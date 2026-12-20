(uiop:define-package #:ooparts/json
  (:use #:cl #:ooparts/parsing)
  (:import-from #:ooparts/prolog #:---> #:--> #:*database* #:make-database #:!)
  (:export #:parse-json))
(in-package #:ooparts/json)

(defparameter *number* (pattern "-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?"))

(defparameter *grammar*
  (let ((*database* (make-database)))
    (install-lexical-rules)
    (---> (document ?x) (ws) (value 0 ?x) (ws))
    (---> (ws) (blank) ! (ws))
    (--> (ws) '(#\Newline) ! (ws))
    (--> (ws) '(#\Return) ! (ws))
    (--> (ws))

    (---> (value ?d :true) '(#\t #\r #\u #\e) !)
    (--> (value ?d :false) '(#\f #\a #\l #\s #\e) !)
    (--> (value ?d :null) '(#\n #\u #\l #\l) !)
    (--> (value ?d ?s) (quoted :json ?s) !)
    (--> (value ?d (:object ?fields)) '(#\{) ! (do (< ?d 256) (is ?n (+ ?d 1)))
         (ws) (members ?n ?fields) '(#\}))
    (--> (value ?d (:array ?xs)) '(#\[) ! (do (< ?d 256) (is ?n (+ ?d 1)))
         (ws) (elements ?n ?xs) '(#\]))
    (--> (value ?d ?x) (number-char ?c) (number-tail ?cs)
         (do (lisp ?s (coerce (cons ?c ?cs) 'string))
             (lispp (fits *number* ?s)) (decimal ?x (?c . ?cs) nil)))
    (---> (number-char ?c) '(?c) (do (lispp (find ?c "+-0123456789.eE"))))
    (---> (number-tail (?c . ?cs)) (number-char ?c) ! (number-tail ?cs))
    (--> (number-tail nil))

    (---> (members ?d (?p . ?ps)) (pair ?d ?p) ! (member-tail ?d ?ps))
    (--> (members ?d nil))
    (---> (member-tail ?d (?p . ?ps)) '(#\,) ! (ws) (pair ?d ?p) (member-tail ?d ?ps))
    (--> (member-tail ?d nil))
    (---> (pair ?d (:field ?key ?x)) (quoted :json ?key) (ws) '(#\:) (ws) (value ?d ?x) (ws))

    (---> (elements ?d (?x . ?xs)) (value ?d ?x) ! (ws) (element-tail ?d ?xs))
    (--> (elements ?d nil))
    (---> (element-tail ?d (?x . ?xs)) '(#\,) ! (ws) (value ?d ?x) (ws) (element-tail ?d ?xs))
    (--> (element-tail ?d nil))
    *database*))

(defun parse-json (string)
  "Read a ground Prolog term, preserving field order and duplicate keys."
  (parse-tokens *grammar* 'document (coerce (as-string string) 'list)))
