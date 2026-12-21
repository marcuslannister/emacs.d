;;; init-local-themes-tests.el --- Theme module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-themes-tests.el -f ert-run-tests-batch-and-exit
;; The theme is not loaded here: the tests stub the frame functions.
;;; Code:

(require 'cl-lib)
(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)
(require 'use-package)

(defvar init-local-themes-tests--keys nil "The (KEY . COMMAND) pairs that the module binds.")
(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-themes-tests--keys)))

;; Load without package installs.  The module demands modus-themes, so give it a fake
;; feature, and stub `load-theme' so no theme loads.
(let ((use-package-always-ensure nil)
      (use-package-ensure-function #'ignore)
      (themes nil))
  (provide 'modus-themes)
  (unwind-protect
      (cl-letf (((symbol-function 'load-theme) (lambda (theme &rest _) (push theme themes))))
        (load (expand-file-name "../user-lisp/init-local-themes.el"
                                (file-name-directory (or load-file-name buffer-file-name)))
              nil t)
        (defconst init-local-themes-tests--loaded-themes themes))
    (setq features (delq 'modus-themes features))))

(ert-deftest init-local-themes-loads-modus-operandi-tinted ()
  (should (equal '(modus-operandi-tinted) init-local-themes-tests--loaded-themes)))

(ert-deftest init-local-themes-toggle-is-on-the-leader-and-not-on-f5 ()
  (should (equal '(("C-c T" . modus-themes-toggle)) init-local-themes-tests--keys)))

(ert-deftest init-local-themes-magit-fast-labels-use-theme-faces ()
  "A fixed color is unreadable on one of the two Modus themes."
  (should (= 6 (length my/magit-fast-status-alist)))
  (dolist (entry my/magit-fast-status-alist)
    (let ((face (cddr entry)))
      (should (stringp (cadr entry)))
      (should (proper-list-p entry))
      (should-not (plist-member face :foreground))
      (should (symbolp (plist-get face :inherit))))))

(ert-deftest init-local-themes-math-font-runs-after-the-base-fonts ()
  "The Base sets a font for all of Unicode, so the math font must come later."
  ;; The module must add the advice itself, before the Base defines the function.
  (should (advice-member-p #'my/math-font-setup 'nn-font-init))
  (dolist (case '(("STIX Two Math" "Segoe UI Symbol") ("Segoe UI Symbol") ()))
    (let (calls)
      ;; `defalias' keeps the advice, as the `defun' in init.el does.
      (defalias 'nn-font-init (lambda () (push 'base calls)))
      (cl-letf (((symbol-function 'find-font)
                 (lambda (spec &rest _) (member (symbol-name (font-get spec :family)) case)))
                ((symbol-function 'set-fontset-font)
                 (lambda (_ range spec &rest _)
                   (push (list range (symbol-name (font-get spec :family))) calls))))
        (nn-font-init))
      (should (equal (cons 'base (and case `(((#x1D400 . #x1D7FF) ,(car case)))))
                     (reverse calls))))))

(provide 'init-local-themes-tests)
;;; init-local-themes-tests.el ends here
