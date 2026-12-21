;;; init-local-time-zone-tests.el --- GMT+8 time zone tests -*- lexical-binding: t; -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-time-zone-tests.el -f ert-run-tests-batch-and-exit
;;; Code:

(require 'cl-lib)
(require 'ert)
(load (expand-file-name "support/windows-ert.el" (file-name-directory load-file-name)) nil t)

(defconst init-local-time-zone-tests--file
  (expand-file-name "../user-lisp/init-local-time-zone.el"
                    (file-name-directory load-file-name)))

(setenv "TZ" "UTC0")
(load init-local-time-zone-tests--file nil t)

(ert-deftest init-local-time-zone-emacs-runs-in-gmt-8 ()
  (should (equal "+0800" (format-time-string "%z"))))

(ert-deftest init-local-time-zone-subprocesses-keep-the-system-zone ()
  (with-temp-buffer
    (should (eq 0 (call-process (expand-file-name invocation-name invocation-directory)
                               nil '(t nil) nil "-Q" "--batch"
                               "--eval" "(princ (getenv \"TZ\"))")))
    (should (equal "UTC0" (buffer-string)))))

(ert-deftest init-local-time-zone-restores-tz-without-resetting-the-clock ()
  (let ((process-environment (copy-sequence process-environment))
        (set-rule (symbol-function 'set-time-zone-rule)))
    (unwind-protect
        (cl-letf (((symbol-function 'set-time-zone-rule)
                   (lambda (rule)
                     (funcall set-rule rule)
                     ;; Force the Windows side effect even when TZ is already set.
                     (when (integerp rule)
                       (setq process-environment
                             (setenv-internal process-environment "TZ" "ZZZ-8" t))))))
          (load init-local-time-zone-tests--file nil t)
          (should (equal "UTC0" (getenv "TZ")))
          (should (equal "+0800" (format-time-string "%z"))))
      (set-time-zone-rule 28800))))

(provide 'init-local-time-zone-tests)
;;; init-local-time-zone-tests.el ends here
