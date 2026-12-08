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
;; Denote and Org load when a command first needs them.
(defvar denote-journal-directory)
(declare-function denote-journal-directory "denote-journal")
(declare-function denote-journal-file-is-journal-p "denote-journal")
(declare-function denote-retrieve-filename-identifier "denote")
(declare-function denote-id-to-date "denote")
(declare-function denote-link-ol-get-id "denote")
(declare-function denote-link-ol-get-heading "denote")
(declare-function org-read-date "org")
(declare-function org-map-entries "org")
(declare-function org-before-first-heading-p "org")
(declare-function org-back-to-heading "org")
(declare-function org-current-level "org")
(declare-function org-end-of-subtree "org")
(declare-function org-link-make-string "ol")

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

(defvar my/denote-journal-notes-inbox-file "~/org/notes.org"
  "The Org file that holds the Notes Inbox, its `* Inbox' heading.")

(defun my/denote-journal--heading-link ()
  "Return an Org link to the Journal heading at point.
The buffer is a Journal entry.  The link text is the date of the entry
and the heading title.  A heading with no CUSTOM_ID gets one in the form
that Denote uses for heading links, and the entry is saved then."
  (let* ((tick (buffer-chars-modified-tick))
         (custom-id (denote-link-ol-get-id))
         (identifier (denote-retrieve-filename-identifier buffer-file-name))
         (link (org-link-make-string
                (format "denote:%s::#%s" identifier custom-id)
                (format "%s %s" (denote-id-to-date identifier) (denote-link-ol-get-heading)))))
    (unless (= tick (buffer-chars-modified-tick))
      (save-buffer))
    link))

(defun my/denote-journal--entry-file (date)
  "Return the Journal entry file for DATE, a YYYY-MM-DD string.
Ask which one when there are several.  Signal a `user-error' when there is none."
  (let* ((directory (denote-journal-directory))
         ;; shortcut: assumes the identifier starts the file name, as Denote does by default.
         (files (directory-files directory nil
                                 (format "\\`%sT[0-9]\\{6\\}.*\\.org\\'"
                                         (replace-regexp-in-string "-" "" date)))))
    (cond ((null files) (user-error "No Journal entry for %s" date))
          ((cdr files) (expand-file-name (completing-read "Journal entry: " files nil t) directory))
          (t (expand-file-name (car files) directory)))))

(defun my/denote-journal--read-heading-link (file)
  "Read a heading of the Journal entry FILE with completion.  Return a link to it."
  (with-current-buffer (find-file-noselect file)
    (save-excursion
      (save-restriction
        (widen)
        (let (candidates)
          (org-map-entries
           (lambda ()
             (let ((title (denote-link-ol-get-heading)))
               ;; Two headings can have one title: add the line number to the second.
               (push (cons (if (assoc title candidates)
                               (format "%s (line %d)" title (line-number-at-pos))
                             title)
                           (point))
                     candidates))))
          (unless candidates
            (user-error "No headings in %s" (file-name-nondirectory file)))
          (setq candidates (nreverse candidates))
          (goto-char (cdr (assoc (completing-read "Journal heading: " candidates nil t)
                                 candidates)))
          (my/denote-journal--heading-link))))))

(defun my/denote-journal-link-heading (&optional date)
  "Insert a heading with a link to a Journal heading, after the current subtree.
The new heading has the level of the current heading.  Read DATE
\(YYYY-MM-DD, today by default), then choose one of the headings of the
Journal entry for that day.  Do not make an entry that is missing."
  (interactive)
  (require 'denote-journal)
  (unless (derived-mode-p 'org-mode)
    (user-error "Not in an Org buffer"))
  (when (org-before-first-heading-p)
    (user-error "Point is not under a heading"))
  (let* ((date (or date (org-read-date nil nil nil "Journal date: ")))
         (link (my/denote-journal--read-heading-link (my/denote-journal--entry-file date))))
    (org-back-to-heading t)
    (let ((stars (make-string (org-current-level) ?*)))
      (org-end-of-subtree t t)
      (unless (bolp)
        (insert "\n"))
      (insert stars " " link "\n"))))

(defun my/denote-journal--inbox-end ()
  "Return the end of the `* Inbox' subtree in the current buffer.
Signal a `user-error' when there is no such heading."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (unless (re-search-forward "^\\* Inbox\\(?:[ \t]+:[^ \t]+:\\)?[ \t]*$" nil t)
        (user-error "No `* Inbox' heading in %s" (buffer-name)))
      (org-end-of-subtree t t)
      (point))))

(defun my/denote-journal-heading-to-inbox ()
  "Add a link to the Journal heading at point to the end of the Notes Inbox.
The link is a level-2 heading in `my/denote-journal-notes-inbox-file',
which this command saves.  Point and window stay in the Journal entry."
  (interactive)
  (require 'denote-journal)
  (unless (and buffer-file-name (derived-mode-p 'org-mode)
               (denote-journal-file-is-journal-p buffer-file-name))
    (user-error "Not in a Journal entry"))
  (when (org-before-first-heading-p)
    (user-error "Point is not under a Journal heading"))
  (let* ((inbox (find-file-noselect (expand-file-name my/denote-journal-notes-inbox-file)))
         (end (with-current-buffer inbox (my/denote-journal--inbox-end)))
         (link (save-excursion (org-back-to-heading t) (my/denote-journal--heading-link))))
    (with-current-buffer inbox
      (save-excursion
        (save-restriction
          (widen)
          (goto-char end)
          (unless (bolp)
            (insert "\n"))
          (insert "** " link "\n")))
      (save-buffer))))

(defvar my/journelly-file
  "~/Library/Mobile Documents/iCloud~com~xenodium~Journelly/Documents/Journelly.org"
  "The Journelly journal that iCloud syncs to this Mac.")

(defvar journelly-denote-source-file)
(declare-function journelly-denote-sync "journelly-denote")

(defun my/journelly-open ()
  "Open the Journelly journal read-only, so that Emacs does not overwrite the app's edits."
  (interactive)
  (find-file-read-only my/journelly-file))

;; Pinned Git package (see init-local-package-list.el); autoload to keep startup deferred.
(setq journelly-denote-source-file my/journelly-file)
(autoload 'journelly-denote-sync "journelly-denote" nil t)
(autoload 'journelly-denote-sync-all "journelly-denote" nil t)
(autoload 'journelly-denote-preview "journelly-denote" nil t)
(autoload 'journelly-denote-preview-all "journelly-denote" nil t)
(autoload 'journelly-denote-preview-existing-links "journelly-denote" nil t)
(autoload 'journelly-denote-convert-existing-links "journelly-denote" nil t)

(my/hel-leader-bind
 "C-c j i" #'my/journelly-open
 "C-c j s" #'journelly-denote-sync
 "C-c j n" #'my/denote-journal-new-line
 "C-c j o" #'denote-journal-new-or-existing-entry
 "C-c j l" #'denote-journal-link-or-create-entry
 "C-c j c" #'my/denote-journal-capture
 "C-c j h" #'my/denote-journal-link-heading
 "C-c j t" #'my/denote-journal-heading-to-inbox)

(provide 'init-local-denote-journal)
;;; init-local-denote-journal.el ends here
