(uiop:define-package #:ooparts/document
  (:use #:cl)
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

(defun emit (tree out)
  (if (stringp tree)
      (escape-text tree out)
      (destructuring-bind (op tag attrs children) tree
        (unless (eq op :element) (error "Expected an element term"))
        (unless (member tag '(:document :section :article :aside :div :span :p
                              :h1 :h2 :h3 :h4 :h5 :h6 :pre :code :em :strong :a
                              :ul :ol :li :dl :dt :dd :blockquote :mark :kbd :samp
                              :i :b :small :sub :sup :br :hr :table :tr :td :th))
          (error "Unsupported element ~S" tag))
        (let ((name (string-downcase (symbol-name tag))))
          (unless (eq tag :document)
            (format out "<~A" name)
            (loop for (kind key value) in attrs do
              (unless (eq kind :attr) (error "Expected an attribute term"))
              (unless (member key '(:id :class :title :href :lang :start))
                (error "Unsupported attribute ~S" key))
              (when (or (not (eq key :href)) (safe-href value))
                (format out " ~A=\"" (string-downcase (symbol-name key)))
                (escape-text value out)
                (write-char #\" out)))
            (write-char #\> out))
          (when (and children (member tag '(:br :hr))) (error "Void element with children"))
          (dolist (child children) (emit child out))
          (unless (member tag '(:document :br :hr))
            (format out "</~A>" name))))))

(defun render-html5 (tree &key (title "") fragment)
  "Serialize a document tree or an individual node."
  (with-output-to-string (out)
    (unless fragment
      (write-string "<!doctype html><html><head><meta charset=\"utf-8\"><title>" out)
      (escape-text title out)
      (write-string "</title></head><body>" out))
    (emit tree out)
    (unless fragment (write-string "</body></html>" out))))
