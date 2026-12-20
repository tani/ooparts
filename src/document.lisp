(uiop:define-package #:ooparts/document
  (:use #:cl)
  (:import-from #:ooparts/prolog #:---> #:--> #:<-- #:<- #:phrase #:*database* #:make-database)
  (:export #:element #:render-html5))
(in-package #:ooparts/document)

(defun element (tag attributes &rest children)
  "Build an (:element TAG ATTRIBUTES CHILDREN) term with string leaves."
  (list :element tag attributes children))

(defun html-special-p (c) (find c "&<>\""))

;; Generate a difference list of strings and characters. No output stream is mutated
;; while Prolog is choosing a derivation.
(defparameter *html-grammar*
  (let ((*database* (make-database)))
    (---> (html ?tree ?mode) (do (ground ?tree) (ground ?mode))
          (page ?mode ?tree))
    (---> (page :fragment ?tree) ! (node ?tree))
    (--> (page (:full ?title) ?tree)
         '("<!doctype html><html><head><meta charset=\"utf-8\"><title>")
         (text ?title) '("</title></head><body>") (node ?tree) '("</body></html>"))

    (---> (node (:element :document nil ?children)) ! (nodes ?children))
    (--> (node (:element ?tag ?attrs ?children)) !
         (do (tag-name ?tag ?name))
         '("<" ?name) (attributes ?attrs) '(">")
         (content ?tag ?name ?children))
    (--> (node ?s) (text ?s))
    ;; The vocabulary is a closed relation. Unknown names fail the phrase.
    (<-- (allowed ?x (?x . ?rest)) !)
    (<- (allowed ?x (?other . ?rest)) (allowed ?x ?rest))
    (<-- (tag-name ?tag ?name)
         (allowed ?tag (:section :article :aside :div :span :p
                        :h1 :h2 :h3 :h4 :h5 :h6 :pre :code :em :strong :a
                        :ul :ol :li :dl :dt :dd :blockquote :mark :kbd :samp
                        :i :b :small :sub :sup :br :hr :table :tr :td :th))
         (lisp ?name (string-downcase (symbol-name ?tag))))
    (<-- (attribute-name ?key ?name)
         (allowed ?key (:id :class :title :href :lang :start))
         (lisp ?name (string-downcase (symbol-name ?key))))

    ;; Fast path for spans with no HTML metacharacters.
    (---> (text ?s) (do (lispp (stringp ?s)) (lispp (not (find-if #'html-special-p ?s)))) ! '(?s))
    (--> (text ?s) (do (lispp (stringp ?s)) (lisp ?chars (coerce ?s 'list))) (escaped ?chars))
    (---> (escaped nil) !)
    (--> (escaped (?c . ?cs)) (escape-one ?c) (escaped ?cs))
    (---> (escape-one #\&) ! '("&amp;"))
    (--> (escape-one #\<) ! '("&lt;"))
    (--> (escape-one #\>) ! '("&gt;"))
    (--> (escape-one #\") ! '("&quot;"))
    (--> (escape-one ?c) '(?c))

    ;; Consume the complete lower-cased href. A relative target cannot
    ;; contain a colon. Reject control characters, spaces and backslashes.
    (---> (href) '(#\h #\t #\t #\p #\:) ! (url-tail :absolute))
    (--> (href) '(#\h #\t #\t #\p #\s #\:) ! (url-tail :absolute))
    (--> (href) '(#\m #\a #\i #\l #\t #\o #\:) ! (url-tail :absolute))
    (--> (href) (url-tail :relative))
    (---> (url-tail ?kind) '(?c) !
          (do (url-char ?kind ?c) (lispp (> (char-code ?c) 32)) (lispp (char/= ?c #\\)))
          (url-tail ?kind))
    (--> (url-tail ?kind))
    (<-- (url-char :relative ?c) (lispp (char/= ?c #\:)))
    (<- (url-char :absolute ?c))

    ;; Commit before checking for children so an invalid void element
    ;; cannot fall through to the paired-tag production.
    (---> (content :br ?name ?children) ! (do (= ?children nil)))
    (--> (content :hr ?name ?children) ! (do (= ?children nil)))
    (--> (content ?tag ?name ?children) (nodes ?children) '("</" ?name ">"))
    (---> (nodes nil) !)
    (--> (nodes (?first . ?rest)) (node ?first) (nodes ?rest))

    (---> (attributes nil) !)
    (--> (attributes ((:attr ?key ?value) . ?rest))
         (attribute ?key ?value) (attributes ?rest))
    (---> (attribute :href ?value) !
          (do (lispp (stringp ?value)) (lisp ?chars (coerce (string-downcase ?value) 'list)))
          (link-attribute ?chars ?value))
    (--> (attribute ?key ?value) (named-attribute ?key ?value))
    (---> (link-attribute ?chars ?value) (do (href ?chars nil)) !
          (named-attribute :href ?value))
    (--> (link-attribute ?chars ?value))
    (---> (named-attribute ?key ?value)
         (do (attribute-name ?key ?name))
         '(" " ?name "=\"") (text ?value) '("\""))
    *database*))

(defun render-html5 (tree &key (title "") fragment)
  "Generate an HTML5 page or fragment from a ground document term."
  (let* ((mode (if fragment :fragment (list :full title)))
         (goal (list 'html tree mode))
         (answer (first (phrase goal '?chunks nil :database *html-grammar* :limit 1))))
    (unless answer (error "Invalid HTML5 document term"))
    (with-output-to-string (out)
      (dolist (chunk (cdr (assoc '?chunks answer))) (write-string (string chunk) out)))))
