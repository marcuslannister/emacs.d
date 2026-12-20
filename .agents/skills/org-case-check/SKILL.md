---
name: org-case-check
description: "Upcase damage check for ~/org. Use when the user asks to check org files for upcased text, after a case-guard save block or log entry, or when org-gtd projects go missing from the agenda."
---

# org-case-check

Report upcase damage in `~/org`: each damaged file or buffer, its match count, and the
matching lines. `scan.el` in this folder does the scan with the canary patterns from
`user-lisp/init-local-case-guard.el`.

Report only. The undo list of the live buffer is the only history of `~/org`, so the user
repairs the damage with undo in Emacs. Leave every buffer and file in `~/org` unchanged: a
save or a revert deletes that history.

## Steps

### 1. Scan the files on disk

Run from the repository root:

```sh
emacs -Q --batch -L user-lisp -l .agents/skills/org-case-check/scan.el -f org-case-check-files
```

Done when the command exits. No output means every file is clean.

### 2. Scan the live buffers

Damage is in a buffer before it is on disk. Evaluate this form with
`mcp__anvil__emacs-eval-async`, with the absolute path of the repository root for `<root>`:

```elisp
(progn (load "<root>/.agents/skills/org-case-check/scan.el") (org-case-check-buffers))
```

Then poll `mcp__anvil__emacs-eval-result` with the job ID until the status is `done` or `error`.

If the Anvil tools are not available, run this from the repository root:

```sh
emacsclient --eval "(progn (load \"$PWD/.agents/skills/org-case-check/scan.el\") (org-case-check-buffers))"
```

Done when you have the result. `""` means every buffer is clean. If neither way reaches Emacs, or
the job ends with `error`, tell the user that the buffers are not checked.

### 3. Report

Give each damaged file and buffer with its lines. A count at or above the threshold blocks
the save. Show the last entries of the file in `my/case-guard-log-file`, if it exists.
