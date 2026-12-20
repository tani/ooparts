(uiop:define-package #:ooparts/json
  (:use #:cl #:ooparts/parsing)
  (:import-from #:ooparts/prolog #:---> #:--> #:*database* #:make-database #:!)
  (:export #:parse-json))
(in-package #:ooparts/json)

(defparameter *number* (pattern "-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?"))

(defparameter *grammar*
  (let ((*database* (make-database)))
    (---> (value ?x) '((:literal ?x)) !)
    (--> (value ?x) '((:string ?x)) !)
    (--> (value (:object ?pairs)) '(:open-object) ! (members ?pairs) '(:close-object))
    (--> (value (:array ?xs)) '(:open-array) (elements ?xs) '(:close-array))

    (---> (members (?pair . ?more)) (pair ?pair) ! (member-tail ?more))
    (--> (members nil))
    (---> (member-tail (?pair . ?more)) '(:comma) ! (pair ?pair) (member-tail ?more))
    (--> (member-tail nil))
    (---> (pair (:field ?key ?x)) '((:string ?key) :colon) (value ?x))

    (---> (elements (?x . ?xs)) (value ?x) ! (element-tail ?xs))
    (--> (elements nil))
    (---> (element-tail (?x . ?xs)) '(:comma) ! (value ?x) (element-tail ?xs))
    (--> (element-tail nil))
    *database*))

(defun json-token ()
  (case (look)
    (#\{ (take) :open-object) (#\} (take) :close-object)
    (#\[ (take) :open-array) (#\] (take) :close-array)
    (#\: (take) :colon) (#\, (take) :comma)
    (#\" (list :string (quoted)))
    (otherwise
     (let ((s (scan (lambda (c) (not (member c '(#\Space #\Tab #\Newline #\Return #\, #\] #\})))))))
       (list :literal
             (cond ((equal s "true") :true) ((equal s "false") :false)
                   ((equal s "null") :null) ((fits *number* s) (decimal s))
                   (t (fail "JSON value"))))))))

(defun parse-json (string)
  "Read a ground Prolog term, preserving field order and duplicate keys."
  (let ((*text* (as-string string)) (*pos* 0))
    (parse-tokens *grammar* 'value
                  (loop with depth = 0 while (progn (spaces t) (look))
                        for token = (json-token)
                        do (case token
                             ((:open-object :open-array)
                              (when (> (incf depth) 256) (fail "shallower JSON")))
                             ((:close-object :close-array) (decf depth)))
                        collect token))))
