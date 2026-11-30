;;; init-local-time-zone-tests.el --- GMT+8 time zone tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-time-zone-tests.el -f ert-run-tests-batch-and-exit
;;; Code:

(require 'ert)

(defvar init-local-time-zone-tests--system-tz (getenv "TZ")
  "The TZ of the environment before the module loads.")

(load (expand-file-name "../user-lisp/init-local-time-zone.el"
                        (file-name-directory (or load-file-name buffer-file-name)))
      nil t)

(ert-deftest init-local-time-zone-emacs-runs-in-gmt-8 ()
  (should (equal "+0800" (format-time-string "%z"))))

(ert-deftest init-local-time-zone-subprocesses-keep-the-system-zone ()
  (should (equal init-local-time-zone-tests--system-tz (getenv "TZ"))))

(provide 'init-local-time-zone-tests)
;;; init-local-time-zone-tests.el ends here
