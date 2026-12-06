;;; init-local-denote-journal-tests.el --- Denote Journal module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-denote-journal-tests.el -f ert-run-tests-batch-and-exit
;; Denote Journal is not loaded: the tests stub what the module calls from it.
;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'use-package)
(require 'warnings)

(defvar denote-file-type 'markdown-yaml)
(defvar journelly-to-denote-journal-source-file)

(defvar init-local-denote-journal-tests--keys nil
  "The (KEY . COMMAND) pairs that the module binds.")
(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-denote-journal-tests--keys)))

;; Load with deferral and without package installs.
(let ((use-package-always-defer t)
      (use-package-always-ensure nil)
      (use-package-ensure-function #'ignore))
  (load (expand-file-name "../user-lisp/init-local-denote-journal.el"
                          (file-name-directory (or load-file-name buffer-file-name)))
        nil t))

(ert-deftest init-local-denote-journal-binds-the-journal-keys ()
  (let ((expected '(("C-c j i" . my/journelly-open)
                    ("C-c j n" . my/denote-journal-new-line)
                    ("C-c j o" . denote-journal-new-or-existing-entry)
                    ("C-c j l" . denote-journal-link-or-create-entry)
                    ("C-c j c" . my/denote-journal-capture))))
    (when (file-directory-p my/journelly-to-denote-journal-directory)
      (setq expected (append expected '(("C-c j s" . journelly-to-denote-journal-sync)))))
    (should (equal expected (reverse init-local-denote-journal-tests--keys))))
  (should (commandp #'my/denote-journal-new-line))
  (should (commandp #'my/denote-journal-capture)))

(ert-deftest init-local-denote-journal-missing-sync-checkout-warns-and-skips-key ()
  (let ((my/journelly-to-denote-journal-directory "/nonexistent/journelly-to-denote-journal/")
        (init-local-denote-journal-tests--keys nil)
        warned)
    (cl-letf (((symbol-function 'display-warning) (lambda (&rest args) (setq warned args))))
      (my/journelly-to-denote-journal-register))
    (should warned)
    (should (string-match-p "/nonexistent/journelly-to-denote-journal/" (nth 1 warned)))
    (should-not init-local-denote-journal-tests--keys)))

(ert-deftest init-local-denote-journal-present-sync-checkout-registers-autoload-and-key ()
  (let* ((dir (make-temp-file "journelly-pkg-" t))
         (my/journelly-to-denote-journal-directory (file-name-as-directory dir))
         (my/journelly-file "/tmp/test-journelly.org")
         (journelly-to-denote-journal-source-file nil)
         (load-path load-path)
         (init-local-denote-journal-tests--keys nil)
         (cmds '(journelly-to-denote-journal-sync
                 journelly-to-denote-journal-sync-all
                 journelly-to-denote-journal-preview))
         (saved-fns (mapcar (lambda (sym) (cons sym (and (fboundp sym) (symbol-function sym))))
                            cmds)))
    (unwind-protect
        (progn
          (dolist (sym cmds) (fmakunbound sym))
          (my/journelly-to-denote-journal-register)
          (should (member my/journelly-to-denote-journal-directory load-path))
          (should (equal journelly-to-denote-journal-source-file my/journelly-file))
          (should (equal '(("C-c j s" . journelly-to-denote-journal-sync))
                         init-local-denote-journal-tests--keys))
          (dolist (sym cmds)
            (should (autoloadp (symbol-function sym)))))
      (dolist (pair saved-fns)
        (if (cdr pair)
            (fset (car pair) (cdr pair))
          (fmakunbound (car pair))))
      (delete-directory dir t))))

(defun init-local-denote-journal-tests--new-line (text)
  "Run `my/denote-journal-new-line' on an entry with TEXT.
Return the buffer text, whether point is at the end, and whether Hel
insert state was turned on."
  (let (insert)
    (with-temp-buffer
      (insert text)
      (goto-char (point-min))
      (cl-letf (((symbol-function 'denote-journal-new-or-existing-entry) #'ignore)
                ((symbol-function 'hel-insert-state) (lambda (arg) (setq insert arg))))
        (my/denote-journal-new-line))
      (list (buffer-string) (eobp) insert))))

(ert-deftest init-local-denote-journal-new-line-adds-a-time-heading-at-the-end ()
  (let ((heading (format-time-string "* %H:%M ")))
    (should (equal (list (concat "#+title:\n\n* 09:00 a\n" heading) t 1)
                   (init-local-denote-journal-tests--new-line "#+title:\n\n* 09:00 a\n")))
    ;; An entry that does not end with a newline gets one first.
    (should (equal (list (concat "* 09:00 a\n" heading) t 1)
                   (init-local-denote-journal-tests--new-line "* 09:00 a")))))

(ert-deftest init-local-denote-journal-add-appends-a-time-heading-and-saves ()
  (let ((file (make-temp-file "journal" nil ".org" "* 09:00 a")))
    (unwind-protect
        (cl-letf (((symbol-function 'denote-journal-path-to-new-or-existing-entry)
                   (lambda () file)))
          (should (equal file (my/denote-journal-add "say \"hi\"")))
          (kill-buffer (get-file-buffer file))
          (should (equal (concat "* 09:00 a\n" (format-time-string "* %H:%M ") "say \"hi\"\n")
                         (with-temp-buffer
                           (insert-file-contents file)
                           (buffer-string)))))
      (delete-file file))))

(ert-deftest init-local-denote-journal-new-entry-is-org ()
  (should (eq 'org (my/denote-journal--org-entry (lambda () denote-file-type))))
  (should (eq 'markdown-yaml denote-file-type)))

(ert-deftest init-local-denote-journal-journelly-opens-read-only ()
  (let ((file (make-temp-file "journelly" nil ".org" "* a\n")))
    (unwind-protect
        (let ((my/journelly-file file))
          (my/journelly-open)
          (should (equal file (buffer-file-name)))
          (should buffer-read-only)
          (kill-buffer))
      (delete-file file))))

(ert-deftest init-local-denote-journal-capture-uses-the-j-template ()
  (let (called)
    (cl-letf (((symbol-function 'org-capture) (lambda (&rest args) (setq called args))))
      (my/denote-journal-capture))
    (should (equal '(nil "j") called))))

(provide 'init-local-denote-journal-tests)
;;; init-local-denote-journal-tests.el ends here
