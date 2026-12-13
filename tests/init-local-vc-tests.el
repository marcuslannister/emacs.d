;;; init-local-vc-tests.el --- Tests for init-local-vc -*- lexical-binding: t -*-
;;; Commentary:
;; Run: emacs -Q --batch -l tests/init-local-vc-tests.el -f ert-run-tests-batch-and-exit
;;; Code:

(require 'ert)
(require 'use-package)

(defvar my--ediff-saved-wconf)
(defvar ediff-buffer-A)
(defvar ediff-buffer-B)
(defvar ediff-buffer-C)

;; Load the module with deferral, so the `use-package' form does not load `vc-dir'.
(let ((use-package-always-defer t)
      (use-package-always-ensure nil))
  (load (expand-file-name "../user-lisp/init-local-vc.el"
                          (file-name-directory (or load-file-name buffer-file-name)))
        nil t))

(ert-deftest init-local-vc-ediff-saves-the-layout-from-before-the-call ()
  (save-window-excursion
    (delete-other-windows)
    (let ((before (current-window-configuration))
          (my--ediff-saved-wconf nil))
      ;; Like `vc-version-ediff': change the layout, then let the Base hook save it.
      (should (eq 'result
                  (my/vc-ediff-keep-layout
                   (lambda ()
                     (split-window)
                     (setq my--ediff-saved-wconf (current-window-configuration))
                     'result))))
      (should (compare-window-configurations before my--ediff-saved-wconf)))))

(ert-deftest init-local-vc-ediff-saves-nothing-when-the-call-fails ()
  (let ((my--ediff-saved-wconf nil))
    (should-error (my/vc-ediff-keep-layout (lambda () (error "More than one file"))))
    (should-not my--ediff-saved-wconf)))

(ert-deftest init-local-vc-ediff-quit-kills-only-unmodified-revision-copies ()
  (let ((rev (generate-new-buffer "f.el.~fc236a0~"))
        (file (generate-new-buffer "f.el"))
        (edited (generate-new-buffer "g.el.~abc~")))
    (with-current-buffer edited (insert "x"))
    (unwind-protect
        (with-temp-buffer
          (setq-local ediff-buffer-A rev ediff-buffer-B file ediff-buffer-C edited)
          (my/ediff-kill-revision-buffers)
          (should-not (buffer-live-p rev))
          (should (buffer-live-p file))
          (should (buffer-live-p edited)))
      (mapc #'kill-buffer (list rev file edited)))))

(ert-deftest init-local-vc-ediff-wraps-lines-only-during-the-session ()
  (require 'ediff)
  (let ((plain (generate-new-buffer "plain"))
        (wrapped (generate-new-buffer "wrapped"))
        (ediff-window-setup-function #'ediff-setup-windows-plain))
    (with-current-buffer plain (insert "one\n") (setq truncate-lines t))
    (with-current-buffer wrapped (insert "two\n") (visual-line-mode 1))
    (unwind-protect
        (save-window-excursion
          (ediff-buffers plain wrapped)
          (dolist (buf (list plain wrapped))
            (should (buffer-local-value 'visual-line-mode buf))
            (should-not (buffer-local-value 'truncate-lines buf)))
          (with-current-buffer (car (buffer-local-value 'ediff-this-buffer-ediff-sessions plain))
            (ediff-really-quit nil))
          (should-not (buffer-local-value 'visual-line-mode plain))
          (should (buffer-local-value 'truncate-lines plain))
          (should (buffer-local-value 'visual-line-mode wrapped)))
      (mapc #'kill-buffer (list plain wrapped)))))

(ert-deftest init-local-vc-dir-binds-m-equals-to-vc-ediff ()
  (require 'vc-dir)
  (should (eq 'vc-ediff (lookup-key vc-dir-mode-map (kbd "M-="))))
  (should (eq 'vc-diff (lookup-key vc-dir-mode-map (kbd "="))))
  (should (advice-member-p #'my/vc-ediff-keep-layout 'vc-version-ediff)))

(provide 'init-local-vc-tests)
;;; init-local-vc-tests.el ends here
