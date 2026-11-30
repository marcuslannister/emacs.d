;;; init-local-scmpuff.el --- scmpuff in Eshell: numbered Git status -*- lexical-binding: t -*-
;;; Commentary:
;; scmpuff numbers the files in the Git status, so `git add 1 3' adds the first and the third
;; file.  Its shell integration (`scmpuff init') is a bash or zsh function, which Eshell cannot
;; load.  This module does the same in Eshell:
;;
;; - `gs' runs `scmpuff status', prints it, and sets $e1, $e2, ... to the files;
;; - `git' lines with `add', `commit', `diff', and the like go to `scmpuff exec',
;;   which turns the numbers (and ranges such as 1-3) in the arguments into file names, and
;;   runs git;
;; - `git add' prints the status again, as `scmpuff init' does;
;; - `gdte 1 3' (or file names, or nothing for every changed file) runs Ediff on the unstaged
;;   changes of those files in the running Emacs, one file after another.  `gdt' in zsh runs
;;   `git difftool', whose tool starts a terminal Emacs; that is not wanted inside Emacs;
;; - `gdtec' does the same for the staged changes, as `git difftool --cached' (zsh `gdtc').
;;
;; Every other `git' line runs git as before.  The aliases `ga', `gco', and `grs' are in
;; `eshell/alias'.  `gs' runs scmpuff on a pty, so the status has its colors.
;;
;; Without the scmpuff program on the PATH, the module warns and defines no command.
;;; Code:

(declare-function eshell-print "esh-io")
(declare-function eshell-stringify "esh-util")
(declare-function eshell-quote-argument "esh-arg")
(declare-function eshell-parse-command "esh-cmd")
(declare-function magit-toplevel "magit-git")
(declare-function magit-unstaged-files "magit-git")
(declare-function magit-staged-files "magit-git")
(declare-function magit-ediff-show-unstaged "magit-ediff")
(declare-function magit-ediff-show-staged "magit-ediff")

(defun my/scmpuff--clear-env ()
  "Unset the variables $e1, $e2, ... that an earlier status set."
  (dolist (name (delq nil (mapcar (lambda (entry)
                                    (and (string-match "\\`\\(e[0-9]+\\)=" entry)
                                         (match-string 1 entry)))
                                  process-environment)))
    (setenv name nil)))

(defun my/scmpuff--set-env (files)
  "Set $e1, $e2, ... to FILES, in order, and unset the old ones."
  (my/scmpuff--clear-env)
  (let ((number 1))
    (dolist (file files)
      (setenv (format "e%d" number) file)
      (setq number (1+ number)))))

(defun my/scmpuff--split (output)
  "Split OUTPUT of `scmpuff status --filelist' into the list of files and the display.
The first line has the files, separated by tabs, and the rest is the status."
  (let ((end (or (string-search "\n" output) (length output))))
    (cons (split-string (substring output 0 end) "\t" t)
          (substring output (min (length output) (1+ end))))))

(defun my/scmpuff--run-status (args)
  "Run `scmpuff status --filelist ARGS' on a pty, and return its output.
scmpuff prints colors only to a terminal that is not dumb, and Eshell sets TERM to dumb, so
the program gets a pty and TERM=xterm-256color.  Eshell turns the color codes into faces."
  (let* ((buffer (generate-new-buffer " *scmpuff*"))
         (process-environment (cons "TERM=xterm-256color" process-environment))
         (process (make-process :name "scmpuff" :buffer buffer :connection-type 'pty
                                :noquery t :sentinel #'ignore
                                :command (append '("scmpuff" "status" "--filelist") args))))
    (unwind-protect
        (progn
          (while (process-live-p process) (accept-process-output process 0.2))
          (while (accept-process-output process 0.05))
          (let ((output (with-current-buffer buffer
                          ;; A pty ends each line with CR LF.
                          (replace-regexp-in-string "\r" "" (buffer-string)))))
            (unless (eq (process-exit-status process) 0)
              (error "scmpuff status failed (exit %s):\n%s"
                     (process-exit-status process) (string-trim output)))
            output))
      (kill-buffer buffer))))

(defun my/scmpuff-status (&rest args)
  "Print the numbered Git status, and set $e1, $e2, ... to its files.  ARGS go to scmpuff."
  (let ((parts (my/scmpuff--split
                (my/scmpuff--run-status (mapcar #'eshell-stringify (flatten-tree args))))))
    (my/scmpuff--set-env (car parts))
    (eshell-print (cdr parts))
    nil))

(defun my/scmpuff--exec-args (args)
  "Return the arguments of scmpuff that run git with ARGS, or nil to run git as it is.
This is the table of `scmpuff init'.  The commands that name files by the path from the
repository root get plain `exec'; the commands that take paths from the current directory
get `--relative'."
  (let ((subcommand (car args)))
    (cond ((member subcommand '("commit" "blame" "log" "rebase" "merge" "add"))
           (append '("exec" "--" "git") args))
          ((member subcommand '("checkout" "diff" "rm" "reset" "restore"))
           (append '("exec" "--relative" "--" "git") args)))))

(defun my/scmpuff--quote (argument)
  "Quote ARGUMENT for an Eshell command line, with `$' as well."
  (string-replace "$" "\\$" (eshell-quote-argument argument)))

(defun my/scmpuff-named-command (command args)
  "Run `git ARGS' through scmpuff, so it expands the file numbers.  Else return nil.
It is a function of `eshell-named-command-hook', where Eshell catches the replacement of the
command: a `throw' from an `eshell/git' function is not caught."
  (when (equal command "git")
    (let* ((args (mapcar #'eshell-stringify (flatten-tree args)))
           (exec (my/scmpuff--exec-args args)))
      (when exec
        (throw 'eshell-replace-command
               (if (equal (car args) "add")
                   ;; A string, so the status can follow; `my/scmpuff--quote' keeps each
                   ;; argument whole.
                   (eshell-parse-command
                    (concat "*scmpuff " (mapconcat #'my/scmpuff--quote exec " ") "; gs"))
                 (eshell-parse-command "*scmpuff" exec)))))))

(defun my/scmpuff--hook-in ()
  "Let scmpuff see the `git' commands of this Eshell buffer."
  (add-hook 'eshell-named-command-hook #'my/scmpuff-named-command nil t))

(defun my/scmpuff--files (args)
  "Return the files that ARGS name, as absolute names.
A number or a range such as 1-3 means the files of the last `gs', which set $e1, $e2, ...;
any other argument is a file name."
  (mapcan (lambda (arg)
            (if (string-match "\\`\\([0-9]+\\)\\(?:-\\([0-9]+\\)\\)?\\'" arg)
                (let ((first (string-to-number (match-string 1 arg)))
                      (last (string-to-number (or (match-string 2 arg) (match-string 1 arg)))))
                  (mapcar (lambda (number)
                            (or (getenv (format "e%d" number))
                                (user-error "No file number %d: run `gs' first" number)))
                          (number-sequence first last)))
              (list (expand-file-name arg))))
          args))

(defun my/scmpuff--ediff-next (show files)
  "Run SHOW on the first of FILES, then on the rest as each Ediff session ends.
SHOW is `magit-ediff-show-unstaged' or `magit-ediff-show-staged'.  `git difftool' also takes
the files one at a time.  Magit gives its Ediff control buffer a local `ediff-quit-hook', so
the chain uses `magit-ediff-quit-hook'.  Shortcut: that hook is global, so a session that you
never end makes the next Magit Ediff you quit start the following file."
  (when files
    (let ((directory default-directory))
      (when (cdr files)
        (letrec ((next (lambda ()
                         (remove-hook 'magit-ediff-quit-hook next)
                         ;; A timer runs in any buffer: Magit needs the repository here.
                         (run-at-time 0 nil (lambda ()
                                              (let ((default-directory directory))
                                                (my/scmpuff--ediff-next show (cdr files))))))))
          (add-hook 'magit-ediff-quit-hook next 90)))
      (funcall show (car files)))))

(defun my/scmpuff--ediff (staged args)
  "Ediff the changes of the files that ARGS name: the staged ones if STAGED, else unstaged.
ARGS are file names or numbers from `gs'; with none, every file with such changes."
  (require 'magit-ediff)                ; Loads `magit-toplevel' and the Magit Git functions.
  (let* ((top (or (magit-toplevel) (user-error "Not in a Git repository")))
         (files (cond (args (mapcar (lambda (file) (file-relative-name file top))
                                    (my/scmpuff--files
                                     (mapcar #'eshell-stringify (flatten-tree args)))))
                      (staged (magit-staged-files))
                      (t (magit-unstaged-files)))))
    (if files
        (my/scmpuff--ediff-next
         (if staged #'magit-ediff-show-staged #'magit-ediff-show-unstaged) files)
      (eshell-print (if staged "No staged changes\n" "No unstaged changes\n")))
    nil))

(defun my/scmpuff-ediff (&rest args)
  "Ediff the unstaged changes of the files that ARGS name, in this Emacs.
It is `git difftool' with Ediff in the running Emacs, not in a terminal Emacs.  ARGS are file
names or numbers from `gs'; with none, every file that has unstaged changes."
  (my/scmpuff--ediff nil args))

(defun my/scmpuff-ediff-staged (&rest args)
  "Ediff the staged changes of the files that ARGS name, in this Emacs.
It is `git difftool --cached' in the running Emacs.  ARGS are as in `my/scmpuff-ediff'."
  (my/scmpuff--ediff t args))

(defun my/scmpuff-setup ()
  "Define the Eshell command `gs' and hook in `git' when scmpuff exists.  Never signals."
  (if (not (executable-find "scmpuff"))
      (display-warning 'init-local-scmpuff "The scmpuff program is not on the PATH; scmpuff is off")
    (defalias 'eshell/gs #'my/scmpuff-status)
    (defalias 'eshell/gdte #'my/scmpuff-ediff)
    (defalias 'eshell/gdtec #'my/scmpuff-ediff-staged)
    ;; Keep "01" and "1-3" as typed: Eshell would turn a numeric argument into a number.
    (put 'eshell/gs 'eshell-no-numeric-conversions t)
    (put 'eshell/gdte 'eshell-no-numeric-conversions t)
    (put 'eshell/gdtec 'eshell-no-numeric-conversions t)
    (add-hook 'eshell-mode-hook #'my/scmpuff--hook-in)))

(provide 'init-local-scmpuff)
;;; init-local-scmpuff.el ends here
