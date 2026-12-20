(uiop:define-package #:ooparts/pod
  (:use #:cl #:ooparts/parsing)
  (:import-from #:ooparts/prolog #:---> #:--> #:*database* #:make-database #:!)
  (:import-from #:ooparts/regexp #:compile-regexp-string #:match-regexp #:match-string)
  (:import-from #:ooparts/document #:element #:render-html5)
  (:export #:parse-pod #:render-html5 #:pod-to-html5))
(in-package #:ooparts/pod)

(defvar *inline*)
(defvar *block*)
(defparameter *white* '(#\Space #\Tab #\Newline #\Return))

(defun handler-for (name handlers)
  (cdr (assoc name handlers :test #'string=)))

(defparameter *numeric-entity* (pattern "0x[0-9a-fA-F]+|[0-9]+"))
(defparameter *numbered-item* (pattern "[0-9]+[.]?"))

(defun entity (s)
  (or (cdr (assoc s '(("lt" . "<") ("gt" . ">") ("amp" . "&") ("quot" . "\"")
                      ("sol" . "/") ("verbar" . "|") ("nbsp" . " ")) :test #'equal))
      (and (fits *numeric-entity* s)
           (let* ((hex (uiop:string-prefix-p "0x" s))
                  (n (parse-integer s :start (if hex 2 0) :radix (if hex 16 10))))
             (unless (and (<= 1 n #x10ffff) (< n char-code-limit)
                          (not (<= #xd800 n #xdfff)) (code-char n))
               (fail "valid entity"))
             (string (code-char n))))
      (fail "known entity")))

(defun link-node (children)
  (let ((label nil))
    (loop for tail on children for part = (car tail)
          for split = (and (stringp part) (position #\| part))
          when split do
            (unless (null (cdr tail)) (fail "plain link target"))
            (return-from link-node
              (list :element :a (list (list :attr :href (subseq part (1+ split))))
                     (nreverse (cons (subseq part 0 split) label))))
          do (push part label))
    (if (and (= (length children) 1) (stringp (first children)))
        (element :a (list (list :attr :href (first children))) (first children))
        (fail "plain link target"))))

(defun inline-node (name children)
  (let ((handler (handler-for name *inline*)))
    (cond (handler (funcall handler children))
          ((equal name "L") (link-node children))
          ((equal name "E") (entity (apply #'concatenate 'string children)))
          ((member name '("X" "Z") :test #'equal) "")
          (t (let ((tag (cdr (assoc name '(("B" . :strong) ("I" . :em)
                                          ("C" . :code) ("F" . :i) ("S" . :span))
                                    :test #'equal))))
               (unless tag (error "Unknown POD inline command ~A" name))
               (list :element tag (when (equal name "S") '((:attr :class "pod-nobr"))) children))))))

(defun opener ()
  (and (look) (char<= #\A (look) #\Z) (eql (look 1) #\<)))

(defun closing (width)
  (and width (loop for i below width always (eql (look i) #\>))
       (or (= width 1) (and (plusp *pos*) (member (char *text* (1- *pos*)) *white*)))))

(defparameter *grammar*
  (let ((*database* (make-database)))
    ;; Equal widths and matching region names are shared logic variables.
    (---> (inlines (?x . ?more)) (inline ?x) ! (inlines ?more))
    (--> (inlines nil))
    (---> (inline ?s) '((:text ?s)) !)
    (--> (inline (:format ?name ?children))
         '((:open ?name ?width)) (inlines ?children) '((:close ?width)))

    (---> (blocks (?x . ?more)) (block-node ?x) ! (blocks ?more))
    (--> (blocks nil))
    (---> (block-node (:leaf ?name ?arg)) '((:line :leaf ?name ?arg)) !)
    ;; Both lists and quotations start with OVER. Commit to the container
    ;; here and choose its content only after seeing the first item.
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
          '((:begin ?name ?start)) (raw) '((:end ?name ?end)))
    (---> (raw) '((:line ?kind ?name ?arg)) ! (raw))
    (--> (raw) (region ?nested) ! (raw))
    (--> (raw))
    *database*))

(defun inline-tokens ()
  ;; Lexical modes distinguish a literal > from a run ending a wide code.
  (loop with widths = nil while (look) for width = (car widths)
        collect
        (cond
          ((closing width) (incf *pos* width) (list :close (pop widths)))
          ((opener)
           (let* ((name (string (take)))
                  (size (length (scan (lambda (c) (char= c #\<))))))
             (when (> size 1)
               (unless (member (look) *white*) (fail "space after delimiter"))
               (spaces t))
             (push size widths)
             (list :open name size)))
          (t (let ((s (scan (lambda (c) (declare (ignore c))
                              (not (or (opener) (closing width)))))))
               (list :text (if (and width (> width 1) (closing width))
                               (string-right-trim *white* s) s)))))))

(defun inlines (s)
  (let ((*text* s) (*pos* 0))
    (labels ((render (node)
               (if (stringp node) node
                   (nested (lambda () (inline-node (second node) (mapcar #'render (third node))))))))
      (mapcar #'render (parse-tokens *grammar* 'inlines (inline-tokens))))))

(defun join-lines (lines)
  (format nil "~{~A~^~%~}" lines))

(defun paragraphs (s embedded)
  (let ((lines nil) (result nil) (active (not embedded)))
    (flet ((flush ()
             (when lines (push (join-lines (nreverse lines)) result) (setf lines nil))))
      (with-input-from-string (in s)
        (loop for raw = (read-line in nil) while raw
              for line = (string-right-trim '(#\Return) raw) do
          (cond ((every #'blankp line) (flush))
                ((and (uiop:string-prefix-p "=cut" line)
                      (or (= (length line) 4) (blankp (char line 4))))
                 (flush) (setf active nil))
                ((and (char= (char line 0) #\=) (not active))
                 (setf active t) (push line lines))
                (active (push line lines)))))
      (flush) (nreverse result))))

(defparameter *command-pattern*
  (compile-regexp-string "^=([^[:space:]]+)([[:space:]]+(.*))?$"))

(defun command (p)
  (when (and p (char= (char p 0) #\=))
    (let ((m (match-regexp *command-pattern* p)))
      (unless m (error "Malformed POD command ~S" p))
      (values (match-string m 1) (or (match-string m 3) "")))))

(defun paragraph-token (p index names)
  (multiple-value-bind (name arg) (command p)
    (cond ((null name) (list :line :leaf (if (blankp (char p 0)) :pre :p) p))
          ((handler-for name *block*) (list :line :leaf name arg))
          ;; Native Prolog atoms unify by EQL. Share equal names locally.
          ((equal name "begin") (list :begin (or (gethash arg names)
                                                 (setf (gethash arg names) arg)) index))
          ((equal name "end") (list :end (gethash arg names) index))
          ((equal name "over") (list :line :over name arg))
          ((equal name "back") (list :line :back name arg))
          ((equal name "item")
           (let* ((end (or (position-if #'blankp arg) (length arg)))
                  (marker (subseq arg 0 end))
                  (kind (cond ((equal marker "*") :ul)
                              ((fits *numbered-item* marker) :ol)
                              (t :dl))))
             (list :line :item kind
                   (if (eq kind :dl) arg (string-left-trim *white* (subseq arg end))))))
          (t (list :line :leaf name arg)))))

(defun leaf (name arg)
  (cond ((eq name :pre) (element :pre nil (element :code nil arg)))
        ((eq name :p) (list :element :p nil (inlines (substitute #\Space #\Newline arg))))
        ((handler-for name *block*) (funcall (handler-for name *block*) arg))
        ((member name '("pod" "encoding") :test #'equal) nil)
        ((equal name "for")
         (let* ((end (position-if (lambda (c) (member c *white*)) arg))
                (handler (handler-for (subseq arg 0 end) *block*)))
           (when handler (funcall handler (if end (string-left-trim *white* (subseq arg end)) "")))))
        ((member name '("head1" "head2" "head3" "head4" "head5" "head6") :test #'equal)
         (list :element (aref #(:h1 :h2 :h3 :h4 :h5 :h6) (1- (digit-char-p (char name 4)))) nil (inlines arg)))
        (t (error "Unknown POD command =~A" name))))

(defun document (tree source)
  ;; Invoke extensions only on the selected derivation, never during backtracking.
  (labels ((children (nodes) (remove nil (mapcar #'render nodes)))
           (items (kind entries)
             (loop for (label body) in entries
                   for text = (inlines label)
                   for content = (children body)
                   append (if (eq kind :dl)
                              (list (list :element :dt nil text) (list :element :dd nil content))
                              (list (list :element :li nil (append text content))))))
           (render (node)
             (destructuring-bind (tag arg &optional data end) node
               (ecase tag
                 (:leaf (leaf arg data))
                 (:list (nested (lambda () (list :element arg nil (items arg data)))))
                 (:quote (nested (lambda () (list :element :blockquote nil (children arg)))))
                 (:region
                  (let ((fn (handler-for arg *block*)))
                    (when fn
                      (funcall fn (format nil "~{~A~^~%~%~}"
                                          (coerce (subseq source (1+ data) end) 'list))))))))))
    (list :element :document nil (children tree))))

(defun parse-pod (string &key inline-commands block-commands embedded)
  "Parse standalone POD. Per-call command alists map names to node builders."
  (let* ((*inline* inline-commands) (*block* block-commands)
         (*text* (as-string string)) (*pos* 0)
         (source (coerce (paragraphs *text* embedded) 'vector))
         (names (make-hash-table :test #'equal))
         (tokens (loop for p across source for i from 0 collect (paragraph-token p i names))))
    (document (parse-tokens *grammar* 'blocks tokens) source)))

(defun pod-to-html5 (string &key inline-commands block-commands embedded (title "") fragment)
  "Parse POD into a document term and generate HTML5 from that term."
  (render-html5 (parse-pod string :inline-commands inline-commands
                                 :block-commands block-commands :embedded embedded)
                :title title :fragment fragment))
