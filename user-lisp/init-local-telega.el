;;; init-local-telega.el --- Telega, the Telegram client, on macOS only -*- lexical-binding: t -*-
;;; Commentary:
;; The Base form of telega is removed (init-www.el): `use-package-always-ensure' made it
;; install telega on every machine, and telega does not compile on Windows.  This module
;; brings it back for macOS only.  The first `M-x telega' installs the package if needed
;; and loads it.
;;
;; telega-server needs TDLib 1.8.66 or newer.  nix-config links it to ~/.local/share/tdlib on
;; the Apple silicon Macs (nixpkgs-unstable; the Intel Mac has none).  With TDLib in place,
;; the first `M-x telega' offers to build the server; build it again after a TDLib update.
;; Telega uses no proxy.  TDLib keeps its proxy list in its own database, so a proxy that an
;; earlier run enabled stays on until it is disabled; the hook disables it before login.
;;
;; Telega's default symbols need the Symbola font, which nix-config installs.  It is the
;; fallback for all Unicode, so it also covers odd characters inside messages.
;;; Code:

(defvar corfu-auto)
(defvar nerd-icons-font-family)
(defvar telega-avatar-workaround-gaps-for)
(defvar telega-symbol-button-close)
(defvar telega-symbol-checkmark)
(defvar telega-symbol-heavy-checkmark)
(defvar telega-symbols-emojify)
(declare-function corfu-mode "corfu" (&optional arg))
(declare-function hel-set-initial-state "hel-core")
(declare-function nerd-icons-codicon "nerd-icons" (icon-name &rest args))
(declare-function nerd-icons-mdicon "nerd-icons" (icon-name &rest args))
(declare-function telega--disableProxy "telega-tdlib" (&optional callback))

(defun my/telega-no-proxy ()
  "Make telega connect with no proxy, even if TDLib saved one earlier."
  (telega--disableProxy))

(defun my/telega-symbol-font-setup ()
  "Use Symbola as the last fallback font, as the telega FAQ advises.
Telega draws symbols (a boost mark, a keyboard, and others) that no font of macOS has, so
Emacs shows a hex box.  Warn and go on when Symbola is not installed."
  (if (member "Symbola" (font-family-list))
      (set-fontset-font t 'unicode "Symbola" nil 'append)
    (display-warning 'init-local-telega
                     "The Symbola font is not installed; some telega symbols show as hex boxes")))

(defun my/telega-display-setup ()
  "Use continuous avatars and Nerd Font glyphs on a graphical display."
  (when (display-graphic-p)
    (setq telega-avatar-workaround-gaps-for '(return t))
    (when (and (boundp 'nerd-icons-font-family)
               (member nerd-icons-font-family (font-family-list)))
      (setq telega-symbol-checkmark (nerd-icons-mdicon "nf-md-check")
            telega-symbol-heavy-checkmark (nerd-icons-codicon "nf-cod-check_all")
            telega-symbol-button-close (nerd-icons-mdicon "nf-md-close_box_outline"))
      ;; Draw these glyphs as text so Telega does not replace them with images.
      (setq telega-symbols-emojify
            (seq-remove (lambda (entry)
                          (memq (or (car-safe entry) entry)
                                '(checkmark heavy-checkmark button-close)))
                        telega-symbols-emojify)))))

(defun my/telega-hel-button-binding (command)
  "Use the button's COMMAND outside Hel Normal navigation in Telega."
  (unless (and (eq (bound-and-true-p hel-state) 'normal)
               (derived-mode-p 'telega-root-mode 'telega-chat-mode))
    command))

(defun my/telega-hel-setup ()
  "Start Telega buffers in Hel Normal state for navigation."
  (when (fboundp 'hel-set-initial-state)
    (dolist (mode '(telega-root-mode telega-chat-mode))
      (hel-set-initial-state mode 'normal))
    ;; Button keymaps take precedence over Hel's state keymaps at point.
    (dolist (binding '((telega-chat-button-map "h" telega-describe-chat)
                       (telega-msg-button-map "l" telega-msg-copy-link)
                       (telega-sticker-button-map "h" telega-sticker-help)
                       (telega-story-button-map "h" telega-describe-story)
                       (telega-topic-button-map "h" telega-describe-topic)))
      (pcase-let ((`(,map ,key ,command) binding))
        (keymap-set (symbol-value map) key
                    `(menu-item "" ,command :filter my/telega-hel-button-binding))))))

(defun my/telega-chat-popup-setup ()
  "Show completion at the chat input when requested."
  (when (fboundp 'corfu-mode)
    ;; A Telegram lookup can block typing if it runs automatically.
    (setq-local corfu-auto nil)
    (corfu-mode 1)))

(defun my/telega-install-and-start ()
  "Install Telega, then start it on macOS."
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "Telega is only configured on macOS"))
  (use-package-ensure-elpa 'telega '(t) nil)
  (require 'telega)
  (call-interactively #'telega))

(when (eq system-type 'darwin)
  (use-package telega
    ;; Compiling the package loads Telega through its Org integration.
    :ensure nil
    :init
    (unless (fboundp 'telega)
      (defalias 'telega #'my/telega-install-and-start))
    :hook ((telega-before-auth . my/telega-no-proxy)
           (telega-chat-mode . telega-completions-setup-capf)
           (telega-chat-mode . my/telega-chat-popup-setup))
    :custom
    (telega-server-libs-prefix "~/.local/share/tdlib")
    (telega-msg-save-dir "~/Downloads")
    (telega-translate-to-language-by-default "zh")
    :config
    (my/telega-symbol-font-setup)
    (my/telega-display-setup)
    (my/telega-hel-setup)
    (defun my/telega-redraw-for-theme (_theme)
      "Rebuild the root view and chat text that contains literal theme colors."
      (telega-root-view--redisplay)
      (dolist (chat (telega-chat-buffers))
        (when (buffer-live-p chat)
          (with-current-buffer chat
            (when telega-chatbuf--ewoc
              (with-telega-buffer-modify
                (telega-save-cursor
                  (telega-chatbuf--footer-update)
                  (ewoc-refresh telega-chatbuf--ewoc))))))))
    (add-hook 'enable-theme-functions #'my/telega-redraw-for-theme)))

(provide 'init-local-telega)
;;; init-local-telega.el ends here
