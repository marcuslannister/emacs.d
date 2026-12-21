;;; windows-ert.el --- Run ERT stubs without a native compiler -*- lexical-binding: t; -*-

;; `emacs -Q' skips early-init.el.  Apply its Windows byte-code policy so
;; primitive stubs work without a native compiler or native callers.
(when (eq system-type 'windows-nt)
  (load (expand-file-name "../../user-lisp/init-local-windows-native-comp.el"
                          (file-name-directory load-file-name))
        nil t))

;;; windows-ert.el ends here
