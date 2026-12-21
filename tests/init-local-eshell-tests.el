;;; init-local-eshell-tests.el --- Tests for init-local-eshell -*- lexical-binding: t -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-eshell-tests.el -f ert-run-tests-batch-and-exit
;; The three Eshell packages are not installed here, so the tests stub them.
;;; Code:

(require 'cl-lib)
(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)
(require 'use-package)
(require 'eshell)
;; A test binds the variables of these before it starts Eshell: they must be special.
(require 'esh-cmd)
(require 'esh-proc)
(require 'em-hist)
(require 'em-dirs)
;; A test stubs `project-current', and the real one would load this.
(require 'project)
;; -Q uses ~/.emacs.d: never install there.
(setq use-package-ensure-function #'ignore use-package-always-defer t)

(defvar init-local-eshell-tests--keys nil "The (KEY . COMMAND) pairs that the module binds.")

(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-eshell-tests--keys)))

;; Stand-ins for the packages, so that no hook or `:after' form needs the real ones.
(dolist (feature '(eshell-z eshell-syntax-highlighting esh-autosuggest))
  (provide feature))
(dolist (command '(esh-autosuggest-mode eshell-syntax-highlighting-global-mode))
  (defalias command #'ignore))

(defvar company-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map [remap completion-at-point] #'company-complete-common)
    (define-key map [remap complete-symbol] #'company-complete-common)
    map)
  "A stand-in with the remaps that the real `company-mode-map' has.")

(defvar corfu-map (make-sparse-keymap) "A stand-in for the global `corfu-map'.")

(defvar eshell-z-freq-dir-hash-table-file-name nil "A stand-in for the eshell-z data file.")

(defconst init-local-eshell-tests--dir
  (file-name-directory (or load-file-name buffer-file-name)))

(let ((user-emacs-directory (expand-file-name ".." init-local-eshell-tests--dir)))
  (load (expand-file-name "../user-lisp/init-local-eshell.el" init-local-eshell-tests--dir)
        nil t))

(defun init-local-eshell-tests--history (input)
  "Return what `my/eshell-add-input-to-history' hands to the original for INPUT."
  (let (seen)
    (my/eshell-add-input-to-history (lambda (line) (setq seen line)) input)
    seen))

(ert-deftest init-local-eshell-script-prefers-the-os-file-then-the-plain-file ()
  (let* ((user-emacs-directory init-local-eshell-tests--dir)
         (plain (concat user-emacs-directory "eshell/profile"))
         (mac (concat plain "-mac"))
         (system-type 'darwin))
    (cl-letf (((symbol-function 'file-readable-p)
               (lambda (file) (member file (list mac plain)))))
      (should (equal mac (my/eshell--script "profile"))))
    (cl-letf (((symbol-function 'file-readable-p)
               (lambda (file) (equal file plain))))
      (should (equal plain (my/eshell--script "profile"))))
    (cl-letf (((symbol-function 'file-readable-p) #'ignore))
      (should-not (my/eshell--script "profile")))))

(ert-deftest init-local-eshell-the-repo-has-a-profile-for-each-os ()
  (dolist (os '("mac" "windows"))
    (should (file-readable-p (expand-file-name (concat "../eshell/profile-" os)
                                               init-local-eshell-tests--dir)))))

(ert-deftest init-local-eshell-history-makes-the-cd-directory-absolute ()
  (let* ((default-directory init-local-eshell-tests--dir)
         (absolute (concat "cd " default-directory "c")))
    (should (equal absolute (init-local-eshell-tests--history "cd c")))
    (should (equal absolute (init-local-eshell-tests--history absolute)))
    (should (equal (format "cd %s" (expand-file-name "~/c"))
                   (init-local-eshell-tests--history "cd ~/c")))))

(ert-deftest init-local-eshell-history-leaves-other-lines-alone ()
  (let ((default-directory "/a/b/"))
    (dolist (line '("cd" "cd -" "cd /ssh:host:/tmp" "cd My Docs" "echo cd c" "git status"))
      (should (equal line (init-local-eshell-tests--history line))))))

(ert-deftest init-local-eshell-history-strips-text-properties ()
  (should-not (text-properties-at 0 (init-local-eshell-tests--history
                                     (propertize "git status" 'face 'bold)))))

(ert-deftest init-local-eshell-input-filter-skips-listing-commands ()
  (dolist (line '("ls -l" "lsd -a" "l x" " git status" ""))
    (should-not (my/eshell-input-filter line)))
  (dolist (line '("git status" "lsof -i" "less x"))
    (should (my/eshell-input-filter line))))

(ert-deftest init-local-eshell-buffer-name-shows-the-project-and-the-sub-directory ()
  (with-temp-buffer
    ;; A project root with a `~', as `project-root' returns it for a Git project.
    (cl-letf (((symbol-function 'project-current) (lambda (&rest _) '(transient . "~/proj/"))))
      (let ((default-directory (expand-file-name "~/proj/sub/")))
        (my/eshell-sync-dir-in-buffer-name)
        (should (equal "*eshell proj* sub/" (buffer-name)))))
    (cl-letf (((symbol-function 'project-current) #'ignore))
      (let ((default-directory "/a/b/"))
        (my/eshell-sync-dir-in-buffer-name)
        (should (equal "*eshell /a/b/*" (buffer-name)))))))

(ert-deftest init-local-eshell-binds-the-leader-key ()
  (should (equal '(("C-c e c" . my/eshell-current-directory)) init-local-eshell-tests--keys))
  (should (commandp 'my/eshell-current-directory)))

(ert-deftest init-local-eshell-starts-with-the-keys-and-completion ()
  (let ((eshell-directory-name (make-temp-file "eshell-test" t))
        (process-connection-type nil) ; the Base sets it so
        (eshell-history-file-name nil)
        (eshell-last-dir-ring-file-name nil)
        corfu-on buffer)
    (unwind-protect
        (progn
          (cl-letf (((symbol-function 'corfu-mode) (lambda (&rest _) (setq corfu-on t))))
            (setq buffer (eshell t)))
          (with-current-buffer buffer
            ;; The Base turns Corfu on only in `prog-mode'.
            (should corfu-on)
            ;; RET in the popup inserts the candidate and runs the line; other modes keep theirs.
            (should (eq #'corfu-send (lookup-key corfu-map (kbd "<return>"))))
            (should (eq #'corfu-send (lookup-key corfu-map (kbd "RET"))))
            ;; The Base selects the first candidate, and RET then ran `cd var/erc/', not `cd var/'.
            (should (eq 'valid corfu-preselect)))
          (with-temp-buffer (should-not (lookup-key corfu-map (kbd "RET"))))
          (with-current-buffer buffer
            (should (eq #'my/eshell-redirect-to-buffer (key-binding (kbd "C-c >"))))
            (should (eq #'consult-history (key-binding (kbd "M-r"))))
            (should (equal '(pcomplete-completions-at-point cape-file)
                           completion-at-point-functions))
            (should (equal eshell-prompt-regexp outline-regexp))
            ;; eza reads a pipe for its file names, and a bare `ls' then waits for ever.
            (should process-connection-type)
            (should (memq #'my/eshell-eza-named-command eshell-named-command-hook))))
      (when (buffer-live-p buffer) (kill-buffer buffer))
      (delete-directory eshell-directory-name t))))

(ert-deftest init-local-eshell-company-leaves-tab-to-completion-at-point ()
  ;; esh-autosuggest turns on company, whose remap made TAB say "No completion found".
  (should-not (lookup-key company-mode-map [remap completion-at-point]))
  (should-not (lookup-key company-mode-map [remap complete-symbol])))

(ert-deftest init-local-eshell-eza-needs-dot-detects-missing-paths ()
  (dolist (args '(nil
                  ("-l" "-snew" "--icons")
                  ("-L" "2")
                  ("-s" "name")
                  ("--color" "always")
                  ("--icons" "always")
                  ("--")))
    (should (my/eshell--eza-needs-dot-p args)))
  (dolist (args '((".")
                  ("-l" "user-lisp")
                  ("-L" "2" "docs")
                  ("--color" "AGENTS.md")
                  ("--help")
                  ("-?")
                  ("--version")
                  ("-v")
                  ("--stdin")
                  ("--" "-file")))
    (should-not (my/eshell--eza-needs-dot-p args))))

(ert-deftest init-local-eshell-eza-hook-appends-dot-on-windows-and-pipes ()
  (let ((eshell-in-pipeline-p nil)
        (expected (eshell-parse-command "*eza" '("-l" "-snew" "--icons" "--" "."))))
    ;; Windows has no pty support, so `eza' gets `.' even when `process-connection-type' is t.
    (let ((system-type 'windows-nt)
          (process-connection-type t))
      (should (equal expected
                     (catch 'eshell-replace-command
                       (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons" nil)))))
      (should-not (catch 'eshell-replace-command
                    (my/eshell-eza-named-command "eza" '("-l" "docs"))))
      (should-not (catch 'eshell-replace-command
                    (my/eshell-eza-named-command "git" '("status"))))
      (should (equal expected
                     (catch 'eshell-replace-command
                       (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons" "--")))))
      ;; First stage of a pipeline still has no stdin input; later stages do.
      (let ((eshell-in-pipeline-p 'first))
        (should (equal (eshell-parse-command "*eza" '("-l" "-snew" "--icons" "--" "."))
                       (catch 'eshell-replace-command
                         (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons"))))))
      (dolist (stage '(last t))
        (let ((eshell-in-pipeline-p stage))
          (should-not (catch 'eshell-replace-command
                        (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons")))))))
    ;; On macOS, a pty needs no rewrite, while a pipe still gets `.'.
    (let ((system-type 'darwin)
          (process-connection-type t))
      (should-not (catch 'eshell-replace-command
                    (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons")))))
    (let ((system-type 'darwin)
          (process-connection-type nil))
      (should (equal expected
                     (catch 'eshell-replace-command
                       (my/eshell-eza-named-command "eza" '("-l" "-snew" "--icons"))))))))

(ert-deftest init-local-eshell-eza-aliases-forward-arguments ()
  (let ((alias-file (expand-file-name "../eshell/alias" init-local-eshell-tests--dir))
        (count 0))
    (with-temp-buffer
      (insert-file-contents alias-file)
      (while (re-search-forward "^alias \\([^ ]+\\) \\(eza\\(?: .*\\)?\\)$" nil t)
        (setq count (1+ count))
        (should (string-suffix-p " $*" (match-string 2)))))
    (should (> count 0))))

(ert-deftest init-local-eshell-l-does-not-hang-on-a-pipe ()
  (unless (executable-find "eza")
    (ert-skip "eza is not on PATH"))
  (let ((eshell-directory-name (expand-file-name "../eshell" init-local-eshell-tests--dir))
        (eshell-history-file-name nil)
        (eshell-last-dir-ring-file-name nil)
        (default-directory (expand-file-name ".." init-local-eshell-tests--dir))
        buffer)
    (unwind-protect
        (progn
          (setq buffer (eshell t))
          (with-current-buffer buffer
            ;; Simulate Windows / pipe stdin where `eza' cannot see a tty.
            (setq-local process-connection-type nil)
            (insert "l")
            (eshell-send-input)
            (let ((i 0))
              (while (and (< i 30) (eshell-interactive-process))
                (accept-process-output nil 0.1)
                (setq i (1+ i))))
            (should-not (eshell-interactive-process))
            (should (string-match-p "init\\.el" (buffer-string)))))
      (when (buffer-live-p buffer) (kill-buffer buffer)))))

(ert-deftest init-local-eshell-windows-utf8-read-binds-read-only-on-windows ()
  (should (advice-member-p #'my/eshell-windows-utf8-read 'eshell-gather-process-output))
  (let ((capture (lambda (_cmd _args)
                   (cons coding-system-for-read coding-system-for-write))))
    (let ((system-type 'windows-nt)
          (coding-system-for-read nil)
          (coding-system-for-write nil))
      (should (equal '(utf-8-dos . nil)
                     (my/eshell-windows-utf8-read capture "eza" '("-l")))))
    (let ((system-type 'windows-nt)
          (coding-system-for-read 'no-conversion)
          (coding-system-for-write nil))
      (should (equal '(no-conversion . nil)
                     (my/eshell-windows-utf8-read capture "eza" '("-l")))))
    (let ((system-type 'darwin)
          (coding-system-for-read nil)
          (coding-system-for-write nil))
      (should (equal '(nil . nil)
                     (my/eshell-windows-utf8-read capture "eza" '("-l")))))))

(ert-deftest init-local-eshell-gather-process-output-uses-utf8-read-on-windows ()
  (with-temp-buffer
    (cl-letf (((symbol-function 'file-executable-p) (lambda (_) t))
              ((symbol-function 'file-regular-p) (lambda (_) t))
              ((symbol-function 'file-truename) #'identity)
              ((symbol-function 'eshell-environment-variables) #'ignore)
              ((symbol-function 'eshell-protect-handles) #'ignore)
              ((symbol-function 'eshell-interactive-output-p) #'ignore)
              ((symbol-function 'make-process)
               (lambda (&rest _)
                 (throw 'captured (cons coding-system-for-read coding-system-for-write)))))
      (let ((system-type 'windows-nt)
            (locale-coding-system 'cp936)
            (coding-system-for-read nil)
            (coding-system-for-write nil)
            (eshell-current-subjob-p nil)
            (eshell-supports-asynchronous-processes t)
            (eshell-current-handles (make-vector 3 '(t . 1))))
        (should (equal (cons 'utf-8-dos
                             (coding-system-change-eol-conversion 'cp936 'unix))
                       (catch 'captured
                         (eshell-gather-process-output "eza" '("-l" "--icons")))))))))

(ert-deftest init-local-eshell-z-drops-malformed-lines-and-reads-again ()
  (let* ((eshell-z-freq-dir-hash-table-file-name (make-temp-file "z"))
         (calls 0)
         (reader (lambda ()
                   (setq calls (1+ calls))
                   (with-temp-buffer
                     (insert-file-contents eshell-z-freq-dir-hash-table-file-name)
                     (when (re-search-forward "^[^|\n]+$" nil t)
                       (error "Malformed line"))))))
    (unwind-protect
        (progn
          (with-temp-file eshell-z-freq-dir-hash-table-file-name
            (insert "/a|1|100\nbroken\n/b|2.5|200\n"))
          (my/eshell-z-drop-bad-lines reader)
          (should (= calls 2))
          (should (equal (with-temp-buffer
                           (insert-file-contents eshell-z-freq-dir-hash-table-file-name)
                           (buffer-string))
                         "/a|1|100\n/b|2.5|200\n")))
      (delete-file eshell-z-freq-dir-hash-table-file-name))))

(provide 'init-local-eshell-tests)
;;; init-local-eshell-tests.el ends here
