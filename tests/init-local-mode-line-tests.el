;;; init-local-mode-line-tests.el --- Tests for init-local-mode-line -*- lexical-binding: t -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-mode-line-tests.el -f ert-run-tests-batch-and-exit
;;; Code:

(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)

(declare-function my/mode-line-vc-refresh "init-local-mode-line")
(declare-function nn-mode-line-set "init-display")
(defvar nn-mode-line--git)
(defvar nn-mode-line--vc-cache-table)

;; Define stub Base functions before loading the module so standalone `emacs -Q'
;; runs call the advised `nn-mode-line--vc--refresh' symbol end-to-end and do
;; not signal `void-function' when any of the hooked major modes activate.
(unless (fboundp 'nn-mode-line-set)
  (defun nn-mode-line-set ()
    "No-op stub for standalone `emacs -Q' runs."
    nil))

(defun nn-mode-line--vc--refresh ()
  "Stub that fails if the Local override advice is not active."
  (error "Unadvised nn-mode-line--vc--refresh was called"))

(load-file (expand-file-name "../user-lisp/init-local-mode-line.el"
                             (file-name-directory (or load-file-name buffer-file-name))))

(defun init-local-mode-line-tests--git (dir &rest args)
  "Run git with ARGS in DIR and fail the test unless it exits 0."
  (let ((default-directory (file-name-as-directory dir)))
    (should (eql 0 (apply #'call-process "git" nil nil nil
                          "-c" "user.name=test"
                          "-c" "user.email=test"
                          "-c" "commit.gpgsign=false"
                          args)))))

(defun init-local-mode-line-tests--refresh-in (dir &optional file)
  "Return `nn-mode-line--vc--refresh' in DIR (or visiting FILE)."
  (with-temp-buffer
    (setq default-directory (file-name-as-directory dir)
          buffer-file-name file)
    (nn-mode-line--vc--refresh)))

