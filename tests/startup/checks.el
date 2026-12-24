;;; checks.el --- Checks that run after the startup of test-startup.sh  -*- lexical-binding: t; -*-

;; test-startup.sh loads this file in the batch Emacs that has just started the
;; config.  Each check needs the real load order, so a unit test cannot do it.
;; A failed check signals an error.  This file is not an ERT file: it lives in a
;; subfolder, so the `tests/*.el' loop of the CI does not run it under `emacs -Q'.

;;; Code:

(declare-function hel-switch-state "hel")
(declare-function my/async-installer-install-missing "init-local-async-installer")
(declare-function my/async-installer-pin-at-target-p "init-local-async-installer")
(defvar async-installer-git-list)
(defvar async-installer-git-native-compile)
(defvar my/hel-leader-bindings)
(defvar my/auto-save-directory)
(defvar my/tabs-select-keys)
(defvar ghostel-keymap-exceptions)
(defvar nn-leisure-menu-items)
(defvar nn-mode-line--vc-cache)
(defvar nn-first-file-hook)
(defvar auto-save-timer)
(defvar hel-state)
(defvar magit-fast-status-alist)
(defvar package-quickstart)
(defvar package-archives)
(defvar use-package-ensure-function)

;; The case guard must be on before any command runs.
(unless (advice-member-p 'my/case-guard 'upcase-region)
  (error "The case guard is not active"))

