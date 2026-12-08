;;; init-local-denote-tests.el --- Denote module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-denote-tests.el -f ert-run-tests-batch-and-exit
;; The tests of the keys do not load Denote: the module only registers deferred forms and keys.
;; The tests of the folders use the real Denote that ./test-startup.sh installs under elpa/, because
;; the settings of the module apply when Denote loads.  They read no file of ~/org.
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

(let ((root (expand-file-name ".." (file-name-directory (or load-file-name buffer-file-name)))))
  (dolist (dir (file-expand-wildcards (expand-file-name "elpa/denote-[0-9]*" root)))
    (add-to-list 'load-path dir)))

(defvar denote-directory)
(defvar denote-dired-directories)

(ert-deftest init-local-denote-directory-is-the-journal-folder ()
  "`denote-directory' is ~/org/journal/ only, the folder of the journal."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (expand-file-name "~/org/journal/") denote-directory)))

(ert-deftest init-local-denote-dired-directories-follow-the-denote-directory ()
  "The attachments folder is in `denote-directory'; the books folder may be missing."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (list (expand-file-name "~/org/journal/")
                       (expand-file-name "~/org/journal/attachments")
                       (expand-file-name "~/Documents/books"))
                 denote-dired-directories))
  ;; A folder that does not exist is skipped without an error.
  (let ((denote-dired-directories (list (make-temp-name "/nonexistent/denote-test-"))))
    (should (= 1 (length (denote-dired--modes-dirs-as-dirs))))))

(provide 'init-local-denote-tests)
;;; init-local-denote-tests.el ends here
