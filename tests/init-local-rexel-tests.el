;;; init-local-rexel-tests.el --- Rexel module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-rexel-tests.el -f ert-run-tests-batch-and-exit
;; Rexel is not loaded: the tests stub the program lookup and the leader.
;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'use-package)

(defvar init-local-rexel-tests--keys nil "The (KEY . COMMAND) pairs that the module binds.")

(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-rexel-tests--keys)))

(load (expand-file-name "../user-lisp/init-local-rexel.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(ert-deftest init-local-rexel-setup-warns-without-the-rex-program ()
  (let (init-local-rexel-tests--keys warnings)
    (cl-letf (((symbol-function 'executable-find) #'ignore)
              ((symbol-function 'file-executable-p) #'ignore)
              ((symbol-function 'display-warning)
               (lambda (type &rest _) (push type warnings))))
      (my/rexel-setup))
    (should (equal warnings '(init-local-rexel)))
    (should-not init-local-rexel-tests--keys)))

(ert-deftest init-local-rexel-setup-uses-the-copy-in-rex-app ()
  (let (init-local-rexel-tests--keys warnings)
    (cl-letf (((symbol-function 'executable-find) #'ignore)
              ((symbol-function 'file-executable-p)
               (lambda (f) (equal f my/rexel-app-program)))
              ((symbol-function 'use-package-ensure-elpa) #'ignore)
              ((symbol-function 'display-warning)
               (lambda (type &rest _) (push type warnings))))
      (my/rexel-setup))
    (should-not warnings)
    (should (autoloadp (symbol-function 'rexel)))
    (should (autoloadp (symbol-function 'rexel-project)))
    (should (eq (alist-get "C-c g r" init-local-rexel-tests--keys nil nil #'equal) 'rexel))))

;; The real clone, which ./test-startup.sh puts in place.
(defconst init-local-rexel-tests--clone
  (expand-file-name "../var/external-packages/rexel"
                    (file-name-directory (or load-file-name buffer-file-name))))

(ert-deftest init-local-rexel-consult-setup-adds-the-extension-and-keys ()
  (skip-unless (file-directory-p init-local-rexel-tests--clone))
  (let ((load-path load-path)
        (saved-map (copy-keymap global-map))
        (lib (expand-file-name "lisp/rexel.el" init-local-rexel-tests--clone)))
    (unwind-protect
        (cl-letf (((symbol-function 'locate-library) (lambda (&rest _) lib))
                  ((symbol-function 'use-package-ensure-elpa) #'ignore))
          (my/rexel-consult-setup)
          (should (member (expand-file-name "extensions/consult-rexel/"
                                            init-local-rexel-tests--clone)
                          (mapcar #'file-name-as-directory load-path)))
          (should (autoloadp (symbol-function 'consult-rexel-project)))
          (should (eq (key-binding (kbd "C-x m")) 'consult-rexel)))
      (setq global-map saved-map)
      (use-global-map saved-map))))

(ert-deftest init-local-rexel-consult-setup-skips-without-the-clone ()
  (let ((load-path load-path))
    (cl-letf (((symbol-function 'locate-library) #'ignore))
      (my/rexel-consult-setup))
    (should (equal load-path load-path))
    (should-not (seq-some (lambda (d) (string-match-p "consult-rexel" d)) load-path))))

(provide 'init-local-rexel-tests)
;;; init-local-rexel-tests.el ends here
