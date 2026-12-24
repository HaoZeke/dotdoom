;;; rg-ui.el --- Daemon-safe font and UI helpers -*- lexical-binding: t; -*-

(require 'cl-lib)

(defvar doom-font)
(defvar doom-big-font)
(defvar doom-variable-pitch-font)
(defvar doom-unicode-font)
(defvar doom-modeline-height)

(declare-function doom-init-fonts-h "doom-ui")

(defgroup rg-ui nil
  "Daemon-safe typography and UI sizing for dotdoom."
  :group 'faces)

(defcustom rg/ui-default-resolution-factor 1.11
  "Fallback resolution scale when no graphical display is active."
  :type 'number)

(defcustom rg/ui-base-font-size 27.0
  "Base font size in pixels at 1080p before resolution scaling."
  :type 'number)

(defcustom rg/ui-monospace-fonts
  '("Intel One Mono"
    "JetBrains Mono"
    "AtkinsonHyperlegibleMono Nerd Font"
    "Cascadia Code PL"
    "Attribute Mono"
    "OperatorMono Nerd Font"
    "Fira Mono"
    "Droid Sans Mono"
    "Droid Sans Fallback")
  "Monospace font families in priority order; the first installed match wins."
  :type '(repeat string))

(defcustom rg/ui-variable-pitch-fonts
  '("Atkinson Hyperlegible Next"
    "Atkinson Hyperlegible")
  "Variable-pitch font families in priority order for prose and Org buffers."
  :type '(repeat string))

(defcustom rg/ui-unicode-fonts
  '("Symbola")
  "Fallback Unicode font families in priority order."
  :type '(repeat string))

(defcustom rg/ui-font-setup-verbose nil
  "When non-nil, log missing font candidates during font selection."
  :type 'boolean)

(defvar rg/ui--daemon-fonts-applied nil
  "Non-nil once graphical font setup has run for a daemon session.")

(defun rg/ui-font-weight-for-family (family)
  "Return the preferred font weight symbol for FAMILY."
  (if (equal family "Droid Sans Mono")
      'medium
    'normal))

(defun rg/ui-resolution-factor (&optional frame)
  "Return the resolution scale factor for FRAME or the fallback default."
  (if (display-graphic-p frame)
      (let ((height (display-pixel-height frame)))
        (if (and (numberp height) (> height 0))
            (/ (float height) 1080.0)
          rg/ui-default-resolution-factor))
    rg/ui-default-resolution-factor))

(defun rg/ui-scaled-size (base factor)
  "Return BASE scaled by FACTOR and rounded to an integer pixel size."
  (max 8 (round (* base factor))))

(defun rg/ui-first-available-font (candidates &optional frame)
  "Return the first font family in CANDIDATES available on FRAME, or nil."
  (cl-loop for family in candidates
           when (find-font (font-spec :family family) frame)
           return family
           do (when rg/ui-font-setup-verbose
                (message "Font '%s' does not exist!" family))))

(defun rg/ui-setup-font-sets (&optional frame)
  "Ensure Unicode fallback fontsets are configured on FRAME."
  (when (and (boundp 'doom-unicode-font)
             doom-unicode-font
             (fboundp 'set-fontset-font)
             (display-graphic-p frame))
    (set-fontset-font t 'unicode doom-unicode-font frame 'append)))

(defun rg/ui-apply-fonts (&optional frame)
  "Configure Doom font specs and modeline height for graphical FRAME.
Returns a plist describing the selected font families and scale, or nil when
FRAME is not graphical."
  (when (display-graphic-p frame)
    (let* ((factor (rg/ui-resolution-factor frame))
           (mono (rg/ui-first-available-font rg/ui-monospace-fonts frame))
           (variable (or (rg/ui-first-available-font rg/ui-variable-pitch-fonts frame)
                         mono))
           (unicode (rg/ui-first-available-font rg/ui-unicode-fonts frame)))
      (unless mono
        (warn "No suitable monospace font found. Using system defaults."))
      (when mono
        (let ((weight (rg/ui-font-weight-for-family mono)))
          (setq doom-font
                (font-spec :family mono
                           :weight weight
                           :size (rg/ui-scaled-size rg/ui-base-font-size factor))
                doom-big-font
                (font-spec :family mono
                           :weight weight
                           :size (rg/ui-scaled-size (+ rg/ui-base-font-size 4) factor)))))
      (when variable
        (setq doom-variable-pitch-font
              (font-spec :family variable
                         :weight (rg/ui-font-weight-for-family variable)
                         :size (rg/ui-scaled-size (- rg/ui-base-font-size 1) factor))))
      (when unicode
        (setq doom-unicode-font
              (font-spec :family unicode
                         :size (rg/ui-scaled-size (- rg/ui-base-font-size 2) factor))))
      (setq doom-modeline-height (rg/ui-scaled-size 36 factor))
      (rg/ui-setup-font-sets frame)
      (list :mono mono :variable variable :unicode unicode :factor factor))))

(defun rg/ui--apply-on-first-graphical-frame (frame)
  "Apply font specs on the first graphical FRAME in a daemon session."
  (when (and (not rg/ui--daemon-fonts-applied)
             (display-graphic-p frame))
    (setq rg/ui--daemon-fonts-applied t)
    (with-selected-frame frame
      (rg/ui-apply-fonts frame)
      (when (fboundp 'doom-init-fonts-h)
        (doom-init-fonts-h)))
    (remove-hook 'after-make-frame-functions #'rg/ui--apply-on-first-graphical-frame)))

(defun rg/ui-install-font-hooks ()
  "Install immediate or daemon-deferred font configuration hooks."
  (add-hook 'after-setting-font-hook #'rg/ui-setup-font-sets)
  (cond
   ((display-graphic-p)
    (rg/ui-apply-fonts))
   ((daemonp)
    (setq rg/ui--daemon-fonts-applied nil)
    (add-hook 'after-make-frame-functions #'rg/ui--apply-on-first-graphical-frame))))

(provide 'rg-ui)
;;; rg-ui.el ends here
