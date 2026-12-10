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

(ert-deftest init-local-denote-directory-is-the-note-and-journal-folders ()
  "The first folder, where new notes go, is ~/org/note/; the journal folder is the second."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (list (expand-file-name "~/org/note/")
                       (expand-file-name "~/org/journal/"))
                 denote-directory)))

(ert-deftest init-local-denote-dired-directories-follow-the-denote-directory ()
  "Both Denote folders, their attachments folders if present, and the books folder."
  (unless (locate-library "denote")
    (error "denote is not installed; run ./test-startup.sh first"))
  (require 'denote)
  (should (equal (append
                  (list (expand-file-name "~/org/note/")
                        (expand-file-name "~/org/journal/"))
                  (seq-filter #'file-directory-p
                              (list (expand-file-name "~/org/note/attachments")
                                    (expand-file-name "~/org/journal/attachments")))
                  (list (expand-file-name "~/Documents/books")))
                 denote-dired-directories))
  ;; A folder that does not exist is skipped without an error.
  (let ((denote-dired-directories (list (make-temp-name "/nonexistent/denote-test-"))))
    (should (= 1 (length (denote-dired--modes-dirs-as-dirs))))))

(defmacro init-local-denote-tests--with-folders (vars &rest body)
  "Run BODY with `denote-directory' as two temp folders, bound to VARS (NOTE JOURNAL)."
  (declare (indent 1))
  (let ((root (make-symbol "root")))
    `(let* ((,root (make-temp-file "denote-folders" t))
            (,(nth 0 vars) (file-name-as-directory (expand-file-name "note" ,root)))
            (,(nth 1 vars) (file-name-as-directory (expand-file-name "journal" ,root))))
       (unless (locate-library "denote")
         (error "denote is not installed; run ./test-startup.sh first"))
       (require 'denote)
       (make-directory ,(nth 0 vars))
       (make-directory ,(nth 1 vars))
       (unwind-protect
           (let ((denote-directory (list ,(nth 0 vars) ,(nth 1 vars))))
             ,@body)
         (delete-directory ,root t)))))

(ert-deftest init-local-denote-link-id-resolves-in-the-journal-folder ()
  (init-local-denote-tests--with-folders (_note journal)
    (let ((entry (expand-file-name "20261207T090000__journal.org" journal)))
      (write-region "* a\n" nil entry nil 'quiet)
      (should (equal entry (denote-get-path-by-id "20261207T090000"))))))

(ert-deftest init-local-denote-new-note-goes-to-the-first-folder ()
  (init-local-denote-tests--with-folders (note _journal)
    (save-window-excursion
      (denote "new note" nil)
      (unwind-protect
          (should (equal note (file-name-directory buffer-file-name)))
        (set-buffer-modified-p nil)
        (kill-buffer)))))

(provide 'init-local-denote-tests)
;;; init-local-denote-tests.el ends here
