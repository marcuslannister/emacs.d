;;; init-local-mode-line.el --- Mode-line Git branch lookup for worktrees -*- lexical-binding: t -*-
;;; Commentary:
;; The Base's `nn-mode-line--vc--refresh' reads `.git/HEAD' directly and assumes
;; `.git' is a directory.  In a linked worktree or Git submodule, `.git' is a
;; regular file with a `gitdir: <path>' line, so opening a buffer there signals
;; a file error.
;;
;; `init-display.el' removes the `:hook' list from `nn-mode-line' so package
;; installs during `init-lang' do not call the Base lookup before `init-local'
;; loads.  This module overrides `nn-mode-line--vc--refresh' to follow `gitdir:'
;; files safely, and adds `nn-mode-line-set' back to the same four mode hooks.
;;; Code:

(declare-function nn-mode-line-set "init-display")
(defvar nn-mode-line--git)
(defvar nn-mode-line--vc-cache-table)

(defconst my/mode-line-hooks
  '(prog-mode-hook text-mode-hook conf-mode-hook dired-mode-hook)
  "Mode hooks that install `nn-mode-line-set'.")

(defun my/mode-line--git-head-file (root)
  "Return the Git HEAD file path for checkout ROOT, or nil.
ROOT may contain a `.git' directory or a `.git' file with a `gitdir:' line."
  (let* ((dir (file-name-as-directory root))
         (dot-git (expand-file-name ".git" dir)))
    (cond
     ((file-directory-p dot-git)
      (expand-file-name "HEAD" dot-git))
     ((and (file-regular-p dot-git) (file-readable-p dot-git))
      (condition-case nil
          (with-temp-buffer
            (insert-file-contents dot-git)
            (goto-char (point-min))
            (when (re-search-forward "\\`gitdir:[ \t]*\\([^\r\n]+\\)" nil t)
              (let ((gitdir (match-string 1)))
                (unless (string-match-p "\\`[ \t]*\\'" gitdir)
                  (expand-file-name "HEAD" (expand-file-name gitdir dir))))))
        (file-error nil))))))

(defun my/mode-line--read-git-branch (root)
  "Return the checked-out Git branch name for ROOT, or nil."
  (when-let* ((head (my/mode-line--git-head-file root))
              ((file-regular-p head))
              ((file-readable-p head)))
    (condition-case nil
        (with-temp-buffer
          (insert-file-contents head)
          (goto-char (point-min))
          (when (re-search-forward "\\`ref:[ \t]+refs/heads/\\([^\r\n]+\\)" nil t)
            (match-string 1)))
      (file-error nil))))

(defun my/mode-line-vc-refresh ()
  "Return the Git branch segment for the mode line, cached per checkout.
Overrides `nn-mode-line--vc--refresh' so linked worktrees and submodules
work without error."
  (concat
   (or (bound-and-true-p nn-mode-line--git) "")
   (or
    (when-let* ((path (or buffer-file-name default-directory))
                (root (locate-dominating-file path ".git")))
      (let* ((table (and (boundp 'nn-mode-line--vc-cache-table)
                         (hash-table-p nn-mode-line--vc-cache-table)
                         nn-mode-line--vc-cache-table))
             (branch (and table (gethash root table))))
        (unless branch
          (setq branch (my/mode-line--read-git-branch root))
          (when table
            (puthash root branch table)))
        branch))
    "!")))

(advice-add 'nn-mode-line--vc--refresh :override #'my/mode-line-vc-refresh)
(dolist (hook my/mode-line-hooks)
  (add-hook hook #'nn-mode-line-set))

(provide 'init-local-mode-line)
;;; init-local-mode-line.el ends here
