(uiop:define-package #:ooparts/document
  (:use #:cl)
  (:import-from #:ooparts/prolog #:---> #:--> #:phrase #:*database* #:make-database)
  (:export #:element #:render-html5))
(in-package #:ooparts/document)

(defun element (tag attributes &rest children)
  "Build an (:element TAG ATTRIBUTES CHILDREN) term with string leaves."
  (list :element tag attributes children))

(defun escape-text (s out)
  (loop for c across s do
    (case c
      (#\& (write-string "&amp;" out))
      (#\< (write-string "&lt;" out))
      (#\> (write-string "&gt;" out))
      (#\" (write-string "&quot;" out))
      (otherwise (write-char c out)))))

(defun safe-href (s)
  (and (every (lambda (c) (and (> (char-code c) 32) (char/= c #\\))) s)
       (or (not (find #\: s))
           (some (lambda (prefix) (uiop:string-prefix-p prefix (string-downcase s)))
                 '("https:" "http:" "mailto:")))))

(defun escaped (text)
  (check-type text string)
  (with-output-to-string (out) (escape-text text out)))

(defun tag-name (tag)
  (unless (member tag '(:section :article :aside :div :span :p
                        :h1 :h2 :h3 :h4 :h5 :h6 :pre :code :em :strong :a
                        :ul :ol :li :dl :dt :dd :blockquote :mark :kbd :samp
                        :i :b :small :sub :sup :br :hr :table :tr :td :th))
    (error "Unsupported element ~S" tag))
  (string-downcase (symbol-name tag)))

(defun attribute-name (key)
  (unless (member key '(:id :class :title :href :lang :start))
    (error "Unsupported attribute ~S" key))
  (string-downcase (symbol-name key)))

;; Generate a difference list of string chunks. No output stream is mutated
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
         (do (lisp ?name (tag-name ?tag)))
         '("<" ?name) (attributes ?attrs) '(">")
         (content ?tag ?name ?children))
    (--> (node ?s) (text ?s))
    (---> (text ?s) (do (lisp ?encoded (escaped ?s))) '(?encoded))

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
    (---> (attribute :href ?value) (do (lispp (not (safe-href ?value)))) !)
    (--> (attribute ?key ?value)
         (do (lisp ?name (attribute-name ?key)))
         '(" " ?name "=\"") (text ?value) '("\""))
    *database*))

(defun render-html5 (tree &key (title "") fragment)
  "Generate an HTML5 page or fragment from a ground document term."
  (let* ((mode (if fragment :fragment (list :full title)))
         (goal (list 'html tree mode))
         (answer (first (phrase goal '?chunks nil :database *html-grammar* :limit 1))))
    (unless answer (error "Invalid HTML5 document term"))
    (with-output-to-string (out)
      (dolist (chunk (cdr (assoc '?chunks answer))) (write-string chunk out)))))
