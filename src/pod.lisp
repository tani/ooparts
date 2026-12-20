(uiop:define-package #:ooparts/pod
  (:use #:cl #:ooparts/parsing)
  (:import-from #:ooparts/prolog #:---> #:--> #:<-- #:<- #:*database* #:make-database #:!)
  (:import-from #:ooparts/regexp #:compile-regexp-string #:match-regexp #:match-string)
  (:import-from #:ooparts/document #:render-html5)
  (:export #:parse-pod #:render-html5 #:pod-to-html5))
(in-package #:ooparts/pod)

(defvar *inline*)
(defvar *block*)
(defvar *source*)
(defparameter *white* '(#\Space #\Tab #\Newline #\Return))

(defun handler-for (name handlers)
  (cdr (assoc name handlers :test #'string=)))

(defparameter *numeric-entity* (pattern "0x[0-9a-fA-F]+|[0-9]+"))
(defparameter *numbered-item* (pattern "[0-9]+[.]?"))

(defparameter *cut-pattern* (pattern "=cut([[:blank:]].*)?"))
(defparameter *command-pattern*
  (compile-regexp-string "^=([^[:space:]]+)([[:space:]]+(.*))?$"))


(defun physical-lines (s)
  (with-input-from-string (in s)
    (loop for raw = (read-line in nil) while raw
          collect (string-right-trim '(#\Return) raw))))

(defun region-text (start end)
  (format nil "~{~A~^~%~%~}" (coerce (subseq *source* (1+ start) end) 'list)))

(defparameter *grammar*
  (let ((*database* (make-database)))
    ;; Categorize physical lines, then use the resulting token stream
    ;; to collect paragraphs. CUT switches back to embedded source.
    (---> (lines (?token . ?more)) '(?s) ! (do (line-token ?s ?token)) (lines ?more))
    (--> (lines nil))
    (<-- (line-token ?s :blank) (lispp (every #'blankp ?s)) !)
    (<- (line-token ?s :cut) (lispp (fits *cut-pattern* ?s)) !)
    (<- (line-token ?s (:command ?s)) (lispp (char= (char ?s 0) #\=)) !)
    (<- (line-token ?s (:text ?s)))

    ;; Split the target of =for or a list marker from its body.
    (<-- (split-argument ?s ?name ?body)
         (lisp ?chars (coerce ?s 'list)) (argument ?a ?b ?chars nil)
         (lisp ?name (coerce ?a 'string)) (lisp ?body (coerce ?b 'string)))
    (---> (argument nil ?body) (space-char) ! (padding) (remainder ?body))
    (--> (argument (?c . ?cs) ?body) '(?c) ! (argument ?cs ?body))
    (--> (argument nil nil))
    (<-- (remainder ?xs ?xs nil))

    ;; The caller supplies physical lines. Only command lines can resume
    ;; POD after a cut or start POD in embedded mode.
    (---> (paragraphs ?ps) '(:embedded) ! (outside ?ps))
    (--> (paragraphs ?ps) '(:standalone) (inside ?ps))
    (---> (outside ?ps) (resume) ! (inside ?ps))
    (--> (outside ?ps) '(?ignored) ! (outside ?ps))
    (--> (outside nil))
    (<-- (resume ((:command ?s) . ?xs) ((:command ?s) . ?xs)))
    (---> (inside ?ps) '(:cut) ! (outside ?ps))
    (--> (inside ?ps) '(:blank) ! (inside ?ps))
    (--> (inside (?p . ?ps)) (line ?s) ! (continuation ?rest)
         (do (lisp ?p (format nil "~{~A~^~%~}" (cons ?s ?rest)))) (inside ?ps))
    (--> (inside nil))
    (---> (line ?s) '((:command ?s)) !)
    (--> (line ?s) '((:text ?s)))
    (---> (continuation (?x . ?xs)) (line ?x) ! (continuation ?xs))
    (--> (continuation nil))

    (---> (tokens ?xs) (token-list 0 ?xs))
    (---> (token-list ?index (:eof)))
    (--> (token-list ?index (?token . ?rest)) '(?p)
         (do (classify ?p ?index ?token) (is ?next (+ ?index 1)))
         (token-list ?next ?rest))
    (<-- (classify ?p ?i ?token)
         (lisp ?m (match-regexp *command-pattern* ?p)) (lispp ?m) !
         (lisp ?name (match-string ?m 1)) (lisp ?arg (or (match-string ?m 3) ""))
         (command-token ?name ?arg ?i ?token))
    (<- (classify ?p ?i (:line :leaf :pre ?p)) (lispp (blankp (char ?p 0))) !)
    (<- (classify ?p ?i (:line :leaf :p ?p)) (lispp (char/= (char ?p 0) #\=)))
    (<-- (command-token ?name ?arg ?i (:line :leaf ?name ?arg))
         (lispp (handler-for ?name *block*)) !)
    (<- (command-token ?name ?arg ?i ?token)
        (lisp ?chars (coerce ?name 'list)) (class-command ?chars ?name ?arg ?i ?token))
    (<-- (class-command (#\b #\e #\g #\i #\n) ?n ?arg ?i (:begin ?arg ?i)) !)
    (<- (class-command (#\e #\n #\d) ?n ?arg ?i (:end ?arg ?i)) !)
    (<- (class-command (#\o #\v #\e #\r) ?n ?arg ?i (:line :over ?n ?arg)) !)
    (<- (class-command (#\b #\a #\c #\k) ?n ?arg ?i (:line :back ?n ?arg)) !)
    (<- (class-command (#\i #\t #\e #\m) ?n ?arg ?i (:line :item ?kind ?label)) !
        (split-argument ?arg ?marker ?body) (item-label ?marker ?body ?arg ?kind ?label))
    (<- (class-command ?chars ?n ?arg ?i (:line :leaf ?n ?arg)))
    (<-- (item-label ?s ?body ?arg :ul ?body) (lispp (equal ?s "*")) !)
    (<- (item-label ?s ?body ?arg :ol ?body) (lispp (fits *numbered-item* ?s)) !)
    (<- (item-label ?s ?body ?arg :dl ?arg))

    ;; Validate the entire block structure before invoking user code.
    (---> (document (:element :document nil ?children))
          (blocks ?tree) '(:eof) ! (do (translate ?tree ?children nil)))
    (---> (blocks (?x . ?more)) (block-node ?x) ! (blocks ?more))
    (--> (blocks nil))
    (---> (block-node (:leaf ?name ?arg)) '((:line :leaf ?name ?arg)) !)
    (--> (block-node ?container)
         '((:line :over ?name ?arg)) ! (container ?container) '((:line :back ?end ?ignored)))
    (--> (block-node ?region) (region ?region))
    (---> (container (:list ?kind ?items)) (items ?kind ?items) !)
    (--> (container (:quote ?children)) (blocks ?children))
    (---> (items ?kind ((?label ?body) . ?more))
          '((:line :item ?kind ?label)) (blocks ?body) (more-items ?kind ?more))
    (---> (more-items ?kind ?xs) (items ?kind ?xs) !)
    (--> (more-items ?kind nil))
    (---> (region (:region ?name ?start ?end))
          '((:begin ?name ?start)) (raw) '((:end ?other ?end)) (do (lispp (equal ?name ?other))))
    (---> (raw) '((:line ?kind ?name ?arg)) ! (raw))
    (--> (raw) (region ?nested) ! (raw))
    (--> (raw))

    ;; Run this DCG in generation mode. Its terminals are document nodes.
    (---> (translate nil) !)
    (--> (translate (?x . ?xs)) (emit-block ?x) ! (translate ?xs))
    (---> (emit-block (:quote ?body)) !
          (do (translate ?body ?nodes nil)) '((:element :blockquote nil ?nodes)))
    (--> (emit-block (:list ?kind ?items)) !
         (do (emit-items ?kind ?items ?nodes nil)) '((:element ?kind nil ?nodes)))
    (--> (emit-block (:region ?name ?start ?end)) !
         (do (lisp ?s (region-text ?start ?end))) (extension ?name ?s))
    (--> (emit-block (:leaf :pre ?s)) ! '((:element :pre nil ((:element :code nil (?s))))))
    (--> (emit-block (:leaf :p ?s)) !
         (do (lisp ?line (substitute #\Space #\Newline ?s)) (markup ?line ?xs nil))
         '((:element :p nil ?xs)))
    (--> (emit-block (:leaf ?name ?s))
         (do (lispp (handler-for ?name *block*))) ! (extension ?name ?s))
    (--> (emit-block (:leaf ?name ?s))
         (do (lisp ?chars (coerce ?name 'list))) (command-node ?chars ?s))

    (---> (command-node (#\p #\o #\d) ?s) !)
    (--> (command-node (#\e #\n #\c #\o #\d #\i #\n #\g) ?s) !)
    (--> (command-node (#\f #\o #\r) ?s) !
         (do (split-argument ?s ?name ?body)) (extension ?name ?body))
    (--> (command-node (#\h #\e #\a #\d ?level) ?s)
         (do (heading ?level ?tag) (markup ?s ?xs nil)) '((:element ?tag nil ?xs)))
    (<-- (heading #\1 :h1)) (<- (heading #\2 :h2)) (<- (heading #\3 :h3))
    (<- (heading #\4 :h4)) (<- (heading #\5 :h5)) (<- (heading #\6 :h6))

    (---> (extension ?name ?s)
          (do (lisp ?fn (handler-for ?name *block*)) (lispp ?fn)) !
          (do (lisp ?node (funcall ?fn ?s))) (optional-node ?node))
    (--> (extension ?name ?s))
    (---> (optional-node nil) !)
    (--> (optional-node ?x) '(?x))

    (---> (emit-items ?kind nil) !)
    (--> (emit-items :dl ((?label ?body) . ?rest)) !
         (do (markup ?label ?term nil) (translate ?body ?nodes nil))
         '((:element :dt nil ?term) (:element :dd nil ?nodes)) (emit-items :dl ?rest))
    (--> (emit-items ?kind ((?label ?body) . ?rest))
         (do (markup ?label ?nodes ?tail) (translate ?body ?tail nil))
         '((:element :li nil ?nodes)) (emit-items ?kind ?rest))

    ;; A delimiter width is represented by a list with one cell per '<'.
    ;; A lookahead shares the input and output tails without consuming text.
    (<-- (markup ?s ?xs ?tail)
         (lisp ?chars (coerce ?s 'list)) (inlines :top nil ?xs ?tail ?chars nil))
    (---> (inlines ?width ?prev ?tail ?tail) (close-code ?width ?prev) !)
    (--> (inlines ?width ?prev (?node . ?xs) ?tail)
         (open-code ?code) ! (width ?size)
         (inlines ?size #\Space ?children nil)
         (do (format-code ?code ?children ?node)) (inlines ?width #\> ?xs ?tail))
    (--> (inlines ?width ?prev (?s . ?xs) ?tail)
         '(?c) (plain ?width ?c ?rest ?last ?trim)
         (do (lisp ?raw (coerce (cons ?c ?rest) 'string)) (trim-text ?trim ?raw ?s))
         (inlines ?width ?last ?xs ?tail))

    (---> (open-code ?c) '(?c #\<) (do (lispp (char<= #\A ?c #\Z))))
    (---> (width (1 1 . ?more)) '(#\<) ! (extra ?more) (space-char) (padding))
    (--> (width (1)))
    (---> (extra (1 . ?more)) '(#\<) ! (extra ?more))
    (--> (extra nil))
    (---> (space-char) '(?c) (do (lispp (member ?c *white*))))
    (---> (padding) (space-char) ! (padding))
    (--> (padding))
    (<-- (close-code :top ?prev nil nil))
    (--> (close-code (1) ?prev) '(#\>))
    (--> (close-code (1 1 . ?more) ?prev)
         (do (lispp (member ?prev *white*))) '(#\> #\>) (extra-close ?more))
    (---> (extra-close nil) !)
    (--> (extra-close (1 . ?more)) '(#\>) (extra-close ?more))

    (---> (plain ?w ?prev nil ?prev ?trim) (boundary ?w ?prev ?trim) !)
    (--> (plain ?w ?prev (?c . ?cs) ?last ?trim) '(?c) (plain ?w ?c ?cs ?last ?trim))
    (<-- (boundary ?w ?prev :keep ?xs ?xs) (open-code ?c ?xs ?rest) !)
    (<- (boundary ?w ?prev ?w ?xs ?xs) (close-code ?w ?prev ?xs ?rest))
    (<-- (trim-text (1 1 . ?more) ?raw ?s) ! (lisp ?s (string-right-trim *white* ?raw)))
    (<- (trim-text ?mode ?s ?s))

    (<-- (format-code ?c ?xs ?node)
         (lisp ?fn (handler-for (string ?c) *inline*)) (lispp ?fn) !
         (lisp ?node (funcall ?fn ?xs)))
    (<- (format-code #\B ?xs (:element :strong nil ?xs)))
    (<- (format-code #\I ?xs (:element :em nil ?xs)))
    (<- (format-code #\C ?xs (:element :code nil ?xs)))
    (<- (format-code #\F ?xs (:element :i nil ?xs)))
    (<- (format-code #\S ?xs (:element :span ((:attr :class "pod-nobr")) ?xs)))
    (<- (format-code #\X ?xs ""))
    (<- (format-code #\Z ?xs ""))
    (<- (format-code #\E ?xs ?s) (lisp ?chars (apply #'concatenate 'list ?xs)) (entity ?chars ?s))
    (<- (format-code #\L ?xs (:element :a ((:attr :href ?url)) ?label))
        (link ?url ?label ?xs nil))

    (<-- (entity (#\l #\t) "<"))
    (<- (entity (#\g #\t) ">"))
    (<- (entity (#\a #\m #\p) "&"))
    (<- (entity (#\q #\u #\o #\t) "\""))
    (<- (entity (#\s #\o #\l) "/"))
    (<- (entity (#\v #\e #\r #\b #\a #\r) "|"))
    (<- (entity (#\n #\b #\s #\p) " "))
    (<- (entity ?digits ?s)
        (lispp (fits *numeric-entity* (coerce ?digits 'string)))
        (entity-code ?digits ?n) (> ?n 0) (lisp ?s (string (scalar ?n))))
    (<-- (entity-code (#\0 #\x . ?cs) ?n) ! (lisp ?n (hex-number ?cs)))
    (<- (entity-code ?cs ?n) (lisp ?n (parse-integer (coerce ?cs 'string))))

    (---> (link ?url ?label) (link-label ?url ?label) !)
    (--> (link ?url (?url)) '(?url) (do (lispp (stringp ?url))))
    (---> (link-label ?url (?label)) '(?s)
          (do (lispp (stringp ?s)) (lisp ?chars (coerce ?s 'list))
              (split-link ?left ?right ?chars nil)
              (lisp ?label (coerce ?left 'string)) (lisp ?url (coerce ?right 'string))))
    (--> (link-label ?url (?x . ?rest)) '(?x) (link-label ?url ?rest))
    (---> (split-link nil ?right) '(#\|) ! (remainder ?right))
    (--> (split-link (?c . ?cs) ?right) '(?c) (split-link ?cs ?right))
    *database*))

(defun parse-pod (string &key inline-commands block-commands embedded)
  "Parse standalone POD. Per-call command alists map names to node builders."
  (let* ((*inline* inline-commands) (*block* block-commands)
         (lines (parse-tokens *grammar* 'lines (physical-lines (as-string string))))
         (ps (parse-tokens *grammar* 'paragraphs (cons (if embedded :embedded :standalone) lines)))
         (*source* (coerce ps 'vector)))
    (parse-tokens *grammar* 'document (parse-tokens *grammar* 'tokens ps))))

(defun pod-to-html5 (string &key inline-commands block-commands embedded (title "") fragment)
  "Parse POD into a document term and generate HTML5 from that term."
  (render-html5 (parse-pod string :inline-commands inline-commands
                                 :block-commands block-commands :embedded embedded)
                :title title :fragment fragment))
