;;; init-local-denote.el --- Denote notes -*- lexical-binding: t -*-
;;; Commentary:
;; Denote keeps notes in plain files with the identifier in the file name.  The one
;; root is ~/org/note/, and a new note is an Org file there.  The journal is its
;; journal/ folder (init-local-denote-journal.el), so links and searches cover the notes
;; and the journal.  The old notes in the Obsidian vault are not below the root: Denote
;; commands do not see them, and their links do not open.  Denote settings apply when
;; Denote loads, and a machine without the folder is fine: Denote makes it on first use.
;;; Code:

(declare-function my/hel-leader-bind "init-local-hel")

(use-package denote
  :ensure t
  ;; Show Denote links in Markdown and plain text files; Org shows them as buttons.
  :hook ((text-mode . denote-fontify-links-mode-maybe)
         (dired-mode . denote-dired-mode))
  :custom
  (denote-directory (expand-file-name "~/org/note/"))
  (denote-save-buffers nil)
  (denote-known-keywords '("emacs" "git" "software" "network" "ai" "economics"))
  (denote-infer-keywords t)
  (denote-sort-keywords t)
  (denote-file-type 'org)
  (denote-prompts '(title keywords))
  (denote-excluded-directories-regexp nil)
  (denote-excluded-keywords-regexp nil)
  (denote-rename-confirmations '(rewrite-front-matter modify-file-name))
  (denote-date-format nil)
  (denote-backlinks-show-context t)
  (denote-dired-directories
   (list denote-directory (expand-file-name "~/Documents/books")))
  ;; The subfolders of the root hold the journal and the attachments.
  (denote-dired-directories-include-subdirectories t)
  :config
  ;; Name Denote buffers by `denote-rename-buffer-format'.
  (denote-rename-buffer-mode 1))

;; Org extras: dynamic blocks, links to headings, subtree to note.  Commands are autoloaded.
(use-package denote-org
  :ensure t)

;; Consult previews in the file prompts of Denote, and grep and find in the notes.
;; denote-journal asks for an entry with its own prompt, which gets no preview.
(use-package consult-denote
  :ensure t
  :custom
  (consult-denote-grep-command #'consult-ripgrep)
  :init
  (with-eval-after-load 'denote
    (when (fboundp 'consult-denote-mode) (consult-denote-mode 1))))

(my/hel-leader-bind
 "C-c d n" #'denote
 "C-c d r" #'denote-rename-file
 "C-c d e" #'denote-org-extract-org-subtree
 "C-c d g" #'consult-denote-grep
 "C-c d f" #'consult-denote-find)

(provide 'init-local-denote)
;;; init-local-denote.el ends here
