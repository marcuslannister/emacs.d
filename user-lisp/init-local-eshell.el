;;; init-local-eshell.el --- Eshell: scripts, history, completion -*- lexical-binding: t -*-
;;; Commentary:
;; The Base (init-tools.el) already sets up Eshell: `C-c `', `eshell/clear', `eshell/emacs',
;; `eshell/less', and `eshell/ebc'.  This module adds the rest of the earlier configuration:
;;
;; - the startup scripts `eshell/profile-<os>' (the environment) and `eshell/alias';
;; - a history that skips `ls' lines and stores `cd' with an absolute path;
;; - buffer names that show the project and the directory;
;; - Corfu and Cape completion, syntax highlighting, autosuggest, and `z' jumps;
;; - `cat' with syntax highlighting and `eshell/update-claude-plugins';
;; - programs on a pty, and a default `.' for eza when Eshell uses a pipe (Windows);
;; - UTF-8 decoding for external process output on Windows (instead of the system code page);
;; - Hel starts in Insert state (init-local-hel.el); `Esc' goes to Normal state;
;; - `SPC e c', which opens Eshell in the directory of the current buffer.
;;
;; Where this differs from the earlier configuration:
;; - It does not install eshell-git-prompt.  The earlier configuration never chose a theme,
;;   so the package and the `eshell/pure-git-*' helpers did nothing.
;; - There is no `M-l' key for Company.  This configuration uses Corfu.
;; - A history `cd' with a `~' path no longer gets the current directory in front of it.
;; - `eshell-history-size' is 1024, as before, and so wins over the Base value.
;;
;; Eshell keeps `history' and `lastdir' in the `eshell/' folder, and git ignores them.
;;; Code:

(declare-function my/hel-leader-bind "init-local-hel")
(declare-function eshell-print "esh-io")
(declare-function eshell-stringify "esh-util")
(declare-function eshell-parse-command "esh-cmd")
(declare-function eshell/cd "em-dirs")
(declare-function eshell-next-prompt "esh-mode")
(declare-function eshell-send-input "esh-mode")
(declare-function eshell-kill-input "esh-mode")
(declare-function eshell-input-filter-default "em-hist")
(declare-function eshell-input-filter-initial-space "em-hist")
(defvar eshell-mode-map)
(defvar eshell-z-freq-dir-hash-table-file-name)
(defvar eshell-hist-mode-map)
(defvar eshell-prompt-regexp)
(defvar eshell-in-pipeline-p)
(defvar company-mode-map)
(defvar corfu-map)
(declare-function corfu-mode "corfu" (&optional arg))

(defun my/eshell--script (base)
  "Return the readable Eshell script BASE-<os> or BASE in the `eshell/' folder, or nil."
  (let ((dir (expand-file-name "eshell" user-emacs-directory))
        (suffix (pcase system-type
                  ('darwin "mac") ('windows-nt "windows") ('gnu/linux "linux"))))
    (seq-find #'file-readable-p
              (mapcar (lambda (name) (expand-file-name name dir))
                      (delq nil (list (and suffix (concat base "-" suffix)) base))))))

(defun my/eshell-ensure-pager ()
  "Set PAGER to `cat' when it is empty: Eshell is a dumb terminal, and `less' refuses it."
  (when (member (getenv "PAGER") '(nil ""))
    (setenv "PAGER" "cat")))

(defun my/eshell-use-pty ()
  "Start the programs of this Eshell buffer on a pty, as a terminal does.
The Base sets `process-connection-type' to nil, so a program gets a pipe for stdin.
eza then reads its file names from that pipe, and a bare `ls' waits for ever."
  (setq-local process-connection-type t))

(defun my/eshell--eza-needs-dot-p (args)
  "Return non-nil when `eza' with ARGS has no path and would read from stdin."
  (let ((rest args)
        (needs-dot t))
    (while (and rest needs-dot)
      (let ((arg (pop rest)))
        (cond
         ((equal arg "--")
          (setq needs-dot (null rest)
                rest nil))
         ((member arg '("-?" "--help" "-v" "--version" "--stdin"))
          (setq needs-dot nil))
         ((member arg '("-w" "--width" "-L" "--level" "-s" "--sort"
                        "-I" "--ignore-glob" "-t" "--time" "--time-style"))
          (pop rest))
         ((and (member arg '("-F" "--classify" "--color" "--colour" "--icons"
                             "--color-scale" "--colour-scale"
                             "--color-scale-mode" "--colour-scale-mode"
                             "--absolute"))
               (member (car rest) '("always" "auto" "never" "all" "age" "size"
                                    "fixed" "gradient" "on" "follow" "off")))
          (pop rest))
         ((string-prefix-p "-" arg))
         (t
          (setq needs-dot nil)))))
    needs-dot))

(defun my/eshell-eza-named-command (command args)
  "Append `.' when `eza' runs on a pipe with no path argument.
On Windows, Emacs has no pty support, so `process-connection-type' cannot give `eza' a
terminal.  Without a path argument on a pipe, `eza' waits for file names on stdin for ever."
  (when (and (or (eq system-type 'windows-nt) (not process-connection-type))
             (not (memq eshell-in-pipeline-p '(last t)))
             (stringp command)
             (member (file-name-nondirectory command) '("eza" "eza.exe")))
    (let ((args (mapcar #'eshell-stringify (flatten-tree args))))
      (when (my/eshell--eza-needs-dot-p args)
        (throw 'eshell-replace-command
               ;; Do not let an option such as `--icons' consume the path.
               (eshell-parse-command (concat "*" command)
                                     (append args (if (equal (car (last args)) "--")
                                                      '(".") '("--" ".")))))))))

