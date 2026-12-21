;;; init-local-time-zone.el --- Emacs runs in GMT+8 -*- lexical-binding: t -*-
;;; Commentary:
;; The system clock can be on US time, but the agenda, the calendar, Org
;; timestamps, and the Denote journal use GMT+8.  `set-time-zone-rule' changes
;; only this Emacs: `process-environment' keeps the system TZ, so git and shell
;; commands still see the system time zone.
;;; Code:

(defconst my/time-zone 28800
  "Time zone of this Emacs, in seconds east of UTC (GMT+8).")

(let ((tz (getenv "TZ")))
  (set-time-zone-rule my/time-zone)
  ;; On Windows, restore the inherited TZ without resetting the Emacs clock.
  (unless (equal tz (getenv "TZ"))
    (setq process-environment (setenv-internal process-environment "TZ" tz t))))

(provide 'init-local-time-zone)
;;; init-local-time-zone.el ends here
