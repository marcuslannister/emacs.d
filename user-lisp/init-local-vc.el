;;; init-local-vc.el --- Ediff from vc-dir, with the window layout kept -*- lexical-binding: t -*-
;;; Commentary:
;; `M-=' in a `vc-dir' buffer runs `vc-ediff' on the marked files or the file at
;; point, as in the Earlier configuration.  `=' stays on `vc-diff', and `E' stays
;; the `vc-dir' prefix map.
;;
;; `vc-version-ediff' visits the file with `find-file' before Ediff runs
;; `ediff-before-setup-hook'.  The Base saves the window layout in that hook, so it
;; saves the layout after the visit, and quitting Ediff does not return to
;; `vc-dir'.  The advice below saves the layout before the visit.
;;; Code:

;; Defined in the `ediff' form of init-tools.el (a Base file).
(defvar my--ediff-saved-wconf)

(defun my/vc-ediff-keep-layout (fn &rest args)
  "Call FN with ARGS, then make Ediff restore the layout from before the call.
When FN signals an error, nothing is saved, so no stale layout stays."
  (let ((wconf (current-window-configuration)))
    (prog1 (apply fn args)
      (setq my--ediff-saved-wconf wconf))))

(use-package vc-dir
  :ensure nil
  :bind (:map vc-dir-mode-map ("M-=" . vc-ediff))
  :config (advice-add 'vc-version-ediff :around #'my/vc-ediff-keep-layout))

(provide 'init-local-vc)
;;; init-local-vc.el ends here
