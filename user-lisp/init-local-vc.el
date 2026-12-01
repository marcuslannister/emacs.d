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
;;
;; On quit, Ediff asks about each unmodified buffer A and B ("Kill buffer A?").  With
;; `ediff-keep-variants' t it keeps them and does not ask, so your own files and buffers
;; stay open.  `my/ediff-kill-revision-buffers' still kills the unmodified `FILE.~REV~'
;; copies that `vc-ediff' makes, so they do not collect in the buffer list.
;;; Code:

;; Defined in the `ediff' form of init-tools.el (a Base file).
(defvar my--ediff-saved-wconf)
;; Buffer-local in the Ediff control buffer (ediff-init.el).
(defvar ediff-buffer-A)
(defvar ediff-buffer-B)
(defvar ediff-buffer-C)

(defun my/vc-ediff-keep-layout (fn &rest args)
  "Call FN with ARGS, then make Ediff restore the layout from before the call.
When FN signals an error, nothing is saved, so no stale layout stays."
  (let ((wconf (current-window-configuration)))
    (prog1 (apply fn args)
      (setq my--ediff-saved-wconf wconf))))

(defun my/ediff-kill-revision-buffers ()
  "Kill the unmodified revision copies (`FILE.~REV~') of this Ediff session."
  (dolist (buf (list ediff-buffer-A ediff-buffer-B ediff-buffer-C))
    (when (and (buffer-live-p buf)
               (not (buffer-modified-p buf))
               (string-match-p "\\.~[^~]+~\\'" (buffer-name buf)))
      (kill-buffer buf))))

(use-package ediff
  :ensure nil
  :custom (ediff-keep-variants t)
  :hook (ediff-cleanup . my/ediff-kill-revision-buffers))

(use-package vc-dir
  :ensure nil
  :bind (:map vc-dir-mode-map ("M-=" . vc-ediff))
  :config (advice-add 'vc-version-ediff :around #'my/vc-ediff-keep-layout))

(provide 'init-local-vc)
;;; init-local-vc.el ends here