(ert-deftest init-local-mode-line-registers-hooks-and-advice ()
  (should (advice-member-p #'my/mode-line-vc-refresh 'nn-mode-line--vc--refresh))
  (dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook dired-mode-hook))
    (should (and (boundp hook) (memq #'nn-mode-line-set (symbol-value hook))))))

(ert-deftest init-local-mode-line-reads-normal-checkout-and-linked-worktree ()
  (skip-unless (executable-find "git"))
  (let* ((tmp (make-temp-file "mode-line-git-" t))
         (main-dir (expand-file-name "main" tmp))
         (main-sub (expand-file-name "sub" main-dir))
         (wt-dir (expand-file-name "wt" tmp))
         (wt-sub (expand-file-name "nested/dir" wt-dir))
         (nn-mode-line--git "G:")
         (nn-mode-line--vc-cache-table (make-hash-table :test #'equal)))
    (unwind-protect
        (progn
          (make-directory main-sub t)
          (init-local-mode-line-tests--git main-dir "init" "-q")
          (init-local-mode-line-tests--git main-dir "symbolic-ref" "HEAD" "refs/heads/main")
          (init-local-mode-line-tests--git main-dir "commit" "-q" "--allow-empty" "-m" "init")
          (init-local-mode-line-tests--git main-dir "worktree" "add" "-q"
                                           "-b" "feat/wt-branch" wt-dir)
          (make-directory wt-sub t)
          ;; Confirm the test fixture is a real linked worktree (`.git' is a file).
          (should (file-regular-p (expand-file-name ".git" wt-dir)))
          (should-not (file-directory-p (expand-file-name ".git" wt-dir)))

          ;; Normal checkout: root, subdirectory, and file path.
          (should (equal (init-local-mode-line-tests--refresh-in main-dir) "G:main"))
          (should (equal (init-local-mode-line-tests--refresh-in
                          main-sub (expand-file-name "a.txt" main-sub))
                         "G:main"))

          ;; Linked worktree: root, subdirectory, and file path.
          (should (equal (init-local-mode-line-tests--refresh-in wt-dir) "G:feat/wt-branch"))
          (should (equal (init-local-mode-line-tests--refresh-in
                          wt-sub (expand-file-name "b.txt" wt-sub))
                         "G:feat/wt-branch"))

          ;; Cache holds each checkout's branch separately (`locate-dominating-file'
          ;; abbreviates paths under HOME, such as TEMP on Windows).
          (should (equal (gethash (abbreviate-file-name (file-name-as-directory main-dir))
                                  nn-mode-line--vc-cache-table)
                         "main"))
          (should (equal (gethash (abbreviate-file-name (file-name-as-directory wt-dir))
                                  nn-mode-line--vc-cache-table)
                         "feat/wt-branch")))
      (delete-directory tmp t))))

(ert-deftest init-local-mode-line-handles-relative-gitdir-and-detached-head ()
  (skip-unless (executable-find "git"))
  (let* ((tmp (make-temp-file "mode-line-rel-" t))
         (main-dir (expand-file-name "main" tmp))
         (detached-dir (expand-file-name "detached" tmp))
         (rel-dir (expand-file-name "submod" tmp))
         (real-git (expand-file-name "real-git" tmp))
         (nn-mode-line--git "G:")
         (nn-mode-line--vc-cache-table (make-hash-table :test #'equal)))
    (unwind-protect
        (progn
          ;; Real detached linked worktree.
          (make-directory main-dir t)
          (init-local-mode-line-tests--git main-dir "init" "-q")
          (init-local-mode-line-tests--git main-dir "symbolic-ref" "HEAD" "refs/heads/main")
          (init-local-mode-line-tests--git main-dir "commit" "-q" "--allow-empty" "-m" "init")
          (init-local-mode-line-tests--git main-dir "worktree" "add" "-q" "--detach" detached-dir)
          (should (file-regular-p (expand-file-name ".git" detached-dir)))
          (should (equal (init-local-mode-line-tests--refresh-in detached-dir) "G:!"))

          ;; Relative `gitdir:' path (submodules / `worktree.useRelativePaths') with CRLF.
          (make-directory rel-dir t)
          (make-directory real-git t)
          (with-temp-file (expand-file-name ".git" rel-dir)
            (insert "gitdir: ../real-git\r\n"))
          (with-temp-file (expand-file-name "HEAD" real-git)
            (insert "ref: refs/heads/rel-branch\r\n"))
          (should (equal (init-local-mode-line-tests--refresh-in rel-dir) "G:rel-branch")))
      (delete-directory tmp t))))

(ert-deftest init-local-mode-line-falls-back-without-error-on-invalid-git ()
  (let* ((tmp (make-temp-file "mode-line-err-" t))
         (plain-dir (expand-file-name "plain" tmp))
         (bad-file-dir (expand-file-name "bad-file" tmp))
         (dangling-dir (expand-file-name "dangling" tmp))
         (empty-git-dir (expand-file-name "empty-git" tmp))
         (nn-mode-line--git "G:")
         (nn-mode-line--vc-cache-table (make-hash-table :test #'equal)))
    (unwind-protect
        (progn
          (make-directory plain-dir t)
          (make-directory bad-file-dir t)
          (make-directory dangling-dir t)
          (make-directory (expand-file-name ".git" empty-git-dir) t)
          (with-temp-file (expand-file-name ".git" bad-file-dir)
            (insert "not a gitdir line\n"))
          (with-temp-file (expand-file-name ".git" dangling-dir)
            (insert "gitdir: ./does-not-exist\n"))

          (unless (locate-dominating-file plain-dir ".git")
            (should (equal (init-local-mode-line-tests--refresh-in plain-dir) "G:!")))
          (should (equal (init-local-mode-line-tests--refresh-in bad-file-dir) "G:!"))
          (should (equal (init-local-mode-line-tests--refresh-in dangling-dir) "G:!"))
          (should (equal (init-local-mode-line-tests--refresh-in empty-git-dir) "G:!")))
      (delete-directory tmp t))))

(provide 'init-local-mode-line-tests)
;;; init-local-mode-line-tests.el ends here
