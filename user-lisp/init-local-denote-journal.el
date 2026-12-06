;;; init-local-denote-journal.el --- Denote Journal in ~/org/journal -*- lexical-binding: t -*-
;;; Commentary:
;; Denote Journal keeps one Org file for each day in ~/org/journal/.  The notes in
;; `denote-directory' stay Markdown; only the journal entries are Org, so that
;; `org-capture' can add to them through denote-journal-capture.  The days follow
;; the Emacs time zone, which init-local-time-zone.el sets to GMT+8.
;;; Code:

(defvar denote-file-type)
(defvar org-capture-templates)
(declare-function org-capture "org-capture")
(declare-function denote-journal-new-or-existing-entry "denote-journal")
(declare-function hel-insert-state "hel-core")
(declare-function my/hel-leader-bind "init-local-hel")

(defun my/denote-journal--org-entry (fn &rest args)
  "Call FN with ARGS, and make the new journal entry an Org file."
  (let ((denote-file-type 'org))
    (apply fn args)))

(use-package denote-journal
  :ensure t
  :hook (calendar-mode . denote-journal-calendar-mode)
  :autoload denote-journal-path-to-new-or-existing-entry
  :custom
  (denote-journal-directory (expand-file-name "~/org/journal/"))
  (denote-journal-keyword "journal")
  ;; No title: the identifier already holds the date.
  (denote-journal-title-format "")
  :config
  (advice-add 'denote-journal-new-entry :around #'my/denote-journal--org-entry))

(use-package denote-journal-capture
  :ensure t
  :after org-capture
  :demand t
  :config
  (add-to-list 'org-capture-templates
               '("j" "Journal" entry (file denote-journal-capture-entry-today)
                 "* %<%H:%M> %?")
               t))

(defun my/denote-journal-capture ()
  "Capture a timestamped heading into today's journal entry."
  (interactive)
  (org-capture nil "j"))

(defun my/denote-journal--insert-heading ()
  "Insert a heading with the time at the end of the buffer."
  (goto-char (point-max))
  (unless (bolp)
    (insert "\n"))
  (insert (format-time-string "* %H:%M ")))

(defun my/denote-journal-new-line ()
  "Open today's journal entry, and add a heading with the time at its end."
  (interactive)
  (denote-journal-new-or-existing-entry)
  (my/denote-journal--insert-heading)
  (when (fboundp 'hel-insert-state)
    (hel-insert-state 1)))

(defun my/denote-journal-add (text)
  "Add TEXT under a heading with the time to today's journal entry, and save it.
Return the file name.  A shell can call it through `emacsclient -e'."
  (with-current-buffer (find-file-noselect (denote-journal-path-to-new-or-existing-entry))
    (my/denote-journal--insert-heading)
    (insert text "\n")
    (save-buffer)
    (buffer-file-name)))

(defvar my/journelly-file
  "~/Library/Mobile Documents/iCloud~com~xenodium~Journelly/Documents/Journelly.org"
  "The Journelly journal that iCloud syncs to this Mac.")

(defvar my/journelly-to-denote-journal-directory
  (expand-file-name "~/Projects/journelly-to-denote-journal/")
  "Folder of the local `journelly-to-denote-journal' package checkout.")

(defvar journelly-to-denote-journal-source-file)
(declare-function journelly-to-denote-journal-sync "journelly-to-denote-journal")

(defun my/journelly-open ()
  "Open the Journelly journal read-only, so that Emacs does not overwrite the app's edits."
  (interactive)
  (find-file-read-only my/journelly-file))

(defun my/journelly-to-denote-journal-register ()
  "Register `journelly-to-denote-journal' autoloads and leader key when present."
  (if (file-directory-p my/journelly-to-denote-journal-directory)
      (progn
        (add-to-list 'load-path my/journelly-to-denote-journal-directory)
        (setq journelly-to-denote-journal-source-file my/journelly-file)
        (autoload 'journelly-to-denote-journal-sync "journelly-to-denote-journal" nil t)
        (autoload 'journelly-to-denote-journal-sync-all "journelly-to-denote-journal" nil t)
        (autoload 'journelly-to-denote-journal-preview "journelly-to-denote-journal" nil t)
        (my/hel-leader-bind
         "C-c j s" #'journelly-to-denote-journal-sync))
    (display-warning
     'init-local
     (format "journelly-to-denote-journal is missing at %s; skipping sync command."
             my/journelly-to-denote-journal-directory)
     :warning)))

(my/hel-leader-bind
 "C-c j i" #'my/journelly-open
 "C-c j n" #'my/denote-journal-new-line
 "C-c j o" #'denote-journal-new-or-existing-entry
 "C-c j l" #'denote-journal-link-or-create-entry
 "C-c j c" #'my/denote-journal-capture)

(my/journelly-to-denote-journal-register)

(provide 'init-local-denote-journal)
;;; init-local-denote-journal.el ends here
