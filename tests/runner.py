#!/usr/bin/env python3
"""Startup smoke test and parallel ERT runner for emacs.d."""
from __future__ import annotations

import argparse
import concurrent.futures
import os
import subprocess
import sys
import time
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

STARTUP_ELISP = """(progn
  (require 'url-vars)
  (setq debug-on-error t
        url-show-status nil)
  (unwind-protect
      (progn
        (load-file "early-init.el")
        (package-activate-all)
        (prepare-user-lisp (not user-lisp-auto-scrape))
        (load-file "init.el")
        ;; early-init.el sets inhibit-message, and only window-setup-hook
        ;; clears it. Batch Emacs never runs that hook on its own.
        (run-hooks 'after-init-hook 'emacs-startup-hook 'window-setup-hook)
        ;; Warnings queued during early startup show up from the command loop,
        ;; which batch Emacs lacks.
        (run-hooks 'delayed-warnings-hook)
        ;; The Base defers most modes to these hooks. Run them so the test
        ;; loads that code too.
        (run-hooks 'nn-first-file-hook 'nn-first-input-hook)
        ;; The checks need the real load order, so they run here.
        (load-file "tests/startup/checks.el"))
    ;; The exit hooks save recentf and savehist into var/. Do not overwrite
    ;; the history of a running Emacs that shares this folder.
    (setq kill-emacs-hook nil)))"""

# Known heavy ERT files run first so worker threads finish together.
HEAVY_FIRST = (
    "tests/init-local-async-installer-tests.el",
    "tests/init-local-eshell-tests.el",
    "tests/init-local-case-guard-tests.el",
    "tests/init-local-denote-journal-tests.el",
)


def check_nbsp(root: Path) -> list[str]:
    """Return sorted POSIX paths of .el files containing a literal U+00A0."""
    hits: list[str] = []
    for name in ("user-lisp", "tests"):
        base = root / name
        if not base.is_dir():
            continue
        for path in base.rglob("*.el"):
            if path.is_file() and b"\xc2\xa0" in path.read_bytes():
                hits.append(path.relative_to(root).as_posix())
    return sorted(hits)


