;;; init-local-denote.el --- Denote notes -*- lexical-binding: t -*-
;;; Commentary:
;; Denote keeps notes in plain files with the identifier in the file name.  There are
;; two folders: new notes go to ~/org/note/, the first one, and ~/org/journal/ is the
;; folder of the journal (init-local-denote-journal.el), so that a Denote link to a
;; Journal heading finds its file.  The old notes in the Obsidian vault are in neither:
;; Denote commands do not see them, and their links do not open.  Denote settings apply
;; when Denote loads, and a machine without the folders is fine: Denote makes them on
;; first use.
;;; Code:

(declare-function my/hel-leader-bind "init-local-hel")

(use-package denote
  :ensure t
  ;; Show Denote links in Markdown and plain text files; Org shows them as buttons.
  :hook ((text-mode . denote-fontify-links-mode-maybe)
         (dired-mode . denote-dired-mode))
  :custom
  (denote-directory (mapcar #'expand-file-name '("~/org/note/" "~/org/journal/")))
  (denote-save-buffers nil)
  (denote-known-keywords '("emacs" "git" "software" "network" "ai" "economics"))
  (denote-infer-keywords t)
  (denote-sort-keywords t)
  (denote-file-type 'markdown-yaml)
  (denote-prompts '(title keywords))
  (denote-excluded-directories-regexp nil)
  (denote-excluded-keywords-regexp nil)
  (denote-rename-confirmations '(rewrite-front-matter modify-file-name))
  (denote-date-format nil)
  (denote-backlinks-show-context t)
  (denote-dired-directories
   (append denote-directory
           (seq-filter #'file-directory-p
                       (mapcar (lambda (dir) (expand-file-name "attachments" dir))
                               denote-directory))
           (list (expand-file-name "~/Documents/books"))))
  :config
  ;; Name Denote buffers by `denote-rename-buffer-format'.
  (denote-rename-buffer-mode 1))

(my/hel-leader-bind
 "C-c d n" #'denote
 "C-c d r" #'denote-rename-file)

(provide 'init-local-denote)
;;; init-local-denote.el ends here
