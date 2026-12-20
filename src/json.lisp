(uiop:define-package #:ooparts/json
  (:use #:cl #:ooparts/parsing)
  (:export #:parse-json))
(in-package #:ooparts/json)

(defparameter *number* (pattern "-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?"))

(defun entries (end parser)
  (spaces t)
  (unless (eat end)
    (loop collect (funcall parser)
          do (spaces t) until (eat end) do (need #\,) (spaces t))))

(defun value ()
  (spaces t)
  (cond
    ((eat #\{)
     (nested (lambda ()
               (entries #\} (lambda ()
                              (unless (eql (look) #\") (fail "object key"))
                              (let ((key (quoted)))
                                (spaces t) (need #\:) (cons key (value))))))))
    ((eat #\[)
     (coerce (nested (lambda () (entries #\] #'value))) 'simple-vector))
    ((eql (look) #\") (quoted))
    (t (let ((s (scan (lambda (c) (not (member c '(#\Space #\Tab #\Newline #\Return #\, #\] #\})))))))
         (cond ((equal s "true") :true) ((equal s "false") :false)
               ((equal s "null") :null) ((fits *number* s) (decimal s))
               (t (fail "JSON value")))))))

(defun parse-json (string)
  "Read one JSON value. Objects preserve source order and duplicate keys."
  (setf string (as-string string))
  (let ((*text* string) (*pos* 0))
    (prog1 (value) (spaces t) (when (look) (fail "end of document")))))