;; Only a terminal-only session skips the language, web, and start-screen modules
;; (init.el), and then it skips the start-screen hook too.
(unless (and (featurep 'init-lang) (featurep 'init-www) (featurep 'init-home))
  (error "init-lang, init-www, or init-home is not loaded outside a terminal-only session"))
(unless (memq 'nn-home-init after-init-hook)
  (error "nn-home-init is not on after-init-hook"))

;; early-init.el defers package.el, but its `package' settings must apply when it loads.
;; Only a terminal-only session skips the install check of `use-package'.
(require 'package)
(unless (and package-quickstart (assoc "melpa" package-archives))
  (error "The package settings of early-init.el do not apply when package.el loads"))
(unless (eq use-package-ensure-function 'use-package-ensure-elpa)
  (error "use-package checks no install outside a terminal-only session"))

;; The Base's Flyspell hooks need Aspell. Keep them when the program is on PATH.
(let ((aspell (and (executable-find "aspell") t)))
  (dolist (hook '(org-mode-hook markdown-ts-mode-hook git-commit-setup-hook))
    (unless (eq (and (boundp hook) (memq 'flyspell-mode (symbol-value hook)) t) aspell)
      (error "The Flyspell entry in %S does not match Aspell availability" hook))))

;; Trailing whitespace is trimmed per mode, never on every save: that rewrites
;; files we only open.
(when (memq 'delete-trailing-whitespace (default-value 'before-save-hook))
  (error "before-save-hook trims whitespace in every buffer"))
;; ...and only in programming buffers, by edited line.
(unless (memq 'ws-butler-mode prog-mode-hook)
  (error "ws-butler is not on prog-mode-hook"))
(when (memq 'ws-butler-mode text-mode-hook)
  (error "ws-butler is on text-mode-hook"))

;; The pinned Git packages must be present at their pinned targets.
;; async-installer clones them in the background, and batch Emacs would exit
;; before the clones finish, so wait here.  Otherwise a green run would prove
;; nothing about the pins.
(unless (fboundp 'my/async-installer-install-missing)
  (error "The Git pin installer is not loaded"))
(setq async-installer-git-native-compile nil)
(my/async-installer-install-missing t)
(unless (equal (sort (mapcar (lambda (pin) (file-name-base (plist-get pin :repo)))
                             async-installer-git-list)
                     #'string<)
               '("anvil.el" "emacs-herdr" "hel" "hel-leader"
                 "journelly-denote" "org-gtd.el"))
  (error "The pin list is wrong: %S" async-installer-git-list))
(dolist (pin async-installer-git-list)
  (unless (my/async-installer-pin-at-target-p pin)
    (error "Git package %s is not at its pinned target" (plist-get pin :repo))))

;; org-gtd loads in batch Emacs, once its pin is in place, and the module turns it
;; on.  A leader key that only autoloads it would pass without this check.
(unless (and (featurep 'org-gtd) (bound-and-true-p org-gtd-mode))
  (error "org-gtd is not active after startup: %S"
         (bound-and-true-p my/gtd-unavailable-reason)))
(unless (advice-member-p 'my/gtd--organize-newest-first 'org-gtd-organize--call)
  (error "The org-gtd settings were not applied"))
;; Every state that org-gtd sets must be a valid Org state, or organizing a Project
;; fails with "State `NEXT' not valid in this file".  Flyspell hook membership is
;; already checked above; skip it here so macOS does not spawn Aspell in a temp buffer.
(with-temp-buffer
  (let ((org-mode-hook (remq 'flyspell-mode org-mode-hook)))
    (org-mode))
  (dolist (state '("TODO" "NEXT" "WAIT" "DONE" "CNCL"))
    (unless (member state org-todo-keywords-1)
      (error "Org does not know the org-gtd state %s: %S" state org-todo-keywords-1))))

;; The theme is Modus Operandi Tinted, and the Base theme no longer loads.  Batch
;; Emacs has no fonts, so this file cannot check them.
(unless (memq 'modus-operandi-tinted custom-enabled-themes)
  (error "modus-operandi-tinted is not enabled: %S" custom-enabled-themes))
(when (memq 'elegant-world custom-enabled-themes)
  (error "The Base theme elegant-world is still enabled"))

;; The fringe has no background of its own.  Modus draws it darker than the text, and
;; with the wide fringes of the Base that shows as a band between two windows.
;; Batch Emacs is a terminal, where `face-background' gives fallback colors, so read
;; the face spec of the theme.
(let ((bg (plist-get (cdar (cadr (assq 'modus-operandi-tinted (get 'fringe 'theme-face))))
                     :background)))
  (unless (or (eq bg 'unspecified) (equal bg (modus-themes-get-color-value 'bg-main)))
    (error "The theme draws the fringe in %S, not in the text background" bg)))

;; Ghostel loads with no error, and the Local setup is in place.  Loading never starts
;; the terminal or the download of the native module.  The Base adds to
;; `project-switch-commands' when Ghostel loads, so this fails if `project' is not
;; loaded by then: the first M-x ghostel in a fresh session would show no prompt.
;; Satisfy `tramp' only for this require: Ghostel does not call TRAMP at load time,
;; and skipping it saves ~220 ms on Windows.
(let ((had-tramp (featurep 'tramp)))
  (unwind-protect
      (progn
        (unless had-tramp (push 'tramp features))
        (condition-case err
            (require 'ghostel)
          (error (error "Loading ghostel fails: %S" err))))
    (unless had-tramp (setq features (delq 'tramp features)))))
(unless (advice-member-p 'my/ghostel-bind-terminal-keys 'ghostel--rebuild-semi-char-keymap)
  (error "The Local Ghostel setup did not run when Ghostel loaded"))

;; The music player of the Base is removed.  Its use-package form made the music
;; browser an autoload on C-c m at startup (the Dired key came only after the package
;; loaded, so a startup check cannot see it).
(when (fboundp 'simple-mpv-audio-browse)
  (error "The simple-mpv commands are still defined at startup"))
(when (eq (key-binding (kbd "C-c m")) 'simple-mpv-audio-browse)
  (error "C-c m still runs the simple-mpv music browser"))

;; Vertico is the minibuffer UI: fido stays off, and Vertico starts with the first key.
(when (bound-and-true-p fido-mode)
  (error "fido-mode is on; Vertico is the minibuffer UI"))
(unless (memq 'vertico-mode nn-first-input-hook)
  (error "Vertico does not start with the first key press"))

;; The saved undo history is restored in `find-file-hook', so the mode must be on before
;; any key press: a file opened first would otherwise lose its history.  C-r is the
;; built-in redo, in every Hel state that has no window prefix.
(unless (bound-and-true-p undo-fu-session-global-mode)
  (error "undo-fu-session-global-mode is not on"))
(unless (memq 'undo-fu-session--recover-safe find-file-hook)
  (error "undo-fu-session does not recover the history in find-file-hook"))
(with-temp-buffer
  (text-mode)
  (dolist (state '(normal insert emacs))
    (hel-switch-state state)
    (unless (eq (key-binding (kbd "C-r")) 'undo-redo)
      (error "C-r in %s state runs %S, not undo-redo" state (key-binding (kbd "C-r"))))))

;; auto-save is a checkout that CI does not have.  When it is there, it is on or waits for
;; the first file; when it is missing, the module has warned and added no hook.
(if (file-directory-p my/auto-save-directory)
    (unless (or (memq 'my/auto-save-setup nn-first-file-hook)
                (bound-and-true-p auto-save-timer))
      (error "auto-save exists at %s but is neither on nor waiting" my/auto-save-directory))
  (when (memq 'my/auto-save-setup nn-first-file-hook)
    (error "auto-save is missing, but its hook is set")))

;; The Telegram client is for macOS only (init-local-telega.el): the Base form installed it
;; on every machine, and it fails to compile on Windows.  It loads on first use, so it is
;; not loaded now.  Only macOS sets its hook, and only macOS shows its Leisure menu entry.
(when (featurep 'telega)
  (error "telega is loaded at startup"))
(when (and (eq system-type 'darwin) (not (commandp 'telega)))
  (error "M-x telega is not available on macOS"))
(unless (eq (and (memq 'my/telega-no-proxy (bound-and-true-p telega-before-auth-hook)) t)
            (eq system-type 'darwin))
  (error "The telega hook must be set on macOS and on no other system"))
(unless (bound-and-true-p nn-leisure-menu-items)
  (error "nn-leisure-menu-items is not bound, so the telega check proves nothing"))
(let ((entry (seq-find (lambda (item) (and (vectorp item) (eq (aref item 1) 'telega)))
                       nn-leisure-menu-items)))
  (unless (and entry (equal (memq :visible (append entry nil))
                            '(:visible (eq system-type 'darwin))))
    (error "The Leisure menu telega entry must show on macOS only")))

;; Emacs 31.1 skips every JIT compile when it reads "battery power", and it reads "not
;; charging" as that: a desktop with no battery, or a laptop on AC with a full battery.
;; With `native-comp-async-on-battery-power' nil the compile queue never moves.
(when (and (fboundp 'native-comp-available-p) (native-comp-available-p))
  (require 'comp-run)
  (when (native--compile-skip-on-battery-p)
    (error "Emacs would skip native compiles as battery power: on-battery-power is %S"
           native-comp-async-on-battery-power)))

;; The tab bar is vim-tab-bar with a number on each tab.  M-1 to M-8 select a tab, M-9 the last
;; one, and M-0 the previous one (the built-in `tab-bar-select-tab-modifiers'), in every Hel
;; state.  Ghostel gives those keys back to Emacs.
(unless (and (bound-and-true-p vim-tab-bar-mode) tab-bar-tab-hints)
  (error "The Vim-style tab bar with tab numbers is not on"))
(with-temp-buffer
  (text-mode)
  (dolist (state '(normal insert emacs))
    (hel-switch-state state)
    (dolist (pair `(("M-0" . tab-recent) ("M-1" . tab-bar-select-tab) ("M-8" . tab-bar-select-tab)
                    ("M-9" . tab-last)))
      (unless (eq (key-binding (kbd (car pair))) (cdr pair))
        (error "%s in %s state runs %S, not %S" (car pair) state
               (key-binding (kbd (car pair))) (cdr pair))))))
(dolist (key my/tabs-select-keys)
  (unless (member key ghostel-keymap-exceptions)
    (error "Ghostel does not give %s back to Emacs" key)))

;; marginalia starts with the first key press, and brings the icons with it.
(unless (bound-and-true-p marginalia-mode)
  (error "marginalia-mode is not on after the first input"))
(unless (bound-and-true-p nerd-icons-completion-mode)
  (error "nerd-icons-completion-mode is not on after the first input"))

;; F5 starts the debugger of the Base.  The theme toggle is on the leader: C-c T.
(unless (eq (key-binding (kbd "<f5>")) 'dape)
  (error "F5 runs %S, not dape" (key-binding (kbd "<f5>"))))

;; Hel runs after startup and the pins are in place.  Every leader key must run
;; a defined command, in both states that have the leader.  This catches a key
;; that still points at a removed or not yet ported command.
(unless (and (boundp 'my/hel-leader-bindings) my/hel-leader-bindings)
  (error "The Hel leader table is not loaded"))
(unless (and (featurep 'hel) (bound-and-true-p hel-mode))
  (error "Hel is not active after startup"))
(unless (and (bound-and-true-p which-key-mode) (= which-key-idle-delay 1.5))
  (error "Which-Key is not active with the Earlier configuration's delay"))
;; magit-fast keeps fixed Catppuccin colors in its own default, which are unreadable on the light
;; Modus theme.  The Local layer must have replaced them with theme faces.  Satisfy `magit' only
;; while requiring `magit-fast': magit-fast does not call Magit at load time, and skipping Magit
;; avoids loading 46 files and 6 git subprocesses (~1 s on Windows).
(let ((had-magit (featurep 'magit)))
  (unwind-protect
      (progn
        (unless had-magit (push 'magit features))
        (when (require 'magit-fast nil t)
          (dolist (entry magit-fast-status-alist)
            (when (and (consp (cddr entry)) (plist-get (cddr entry) :foreground))
              (error "The Magit status label %S still has a fixed color" (cadr entry))))))
    (unless had-magit (setq features (delq 'magit features)))))
;; Eshell is a prompt: it must start in Insert state, or the letters of a command are
;; Normal-state commands and `ls' RET does nothing.
(unless (eq 'insert (hel-initial-state-for-mode 'eshell-mode t))
  (error "Eshell does not start in Hel Insert state: %S"
         (hel-initial-state-for-mode 'eshell-mode t)))
(dolist (state '(normal emacs))
  (with-temp-buffer
    (text-mode)
    (hel-switch-state state)
    (dolist (preview '((nil . "+buffer") (("C-c" "g") . "Polish region below")))
      (let ((hel-leader--keys (car preview))
            (hel-leader--pending-modifier nil))
        (unless (seq-find (lambda (entry) (equal (nth 2 entry) (cdr preview)))
                          (hel-leader--which-key-get-bindings))
          (error "Hel Which-Key preview in %s state does not show %s"
                 state (cdr preview)))))))
(dolist (state '(normal emacs))
  (with-temp-buffer
    (text-mode)
    (hel-switch-state state)
    (dolist (binding my/hel-leader-bindings)
      (let ((key (car binding))
            (command (cdr binding)))
        (unless (fboundp command)
          (error "Leader key %s runs an undefined command %S" key command))
        (unless (eq (key-binding (kbd key)) command)
          (error "Leader key %s in %s state runs %S, not %S"
                 key state (key-binding (kbd key)) command))))))

;; B binds these keys globally.  Hel binds none of the first four in any state,
;; so B keeps them.  C-w is the Hel window map in normal and emacs state.  In
;; insert state, in a text buffer, Hel deletes a word backward.
(with-temp-buffer
  (text-mode)
  (dolist (state '(normal insert emacs))
    (hel-switch-state state)
    (dolist (pair '(("C-a" . back-to-indentation)
                    ("C-v" . yank)
                    ("C-z" . undo)
                    ("M-w" . my-copy)))
      (unless (eq (key-binding (kbd (car pair))) (cdr pair))
        (error "%s in %s state runs %S, not %S" (car pair) state
               (key-binding (kbd (car pair))) (cdr pair))))
    (let ((expected (if (eq state 'insert) 'hel-delete-backward-word 'hel-window-map)))
      (unless (eq (key-binding (kbd "C-w")) expected)
        (error "C-w in %s state runs %S, not %S" state
               (key-binding (kbd "C-w")) expected)))))

;; The one-key case commands of Hel stay off.  Without Hel binding, a key may
;; fall through to a global command, which is fine unless it changes case.
(with-temp-buffer
  (text-mode)
  (hel-switch-state 'normal)
  (dolist (key '("`" "M-`" "~" "g u" "g U"))
    (let ((command (key-binding (kbd key))))
      (when (and (symbolp command) command
                 (string-match-p "upcase\\|downcase\\|invert-case" (symbol-name command)))
        (error "Hel key %s still changes case: %S" key command)))))

;; Dired starts in Emacs state, h j k l move, and / goes to a file or its folder.
;; The listing sorts files and directories by date, and does not group directories
;; first.  dired-noselect returns nil when the ls program rejects
;; dired-listing-switches (the BSD ls of a stock macOS rejects a GNU only option), so
;; say that before anything else fails.
(require 'dired)
(unless (string-match-p dired-sort-by-date-regexp dired-listing-switches)
  (error "Dired does not sort by date: %S" dired-listing-switches))
(when (or ls-lisp-dirs-first
          (string-search "--group-directories-first" dired-listing-switches))
  (error "Dired still groups directories first: %S %S"
         ls-lisp-dirs-first dired-listing-switches))
(let* ((dir (make-temp-file "emacs-dired-check-" t))
       (buf (dired-noselect dir)))
  (unless (bufferp buf)
    (delete-directory dir t)
    (error "dired-noselect returned %S: does %S accept the switches %S?"
           buf insert-directory-program dired-listing-switches))
  (unwind-protect
      (with-current-buffer buf
        (unless (and (eq hel-state 'emacs)
                     (eq (key-binding (kbd "j")) 'hel-next-line)
                     (eq (key-binding (kbd "/")) 'my/dired-goto-file-or-folder))
          (error "Dired does not start in Hel Emacs state with j and /: %S %S %S"
                 hel-state (key-binding (kbd "j")) (key-binding (kbd "/"))))
        (save-window-excursion
          (set-window-buffer nil buf)
          (hel-update-cursor)
          (unless (eq cursor-type 'box)
            (error "Dired cursor is not a block: %S" cursor-type))))
    (when (buffer-live-p buf) (kill-buffer buf))
    (delete-directory dir t)))

;; The calendar moves with h j k l, and RET opens the journal entry, as F does.
(with-temp-buffer
  (calendar-mode)
  (let ((commands (mapcar (lambda (key) (key-binding (kbd key))) '("h" "j" "k" "l" "RET"))))
    (unless (equal commands '(calendar-backward-day calendar-forward-week
                              calendar-backward-week calendar-forward-day
                              denote-journal-calendar-find-file))
      (error "Calendar keys h j k l RET are wrong: %S" commands))))

;; The Hel state shows in the mode line of B.
(with-temp-buffer
  (emacs-lisp-mode)
  (unless (member '(:eval (my/hel-mode-line-state)) mode-line-format)
    (error "The Hel state is not in the mode line")))

;; The mode line uses the Local branch lookup (for linked worktrees too) and
;; stays hooked to the four Base major modes.
(unless (advice-member-p 'my/mode-line-vc-refresh 'nn-mode-line--vc--refresh)
  (error "The Local mode-line branch lookup is not active"))
(dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook dired-mode-hook))
  (unless (and (boundp hook) (memq 'nn-mode-line-set (symbol-value hook)))
    (error "nn-mode-line-set is not on %S" hook)))
(with-temp-buffer
  (emacs-lisp-mode)
  (unless (stringp nn-mode-line--vc-cache)
    (error "The mode line did not set nn-mode-line--vc-cache: %S" nn-mode-line--vc-cache)))

;; Plain `special-mode' starts in Hel Normal state so `v', arrow keys, `y', and
;; `q' work immediately, while derived modes still start in Emacs state and can
;; press `v' to enter Normal state with extending selection.
(let ((buf (generate-new-buffer " *hel-special-check*")))
  (unwind-protect
      (with-current-buffer buf
        (special-mode)
        (unless (and (eq hel-state 'normal)
                     (eq (key-binding (kbd "v")) 'hel-extend-selection)
                     (eq (key-binding (kbd "y")) 'hel-copy)
                     (eq (key-binding (kbd "q")) 'quit-window))
          (error "special-mode does not start in Normal state with v, y, q: %S %S %S %S"
                 hel-state (key-binding (kbd "v")) (key-binding (kbd "y"))
                 (key-binding (kbd "q")))))
    (when (buffer-live-p buf) (kill-buffer buf))))
(let ((buf (generate-new-buffer " *hel-tabulated-check*")))
  (unwind-protect
      (with-current-buffer buf
        (tabulated-list-mode)
        (unless (and (eq hel-state 'emacs)
                     (eq (key-binding (kbd "v")) 'my/hel-special-extend-selection))
          (error "Derived special-mode changed initial state or lost v: %S %S"
                 hel-state (key-binding (kbd "v")))))
    (when (buffer-live-p buf) (kill-buffer buf))))

;; The server has the default name, so plain `emacsclient' reaches it.  Anvil is on
;; where it runs (macOS and Windows): the worker pool is in, the org module stays
;; out, and the bridge script goes to the config root.
(unless (equal (bound-and-true-p my/server-name) "server")
  (error "The server name is %S, not \"server\"" (bound-and-true-p my/server-name)))
(let ((expected (and (memq system-type '(darwin windows-nt)) t)))
  (unless (eq expected (and (bound-and-true-p my/anvil-enabled) t))
    (error "my/anvil-enabled is %S, not %S" (bound-and-true-p my/anvil-enabled) expected)))
(unless (memq 'worker my/anvil-modules)
  (error "The Anvil worker module is not in my/anvil-modules"))
(when (or (memq 'org my/anvil-modules) (memq 'org my/anvil-optional-modules))
  (error "The Anvil org module is on"))
(unless (equal my/anvil-bridge-directory (expand-file-name user-emacs-directory))
  (error "The Anvil bridge folder is %S, not the config root" my/anvil-bridge-directory))
;; Batch Emacs starts no Anvil: loading anvil.el only defines things, and the MCP
;; tools wait for the anvil-enable command.
(when (and (featurep 'anvil) (bound-and-true-p anvil--enabled))
  (error "Anvil is enabled after startup"))

;; JIT native compilation is on everywhere except Windows, where the helper turns it off
;; and Emacs loads byte code only (Defender scans each .eln file as a DLL; see ADR 0001).
(princ (format "Native compilation: available=%S jit=%S\n"
               (and (fboundp 'native-comp-available-p) (native-comp-available-p))
               (and (boundp 'native-comp-jit-compilation) native-comp-jit-compilation)))
(when (featurep 'native-compile)
  (if (eq system-type 'windows-nt)
      (progn
        (when native-comp-jit-compilation
          (error "native-comp-jit-compilation is on, but Windows loads byte code only"))
        ;; Loading an .eln file needs no libgccjit, so check the lookup path too.
        (dolist (dir native-comp-eln-load-path)
          (when (and (file-directory-p dir) (directory-files-recursively dir "\\.eln\\'"))
            (error "native-comp-eln-load-path has .eln files in %s" dir))))
    (when (and (native-comp-available-p) (not native-comp-jit-compilation))
      (error "native-comp-jit-compilation is off"))))

;; C-x C-u is one slip from C-x u (undo), and it upcases mark-to-point with no
;; prompt.
(with-temp-buffer
  (when (key-binding (kbd "C-x C-u"))
    (error "C-x C-u should be unbound, got %S" (key-binding (kbd "C-x C-u")))))

;; The agenda, the calendar, and the journal use GMT+8 whatever the system zone is.
(unless (equal "+0800" (format-time-string "%z"))
  (error "Emacs time zone is %s, not GMT+8" (format-time-string "%z")))

;; The Base sets `ediff-keep-variants' to nil; the Local layer must win, or quitting
;; Ediff asks to kill each buffer again.
(require 'ediff)
(unless (and (eq ediff-keep-variants t)
             (memq 'my/ediff-kill-revision-buffers ediff-cleanup-hook))
  (error "Ediff setup: ediff-keep-variants is %S" ediff-keep-variants))

;; grep-mode buffers wrap long lines so exported search matches stay readable.
(with-temp-buffer
  (grep-mode)
  (unless (and (bound-and-true-p visual-line-mode) (not truncate-lines))
    (error "grep-mode does not wrap lines: visual-line-mode=%S truncate-lines=%S"
           (bound-and-true-p visual-line-mode) truncate-lines)))

(when inhibit-message
  (error "inhibit-message is still set; warnings stay hidden"))

;; display-warning keeps its text in this buffer even when the echo area is
;; quiet.
(when-let* ((buf (get-buffer "*Warnings*")))
  (princ (format "Warnings during startup:\n%s\n"
                 (with-current-buffer buf (buffer-string)))))

;;; checks.el ends here
