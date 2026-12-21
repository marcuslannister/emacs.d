;;; init-local-spell.el --- Keep Flyspell off without Aspell -*- lexical-binding: t -*-

;; The Base's Ispell arguments are specific to Aspell.
(unless (executable-find "aspell")
  (dolist (hook '(org-mode-hook markdown-ts-mode-hook git-commit-setup-hook))
    (remove-hook hook #'flyspell-mode))
  (display-warning 'init-local-spell "Aspell is not on PATH; automatic Flyspell is off"))

(provide 'init-local-spell)
;;; init-local-spell.el ends here
