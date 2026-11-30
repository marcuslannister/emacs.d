;;; init-local-denote-tests.el --- Denote module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-denote-tests.el -f ert-run-tests-batch-and-exit
;; Denote is not loaded: the module only registers deferred forms and keys.
;;; Code:

(require 'ert)
(require 'use-package)

(defvar init-local-denote-tests--keys nil "The (KEY . COMMAND) pairs that the module binds.")
(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-denote-tests--keys)))

;; Load with deferral and without package installs.
(let ((use-package-always-defer t)
      (use-package-always-ensure nil)
      (use-package-ensure-function #'ignore))
  (load (expand-file-name "../user-lisp/init-local-denote.el"
                          (file-name-directory (or load-file-name buffer-file-name)))
        nil t))

(ert-deftest init-local-denote-binds-the-note-keys ()
  (should (equal '(("C-c d n" . denote)
                   ("C-c d r" . denote-rename-file))
                 (reverse init-local-denote-tests--keys))))

(provide 'init-local-denote-tests)
;;; init-local-denote-tests.el ends here
