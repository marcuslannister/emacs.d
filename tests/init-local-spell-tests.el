;;; init-local-spell-tests.el --- Test the Flyspell startup guard -*- lexical-binding: t -*-

(require 'cl-lib)
(require 'ert)
(require 'warnings)

(defvar org-mode-hook)
(defvar markdown-ts-mode-hook)
(defvar git-commit-setup-hook)

(defconst init-local-spell-tests--module
  (expand-file-name "../user-lisp/init-local-spell.el"
                    (file-name-directory load-file-name)))

(ert-deftest init-local-spell-keeps-flyspell-hooks-only-with-aspell ()
  (dolist (aspell '(nil "/bin/aspell"))
    (let ((org-mode-hook '(flyspell-mode ignore))
          (markdown-ts-mode-hook '(flyspell-mode))
          (git-commit-setup-hook '(flyspell-mode))
          warnings)
      (cl-letf (((symbol-function 'executable-find)
                 (lambda (program) (should (equal program "aspell")) aspell))
                ((symbol-function 'display-warning)
                 (lambda (type message &rest _) (push (cons type message) warnings))))
        (load init-local-spell-tests--module nil t))
      (should (equal org-mode-hook (if aspell '(flyspell-mode ignore) '(ignore))))
      (should (equal markdown-ts-mode-hook (and aspell '(flyspell-mode))))
      (should (equal git-commit-setup-hook (and aspell '(flyspell-mode))))
      (if aspell
          (should-not warnings)
        (should (= (length warnings) 1))
        (should (eq (caar warnings) 'init-local-spell))
        (should (string-match-p "Aspell is not on PATH" (cdar warnings)))))))

;;; init-local-spell-tests.el ends here
