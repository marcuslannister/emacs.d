;;; init-local-completion-tests.el --- Completion icon advice tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-completion-tests.el -f ert-run-tests-batch-and-exit
;; The packages are not loaded: the tests give the module `use-package' without
;; installs, and call its functions directly.
;;; Code:

(require 'cl-lib)
(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)
(require 'use-package)

(defvar vertico-mode)
(defvar init-local-completion-tests--keys nil "The (KEY . COMMAND) pairs that the module binds.")
(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-completion-tests--keys)))

(let ((use-package-always-defer t)
      (use-package-always-ensure nil)
      (use-package-ensure-function #'ignore))
  (load (expand-file-name "../user-lisp/init-local-completion.el"
                          (file-name-directory (or load-file-name buffer-file-name)))
        nil t))

(defun init-local-completion-tests--call (in-minibuffer)
  "Call the advice with a fake icon function and original; return which one ran."
  (cl-letf (((symbol-function 'minibufferp) (lambda (&rest _) in-minibuffer)))
    (my/completion-icons-in-minibuffer-only
     (lambda (_orig _metadata _prop) 'icon-advice)
     (lambda (_metadata _prop) 'original)
     'metadata 'affixation-function)))

(ert-deftest init-local-completion-icons-apply-in-the-minibuffer ()
  (should (eq 'icon-advice (init-local-completion-tests--call t))))

(ert-deftest init-local-completion-icons-skip-the-in-buffer-popup ()
  ;; corfu has its own icons (nerd-icons-corfu); a second icon would show per row.
  (should (eq 'original (init-local-completion-tests--call nil))))

(ert-deftest init-local-completion-passes-the-arguments-through ()
  (let (seen)
    (cl-letf (((symbol-function 'minibufferp) (lambda (&rest _) nil)))
      (my/completion-icons-in-minibuffer-only
       #'ignore (lambda (metadata prop) (setq seen (list metadata prop))) 'm 'p))
    (should (equal '(m p) seen))))

(ert-deftest init-local-completion-leader-uses-the-consult-commands ()
  (should (equal '(("C-c ," . consult-buffer)
                   ("C-c r" . consult-recent-file)
                   ("C-c s c g" . consult-ripgrep)
                   ("C-c s c f" . consult-fd)
                   ("C-c s c h" . consult-org-heading)
                   ("C-c s c d" . consult-dir))
                 (reverse init-local-completion-tests--keys))))

(ert-deftest init-local-completion-isearch-c-o-opens-consult-line ()
  (require 'isearch)
  (should (eq 'my/isearch-consult-line (keymap-lookup isearch-mode-map "C-o"))))

(ert-deftest init-local-completion-isearch-hands-the-quoted-string-to-consult-line ()
  (let (seen)
    (cl-letf (((symbol-function 'isearch-done) #'ignore)
              ((symbol-function 'consult-line) (lambda (text) (setq seen text))))
      (let ((isearch-string "a.b") (isearch-regexp nil))
        (my/isearch-consult-line))
      (should (equal "a\\.b" seen))
      (let ((isearch-string "a.b") (isearch-regexp t))
        (my/isearch-consult-line))
      (should (equal "a.b" seen)))))

(ert-deftest init-local-completion-ripgrep-at-point-uses-the-symbol ()
  (let (seen)
    (cl-letf (((symbol-function 'consult-ripgrep) (lambda (dir text) (setq seen (list dir text)))))
      (with-temp-buffer
        (insert "foo-bar baz")
        (goto-char 2)
        (my/consult-ripgrep-at-point))
      (should (equal '(nil "foo-bar") seen)))))

(ert-deftest init-local-completion-files-sort-newest-first ()
  (let* ((dir (make-temp-file "fido-files-" t))
         (older (expand-file-name "a-older.el" dir))
         (newer (expand-file-name "z-newer.el" dir)))
    (unwind-protect
        (progn
          (write-region "" nil older)
          (write-region "" nil newer)
          (set-file-times older (seconds-to-time 1000000000))
          (set-file-times newer (seconds-to-time 1000000100))
          (with-temp-buffer
            (let ((vertico-mode t)
                  (minibuffer-completing-file-name t)
                  (minibuffer-completion-table #'read-file-name-internal)
                  (completion-styles '(flex)))
              (insert (file-name-as-directory dir) ".el")
              (run-hooks 'minibuffer-setup-hook)
              (let ((sort (completion-metadata-get
                           (completion-metadata "" minibuffer-completion-table nil)
                           'display-sort-function)))
                (should (equal (funcall sort '("a-older.el" "z-newer.el"))
                               '("z-newer.el" "a-older.el")))))))
      (delete-directory dir t))))

(ert-deftest init-local-completion-async-min-input-allows-short-chinese ()
  (let* ((min-input
          (lambda (sink)
            (lambda (action)
              (if (stringp action)
                  (funcall sink (if (or (and (not (equal action ""))
                                             (get-text-property 0 'consult--force action))
                                        (>= (length action) 3))
                                    action 'cancel))
                (funcall sink action)))))
         (seen nil)
         (async (funcall (my/consult-async-min-input-cjk min-input)
                         (lambda (action) (push action seen)))))
    (dolist (input '("苏" "苏州" "苏a" "a" "ab" "abc" "" setup))
      (funcall async input))
    (should (equal '("苏" "苏州" "苏a" cancel cancel "abc" cancel setup)
                   (nreverse seen)))))

(provide 'init-local-completion-tests)
;;; init-local-completion-tests.el ends here