def run_emacs(emacs: str, args: list[str], cwd: Path) -> tuple[bool, str, str]:
    """Run batch Emacs and return (ok, stdout, stderr)."""
    proc = subprocess.run(
        [emacs, *args],
        cwd=str(cwd),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.returncode == 0, proc.stdout, proc.stderr


def run_startup(emacs: str, cwd: Path) -> tuple[bool, str, str]:
    """Run the batch startup sequence and tests/startup/checks.el."""
    return run_emacs(emacs, ["--batch", "--init-directory", ".", "--eval", STARTUP_ELISP], cwd)


def run_ert_file(emacs: str, relpath: str, cwd: Path) -> tuple[bool, str, str]:
    """Run one isolated ERT test file under emacs -Q --batch."""
    return run_emacs(
        emacs,
        ["-Q", "--batch", "-l", relpath, "-f", "ert-run-tests-batch-and-exit"],
        cwd,
    )


def discover_ert_files(root: Path) -> list[str]:
    """Return top-level tests/*.el files ordered heaviest first."""
    paths = [p for p in (root / "tests").glob("*.el") if p.is_file()]
    heavy_rank = {name: i for i, name in enumerate(HEAVY_FIRST)}

    def sort_key(path: Path) -> tuple[int, int, str]:
        rel = path.relative_to(root).as_posix()
        if rel in heavy_rank:
            return (0, heavy_rank[rel], rel)
        return (1, -path.stat().st_size, rel)

    return [p.relative_to(root).as_posix() for p in sorted(paths, key=sort_key)]


def packages_ready(root: Path) -> bool:
    """Return True when elpa/ already holds async-installer for ERT tests."""
    return any(root.glob("elpa/async-installer*"))


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Run the Emacs startup smoke test and parallel ERT suites."
    )
    parser.add_argument(
        "--startup-only",
        action="store_true",
        help="Run only the U+00A0 scan and startup smoke test (skip tests/*.el).",
    )
    parser.add_argument(
        "--profile",
        action="store_true",
        help="Print the slowest checks and their elapsed times.",
    )
    parser.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=min(8, max(4, os.cpu_count() or 4)),
        help="Maximum parallel Emacs worker processes.",
    )
    parser.add_argument(
        "tests",
        nargs="*",
        help="Optional ERT test files to run instead of the full suite.",
    )
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    t0 = time.perf_counter()
    args = parse_args(argv)
    emacs = os.environ.get("EMACS") or "emacs"
    profile = args.profile or os.environ.get("TEST_PROFILE") == "1"

    hits = check_nbsp(REPO_ROOT)
    if hits:
        for path in hits:
            print(path, file=sys.stderr)
        print(
            "A literal U+00A0 is in the files above. Write \\u00a0 in Lisp strings.",
            file=sys.stderr,
        )
        return 1

    if args.startup_only and args.tests:
        print("Cannot combine --startup-only with explicit test files.", file=sys.stderr)
        return 2

    if args.startup_only:
        print("Starting the config in batch Emacs...")
        ok, out, err = run_startup(emacs, REPO_ROOT)
        if out.strip():
            print(out.rstrip())
        if not ok:
            if err.strip():
                print(err.rstrip(), file=sys.stderr)
            print(f"Startup check failed in {time.perf_counter() - t0:.2f}s.", file=sys.stderr)
            return 1
        print(f"Startup check passed ({time.perf_counter() - t0:.2f}s).")
        return 0

    ert_files = args.tests if args.tests else discover_ert_files(REPO_ROOT)
    run_startup_check = not args.tests
    startup_stdout = ""
    failures: list[tuple[str, str]] = []
    timings: list[tuple[float, str]] = []

    # On a fresh checkout, run startup first so package.el installs elpa/async-installer
    # before tests/init-local-async-installer-tests.el reads it.
    if run_startup_check and not packages_ready(REPO_ROOT):
        s = time.perf_counter()
        ok, out, err = run_startup(emacs, REPO_ROOT)
        timings.append((time.perf_counter() - s, "startup"))
        startup_stdout = out
        if not ok:
            detail = "\n".join(part.strip() for part in (out, err) if part.strip())
            print(f"\nFAIL startup\n{detail}", file=sys.stderr)
            print(
                f"\nStartup check failed before ERT in {time.perf_counter() - t0:.2f}s.",
                file=sys.stderr,
            )
            return 1
        run_startup_check = False

    tasks: list[tuple[str, object]] = []
    if ert_files and ert_files[0] == HEAVY_FIRST[0]:
        tasks.append((ert_files[0], lambda f=ert_files[0]: run_ert_file(emacs, f, REPO_ROOT)))
        rest = ert_files[1:]
    else:
        rest = ert_files
    if run_startup_check:
        tasks.append(("startup", lambda: run_startup(emacs, REPO_ROOT)))
    for rel in rest:
        tasks.append((rel, lambda f=rel: run_ert_file(emacs, f, REPO_ROOT)))

    def timed(fn):
        s = time.perf_counter()
        ok, out, err = fn()
        return ok, out, err, time.perf_counter() - s

    workers = max(1, min(args.jobs, len(tasks))) if tasks else 1
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as ex:
        futs = {ex.submit(timed, fn): label for label, fn in tasks}
        for fut in concurrent.futures.as_completed(futs):
            label = futs[fut]
            try:
                ok, out, err, elapsed = fut.result()
            except Exception as exc:  # pragma: no cover
                ok, out, err, elapsed = False, "", repr(exc), 0.0
            timings.append((elapsed, label))
            if label == "startup":
                startup_stdout = out
            if not ok:
                detail = "\n".join(part.strip() for part in (out, err) if part.strip())
                failures.append((label, detail))

    if startup_stdout.strip():
        print(startup_stdout.rstrip())

    dt = time.perf_counter() - t0
    if profile:
        for elapsed, label in sorted(timings, reverse=True)[:12]:
            print(f"  {elapsed:5.2f}s  {label}")

    if failures:
        for label, detail in sorted(failures):
            print(f"\nFAIL {label}\n{detail}", file=sys.stderr)
        print(
            f"\nChecks failed ({len(failures)}/{len(timings)} failed) in {dt:.2f}s.",
            file=sys.stderr,
        )
        return 1

    label = (
        f"startup + {len(ert_files)} ERT suites"
        if not args.tests
        else f"{len(ert_files)} ERT suite(s)"
    )
    print(f"All checks passed ({label} in {dt:.2f}s).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
