;;; init-local-denote-journal.el --- Denote Journal in ~/org/note/journal -*- lexical-binding: t -*-
;;; Commentary:
;; Denote Journal keeps one Org file for each day in ~/org/note/journal/, below the
;; Denote root (init-local-denote.el).  `org-capture' adds to the entry of today through
;; denote-journal-capture.  The days follow the Emacs time zone, which
;; init-local-time-zone.el sets to GMT+8.
;;; Code:

(defvar denote-file-type)
(defvar org-capture-templates)
(declare-function org-capture "org-capture")
(declare-function denote-journal-new-or-existing-entry "denote-journal")
(declare-function hel-insert-state "hel-core")
(declare-function my/hel-leader-bind "init-local-hel")
;; Denote and Org load when a command first needs them.
(declare-function denote-journal--get-entry "denote-journal")
(declare-function denote-journal-select-file-prompt "denote-journal")
(declare-function denote-journal-file-is-journal-p "denote-journal")
(declare-function denote-valid-date-p "denote")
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
(declare-function org-paste-subtree "org")
(declare-function org-edit-headline "org")
(declare-function org-get-heading "org")
(declare-function org-in-commented-heading-p "org")
(declare-function my/append-review--path "init-local-append-review")
(declare-function org-link-make-string "ol")

(defun my/denote-journal--org-entry (fn &rest args)
  "Call FN with ARGS, and make the new journal entry an Org file."
  (let ((denote-file-type 'org))
    (apply fn args)))

(use-package denote-journal
  :ensure t
  :hook (calendar-mode . denote-journal-calendar-mode)
  :autoload denote-journal-path-to-new-or-existing-entry
  :bind (:map denote-journal-calendar-mode-map ("RET" . denote-journal-calendar-find-file))
  ;; Most days have an entry, so the default box draws a grid.  Color the day only.
  :custom-face
  (denote-journal-calendar ((t (:inherit link :underline nil :weight bold))))
  :custom
  (denote-journal-directory (expand-file-name "~/org/note/journal/"))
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

(defun my/denote-journal--require-saved (buffer)
  "Signal a `user-error' when BUFFER has unsaved changes.
The link commands save a Journal entry and the Notes file.  They must
not save edits that the user did not make with them."
  (when (buffer-modified-p buffer)
    (user-error "Save %s first" (buffer-name buffer))))

