;;; init-local-rexel.el --- Rex multiplexer sessions in Ghostel -*- lexical-binding: t -*-
;;; Commentary:
;; Rexel (a Git pin, see init-local-package-list.el) is a client of the Rex terminal
;; multiplexer.  Each terminal of a Rex session is a Ghostel buffer, and the shells keep
;; running on the Rex server when Emacs goes away.
;;
;; Rexel finds `rex' on the PATH, or on macOS inside Rex.app, which does not put it on
;; the PATH.  With neither, the module does nothing and warns.  Rexel loads on first use.
;;; Code:

(defvar rexel-prefix-map)
(defvar project-prefix-map)
(defvar project-switch-commands)
(declare-function my/hel-leader-bind "init-local-hel")
(declare-function rexel "rexel")
(declare-function rexel-attach "rexel")
(declare-function rexel-project "rexel-project")
(declare-function consult-rexel "consult-rexel")
(declare-function consult-rexel-project "consult-rexel")
(declare-function consult-rexel-tab "consult-rexel")
(declare-function consult-rexel-mode "consult-rexel")

(defconst my/rexel-app-program
  "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  "The copy of `rex' inside Rex.app on macOS.")

(defun my/rexel-setup ()
  "Set Rexel up when the rex program exists.  Never signals."
  (if (not (or (executable-find "rex") (file-executable-p my/rexel-app-program)))
      (display-warning 'init-local-rexel
                       "The rex program is not on the PATH and Rex.app is missing; Rexel is off")
    ;; Rexel needs websocket, which the Git pin does not install.
    (use-package websocket :defer t)
    ;; The pin has no autoload file.
    (dolist (command '(rexel rexel-attach rexel-new-session rexel-start-server))
      (autoload command "rexel" nil t))
    (autoload 'rexel-project "rexel-project" nil t)
    (my/hel-leader-bind
     "C-c g r" #'rexel
     "C-c g a" #'rexel-attach
     "C-c g R" #'rexel-project)
    (my/rexel-consult-setup)))

;;;; consult-rexel

(defun my/rexel-consult-setup ()
  "Set up consult-rexel from the extensions folder of the Rexel clone.
It needs consult, which only this module uses: the rest of the config uses Fido."
  (when-let* ((lib (locate-library "rexel"))
              (dir (expand-file-name "../extensions/consult-rexel" (file-name-directory lib)))
              ((file-directory-p dir)))
    (use-package consult :defer t)
    (add-to-list 'load-path dir)
    (dolist (command '(consult-rexel consult-rexel-project consult-rexel-tab))
      (autoload command "consult-rexel" nil t))
    (autoload 'consult-rexel-mode "consult-rexel" nil t)
    (global-set-key (kbd "C-x m") #'consult-rexel)
    ;; The mode wires the rexel prompts to consult; it waits for Rexel, not startup.
    (with-eval-after-load 'rexel
      (consult-rexel-mode 1)
      (define-key rexel-prefix-map "r" #'consult-rexel)
      (define-key rexel-prefix-map "t" #'consult-rexel-tab))
    ;; `C-x p r' was `project-query-replace-regexp'.
    (with-eval-after-load 'project
      (define-key project-prefix-map "r" #'consult-rexel-project)
      (add-to-list 'project-switch-commands '(consult-rexel-project "Rexel") t))))

(provide 'init-local-rexel)
;;; init-local-rexel.el ends here
