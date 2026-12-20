(uiop:define-package #:ooparts/parsing
  (:use #:cl)
  (:import-from #:ooparts/prolog #:phrase)
  (:import-from #:ooparts/utf8 #:as-string #:scalar-p)
  (:import-from #:ooparts/regexp #:compile-regexp-string #:match-regexp)
  (:export #:parse-tokens #:as-string #:*text* #:*pos* #:look #:take #:eat #:need #:fail #:scan
           #:spaces #:blankp #:fits #:pattern #:quoted #:decimal #:nested))
(in-package #:ooparts/parsing)

(defvar *text*)
(defvar *pos*)
(defvar *depth* 0)

(defun fail (expected)
  (error "Expected ~A at character ~D." expected *pos*))

(defun nested (function)
  (let ((*depth* (1+ *depth*)))
    (when (> *depth* 256) (fail "Shallower nesting"))
    (funcall function)))

(defun look (&optional (offset 0))
  (let ((i (+ *pos* offset)))
    (when (< i (length *text*)) (char *text* i))))

(defun take ()
  (prog1 (or (look) (fail "more input")) (incf *pos*)))

(defun eat (c)
  (when (eql c (look)) (incf *pos*)))

(defun need (c)
  (unless (eat c) (fail c)))

(defun scan (predicate)
  (let ((start *pos*))
    (loop while (and (look) (funcall predicate (look))) do (incf *pos*))
    (subseq *text* start *pos*)))

(defun blankp (c) (member c '(#\Space #\Tab)))

(defun spaces (&optional lines)
  (loop while (or (blankp (look))
                  (and lines (member (look) '(#\Return #\Newline))))
        do (incf *pos*)))

(defun pattern (s)
  (compile-regexp-string (concatenate 'string "^(" s ")$")))

(defun valid-code (c) (and (plusp (char-code c)) (scalar-p (char-code c))))

(defun fits (re s)
  (and (every (lambda (c) (valid-code c)) s)
       (match-regexp re s)))

(defun hex-code (n)
  (loop with value = 0 repeat n for c = (take)
        do (setf value (+ (* 16 value)
                          (or (and (< (char-code c) 128) (digit-char-p c 16))
                              (fail "hex digit"))))
        finally (return value)))

(defun scalar (n)
  (or (and (scalar-p n) (< n char-code-limit) (code-char n))
      (fail "Unicode scalar")))

(defun escape-char (toml)
  (case (take)
    (#\" #\") (#\\ #\\) (#\/ (if toml (fail "TOML escape") #\/))
    (#\n #\Newline) (#\t #\Tab) (#\r #\Return) (#\b #\Backspace) (#\f #\Page)
    (#\U (if toml (scalar (hex-code 8)) (fail "JSON escape")))
    (#\u (let ((n (hex-code 4)))
           (when (and (not toml) (<= #xd800 n #xdbff))
             (need #\\) (need #\u)
             (let ((low (hex-code 4)))
               (unless (<= #xdc00 low #xdfff) (fail "low surrogate"))
               (setf n (+ #x10000 (* 1024 (- n #xd800)) (- low #xdc00)))))
           (scalar n)))
    (otherwise (fail "escape"))))

(defun quoted (&optional toml multiline)
  (let* ((q (take))
         (multi (and multiline (eql q (look)) (eql q (look 1)))))
    (when multi (incf *pos* 2) (eat #\Newline))
    (with-output-to-string (out)
      (loop for c = (take) do
        (cond
          ((and (eql c q) (or (not multi) (and (eql q (look)) (eql q (look 1)))))
           (when multi
             (incf *pos* 2)
             (loop repeat 2 while (eat q) do (write-char q out)))
           (return))
          ((and (eql c #\\) (eql q #\"))
           (if (and multi (or (blankp (look)) (eql (look) #\Newline)))
               (progn (spaces) (need #\Newline) (spaces t))
               (write-char (escape-char toml) out)))
          ((or (and toml (eql c #\Tab)) (and multi (eql c #\Newline))
               (and (>= (char-code c) 32) (not (and toml (= (char-code c) 127)))))
           (write-char c out))
          (t (fail "printable character")))))))

(defun decimal (s)
  ;; Only called on validated decimal tokens. Never invoke the Lisp reader.
  (let ((e (position #\e s :test #'char-equal)) (dot (position #\. s)))
    (if (or e dot)
        (let* ((end (or e (length s)))
               (power (- (if e (parse-integer s :start (1+ e)) 0)
                         (if dot (- end dot 1) 0)))
               (digits (remove #\. (subseq s 0 end))))
          (when (> (abs power) 10000) (fail "representable exponent"))
          (let ((value (float (* (parse-integer digits) (expt 10 power)) 1d0)))
            (if (and (zerop value) (char= #\- (char s 0))) -0d0 value)))
        (parse-integer s))))

(defun parse-tokens (database rule tokens)
  "Run a complete DCG phrase in a private database. Return its synthesized tree."
  (let* ((goal (list rule '?tree))
         (answer (first (ooparts/prolog:phrase goal tokens nil :limit 1 :database database))))
    (unless answer (error "Invalid syntax for ~S." rule))
    (cdr (assoc '?tree answer))))
