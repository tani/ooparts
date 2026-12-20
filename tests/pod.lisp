(uiop:define-package #:ooparts-tests/pod
  (:use #:cl)
  (:import-from #:ooparts/utf8 #:encode-utf8)
  (:import-from #:ooparts/document #:element #:render-html5)
  (:import-from #:ooparts/pod #:parse-pod)
  (:export #:run-tests))
(in-package #:ooparts-tests/pod)

(defun run-tests ()
  (when (> char-code-limit #x65e5)
    (let* ((name (string (code-char #x65e5)))
           (source (format nil "ignored~%~%=~A ~A~%~%=cut" name name))
           (tree (parse-pod (encode-utf8 source) :embedded t
                            :block-commands (list (cons name (lambda (s) (element :p nil s)))))))
      (assert (equal tree (list :document nil (list :p nil name))))))
  (let ((tree (parse-pod "=head1 Title

B<hi I<x>> C<< a > b >> E<amp>

=note here

Q<ok>

=cut
ignored"
                :inline-commands (list (cons "Q" (lambda (xs) (list* :mark nil xs))))
                :block-commands (list (cons "note" (lambda (s) (element :aside nil s)))))))
    (assert (equal (third tree) '(:h1 nil "Title")))
    (assert (equal (render-html5 tree :fragment t)
                   "<h1>Title</h1><p><strong>hi <em>x</em></strong> <code>a &gt; b</code> &amp;</p><aside>here</aside><p><mark>ok</mark></p>")))
  (assert (equal (render-html5 (parse-pod "=over

=item * one

=over

=item 1. two

=back

=back") :fragment t) "<ul><li>one<ol><li>two</li></ol></li></ul>"))
  (let ((html (render-html5 (parse-pod "L<x|javascript:bad> <script>

  B<literal>") :title "<test>")))
    (assert (search "<title>&lt;test&gt;</title>" html))
    (assert (search "<a>x</a> &lt;script&gt;" html))
    (assert (search "  B&lt;literal&gt;" html)))
  (assert (equal (parse-pod "=begin note

a & b

=end note

=for note hello

E<0x41>E<66>" :block-commands (list (cons "note" #'identity)))
                 '(:document nil "a & b" "hello" (:p nil "A" "B"))))
  (dolist (s '("B<oops" "=over" "=back" "Q<not registered>" "=begin x

=end y"))
    (assert (handler-case (progn (parse-pod s) nil) (error () t))))
  t)
