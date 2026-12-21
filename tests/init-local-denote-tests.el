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
                   ("C-c d r" . denote-rename-file)
                   ("C-c d e" . denote-org-extract-org-subtree)
                   ("C-c d g" . consult-denote-grep)
                   ("C-c d f" . consult-denote-find))
                 (reverse init-local-denote-tests--keys))))

(let ((root (expand-file-name ".." (file-name-directory (or load-file-name buffer-file-name)))))
  (dolist (pattern '("elpa/compat-[0-9]*" "elpa/consult-[0-9]*"
                     "elpa/consult-denote-[0-9]*" "elpa/denote-[0-9]*"))
    (dolist (dir (file-expand-wildcards (expand-file-name pattern root)))
      (add-to-list 'load-path dir))))

(defvar consult-denote-grep-command)
(defvar denote-directory)
(defvar denote-dired-directories)
(defvar denote-dired-directories-include-subdirectories)
(defvar denote-file-type)

(ert-deftest init-local-denote-grep-uses-ripgrep ()
  (unless (locate-library "consult-denote")
    (error "consult-denote is not installed; run ./test-startup.sh first"))
  (require 'consult-denote)
  (should (eq #'consult-ripgrep consult-denote-grep-command)))

(ert-deftest init-local-denote-directory-is-the-note-folder ()
  "`denote-directory' is one root, ~/org/note/, and a new note is an Org file."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (expand-file-name "~/org/note/") denote-directory))
  (should (eq 'org denote-file-type)))

(ert-deftest init-local-denote-dired-directories-follow-the-denote-directory ()
  "The root with its subfolders, and the books folder, which may be missing."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (list (expand-file-name "~/org/note/")
                       (expand-file-name "~/Documents/books"))
                 denote-dired-directories))
  (should denote-dired-directories-include-subdirectories)
  ;; A folder that does not exist is skipped without an error.
  (let ((denote-dired-directories (list (make-temp-name "/nonexistent/denote-test-"))))
    (should (= 1 (length (denote-dired--modes-dirs-as-dirs))))))

(defmacro init-local-denote-tests--with-root (var &rest body)
  "Run BODY with `denote-directory' as a temp root, bound to VAR."
  (declare (indent 1))
  `(progn
     (unless (locate-library "denote")
       (error "denote is not installed; run ./test-startup.sh first"))
     (require 'denote)
     (let* ((,var (file-name-as-directory (make-temp-file "denote-root" t)))
            (denote-directory ,var))
       (unwind-protect
           (progn ,@body)
         (delete-directory ,var t)))))

(ert-deftest init-local-denote-link-id-resolves-in-the-journal-folder ()
  (init-local-denote-tests--with-root root
    (let ((entry (expand-file-name "journal/20261207T090000__journal.org" root)))
      (make-directory (file-name-directory entry))
      (write-region "* a\n" nil entry nil 'quiet)
      (should (equal entry (denote-get-path-by-id "20261207T090000"))))))

(ert-deftest init-local-denote-new-note-is-an-org-file-in-the-root ()
  (init-local-denote-tests--with-root root
    (save-window-excursion
      (denote "new note" nil)
      (unwind-protect
          (progn
            (should (equal root (file-name-directory buffer-file-name)))
            (should (string-suffix-p "--new-note.org" buffer-file-name)))
        (set-buffer-modified-p nil)
        (kill-buffer)))))

(provide 'init-local-denote-tests)
;;; init-local-denote-tests.el ends here
