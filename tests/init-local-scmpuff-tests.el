;;; init-local-scmpuff-tests.el --- Tests for init-local-scmpuff -*- lexical-binding: t -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-scmpuff-tests.el -f ert-run-tests-batch-and-exit
;; The last test runs the real scmpuff and git in Eshell, in a new Git repository in /tmp.  It is
;; skipped when either program is missing.
;;; Code:

(require 'cl-lib)
(require 'ert)
(require 'eshell)
(require 'em-hist)
(require 'em-dirs) ; The test binds variables of these two: they must be special first.
(require 'warnings) ; `display-warning' starts as an autoload, and a stub would not stay.

;; The `gdte' tests stub the Magit functions, so Magit itself is not needed.
(provide 'magit-ediff)
(defvar magit-ediff-quit-hook nil) ; Magit defines it; special here, so the tests can bind it.

(load (expand-file-name "../user-lisp/init-local-scmpuff.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(ert-deftest init-local-scmpuff-split-takes-the-files-from-the-first-line ()
  (should (equal '(("/r/a" "/r/b c") . "# On branch: main\n#\n")
                 (my/scmpuff--split "/r/a\t/r/b c\n# On branch: main\n#\n")))
  (should (equal '(nil . "# nothing\n") (my/scmpuff--split "\n# nothing\n")))
  (should (equal '(nil . "") (my/scmpuff--split ""))))

(ert-deftest init-local-scmpuff-env-holds-the-new-files-only ()
  (let ((process-environment (list "PATH=/bin" "e1=/old/a" "e2=/old/b" "e3=/old/c" "editor=x")))
    (my/scmpuff--set-env '("/new/a" "/new/b"))
    (should (equal "/new/a" (getenv "e1")))
    (should (equal "/new/b" (getenv "e2")))
    (should-not (getenv "e3"))
    (should (equal "x" (getenv "editor")))
    (should (equal "/bin" (getenv "PATH")))
    (my/scmpuff--set-env nil)
    (should-not (getenv "e1"))))

(ert-deftest init-local-scmpuff-exec-args-follow-scmpuff-init ()
  (should (equal '("exec" "--" "git" "add" "1" "2") (my/scmpuff--exec-args '("add" "1" "2"))))
  (should (equal '("exec" "--" "git" "commit" "-m" "x")
                 (my/scmpuff--exec-args '("commit" "-m" "x"))))
  (should (equal '("exec" "--relative" "--" "git" "diff" "1-3")
                 (my/scmpuff--exec-args '("diff" "1-3"))))
  (dolist (subcommand '("checkout" "rm" "reset" "restore"))
    (should (equal "--relative" (cadr (my/scmpuff--exec-args (list subcommand "1"))))))
  (dolist (line '(nil ("status") ("push" "origin") ("--version")))
    (should-not (my/scmpuff--exec-args line))))

(ert-deftest init-local-scmpuff-quote-keeps-an-argument-whole ()
  (should (equal "a\\ b\\;c\\$d" (my/scmpuff--quote "a b;c$d")))
  (should (equal "1-3" (my/scmpuff--quote "1-3"))))

(ert-deftest init-local-scmpuff-setup-warns-and-defines-nothing-without-the-program ()
  (let (warnings)
    (cl-letf (((symbol-function 'executable-find) (lambda (&rest _) nil))
              ((symbol-function 'display-warning)
               (lambda (type message &rest _) (push (cons type message) warnings))))
      (my/scmpuff-setup))
    (should (= 1 (length warnings)))
    (should (eq 'init-local-scmpuff (car (car warnings))))
    (should-not (fboundp 'eshell/gs))
    (should-not (memq 'my/scmpuff--hook-in eshell-mode-hook))))

(ert-deftest init-local-scmpuff-files-resolve-numbers-ranges-and-names ()
  (let ((process-environment (list "e1=/r/a.txt" "e2=/r/b c.txt" "e3=/r/d.txt"))
        (default-directory (file-name-as-directory (expand-file-name temporary-file-directory))))
    (should (equal '("/r/a.txt" "/r/d.txt") (my/scmpuff--files '("1" "3"))))
    (should (equal '("/r/b c.txt" "/r/d.txt") (my/scmpuff--files '("2-3"))))
    (should (equal (list (concat default-directory "x.txt") "/r/a.txt")
                   (my/scmpuff--files '("x.txt" "1"))))
    (should (equal (list (concat default-directory "12x")) (my/scmpuff--files '("12x"))))
    (should-error (my/scmpuff--files '("4")) :type 'user-error)))

(defmacro init-local-scmpuff-tests--with-ediff-stubs (shown &rest body)
  "Run BODY with the Magit functions of `gdte' and `gdtec' stubbed; push each file shown on SHOWN.
A staged file is pushed as (staged . FILE)."
  (declare (indent 1))
  `(cl-letf (((symbol-function 'magit-toplevel) (lambda (&rest _) "/r/"))
             ((symbol-function 'magit-unstaged-files) (lambda (&rest _) '("u1" "u2")))
             ((symbol-function 'magit-staged-files) (lambda (&rest _) '("s1" "s2")))
             ((symbol-function 'magit-ediff-show-unstaged)
              (lambda (file) (push file ,shown)))
             ((symbol-function 'magit-ediff-show-staged)
              (lambda (file) (push (cons 'staged file) ,shown))))
     ,@body))

(ert-deftest init-local-scmpuff-ediff-takes-the-files-one-after-the-other ()
  (let ((process-environment (list "e1=/r/a.txt" "e2=/r/sub/b.txt"))
        (default-directory "/r/")
        (magit-ediff-quit-hook nil)
        shown directories)
    (init-local-scmpuff-tests--with-ediff-stubs shown
      (cl-letf (((symbol-function 'magit-ediff-show-unstaged)
                 (lambda (file) (push file shown) (push default-directory directories))))
        (should-not (my/scmpuff-ediff "1" "2"))
        (should (equal '("a.txt") shown))
        ;; The first session ends: the second file follows, from any buffer.
        (run-hooks 'magit-ediff-quit-hook)
        (let ((default-directory "/elsewhere/"))
          (accept-process-output nil 0.1))
        (should (equal '("sub/b.txt" "a.txt") shown))
        (should (equal '("/r/" "/r/") directories))
        (should-not magit-ediff-quit-hook)))))

(ert-deftest init-local-scmpuff-ediff-without-arguments-takes-every-unstaged-file ()
  (let ((magit-ediff-quit-hook nil) shown)
    (init-local-scmpuff-tests--with-ediff-stubs shown
      (my/scmpuff-ediff)
      (should (equal '("u1") shown)))))

(ert-deftest init-local-scmpuff-ediff-staged-shows-the-staged-changes ()
  (let ((process-environment (list "e1=/r/a.txt"))
        (magit-ediff-quit-hook nil)
        printed shown)
    (init-local-scmpuff-tests--with-ediff-stubs shown
      (my/scmpuff-ediff-staged)
      (my/scmpuff-ediff-staged "1")
      (should (equal '((staged . "a.txt") (staged . "s1")) shown))
      (cl-letf (((symbol-function 'magit-staged-files) #'ignore)
                ((symbol-function 'eshell-print) (lambda (text) (push text printed))))
        (my/scmpuff-ediff-staged)))
    (should (equal '("No staged changes\n") printed))))

(ert-deftest init-local-scmpuff-ediff-says-so-when-nothing-changed ()
  (let (printed shown)
    (init-local-scmpuff-tests--with-ediff-stubs shown
      (cl-letf (((symbol-function 'magit-unstaged-files) #'ignore)
                ((symbol-function 'eshell-print) (lambda (text) (push text printed))))
        (my/scmpuff-ediff)))
    (should (equal '("No unstaged changes\n") printed))
    (should-not shown)))

(ert-deftest init-local-scmpuff-ediff-needs-a-repository ()
  (cl-letf (((symbol-function 'magit-toplevel) #'ignore))
    (should-error (my/scmpuff-ediff) :type 'user-error)))

(defun init-local-scmpuff-tests--run (buffer command)
  "Type COMMAND in the Eshell BUFFER, press RET, and wait for the next prompt.
Return the text of the buffer from the command on."
  (with-current-buffer buffer
    (goto-char (point-max))
    (let ((start (point)))
      (insert command)
      (eshell-send-input)
      (let ((deadline (+ (float-time) 20)))
        (while (and (< (float-time) deadline)
                    (not (string-match-p "\\$ \\'" (buffer-substring-no-properties
                                                   (max start (- (point-max) 2)) (point-max)))))
          (accept-process-output nil 0.1)))
      (buffer-substring-no-properties start (point-max)))))

(ert-deftest init-local-scmpuff-numbers-work-in-eshell ()
  (when (eq system-type 'windows-nt)
    (ert-skip "Windows Emacs has no pseudo-terminal for the colored scmpuff status"))
  (skip-unless (and (executable-find "scmpuff") (executable-find "git")))
  (let* ((repo (file-name-as-directory (make-temp-file "scmpuff-test" t)))
         (default-directory repo)
         (eshell-directory-name (make-temp-file "eshell-test" t))
         (eshell-history-file-name nil)
         (eshell-last-dir-ring-file-name nil)
         (process-environment (cons "GIT_CONFIG_GLOBAL=/dev/null" process-environment))
         buffer)
    (unwind-protect
        (progn
          (should (eq 0 (call-process "git" nil nil nil "init" "-q")))
          (dolist (file '("a.txt" "b.txt" "c.txt"))
            (with-temp-file (expand-file-name file repo) (insert file)))
          (my/scmpuff-setup)
          (setq buffer (eshell t))
          (with-current-buffer buffer (setq default-directory repo))
          ;; gs numbers the untracked files, and sets $e1 ... $e3.
          (should (string-match-p "\\[1\\] +a\\.txt" (init-local-scmpuff-tests--run buffer "gs")))
          ;; The status has its colors: scmpuff runs on a pty.
          (with-current-buffer buffer
            (goto-char (point-min))
            (should (re-search-forward "Untracked files" nil t))
            ;; Only the arrow before the heading is colored, not the words.
            (should (get-text-property (- (match-beginning 0) 2) 'font-lock-face)))
          (should (equal (expand-file-name "b.txt" (file-truename repo))
                         (file-truename (with-current-buffer buffer (getenv "e2")))))
          ;; git add 1 3 adds the first and the third file, then shows the status again.
          (let ((output (init-local-scmpuff-tests--run buffer "git add 1 3")))
            (should (string-match-p "Changes to be committed" output)))
          (should (equal '("A  a.txt" "A  c.txt" "?? b.txt")
                         (with-temp-buffer
                           (let ((default-directory repo))
                             (call-process "git" nil t nil "status" "--porcelain"))
                           (split-string (string-trim-right (buffer-string)) "\n"))))
          ;; A line with no number, and another git command, run as they did before.
          (should (string-match-p "On branch\\|No commits"
                                  (init-local-scmpuff-tests--run buffer "git status"))))
      (when (buffer-live-p buffer)
        (let ((kill-buffer-query-functions nil)) (kill-buffer buffer)))
      (fmakunbound 'eshell/gs)
      (remove-hook 'eshell-mode-hook #'my/scmpuff--hook-in)
      (delete-directory repo t)
      (delete-directory eshell-directory-name t))))

(provide 'init-local-scmpuff-tests)
;;; init-local-scmpuff-tests.el ends here
