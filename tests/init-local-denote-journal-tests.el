;;; init-local-denote-journal-tests.el --- Denote Journal module tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-denote-journal-tests.el -f ert-run-tests-batch-and-exit
;; The tests of the existing commands stub what they call from Denote Journal.  The tests of the
;; heading links use the real Denote and Denote Journal that ./test-startup.sh installs under elpa/,
;; so that they check the CUSTOM_ID form of Denote.  They use temp files, never ~/org.
;;; Code:

(require 'cl-lib)
(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)
(require 'use-package)
(require 'org)

(defvar denote-file-type 'markdown-yaml)
(defvar denote-journal-directory)
(defvar denote-journal-interval)
(defvar journelly-denote-source-file)

(defvar init-local-denote-journal-tests--keys nil
  "The (KEY . COMMAND) pairs that the module binds.")
(defun my/hel-leader-bind (&rest args)
  "Record the KEY COMMAND pairs in ARGS."
  (while args
    (push (cons (pop args) (pop args)) init-local-denote-journal-tests--keys)))

;; The Notes Inbox path comes from the append-review module, and the Denote folder from the
;; denote module.  Load them for real, and forget the keys that they bind: the key test below
;; lists only the keys of the journal module.
(let ((use-package-always-defer t)
      (use-package-always-ensure nil)
      (use-package-ensure-function #'ignore))
  (dolist (file '("init-local-append-review.el" "init-local-denote.el"))
    (load (expand-file-name (concat "../user-lisp/" file)
                            (file-name-directory (or load-file-name buffer-file-name)))
          nil t)))
(setq init-local-denote-journal-tests--keys nil)

;; Load with deferral and without package installs.
(let ((use-package-always-defer t)
      (use-package-always-ensure nil)
      (use-package-ensure-function #'ignore))
  (load (expand-file-name "../user-lisp/init-local-denote-journal.el"
                          (file-name-directory (or load-file-name buffer-file-name)))
        nil t))

(ert-deftest init-local-denote-journal-binds-the-journal-keys ()
  (should (equal '(("C-c j i" . my/journelly-open)
                   ("C-c j s" . journelly-denote-sync)
                   ("C-c j n" . my/denote-journal-new-line)
                   ("C-c j o" . denote-journal-new-or-existing-entry)
                   ("C-c j l" . denote-journal-link-or-create-entry)
                   ("C-c j c" . my/denote-journal-capture)
                   ("C-c j h" . my/denote-journal-link-heading)
                   ("C-c j t" . my/denote-journal-heading-to-inbox)
                   ("C-c j m" . my/denote-journal-move-subtree)
                   ("C-c j u" . my/journelly-convert-line-links))
                 (reverse init-local-denote-journal-tests--keys)))
  (should (commandp #'my/denote-journal-new-line))
  (should (commandp #'my/denote-journal-capture))
  (should (commandp #'my/denote-journal-link-heading))
  (should (commandp #'my/denote-journal-heading-to-inbox))
  (should (equal journelly-denote-source-file my/journelly-file))
  (dolist (sym '(journelly-denote-sync
                 journelly-denote-sync-all
                 journelly-denote-preview
                 journelly-denote-preview-all
                 journelly-denote-preview-existing-links
                 journelly-denote-convert-existing-links
                 journelly-denote-set-web-link-title))
    (should (autoloadp (symbol-function sym)))))

(defun init-local-denote-journal-tests--new-line (text)
  "Run `my/denote-journal-new-line' on an entry with TEXT.
Return the buffer text, whether point is at the end, and whether Hel
insert state was turned on."
  (let (insert)
    (with-temp-buffer
      (insert text)
      (goto-char (point-min))
      (cl-letf (((symbol-function 'denote-journal-new-or-existing-entry) #'ignore)
                ((symbol-function 'hel-insert-state) (lambda (arg) (setq insert arg))))
        (my/denote-journal-new-line))
      (list (buffer-string) (eobp) insert))))

(ert-deftest init-local-denote-journal-new-line-adds-a-time-heading-at-the-end ()
  (let ((heading (format-time-string "* %H:%M ")))
    (should (equal (list (concat "#+title:\n\n* 09:00 a\n" heading) t 1)
                   (init-local-denote-journal-tests--new-line "#+title:\n\n* 09:00 a\n")))
    ;; An entry that does not end with a newline gets one first.
    (should (equal (list (concat "* 09:00 a\n" heading) t 1)
                   (init-local-denote-journal-tests--new-line "* 09:00 a")))))

(ert-deftest init-local-denote-journal-add-appends-a-time-heading-and-saves ()
  (let ((file (make-temp-file "journal" nil ".org" "* 09:00 a")))
    (unwind-protect
        (cl-letf (((symbol-function 'denote-journal-path-to-new-or-existing-entry)
                   (lambda () file)))
          (should (equal file (my/denote-journal-add "say \"hi\"")))
          (kill-buffer (get-file-buffer file))
          (should (equal (concat "* 09:00 a\n" (format-time-string "* %H:%M ") "say \"hi\"\n")
                         (with-temp-buffer
                           (insert-file-contents file)
                           (buffer-string)))))
      (delete-file file))))

(defmacro init-local-denote-journal-tests--with-move (journal source text &rest body)
  "Run BODY in the buffer of a file that holds TEXT, with a temp entry for today.
Bind JOURNAL to the file of the entry, which holds `* a', and SOURCE to the file with TEXT."
  (declare (indent 3))
  (let ((root (make-symbol "root")))
    `(let* ((,root (make-temp-file "journal-move" t))
            (,journal (expand-file-name "journal.org" ,root))
            (,source (expand-file-name "note.org" ,root))
            (create-lockfiles nil)
            (make-backup-files nil)
            (org-tags-column 0))
       (write-region "* a\n" nil ,journal nil 'quiet)
       (write-region ,text nil ,source nil 'quiet)
       (unwind-protect
           (cl-letf (((symbol-function 'denote-journal-path-to-new-or-existing-entry)
                      (lambda () ,journal)))
             (with-current-buffer (find-file-noselect ,source)
               ,@body))
         (init-local-denote-journal-tests--delete ,root)))))

(defun init-local-denote-journal-tests--timeless-text (file)
  "Return the text of FILE with each time as HH:MM, so that the minute can change."
  (replace-regexp-in-string "[0-2][0-9]:[0-5][0-9]" "HH:MM"
                            (init-local-denote-journal-tests--file-text file)))

(ert-deftest init-local-denote-journal-move-subtree-moves-to-today ()
  (init-local-denote-journal-tests--with-move journal source
      "* Top\n** TODO [#A] Test :tag:\nbody\n*** child\n** Next\n*** Deep\n**** leaf\n"
    (re-search-forward "^body")
    (my/denote-journal-move-subtree)
    (should-not (buffer-modified-p))
    (goto-char (point-min))
    (re-search-forward "Deep")
    (my/denote-journal-move-subtree)
    (should (equal "* Top\n** Next\n" (init-local-denote-journal-tests--file-text source)))
    ;; From level 2 and level 3 to level 1.  TODO, priority, and tags stay.
    (should (equal (concat "* a\n* TODO [#A] HH:MM Test :tag:\nbody\n** child\n"
                           "* HH:MM Deep\n** leaf\n")
                   (init-local-denote-journal-tests--timeless-text journal)))))

(ert-deftest init-local-denote-journal-move-subtree-shifts-deep-children ()
  (init-local-denote-journal-tests--with-move journal source
      "** Test\n*** a\n**** b\n***** c\n"
    (my/denote-journal-move-subtree)
    (should (equal "" (init-local-denote-journal-tests--file-text source)))
    (should (equal "* a\n* HH:MM Test\n** a\n*** b\n**** c\n"
                   (init-local-denote-journal-tests--timeless-text journal)))))

(ert-deftest init-local-denote-journal-move-subtree-keeps-comment ()
  ;; A tab after COMMENT is no comment in Org, so these headings stay active.  The last heading
  ;; has no title and no final newline.
  (init-local-denote-journal-tests--with-move journal source
      (concat "** COMMENT Private\n** TODO [#B] COMMENT Other :tag:\n"
              "** COMMENT\tActive\n** COMMENT\t:tag:\n** COMMENT")
    (dotimes (_ 5)
      (goto-char (point-min))
      (my/denote-journal-move-subtree))
    (should (equal "" (init-local-denote-journal-tests--file-text source)))
    (should (equal (concat "* a\n* COMMENT HH:MM Private\n"
                           "* TODO [#B] COMMENT HH:MM Other :tag:\n"
                           "* HH:MM COMMENT\tActive\n* HH:MM COMMENT :tag:\n* COMMENT HH:MM\n")
                   (init-local-denote-journal-tests--timeless-text journal)))))

(ert-deftest init-local-denote-journal-move-subtree-needs-a-saved-writable-source ()
  (init-local-denote-journal-tests--with-move journal source "* Test\n"
    (setq buffer-read-only t)
    (should-error (my/denote-journal-move-subtree) :type 'user-error)
    (setq buffer-read-only nil)
    (goto-char (point-max))
    (insert "draft\n")
    (should-error (my/denote-journal-move-subtree) :type 'user-error)
    (should (equal "* Test\ndraft\n" (buffer-string)))
    (should (equal "* Test\n" (init-local-denote-journal-tests--file-text source)))
    (should (equal "* a\n" (init-local-denote-journal-tests--file-text journal)))
    (should-not (get-file-buffer journal))))

(ert-deftest init-local-denote-journal-move-subtree-stops-when-the-source-changes ()
  (init-local-denote-journal-tests--with-move journal source "* keep\n** move\n"
    (let ((note (current-buffer)))
      ;; A hook of the entry edits the source while the entry is saved.
      (with-current-buffer (find-file-noselect journal)
        (add-hook 'before-save-hook
                  (lambda ()
                    (with-current-buffer note
                      (save-excursion (goto-char (point-min)) (insert "abc\n"))))
                  nil t))
      (re-search-forward "move")
      (should-error (my/denote-journal-move-subtree) :type 'user-error)
      (should (equal "abc\n* keep\n** move\n" (buffer-string)))
      (should (equal "* keep\n** move\n" (init-local-denote-journal-tests--file-text source)))
      (should (equal "* a\n* HH:MM move\n"
                     (init-local-denote-journal-tests--timeless-text journal))))))

(ert-deftest init-local-denote-journal-new-entry-is-org ()
  ;; Also when notes of another file type are the default.
  (let ((denote-file-type 'markdown-yaml))
    (should (eq 'org (my/denote-journal--org-entry (lambda () denote-file-type))))
    (should (eq 'markdown-yaml denote-file-type))))

(ert-deftest init-local-denote-journal-journelly-opens-read-only ()
  (let ((file (make-temp-file "journelly" nil ".org" "* a\n")))
    (unwind-protect
        (let ((my/journelly-file file))
          (my/journelly-open)
          (should (equal file (buffer-file-name)))
          (should buffer-read-only)
          (kill-buffer))
      (delete-file file))))

(ert-deftest init-local-denote-journal-capture-uses-the-j-template ()
  (let (called)
    (cl-letf (((symbol-function 'org-capture) (lambda (&rest args) (setq called args))))
      (my/denote-journal-capture))
    (should (equal '(nil "j") called))))

;;; The folder of the entries

(defvar denote-directory)

(ert-deftest init-local-denote-journal-folder-is-below-the-denote-directory ()
  "A Denote link to a Journal heading finds its file when the entries are below the root."
  (unless (locate-library "denote-journal")
    (error "denote-journal is not installed; run ./test-startup.sh first"))
  (require 'denote-journal)
  (should (equal (expand-file-name "~/org/note/journal/") denote-journal-directory))
  (should (string-prefix-p denote-directory denote-journal-directory)))

;;; Heading links

(let ((root (expand-file-name ".." (file-name-directory (or load-file-name buffer-file-name)))))
  (dolist (pattern '("elpa/denote-[0-9]*"
                     "elpa/denote-journal-[0-9]*"
                     "elpa/denote-journal-capture-[0-9]*"
                     "var/external-packages/journelly-denote"))
    (dolist (dir (file-expand-wildcards (expand-file-name pattern root)))
      (add-to-list 'load-path dir))))

(defconst init-local-denote-journal-tests--entry
  (concat "* 09:00 morning\nbody\n** 09:30 sub\n"
          "* TODO 10:00 task :tag:\n:PROPERTIES:\n:CUSTOM_ID: my-id\n:END:\n")
  "A Journal entry: one heading with a CUSTOM_ID and two without.")

(defmacro init-local-denote-journal-tests--with-files (vars &rest body)
  "Run BODY with temp files for the Journal entry and the Notes Inbox.
VARS is (DIR ENTRY INBOX): bind DIR to a temp Journal directory, ENTRY to the file of
the Journal entry for 2026-12-07 in it, and INBOX to a Notes Inbox file with one item.
The Denote root is the parent of DIR.  `denote-journal-directory' points at DIR, and
`org-directory' and `my/append-review-file' at the Notes Inbox."
  (declare (indent 1))
  (let ((root (make-symbol "root")))
    `(let* ((,root (make-temp-file "journal-links" t))
            (,(nth 0 vars) (file-name-as-directory (expand-file-name "journal" ,root)))
            (,(nth 1 vars) (expand-file-name "20261207T090000__journal.org" ,(nth 0 vars)))
            (,(nth 2 vars) (expand-file-name "notes.org" ,root))
            (create-lockfiles nil)
            (make-backup-files nil)
            (org-directory ,root)
            (my/append-review-file "notes.org"))
       (unless (locate-library "denote-journal")
         (error "denote-journal is not installed; run ./test-startup.sh first"))
       (require 'denote-journal)
       (make-directory ,(nth 0 vars))
       (write-region init-local-denote-journal-tests--entry nil ,(nth 1 vars) nil 'quiet)
       (write-region "* Inbox\n** old item\n* Projects\n" nil ,(nth 2 vars) nil 'quiet)
       (unwind-protect
           (let ((denote-directory ,root)
                 (denote-journal-directory ,(nth 0 vars)))
             ,@body)
         (init-local-denote-journal-tests--delete ,root)))))

(defun init-local-denote-journal-tests--delete (root)
  "Kill the buffers that visit a file below ROOT, and delete ROOT."
  (dolist (buffer (buffer-list))
    (when (and (buffer-file-name buffer)
               (file-in-directory-p (buffer-file-name buffer) root))
      (with-current-buffer buffer (set-buffer-modified-p nil))
      (kill-buffer buffer)))
  (delete-directory root t))

(defun init-local-denote-journal-tests--file-text (file)
  "Return the text of FILE as it is on disk."
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(defmacro init-local-denote-journal-tests--at-heading (file regexp &rest body)
  "Run BODY in the buffer of FILE, with point at the line that REGEXP matches."
  (declare (indent 2))
  `(with-current-buffer (find-file-noselect ,file)
     (goto-char (point-min))
     (re-search-forward ,regexp)
     (beginning-of-line)
     ,@body))

(ert-deftest init-local-denote-journal-heading-link-writes-an-h-custom-id ()
  (init-local-denote-journal-tests--with-files (_dir entry _inbox)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (let ((link (my/denote-journal--save-id-and-link))
            (format (concat "\\`\\[\\[denote:20261207T090000::#\\(h:[^]]+\\)\\]"
                            "\\[2026-12-07 09:00 morning\\]\\]\\'"))
            id)
        (should (string-match format link))
        (setq id (match-string 1 link))
        ;; The heading gets the CUSTOM_ID, and the entry is saved.
        (should (equal id (org-entry-get nil "CUSTOM_ID")))
        (should-not (buffer-modified-p))
        (should (string-match-p (regexp-quote (concat ":CUSTOM_ID: " id))
                                (init-local-denote-journal-tests--file-text entry)))
        ;; A second link to the same heading reuses the CUSTOM_ID.
        (let ((text (init-local-denote-journal-tests--file-text entry)))
          (should (equal link (my/denote-journal--save-id-and-link)))
          (should (equal text (init-local-denote-journal-tests--file-text entry))))))))

(ert-deftest init-local-denote-journal-heading-link-reuses-a-custom-id-and-cleans-the-title ()
  (init-local-denote-journal-tests--with-files (_dir entry _inbox)
    (init-local-denote-journal-tests--at-heading entry "^\\* TODO 10:00"
      (let ((text (init-local-denote-journal-tests--file-text entry)))
        (should (equal "[[denote:20261207T090000::#my-id][2026-12-07 10:00 task]]"
                       (my/denote-journal--save-id-and-link)))
        (should (equal text (init-local-denote-journal-tests--file-text entry)))))))

(defun init-local-denote-journal-tests--link-heading (text title &optional date)
  "Run `my/denote-journal-link-heading' in an Org buffer with TEXT, at the line of TITLE.
Choose the heading TITLE of the Journal entry.  Return the buffer text, the titles offered, the
text from the start of the line to point, and whether point is at the end of the line."
  (let (offered)
    (with-temp-buffer
      (insert text)
      (org-mode)
      (goto-char (point-min))
      (re-search-forward title)
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (_prompt collection &rest _)
                   (setq offered (mapcar #'car collection))
                   "09:30 sub")))
        (my/denote-journal-link-heading (or date "2026-12-07")))
      (list (buffer-string) offered
            (buffer-substring-no-properties (line-beginning-position) (point))
            (eolp)))))

(ert-deftest init-local-denote-journal-link-heading-inserts-after-the-current-subtree ()
  (init-local-denote-journal-tests--with-files (_dir entry _inbox)
    (let* ((result (init-local-denote-journal-tests--link-heading
                    "* Top\nbody\n** Child\ntext\n*** Grand\n* Next\n" "^\\*\\* Child"))
           (lines (split-string (car result) "\n")))
      (should (equal '("09:00 morning" "09:30 sub" "10:00 task") (cadr result)))
      ;; Same level as `** Child', after its `*** Grand', before `* Next'.
      (should (equal '("* Top" "body" "** Child" "text" "*** Grand") (seq-take lines 5)))
      (should (string-match-p
               "\\`\\*\\* \\[\\[denote:20261207T090000::#h:[^]]+\\]\\[2026-12-07 09:30 sub\\]\\]\\'"
               (nth 5 lines)))
      (should (equal '("* Next" "") (nthcdr 6 lines)))
      ;; Point is at the end of the new heading.
      (should (equal (nth 5 lines) (nth 2 result)))
      (should (nth 3 result))
      ;; The chosen Journal heading has the CUSTOM_ID that the link names.
      (should (string-match-p "09:30 sub\n:PROPERTIES:\n:CUSTOM_ID: h:"
                              (init-local-denote-journal-tests--file-text entry))))))

(ert-deftest init-local-denote-journal-link-heading-asks-which-entry-when-a-day-has-two ()
  (init-local-denote-journal-tests--with-files (dir _entry _inbox)
    (write-region "* 18:00 evening\n" nil (expand-file-name "20261207T180000__journal.org" dir)
                  nil 'quiet)
    (with-temp-buffer
      (org-mode)
      (insert "* Top\n")
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (prompt &rest _)
                   (if (string-match-p "entry" prompt)
                       "20261207T180000__journal.org"
                     "18:00 evening"))))
        (my/denote-journal-link-heading "2026-12-07"))
      (should (string-match-p
               "denote:20261207T180000::#h:[^]]+\\]\\[2026-12-07 18:00 evening\\]"
               (buffer-string))))))

(ert-deftest init-local-denote-journal-link-heading-works-at-the-end-of-the-buffer ()
  (init-local-denote-journal-tests--with-files (_dir _entry _inbox)
    (should (string-match-p
             "\\`\\* Top\n\\* \\[\\[denote:20261207T090000::#h:"
             (car (init-local-denote-journal-tests--link-heading "* Top" "^\\* Top"))))))

(ert-deftest init-local-denote-journal-link-heading-signals-user-errors-and-makes-no-entry ()
  (init-local-denote-journal-tests--with-files (dir _entry _inbox)
    (let ((files (directory-files dir)))
      ;; No entry for the day.
      (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top" "2026-12-08")
                    :type 'user-error)
      (should (equal files (directory-files dir))))
    ;; An entry without headings.
    (write-region "#+title:\nno heading\n" nil (expand-file-name "20261208T090000__journal.org" dir)
                  nil 'quiet)
    (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top" "2026-12-08")
                  :type 'user-error)
    ;; Point is before the first heading.
    (with-temp-buffer
      (insert "intro\n* Top\n")
      (org-mode)
      (goto-char (point-min))
      (should-error (my/denote-journal-link-heading "2026-12-07") :type 'user-error))
    ;; The buffer is not Org.
    (with-temp-buffer
      (should-error (my/denote-journal-link-heading "2026-12-07") :type 'user-error))))

(ert-deftest init-local-denote-journal-heading-to-inbox-appends-under-the-inbox ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (let ((buffer (current-buffer))
            (window-buffer (window-buffer))
            (point (point)))
        (my/denote-journal-heading-to-inbox)
        ;; Point, buffer, and window stay.
        (should (eq buffer (current-buffer)))
        (should (eq window-buffer (window-buffer)))
        (should (= point (point)))
        (should (looking-at "\\* 09:00 morning"))
        ;; The Notes Inbox file has the level-2 heading at the end of `* Inbox', and is saved.
        (should (string-match
                 (concat "\\`\\* Inbox\n\\*\\* old item\n"
                         "\\*\\* \\[\\[denote:20261207T090000::#\\(h:[^]]+\\)\\]"
                         "\\[2026-12-07 09:00 morning\\]\\]\n\\* Projects\n\\'")
                 (init-local-denote-journal-tests--file-text inbox)))
        (should (equal (match-string 1 (init-local-denote-journal-tests--file-text inbox))
                       (org-entry-get nil "CUSTOM_ID")))
        ;; The link resolves from the Denote root, one level above the journal.
        (should (equal entry (denote-get-path-by-id "20261207T090000")))
        (should-not (buffer-modified-p (get-file-buffer inbox)))))))

(ert-deftest init-local-denote-journal-heading-to-inbox-works-from-the-heading-body ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (init-local-denote-journal-tests--at-heading entry "^body"
      (my/denote-journal-heading-to-inbox)
      ;; Point stays on the same text, although the entry has a new drawer above it.
      (should (looking-at "body"))
      (should (string-match-p "09:00 morning\\]\\]\n\\* Projects"
                              (init-local-denote-journal-tests--file-text inbox))))))

(ert-deftest init-local-denote-journal-heading-to-inbox-signals-user-errors ()
  (init-local-denote-journal-tests--with-files (dir entry inbox)
    ;; An Org file that is not a Journal entry.
    (let ((other (expand-file-name "other.org" dir)))
      (write-region "* a\n" nil other nil 'quiet)
      (with-current-buffer (find-file-noselect other)
        (should-error (my/denote-journal-heading-to-inbox) :type 'user-error)))
    ;; Point is before the first heading.
    (with-current-buffer (find-file-noselect entry)
      (goto-char (point-min))
      (insert "intro\n")
      (set-buffer-modified-p nil)
      (goto-char (point-min))
      (should-error (my/denote-journal-heading-to-inbox) :type 'user-error))
    ;; The Notes Inbox has no `* Inbox' heading: no link, and no CUSTOM_ID in the entry.
    (write-region "* Projects\n" nil inbox nil 'quiet)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (should-error (my/denote-journal-heading-to-inbox) :type 'user-error)
      (should-not (org-entry-get nil "CUSTOM_ID")))
    (should (equal "* Projects\n" (init-local-denote-journal-tests--file-text inbox)))))

(ert-deftest init-local-denote-journal-link-heading-ignores-files-that-are-not-entries ()
  (init-local-denote-journal-tests--with-files (dir _entry _inbox)
    (let ((shopping (expand-file-name "20261208T090000--shopping.org" dir))
          (markdown (expand-file-name "20261208T100000__journal.md" dir)))
      (write-region "* 09:00 milk\n" nil shopping nil 'quiet)
      (write-region "* 10:00 old\n" nil markdown nil 'quiet)
      ;; A note of another kind, and an entry that is not Org, are no entries for the day.
      (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top" "2026-12-08")
                    :type 'user-error)
      (should (equal "* 09:00 milk\n" (init-local-denote-journal-tests--file-text shopping)))
      (should-not (get-file-buffer shopping))
      (should-not (get-file-buffer markdown)))))

(ert-deftest init-local-denote-journal-link-heading-finds-an-entry-in-a-subfolder ()
  (init-local-denote-journal-tests--with-files (dir _entry _inbox)
    (make-directory (expand-file-name "archive" dir))
    (write-region "* 08:00 early\n" nil
                  (expand-file-name "archive/20261209T080000__journal.org" dir) nil 'quiet)
    (with-temp-buffer
      (org-mode)
      (insert "* Top\n")
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "08:00 early")))
        (my/denote-journal-link-heading "2026-12-09"))
      (should (string-match-p
               "denote:20261209T080000::#h:[^]]+\\]\\[2026-12-09 08:00 early\\]"
               (buffer-string))))))

(ert-deftest init-local-denote-journal-link-heading-does-not-save-unsaved-edits ()
  (init-local-denote-journal-tests--with-files (_dir entry _inbox)
    (let ((disk (init-local-denote-journal-tests--file-text entry)))
      (with-current-buffer (find-file-noselect entry)
        (goto-char (point-max))
        (insert "draft\n")
        (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top")
                      :type 'user-error)
        (should (buffer-modified-p)))
      (should (equal disk (init-local-denote-journal-tests--file-text entry))))))

(ert-deftest init-local-denote-journal-link-heading-works-in-a-narrowed-buffer ()
  (init-local-denote-journal-tests--with-files (_dir _entry _inbox)
    ;; The region ends inside `body'.  It holds the heading, or it hides the heading.
    (dolist (region '((1 . 12) (10 . 12)))
      (with-temp-buffer
        (insert "* Parent\nbody\n** Child\n* Next\n")
        (org-mode)
        (narrow-to-region (car region) (cdr region))
        (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "09:30 sub")))
          (my/denote-journal-link-heading "2026-12-07"))
        ;; The restriction is back, and the link went after `** Child'.
        (should (equal region (cons (point-min) (point-max))))
        (widen)
        (should (string-match-p
                 (concat "\\`\\* Parent\nbody\n\\*\\* Child\n\\* \\[\\[denote:20261207T090000::#h:"
                         "[^]]+\\]\\[2026-12-07 09:30 sub\\]\\]\n\\* Next\n\\'")
                 (buffer-string)))))))

(ert-deftest init-local-denote-journal-heading-to-inbox-does-not-save-unsaved-edits ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (let ((entry-disk (init-local-denote-journal-tests--file-text entry))
          (inbox-disk (init-local-denote-journal-tests--file-text inbox))
          (notes (find-file-noselect inbox)))
      ;; An ID that only the buffer of the entry has.
      (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
        (org-entry-put nil "CUSTOM_ID" "h:only-in-the-buffer")
        (should-error (my/denote-journal-heading-to-inbox) :type 'user-error)
        (should (buffer-modified-p))
        (revert-buffer t t))
      ;; A draft in the Notes Inbox buffer.
      (with-current-buffer notes
        (goto-char (point-max))
        (insert "* Draft\n"))
      (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
        (should-error (my/denote-journal-heading-to-inbox) :type 'user-error)
        (should-not (buffer-modified-p)))
      (should (buffer-modified-p notes))
      (should (equal entry-disk (init-local-denote-journal-tests--file-text entry)))
      (should (equal inbox-disk (init-local-denote-journal-tests--file-text inbox))))))

(ert-deftest init-local-denote-journal-heading-to-inbox-finds-the-end-after-saving-the-entry ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (let ((notes (find-file-noselect inbox)))
      (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
        ;; A hook of the entry adds a heading above `* Inbox' while the entry is saved.
        (add-hook 'after-save-hook
                  (lambda ()
                    (with-current-buffer notes
                      (save-excursion (goto-char (point-min)) (insert "* Hook heading\n"))))
                  nil t)
        (my/denote-journal-heading-to-inbox))
      (should (string-match-p
               (concat "\\`\\* Hook heading\n\\* Inbox\n\\*\\* old item\n"
                       "\\*\\* \\[\\[denote:20261207T090000::#h:[^]]+\\]"
                       "\\[2026-12-07 09:00 morning\\]\\]\n\\* Projects\n\\'")
               (init-local-denote-journal-tests--file-text inbox))))))

(ert-deftest init-local-denote-journal-heading-to-inbox-matches-the-inbox-name-with-case ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (write-region "* INBOX\n* Else\n* Inbox\n** old\n" nil inbox nil 'quiet)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (my/denote-journal-heading-to-inbox))
    (should (string-match-p "\\`\\* INBOX\n\\* Else\n\\* Inbox\n\\*\\* old\n\\*\\* \\[\\[denote:"
                            (init-local-denote-journal-tests--file-text inbox))))
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (write-region "* inbox\n" nil inbox nil 'quiet)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (should-error (my/denote-journal-heading-to-inbox) :type 'user-error))
    (should (equal "* inbox\n" (init-local-denote-journal-tests--file-text inbox)))))

(ert-deftest init-local-denote-journal-heading-to-inbox-uses-the-append-review-file ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (let ((other (expand-file-name "other.org" org-directory))
          (my/append-review-file "other.org"))
      (write-region "* Inbox\n" nil other nil 'quiet)
      (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
        (my/denote-journal-heading-to-inbox))
      (should (string-match-p "\\`\\* Inbox\n\\*\\* \\[\\[denote:"
                              (init-local-denote-journal-tests--file-text other)))
      (should (equal "* Inbox\n** old item\n* Projects\n"
                     (init-local-denote-journal-tests--file-text inbox))))))

(ert-deftest init-local-denote-journal-link-heading-ignores-a-date-in-a-title ()
  (init-local-denote-journal-tests--with-files (dir _entry _inbox)
    (let ((copy (expand-file-name "20261210T100000--copy-of-20261208T090000__journal.org" dir)))
      (write-region "* 10:00 copy\n" nil copy nil 'quiet)
      ;; The identifier of the file is December 10, whatever its title says.
      (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top" "2026-12-08")
                    :type 'user-error)
      (should (equal "* 10:00 copy\n" (init-local-denote-journal-tests--file-text copy)))
      (should-not (get-file-buffer copy)))))

(ert-deftest init-local-denote-journal-link-heading-looks-for-the-day-not-the-interval ()
  (init-local-denote-journal-tests--with-files (_dir _entry _inbox)
    (let ((denote-journal-interval 'monthly)
          (get-entry (symbol-function 'denote-journal--get-entry))
          interval)
      (cl-letf (((symbol-function 'denote-journal--get-entry)
                 (lambda (date interval-arg)
                   (setq interval interval-arg)
                   (funcall get-entry date interval-arg))))
        ;; Only a December 7 entry exists: it is no entry for December 8.
        (should-error (init-local-denote-journal-tests--link-heading "* Top\n" "Top" "2026-12-08")
                      :type 'user-error)
        (should (string-match-p "denote:20261207T090000::#h:"
                                (car (init-local-denote-journal-tests--link-heading
                                      "* Top\n" "Top" "2026-12-07")))))
      (should (eq 'daily interval)))))

(ert-deftest init-local-denote-journal-heading-to-inbox-ignores-a-nested-inbox ()
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    (write-region "* Projects\n** Inbox\n** Tasks\n* Inbox :tag:\n** Good\n* Last\n"
                  nil inbox nil 'quiet)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (my/denote-journal-heading-to-inbox))
    ;; The link goes to the end of the level-1 `* Inbox' (it has a tag), not into Projects.
    (should (string-match-p
             (concat "\\`\\* Projects\n\\*\\* Inbox\n\\*\\* Tasks\n\\* Inbox :tag:\n\\*\\* Good\n"
                     "\\*\\* \\[\\[denote:20261207T090000::#h:[^]]+\\]"
                     "\\[2026-12-07 09:00 morning\\]\\]\n\\* Last\n\\'")
             (init-local-denote-journal-tests--file-text inbox))))
  (init-local-denote-journal-tests--with-files (_dir entry inbox)
    ;; A nested `Inbox' alone is no Notes Inbox.
    (write-region "* Projects\n** Inbox\n" nil inbox nil 'quiet)
    (init-local-denote-journal-tests--at-heading entry "^\\* 09:00"
      (should-error (my/denote-journal-heading-to-inbox) :type 'user-error)
      (should-not (org-entry-get nil "CUSTOM_ID")))
    (should (equal "* Projects\n** Inbox\n" (init-local-denote-journal-tests--file-text inbox)))))

;;; The commands, with the journal below the Denote root

(defmacro init-local-denote-journal-tests--with-root (var &rest body)
  "Run BODY with a temp Denote root, bound to VAR, and the journal in its journal/."
  (declare (indent 1))
  `(progn
     (unless (locate-library "denote-journal")
       (error "denote-journal is not installed; run ./test-startup.sh first"))
     (require 'denote-journal)
     (let* ((,var (file-name-as-directory (make-temp-file "denote-root" t)))
            (denote-directory ,var)
            (denote-journal-directory (expand-file-name "journal/" ,var))
            (org-directory ,var)
            (create-lockfiles nil)
            (make-backup-files nil))
       (unwind-protect
           (save-window-excursion ,@body)
         (init-local-denote-journal-tests--delete ,var)))))

(ert-deftest init-local-denote-journal-commands-work-below-the-denote-root ()
  (init-local-denote-journal-tests--with-root root
    (require 'org-capture)
    ;; C-c j n makes today's entry in journal/ and adds a heading.
    (my/denote-journal-new-line)
    (let ((entry buffer-file-name))
      (should (equal denote-journal-directory (file-name-directory entry)))
      (should (string-suffix-p "__journal.org" entry))
      (insert "typed")
      (save-buffer)
      ;; C-c j o opens the same entry.
      (denote-journal-new-or-existing-entry)
      (should (equal entry buffer-file-name))
      ;; C-c j c captures into it.
      (my/denote-journal-capture)
      (insert "captured")
      (org-capture-finalize)
      (should (string-match-p "typed\n+\\* [0-9:]+ captured"
                              (init-local-denote-journal-tests--file-text entry)))
      ;; C-c d n makes an Org note in the root.
      (denote "topic" nil)
      (save-buffer)
      (let ((note buffer-file-name)
            (id (denote-retrieve-filename-identifier entry))
            (denote-rename-confirmations nil))
        (should (equal root (file-name-directory note)))
        (should (string-suffix-p "--topic.org" note))
        ;; C-c j l links the note to the entry, and the link resolves.
        (goto-char (point-max))
        (denote-journal-link-or-create-entry)
        (should (string-search (concat "[[denote:" id "]") (buffer-string)))
        (should (equal entry (denote-get-path-by-id id)))
        (save-buffer)
        ;; C-c d r renames the note, and it stays in the root.
        (denote-rename-file note "renamed" nil "" 'keep-current 'keep-current)
        (should-not (file-exists-p note))
        (should (= 1 (length (directory-files root nil "--renamed\\.org\\'"))))))
    (should (= 1 (length (directory-files denote-journal-directory nil "\\.org\\'"))))))

(ert-deftest init-local-denote-journal-journelly-sync-writes-below-the-denote-root ()
  (init-local-denote-journal-tests--with-root root
    (unless (locate-library "journelly-denote")
      (error "journelly-denote is not installed; run ./test-startup.sh first"))
    (require 'journelly-denote)
    (let ((journelly-denote-source-file (expand-file-name "Journelly.org" root)))
      (write-region (format-time-string "* [%Y-%m-%d %a %H:%M] @ -\nfrom the phone\n") nil
                    journelly-denote-source-file nil 'quiet)
      ;; C-c j s
      (journelly-denote-sync)
      (let ((entries (directory-files denote-journal-directory t "__journal\\.org\\'")))
        (should (= 1 (length entries)))
        (should (string-search "from the phone"
                               (init-local-denote-journal-tests--file-text (car entries))))))))

(ert-deftest init-local-denote-journal-convert-line-links-adds-the-page-title ()
  (unless (locate-library "journelly-denote")
    (error "journelly-denote is not installed; run ./test-startup.sh first"))
  (require 'journelly-denote)
  (cl-letf (((symbol-function 'journelly-denote--fetch-web-link-title)
             (lambda (url) (if (string-suffix-p "ok" url) '("Title") '(nil . "HTTP 404")))))
    ;; Only the current line changes.
    (with-temp-buffer
      (insert "* 21:16 https://example.com/ok\nhttps://example.com/ok")
      (goto-char (point-min))
      (my/journelly-convert-line-links)
      (should (equal "* 21:16 [[https://example.com/ok][Title]]\nhttps://example.com/ok"
                     (buffer-string))))
    (with-temp-buffer
      (insert "* 21:16 https://example.com/bad")
      (should-error (my/journelly-convert-line-links) :type 'user-error)
      (should (equal "* 21:16 https://example.com/bad" (buffer-string))))))

(provide 'init-local-denote-journal-tests)
;;; init-local-denote-journal-tests.el ends here