(defun my/eshell-setup-eza ()
  "Prevent `eza' from waiting on a pipe stdin in this Eshell buffer."
  (add-hook 'eshell-named-command-hook #'my/eshell-eza-named-command nil t))

(defun my/eshell-windows-utf8-read (orig-fun command args)
  "Call ORIG-FUN for COMMAND and ARGS with UTF-8 decoding on Windows.
`eshell-gather-process-output' forces `coding-system-for-read' to
`locale-coding-system' on `windows-nt', which garbles UTF-8 output (such as
`eza' icons) when Windows uses a legacy code page such as cp936.  Keep
`coding-system-for-write' untouched so non-ASCII arguments follow the system
code page, and honor an explicit `coding-system-for-read'."
  (if (and (eq system-type 'windows-nt)
           (null coding-system-for-read))
      (let ((coding-system-for-read 'utf-8-dos))
        (funcall orig-fun command args))
    (funcall orig-fun command args)))

(defun my/eshell-redirect-to-buffer (buffer)
  "Insert the Eshell redirection to BUFFER."
  (interactive (list (read-buffer "Redirect to buffer: ")))
  (insert (format " >>> #<%s>" buffer)))

(defun my/eshell-setup-keys ()
  "Bind the Eshell keys.  `use-package' `:bind' does not reach the Eshell maps."
  (define-key eshell-mode-map (kbd "C-c >") #'my/eshell-redirect-to-buffer)
  (define-key eshell-hist-mode-map (kbd "M-r") #'consult-history))

(defun my/eshell-setup-completion ()
  "Complete with Corfu on demand (no popup while typing), with Pcomplete and file names."
  (setq-local completion-styles '(basic)
              corfu-count 10
              corfu-auto nil
              corfu-preview-current nil
              ;; Select the typed input when it is valid, so `cd var/' TAB RET runs `cd var/'.
              corfu-preselect 'valid
              completion-at-point-functions '(pcomplete-completions-at-point cape-file))
  ;; The Base turns Corfu on only in `prog-mode'.
  (when (fboundp 'corfu-mode)
    (corfu-mode 1)
    ;; RET inserts the candidate and runs the line (`cd' TAB, pick, RET); TAB only inserts.
    (setq-local corfu-map (define-keymap :parent corfu-map
                            "<return>" #'corfu-send "RET" #'corfu-send))))

(defun my/eshell-outline-regexp ()
  "Make each prompt an outline heading."
  (setq-local outline-regexp eshell-prompt-regexp))

(defun my/eshell-sync-dir-in-buffer-name ()
  "Name the Eshell buffer after the project and the directory in it."
  (let ((project (project-current)))
    (rename-buffer
     (if project
         ;; `project-root' can return a `~' path, and `default-directory' never has one.
         (format "*eshell %s* %s" (project-name project)
                 (string-remove-prefix (expand-file-name (project-root project))
                                       default-directory))
       (format "*eshell %s*" default-directory))
     t)))

(defun my/eshell-input-filter (input)
  "Return non-nil when INPUT belongs in the history.
Skip the lines that `eshell-input-filter-default' and `eshell-input-filter-initial-space'
skip, and the `ls', `lsd', and `l' commands."
  (and (eshell-input-filter-default input)
       (eshell-input-filter-initial-space input)
       (not (string-match-p "\\`\\(?:ls\\|lsd\\|l\\) " input))))

(defun my/eshell-add-input-to-history (orig-fun input)
  "Call ORIG-FUN with INPUT, with the directory of a \"cd DIR\" made absolute.
A relative path means nothing in the history.  Leave \"cd -\", a remote path, and any
line with more than one argument as they are."
  (set-text-properties 0 (length input) nil input)
  (let* ((words (split-string input))
         (dir (nth 1 words)))
    (funcall orig-fun
             (if (and (equal (car words) "cd") (length= words 2)
                      (not (equal dir "-")) (not (string-prefix-p "/ssh:" dir)))
                 (format "cd %s" (expand-file-name dir))
               input))))

(defun my/eshell-cat-with-syntax-highlighting (filename)
  "Print FILENAME like cat(1), with syntax highlighting."
  (let ((existing-buffer (get-file-buffer filename))
        (buffer (find-file-noselect filename)))
    (eshell-print
     (with-current-buffer buffer
       (font-lock-ensure)
       (let ((contents (buffer-string)))
         (remove-text-properties 0 (length contents) '(read-only nil) contents)
         contents)))
    (unless existing-buffer
      (kill-buffer buffer))
    nil))

(defun my/eshell-current-directory (&optional directory)
  "Open Eshell in `default-directory' or DIRECTORY."
  (interactive)
  (let ((current-dir (or directory default-directory))
        (eshell-buffer (or (get-buffer "*eshell*") (eshell))))
    (switch-to-buffer eshell-buffer)
    (eshell/cd current-dir)
    (eshell-next-prompt)
    ;; Draw the prompt again to show the directory, and keep half-typed input.
    (if (eobp)
        (eshell-send-input nil nil nil)
      (move-end-of-line nil)
      (eshell-kill-input)
      (eshell-send-input nil nil nil)
      (yank))))

(defun my/eshell--claude (claude &rest args)
  "Run the CLAUDE program with ARGS from the home folder.  Return its output.
Signal an error with the output when it fails."
  (let ((default-directory (expand-file-name "~/")))
    (with-temp-buffer
      ;; A call-process destination of t captures stdout and stderr.
      (let ((status (apply #'call-process claude nil t nil args)))
        (unless (eq status 0)
          (error "claude %s failed (exit %s):\n%s"
                 (string-join args " ") status (string-trim (buffer-string))))
        (buffer-string)))))

(defun eshell/update-claude-plugins ()
  "Refresh the marketplaces and update every installed Claude Code plugin.
It runs wherever Eshell runs.  Afterward run `/reload-plugins' or restart Claude Code."
  (let* ((claude (or (executable-find "claude") (error "Cannot find `claude' on PATH")))
         (git (executable-find "git"))
         ;; claude.cmd runs Node, and Node (since CVE-2024-27980) rejects a git that is
         ;; not clearly on PATH.  Put the git folder in PATH for the child.
         (process-environment
          (if git
              (cons (concat "PATH=" (convert-standard-filename (file-name-directory git))
                            path-separator (getenv "PATH"))
                    process-environment)
            process-environment)))
    (eshell-print "Refreshing marketplaces...\n")
    (eshell-print (my/eshell--claude claude "plugin" "marketplace" "update"))
    (dolist (id (mapcar (lambda (plugin) (alist-get 'id plugin))
                        (json-parse-string
                         (my/eshell--claude claude "plugin" "list" "--json")
                         :array-type 'list :object-type 'alist)))
      (eshell-print (format "\nUpdating %s...\n" id))
      (eshell-print (my/eshell--claude claude "plugin" "update" id)))
    (eshell-print "\nDone. Run /reload-plugins (or restart) to apply.\n"))
  nil)

(use-package eshell
  :ensure nil
  :hook ((eshell-directory-change . my/eshell-sync-dir-in-buffer-name)
         (eshell-mode . my/eshell-outline-regexp)
         (eshell-mode . my/eshell-use-pty)
         (eshell-mode . my/eshell-setup-eza)
         (eshell-mode . my/eshell-setup-keys)
         (eshell-mode . my/eshell-setup-completion)
         (eshell-first-time-mode . my/eshell-ensure-pager))
  :custom
  (eshell-rc-script (my/eshell--script "profile"))
  (eshell-login-script (my/eshell--script "login"))
  (eshell-scroll-to-bottom-on-input t)
  (eshell-highlight-prompt t)
  (eshell-history-size 1024)
  (eshell-input-filter #'my/eshell-input-filter)
  (eshell-cd-on-directory t)
  (eshell-list-files-after-cd nil)
  (eshell-pushd-dunique t)
  (eshell-last-dir-unique t)
  (eshell-last-dir-ring-size 32)
  :config
  (advice-add 'eshell-add-input-to-history :around #'my/eshell-add-input-to-history)
  (advice-add 'eshell/cat :override #'my/eshell-cat-with-syntax-highlighting)
  (advice-add 'eshell-gather-process-output :around #'my/eshell-windows-utf8-read))

(use-package eshell-syntax-highlighting
  :hook (eshell-first-time-mode . eshell-syntax-highlighting-global-mode)
  :init
  ;; Define the face first: the package then keeps this spec.
  (defface eshell-syntax-highlighting-invalid-face
    '((t :inherit diff-error))
    "Face used for invalid Eshell commands."
    :group 'eshell-syntax-highlighting))

(use-package esh-autosuggest
  :hook (eshell-mode . esh-autosuggest-mode)
  :config
  ;; Company is here only for history previews; keep TAB on Corfu and Pcomplete.
  (define-key company-mode-map [remap completion-at-point] nil)
  (define-key company-mode-map [remap complete-symbol] nil))

;; eshell-z reads the data file after each command, and one line without `|' makes it fail
;; every time.  On that error, keep only the well-formed lines and read the file again.
(defun my/eshell-z-drop-bad-lines (orig)
  "Call ORIG.  If it fails, remove the malformed lines of the z data file, then call ORIG again."
  (condition-case nil
      (funcall orig)
    (error
     (let ((file eshell-z-freq-dir-hash-table-file-name))
       (with-temp-file file
         (insert-file-contents file)
         (keep-lines "^[^|\n]+|[0-9.]+|[0-9]+$" (point-min) (point-max)))
       (funcall orig)))))

;; Loading it after Eshell is enough: it tracks the directories by its own hooks.
(use-package eshell-z
  :after eshell
  :demand t
  :config
  (advice-add 'eshell-z--read-freq-dir-hash-table :around #'my/eshell-z-drop-bad-lines))

(my/hel-leader-bind "C-c e c" #'my/eshell-current-directory)

(provide 'init-local-eshell)
;;; init-local-eshell.el ends here
