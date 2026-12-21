;;; init-local-completion.el --- Vertico, Consult and Embark in the minibuffer -*- lexical-binding: t -*-
;;; Commentary:
;; The minibuffer stack of the earlier configuration.  The Base's fido and
;; minibuffer-frame are off (init-editor.el, init-display.el).
;;
;; - vertico shows the candidates in a vertical list, and vertico-posframe shows the
;;   list in a child frame.
;; - orderless matches the words of the input in any order.
;; - consult gives search and switch commands with previews; consult-dir jumps to a
;;   folder in a file prompt.
;; - embark acts on a candidate (C-c C-c) or exports the list to a buffer (C-c C-o);
;;   embark-consult joins it to consult.
;; - marginalia adds the details of a candidate, nerd-icons-completion an icon.
;;
;; All of it starts with the first key press (`nn-first-input-hook'), not at startup.
;;; Code:

(defvar vertico-map)
(declare-function consult-ripgrep "consult")
(declare-function consult-line "consult")
(declare-function my/hel-leader-bind "init-local-hel")

(use-package orderless
  :ensure t)

(use-package vertico
  :ensure t
  :hook (nn-first-input . vertico-mode)
  :config
  (when (require 'orderless nil t)
    (setq completion-styles '(orderless basic)
          completion-category-defaults nil))
  (keymap-set vertico-map "C-c C-c" #'embark-act)
  (keymap-set vertico-map "C-c C-o" #'embark-export)
  (keymap-set vertico-map "C-x C-d" #'consult-dir)
  (keymap-set vertico-map "C-x C-j" #'consult-dir-jump-file))

(use-package vertico-posframe
  :ensure t
  :hook (vertico-mode . vertico-posframe-mode)
  :custom
  (vertico-posframe-parameters '((left-fringe . 8) (right-fringe . 8))))

(defun my/consult-ripgrep-at-point (&optional dir)
  "Run `consult-ripgrep' for the region, else for the symbol at point.
A prefix argument DIR asks for the folder to search, as in `consult-ripgrep'."
  (interactive "P")
  (consult-ripgrep dir (if (use-region-p)
                           (buffer-substring-no-properties (region-beginning) (region-end))
                         (thing-at-point 'symbol t))))

(defun my/isearch-consult-line ()
  "Stop isearch and show its matches in `consult-line'."
  (interactive)
  (let ((text (if isearch-regexp isearch-string (regexp-quote isearch-string))))
    (isearch-done nil t)
    (consult-line text)))

(defun my/consult-async-min-input-cjk (wrapper)
  "Allow short Consult async queries that contain Chinese characters.
Wrap the async function WRAPPER returned by `consult--async-min-input' so ASCII
queries still need `consult-async-min-input' characters, while any query with a
Chinese character passes through as forced."
  (lambda (sink)
    (let ((async (funcall wrapper sink)))
      (lambda (action)
        (funcall async
                 (if (and (stringp action) (string-match-p "\\cc" action))
                     (propertize action 'consult--force t)
                   action))))))

(use-package consult
  :ensure t
  :bind (([remap switch-to-buffer] . consult-buffer)
         ([remap switch-to-buffer-other-window] . consult-buffer-other-window)
         ([remap switch-to-buffer-other-frame] . consult-buffer-other-frame)
         ([remap goto-line] . consult-goto-line)
         ("M-?" . my/consult-ripgrep-at-point))
  :config
  ;; A preview of a search or a file opens a buffer for each candidate: M-P asks for it.
  (consult-customize consult-ripgrep consult-git-grep consult-grep consult-bookmark
                     consult-recent-file consult-xref my/consult-ripgrep-at-point
                     :preview-key "M-P")
  (advice-add 'consult--async-min-input :filter-return
              #'my/consult-async-min-input-cjk))

(my/hel-leader-bind
 "C-c ," #'consult-buffer
 "C-c r" #'consult-recent-file
 "C-c s c g" #'consult-ripgrep
 "C-c s c f" #'consult-fd
 "C-c s c h" #'consult-org-heading
 "C-c s c d" #'consult-dir)

(with-eval-after-load 'isearch
  (keymap-set isearch-mode-map "C-o" #'my/isearch-consult-line)
  (keymap-set isearch-mode-map "C-c C-o" #'my/isearch-consult-line))

(use-package consult-dir
  :ensure t
  :bind ("C-x C-d" . consult-dir))

(use-package embark
  :ensure t)

(use-package embark-consult
  :ensure t
  :init
  (with-eval-after-load 'embark
    (with-eval-after-load 'consult
      (require 'embark-consult nil t))))

(use-package marginalia
  :ensure t
  :hook (nn-first-input . marginalia-mode))

(defun my/completion-icons-in-minibuffer-only (fn orig metadata prop)
  "Run FN, the icon advice of nerd-icons-completion, only in the minibuffer.
The icon advice wraps every `completion-metadata-get'.  The in-buffer popup (corfu)
has its own icons from `nerd-icons-corfu', so with this advice each row of that
popup shows two icons.  Call ORIG with METADATA and PROP when no minibuffer is current."
  (if (minibufferp)
      (funcall fn orig metadata prop)
    (funcall orig metadata prop)))

(use-package nerd-icons-completion
  :ensure t
  :after marginalia
  :hook (marginalia-mode . nerd-icons-completion-marginalia-setup)
  :config
  (advice-add 'nerd-icons-completion-completion-metadata-get :around
              #'my/completion-icons-in-minibuffer-only))

(defun my/completion-sort-files-by-mtime (candidates)
  "Sort local file CANDIDATES by modification time, newest first."
  (let* ((input (buffer-substring-no-properties (minibuffer-prompt-end) (point)))
         (prefix (file-name-directory input))
         (dir (ignore-errors (expand-file-name (substitute-in-file-name (or prefix "./"))))))
    ;; Do not request attributes for every candidate on a remote host.
    (if (or (null dir) (file-remote-p dir))
        candidates
      (let ((dated (mapcar (lambda (candidate)
                             (cons candidate
                                   (ignore-errors
                                     (file-attribute-modification-time
                                      (file-attributes
                                       (substitute-in-file-name (concat prefix candidate)))))))
                           candidates)))
        (mapcar #'car (sort dated :key #'cdr :lessp
                            (lambda (a b) (and a (or (null b) (time-less-p b a))))))))))

(defun my/completion-setup-file-sort ()
  "Use modification time for file completion in Vertico."
  (when (and (bound-and-true-p vertico-mode) minibuffer-completing-file-name)
    (setq-local completion-category-overrides (copy-tree completion-category-overrides))
    (setf (alist-get 'display-sort-function (alist-get 'file completion-category-overrides))
          #'my/completion-sort-files-by-mtime)))

(add-hook 'minibuffer-setup-hook #'my/completion-setup-file-sort)

(provide 'init-local-completion)
;;; init-local-completion.el ends here
