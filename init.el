;;; -*- lexical-binding: t -*-

;; Font download link
;; [IBM Plex Mono](https://github.com/IBM/plex)
;; [Iosevka SS13](https://github.com/be5invis/Iosevka)
;; [LXGW WenKai Mono](https://github.com/lxgw/LxgwWenKai)
;; [Maple Mono](https://github.com/subframe7536/maple-font)
;; [Sarasa Mono SC](https://github.com/be5invis/Sarasa-Gothic)

(require 'cl-lib)

(use-package nn-init
  :ensure nil
  :init
  ;; emacs.d-nn: a terminal-only session (`emacs -nw') skips the language, web, and
  ;; start-screen modules, about 115 ms.  `nn--tui' comes from early-init.el.
  (let ((file-name-handler-alist nil))
    (require 'init-builtin)
    (require 'init-display)
    (unless nn--tui (require 'init-lang))
    (require 'init-editor)
    (require 'init-tools)
    (unless nn--tui (require 'init-www))
    (require 'init-keybind)
    (unless nn--tui (require 'init-home))
    ;; emacs.d-nn: the one hook for the Local layer.  It loads last, so it wins
    ;; every overlap.  See docs/adr/0001-fork-b-as-base.md.
    (require 'init-local))

  (defun nn-font-init ()
    ;; emacs.d-nn: use the default monospace font when it has the glyph, so symbols
    ;; in Ghostel and Herdr stay 1 column wide instead of falling back to proportional
    ;; Segoe UI Symbol or Apple Symbols.
    (setq use-default-font-for-symbols t)

    ;; Unicode
    (cl-loop for font in '("Segoe UI" "Arial Unicode MS")
             for spec = (font-spec :family font)
             when (find-font spec)
             return (set-fontset-font t 'unicode spec))
    ;; Symbol
    (cl-loop for font in '("Segoe UI Symbol" "Apple Symbols" "Symbol")
             for spec = (font-spec :family font)
             when (find-font spec)
             return (progn
                      (set-fontset-font t 'symbol spec)
                      ;; emacs.d-nn: Braille (#x2800..#x28FF) is its own script, not
                      ;; `symbol', so the Unicode line leaves it on Segoe UI (0 Braille).
                      (set-fontset-font t 'braille spec)))
    ;; Emoji
    (cl-loop for font in '("Segoe UI Emoji" "Apple Color Emoji" "Noto Color Emoji")
             for spec = (font-spec :family font)
             when (find-font spec)
             return (set-fontset-font t 'emoji spec))
    ;; Nerd Fonts
    (cl-loop for font in '("Symbols Nerd Font Mono")
             for spec = (font-spec :family font)
             when (find-font spec)
             return (progn
                      (set-fontset-font t '(#xe000 . #xf8ff) spec)
                      (set-fontset-font t '(#xf0000 . #xfffff) spec)))
    ;; Extra
    ;; emacs.d-nn: prepend installed monospace fonts in reverse priority order so the
    ;; first font wins for glyphs it has, while OpenMono Nerd / Aporetic Sans Mono and
    ;; the symbol/braille fontset stay as fallbacks for missing geometric shapes and
    ;; Braille.  Box Drawing and Block Elements extend to #x259F (Base stopped at #x257F).
    (cl-loop for font in (reverse
                          (if (eq system-type 'windows-nt)
                              '("Maple Mono NL NF CN" "OpenMono Nerd"
                                "Aporetic Sans Mono" "MonoLisa Nerd Font")
                            '("MonoLisa Nerd Font" "Aporetic Sans Mono"
                              "AporeticSansMono Nerd Font" "Maple Mono NL NF CN")))
             for spec = (font-spec :family font)
             when (find-font spec)
             do (progn
                  ;; Box Drawing and Block Elements
                  (set-fontset-font t '(#x2500 . #x259F) spec nil 'prepend)
                  ;; Geometric Shapes
                  (set-fontset-font t '(#x25A0 . #x25FF) spec nil 'prepend)
                  ;; Braille Patterns
                  (set-fontset-font t '(#x2800 . #x28FF) spec nil 'prepend)))
    ;; Chinese
    ;; emacs.d-nn: Maple Mono NL NF CN first on Windows; Maple Mono NF CN elsewhere.
    (cl-loop for font in (append (when (eq system-type 'windows-nt)
                                   '("Maple Mono NL NF CN"))
                                 '("Maple Mono NF CN" "LXGW WenKai Mono" "Sarasa Mono SC"
                                   "Microsoft YaHei" "DengXian" "Simhei"))
             for spec = (font-spec :family font)
             when (find-font spec)
             return (progn
                      (set-fontset-font t 'han spec)
                      ;; Greek letters
                      (set-fontset-font t '(#x0370 . #x03FF) spec)))
    ;; Default
    ;; emacs.d-nn: Windows: Maple Mono NL NF CN, OpenMono Nerd, Aporetic Sans Mono,
    ;; then MonoLisa.  macOS and others: MonoLisa, then Aporetic (on macOS it is
    ;; installed as the Nerd Font).  Height 100 on Windows, 160 elsewhere.
    (cl-loop for font in (append (if (eq system-type 'windows-nt)
                                     '("Maple Mono NL NF CN" "OpenMono Nerd"
                                       "Aporetic Sans Mono" "MonoLisa Nerd Font")
                                   '("MonoLisa Nerd Font" "Aporetic Sans Mono"
                                     "AporeticSansMono Nerd Font"))
                                 '("IBM Plex Mono" "JetBrains Mono" "Iosevka SS13"
                                   "Cascadia Mono"))
             for spec = (font-spec :family font)
             when (find-font spec)
             return (set-face-attribute 'default nil :family font
                                        :height (if (eq system-type 'windows-nt) 100 160)))

    ;; Font Ligature
    ;; (cl-loop for chars in '("::" "..." "->" "=>" "<=" ">=" "!==" "!=" "===" "==")
    ;;          for key = (aref chars 0)
    ;;          do (set-char-table-range
    ;;              composition-function-table  key
    ;;              (nconc (char-table-range composition-function-table key)
    ;;                     `(,(vector (regexp-quote chars) 0 'font-shape-gstring)))))
    )

  (defun nn-home-init ()
    (nn-home-create)
    (nn-home-set-margins)
    (nn-home-render)
    (nn-home-show)
    (goto-char (point-min))
    (nn-home-next-line))

  (defun nn-theme-init ()
    (require 'elegant-world-theme)
    (load-theme 'elegant-world t))

  (let ((hook (if (daemonp)
                  'server-after-make-frame-hook
                'after-init-hook)))
    (add-hook hook #'nn-font-init -100)
    ;; emacs.d-nn: `nn-home-init' calls functions of `init-home', which a terminal-only
    ;; session does not load.
    (when (featurep 'init-home) (add-hook hook #'nn-home-init -90))
    ;; emacs.d-nn: the theme hook is removed.  user-lisp/init-local-themes.el loads
    ;; modus-operandi-tinted.  `nn-theme-init' stays above, unused, so a later
    ;; Upstream change to it does not conflict.
    ))
