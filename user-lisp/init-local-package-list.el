;;; init-local-package-list.el --- Git packages that async-installer installs  -*- lexical-binding: t; -*-
;;; Commentary:
;; Each entry names a tag, and the tag is the pin.  `async-installer-reload'
;; loads this file, so a bump takes effect without a restart.  Move a tag on
;; purpose, and test the package when you do.
;;; Code:

;; Bumping anvil: edit the `:tag' below, then
;;   1. M-x my/update-all-packages  -- reads the new tag, fetches and checks
;;      it out, rewrites the .gitcommit cache, native-compiles, and refreshes
;;      the Anvil bridge script (the per-machine MCP stdio bridge) when Anvil
;;      is loaded
;;   2. restart Emacs and reconnect the MCP client
;; Do not `git checkout' var/external-packages/anvil.el by hand: it desyncs the
;; async-installer .gitcommit cache and skips the native-compile.
(async-installer-git-add "https://github.com/zawatton/anvil.el.git"
                         :tag "v1.4.1"
                         :main "anvil.el")

;; Hel: Helix-style modal editing.  v0.13.0 now contains the fixes this was
;; pinned to a commit for (multiple-cursors keys lost on a major-mode change,
;; three scroll fixes, a search variable used out of scope, a duplicated
;; advice), so it moved from `:commit' to the tag.
;; Dependencies stay managed by package.el.
(async-installer-git-add "https://github.com/anuvyklack/hel.git"
                         :tag "v0.13.0"
                         :main "hel.el")

;; Native leader translation for Hel, pinned to the reviewed tag below.  The
;; two commits between v2.1 and the former commit pin are documentation only,
;; so the tag is functionally the same code.
(async-installer-git-add "https://github.com/anuvyklack/hel-leader.git"
                         :tag "v2.1"
                         :main "hel-leader.el")

;; GTD process layer.  Pinned to a tag: `org-gtd-refile-prompt-for-types' is
;; obsolete from 4.1.0, and on master the type registry migration silently skips
;; `project-heading' and `project-task', so projects would auto-file into
;; org-gtd-tasks.org instead of prompting for a topic file.  4.6.1 is the newest
;; release; move the tag deliberately, and re-test the refile prompt when you do.
;; Dependencies (org-edna from GNU ELPA, transient) stay with package.el.
(async-installer-git-add "https://github.com/Trevoke/org-gtd.el.git"
                         :tag "4.6.1"
                         :main "org-gtd.el")

;; Herdr: control the Herdr agent multiplexer from Emacs.  The repository has no
;; tags, so the pin is the commit of 2026-10-11 ("Keep polling through a server
;; outage ...").  It requires ghostel when it loads.  Move the commit deliberately,
;; and re-check `my/herdr-send-raw' in init-local-emacs-herdr.el, which uses private
;; helpers of the package.
(async-installer-git-add "https://github.com/baongoc124/emacs-herdr.git"
                         :commit "e2ea72948207dda981b41f57f6e7a438393e0c7d"
                         :main "herdr.el")

;; Rexel: Rex multiplexer client on Ghostel.  Its Lisp is in lisp/.  Dependencies
;; (ghostel, websocket) come from package.el; see init-local-rexel.el.
(async-installer-git-add "https://github.com/dakra/rexel.git"
                         :tag "v0.7.0"
                         :subdir "lisp"
                         :main "rexel.el")

;; Incremental read-only sync from iCloud Journelly.org into Denote Journal.
;; Pinned to a tag; dependencies (`denote', `denote-journal') come from package.el.
(async-installer-git-add "https://github.com/marcuslannister/journelly-denote.git"
                         :tag "v0.3.0"
                         :main "journelly-denote.el")

(provide 'init-local-package-list)
;;; init-local-package-list.el ends here
