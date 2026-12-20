(uiop:define-package #:ooparts/parsing
  (:use #:cl)
  (:import-from #:ooparts/prolog #:phrase #:---> #:--> #:<-- #:<-)
  (:import-from #:ooparts/utf8 #:as-string #:scalar-p)
  (:import-from #:ooparts/regexp #:compile-regexp-string #:match-regexp)
  (:export #:parse-tokens #:as-string #:blankp #:fits #:pattern #:decimal
           #:install-lexical-rules #:quoted #:blanks #:blank #:newline #:scalar #:hex-number))
(in-package #:ooparts/parsing)

(defun blankp (c) (member c '(#\Space #\Tab)))

(defun pattern (s)
  (compile-regexp-string (concatenate 'string "^(" s ")$")))

(defun valid-code (c) (and (plusp (char-code c)) (scalar-p (char-code c))))

(defun fits (re s)
  (and (every (lambda (c) (valid-code c)) s)
       (match-regexp re s)))

(defun hex-number (chars)
  (unless (every (lambda (c) (and (< (char-code c) 128) (digit-char-p c 16))) chars)
    (error "Invalid hexadecimal escape"))
  (parse-integer (coerce chars 'string) :radix 16))

(defun scalar (n)
  (or (and (scalar-p n) (< n char-code-limit) (code-char n))
      (error "Invalid Unicode scalar ~S" n)))

;; Install the same lexical DCGs in each reader's private database.
(defun install-lexical-rules ()
  (---> (blanks) (blank) ! (blanks))
  (--> (blanks))
  (---> (blank) '(#\Space) !)
  (--> (blank) '(#\Tab))
  (---> (newline) '(#\Return #\Newline) !)
  (--> (newline) '(#\Newline))

  (---> (quoted ?dialect ?s) (delimiter ?dialect ?q ?mode) !
        (string-body ?dialect ?q ?mode ?chars)
        (do (lisp ?s (coerce ?chars 'string))))
  (---> (delimiter :toml ?q :multi) '(?q ?q ?q) (do (quote-mark ?q)) ! (first-break))
  (--> (delimiter ?dialect #\" :single) '(#\"))
  (--> (delimiter ?dialect #\' :single) '(#\') (do (toml-mode ?dialect)))
  (<-- (toml-mode :toml)) (<- (toml-mode :key))
  (<-- (quote-mark #\")) (<- (quote-mark #\'))
  (---> (first-break) (newline) !)
  (--> (first-break))

  (---> (string-body ?d ?q :single nil) '(?q) !)
  (--> (string-body ?d ?q :multi ?tail) '(?q ?q ?q) ! (extra-quotes ?q ?tail))
  (--> (string-body ?d #\" :multi ?xs) '(#\\) (blanks) (newline) !
       (fold-space) (string-body ?d #\" :multi ?xs))
  (--> (string-body ?d #\" ?m (?c . ?xs)) '(#\\) ! (escape ?d ?c)
       (string-body ?d #\" ?m ?xs))
  (--> (string-body ?d ?q :multi (#\Newline . ?xs)) (newline) !
       (string-body ?d ?q :multi ?xs))
  (--> (string-body ?d ?q ?m (?c . ?xs)) '(?c)
       (do (string-char ?d ?c)) (string-body ?d ?q ?m ?xs))
  (---> (extra-quotes ?q (?q ?q)) '(?q ?q) !)
  (--> (extra-quotes ?q (?q)) '(?q) !)
  (--> (extra-quotes ?q nil))
  (---> (fold-space) (blanks) (newline) ! (fold-space))
  (--> (fold-space) (blanks))
  (<-- (string-char :json ?c) ! (lispp (>= (char-code ?c) 32)))
  (<- (string-char ?d #\Tab) !)
  (<- (string-char ?d ?c) (lispp (>= (char-code ?c) 32)) (lispp (/= (char-code ?c) 127)))

  (---> (escape ?d #\") '(#\"))
  (--> (escape ?d #\\) '(#\\))
  (--> (escape :json #\/) '(#\/))
  (--> (escape ?d #\Newline) '(#\n))
  (--> (escape ?d #\Tab) '(#\t))
  (--> (escape ?d #\Return) '(#\r))
  (--> (escape ?d #\Backspace) '(#\b))
  (--> (escape ?d #\Page) '(#\f))
  (--> (escape ?d ?c) '(#\u) (hex4 ?n) (unicode ?d ?n ?c))
  (--> (escape ?d ?c) '(#\U) (do (toml-mode ?d)) (hex4 ?hi) (hex4 ?lo)
       (do (is ?n (+ (* 65536 ?hi) ?lo)) (lisp ?c (scalar ?n))))
  (---> (hex4 ?n) '(?a ?b ?c ?d)
        (do (lisp ?n (hex-number (list ?a ?b ?c ?d)))))
  (---> (unicode :json ?hi ?c) (do (>= ?hi #xd800) (=< ?hi #xdbff)) !
        '(#\\ #\u) (hex4 ?lo)
        (do (>= ?lo #xdc00) (=< ?lo #xdfff)
            (is ?n (+ #x10000 (+ (* 1024 (- ?hi #xd800)) (- ?lo #xdc00))))
            (lisp ?c (scalar ?n))))
  (--> (unicode ?d ?n ?c) (do (lisp ?c (scalar ?n))))

  ;; The format-specific regular expressions have checked the spelling.
  ;; Accumulate a decimal coefficient and scale with integer arithmetic.
  (---> (decimal ?x) (sign ?sign) (digits 0 0 ?whole ?count)
        (fraction ?whole ?coefficient ?places ?frac) (exponent ?power ?exp)
        (do (is ?scale (- ?power ?places))
            (numeric-result ?frac ?exp ?sign ?coefficient ?scale ?x)))
  (---> (sign -1) '(#\-) !)
  (--> (sign 1) '(#\+) !)
  (--> (sign 1))
  (---> (digits ?acc ?count ?n ?length) '(?c)
        (do (lisp ?digit (digit-char-p ?c)) (integer ?digit)) !
        (do (is ?next (+ (* 10 ?acc) ?digit)) (is ?k (+ ?count 1)))
        (digits ?next ?k ?n ?length))
  (--> (digits ?n ?k ?n ?k) (do (> ?k 0)))
  (---> (fraction ?whole ?n ?k :yes) '(#\.) ! (digits ?whole 0 ?n ?k))
  (--> (fraction ?n ?n 0 :no))
  (---> (exponent ?power :yes) '(?e) (do (lispp (find ?e "eE"))) !
        (sign ?sign) (digits 0 0 ?n ?k) (do (is ?power (* ?sign ?n))))
  (--> (exponent 0 :no))
  (<-- (numeric-result :no :no ?sign ?n 0 ?x) ! (is ?x (* ?sign ?n)))
  (<- (numeric-result ?fraction ?exp ?sign ?n ?scale ?x)
      (>= ?scale -10000) (=< ?scale 10000)
      (lisp ?x (* ?sign (float (* ?n (expt 10 ?scale)) 1d0)))))

(defun parse-tokens (database rule tokens)
  "Run a complete DCG phrase in a private database. Return its synthesized tree."
  (let* ((goal (list rule '?tree))
         (answer (first (ooparts/prolog:phrase goal tokens nil :limit 1 :database database))))
    (unless answer (error "Invalid syntax for ~S." rule))
    (cdr (assoc '?tree answer))))