(defun my/denote-journal--save-id-and-link ()
  "Return an Org link to the Journal heading at point, and save its ID.
The buffer is a Journal entry.  The link text is the date of the entry and
the heading title.  A heading with no CUSTOM_ID gets one in the form that
Denote uses for heading links, and the entry is saved then.  A buffer with
unsaved changes is a `user-error'."
  (my/denote-journal--require-saved (current-buffer))
  (let* ((custom-id (denote-link-ol-get-id))
         (identifier (denote-retrieve-filename-identifier buffer-file-name))
         (link (org-link-make-string
                (format "denote:%s::#%s" identifier custom-id)
                (format "%s %s" (denote-id-to-date identifier) (denote-link-ol-get-heading)))))
    ;; The buffer had no changes before, so a change is the new CUSTOM_ID.
    (when (buffer-modified-p)
      (save-buffer))
    link))

(defun my/denote-journal--entry-file (date)
  "Return the Journal entry file for DATE, a YYYY-MM-DD string.
Use the lookup of Denote Journal, and ask which one when there are several.
Signal a `user-error' when there is none."
  (let* ((time (denote-valid-date-p date))
         (day (format-time-string "%F" time))
         (files (seq-filter
                 (lambda (file)
                   (and (string-suffix-p ".org" file)
                        (denote-journal-file-is-journal-p file)
                        ;; The lookup matches a date anywhere in the name, also in a title.
                        (equal day (denote-id-to-date
                                    (denote-retrieve-filename-identifier file)))))
                 ;; The day, not the interval of `denote-journal-interval'.
                 (denote-journal--get-entry time 'daily))))
    (unless files
      (user-error "No Journal entry for %s" date))
    (denote-journal-select-file-prompt files)))

(defun my/denote-journal--read-heading-link (file)
  "Read a heading of the Journal entry FILE with completion.  Return a link to it."
  (with-current-buffer (find-file-noselect file)
    (my/denote-journal--require-saved (current-buffer))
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
          (my/denote-journal--save-id-and-link))))))

(defun my/denote-journal-link-heading (&optional date)
  "Insert a heading with a link to a Journal heading, after the current subtree.
The new heading has the level of the current heading, and point goes to it.
Read DATE \(YYYY-MM-DD, today by default), then choose one of the headings of
the Journal entry for that day.  Do not make an entry that is missing.  A
Journal entry with unsaved changes is a `user-error'."
  (interactive)
  (require 'denote-journal)
  (unless (derived-mode-p 'org-mode)
    (user-error "Not in an Org buffer"))
  ;; A narrowed buffer can hide the heading or the end of its subtree.
  (save-restriction
    (widen)
    (when (org-before-first-heading-p)
      (user-error "Point is not under a heading"))
    (let* ((date (or date (org-read-date nil nil nil "Journal date: ")))
           (link (my/denote-journal--read-heading-link (my/denote-journal--entry-file date))))
      (org-back-to-heading t)
      (let ((stars (make-string (org-current-level) ?*)))
        (org-end-of-subtree t t)
        (unless (bolp)
          (insert "\n"))
        (insert stars " " link "\n")
        (backward-char)))))

(defun my/denote-journal-move-subtree ()
  "Move the Org subtree at point to the end of today's journal entry.
The subtree becomes a level-1 heading, and its children keep their relative
levels.  The time now goes before its title, after COMMENT when the heading has
it: `** Test' becomes `* 19:00 Test'.  Save the journal entry first, then cut
the subtree and save its file.

A read-only buffer, or a buffer with unsaved changes, is a `user-error'.  So
is a source that changes during the move: the subtree stays there, and the
journal entry already has the copy."
  (interactive)
  (unless (and buffer-file-name (derived-mode-p 'org-mode))
    (user-error "Not in an Org file"))
  (when buffer-read-only
    (user-error "%s is read-only" (buffer-name)))
  (my/denote-journal--require-saved (current-buffer))
  (save-restriction
    (widen)
    (when (org-before-first-heading-p)
      (user-error "Point is not under a heading"))
    (org-back-to-heading t)
    (let* ((start (point))
           (end (save-excursion (org-end-of-subtree t t) (point)))
           (text (buffer-substring-no-properties start end))
           ;; Ask here: tag alignment in the journal can turn `COMMENT<TAB>:tag:' into COMMENT.
           (comment (org-in-commented-heading-p t))
           (tick (buffer-chars-modified-tick))
           (journal (find-file-noselect (denote-journal-path-to-new-or-existing-entry))))
      (when (eq journal (current-buffer))
        (user-error "The subtree is already in today's journal entry"))
      (my/denote-journal--require-saved journal)
      (with-current-buffer journal
        (save-excursion
          (save-restriction
            (widen)
            (goto-char (point-max))
            (unless (bolp)
              (insert "\n"))
            (let ((heading (point)))
              (org-paste-subtree 1 text)
              (goto-char heading))
            (let ((title (org-get-heading t t t)))
              ;; COMMENT must stay the first word, else Org exports the subtree.
              (org-edit-headline
               (concat (and comment "COMMENT ")
                       (format-time-string "%H:%M ")
                       (if comment
                           (string-trim-left (string-remove-prefix "COMMENT" title))
                         title))))))
        (save-buffer))
      ;; A hook can edit the source, and then START and END are wrong.
      (unless (= tick (buffer-chars-modified-tick))
        (user-error "%s changed during the move; the journal already has the copy"
                    (buffer-name)))
      (delete-region start end)
      (save-buffer))))

(defun my/denote-journal--today-top ()
  "Return the position of the first child of `* Today' in the current buffer.
Body text of the heading stays above it.  Signal a `user-error' when there is
no such heading."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      ;; Not `org-find-exact-headline-in-buffer': it finds a `Today' of any level.
      (let ((case-fold-search nil))
        (unless (re-search-forward "^\\* Today\\(?:[ \t]+:[[:alnum:]_@#%:]+:\\)?[ \t]*$" nil t)
          (user-error "No `* Today' heading in %s" (buffer-name))))
      (outline-next-heading)
      (point))))

(defun my/denote-journal-heading-to-today ()
  "Add a link to the Journal heading at point to the top of Notes Today.
The link is a level-2 heading in the file of `my/append-review-file', which
this command saves.  Point and window stay in the Journal entry.  A Journal
entry or a Notes file with unsaved changes is a `user-error'."
  (interactive)
  (require 'denote-journal)
  (unless (and buffer-file-name (derived-mode-p 'org-mode)
               (denote-journal-file-is-journal-p buffer-file-name))
    (user-error "Not in a Journal entry"))
  (when (org-before-first-heading-p)
    (user-error "Point is not under a Journal heading"))
  (let ((notes (find-file-noselect (my/append-review--path))))
    (my/denote-journal--require-saved notes)
    ;; Check the heading now, so that a missing one changes no file.
    (with-current-buffer notes (my/denote-journal--today-top))
    (let ((link (save-excursion
                  (org-back-to-heading t)
                  (my/denote-journal--save-id-and-link))))
      (with-current-buffer notes
        (save-excursion
          (save-restriction
            (widen)
            ;; Look for the top again: saving the Journal entry can run hooks.
            (goto-char (my/denote-journal--today-top))
            (unless (bolp)
              (insert "\n"))
            (insert "** " link "\n")))
        (save-buffer)))))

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
(autoload 'journelly-denote-set-web-link-title "journelly-denote" nil t)
(declare-function journelly-denote--rewrite-web-links-in-line "journelly-denote")

(defun my/journelly-convert-line-links ()
  "Turn each bare URL on the current line into an Org link with the page title.
Signal a `user-error', and change nothing, when no URL gets a title."
  (interactive)
  (require 'journelly-denote)
  (let* ((old (buffer-substring-no-properties (line-beginning-position) (line-end-position)))
         ;; shortcut: a private function of the pinned package, re-check it when the tag moves.
         (new (journelly-denote--rewrite-web-links-in-line old)))
    (when (equal old new)
      (user-error "No bare URL with a page title on this line"))
    (delete-region (line-beginning-position) (line-end-position))
    (insert new)))

(my/hel-leader-bind
 "C-c j i" #'my/journelly-open
 "C-c j s" #'journelly-denote-sync
 "C-c j n" #'my/denote-journal-new-line
 "C-c j o" #'denote-journal-new-or-existing-entry
 "C-c j l" #'denote-journal-link-or-create-entry
 "C-c j c" #'my/denote-journal-capture
 "C-c j h" #'my/denote-journal-link-heading
 "C-c j t" #'my/denote-journal-heading-to-today
 "C-c j m" #'my/denote-journal-move-subtree
 "C-c j u" #'my/journelly-convert-line-links)

(provide 'init-local-denote-journal)
;;; init-local-denote-journal.el ends here
