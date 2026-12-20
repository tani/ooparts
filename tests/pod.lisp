(uiop:define-package #:ooparts-tests/pod
  (:use #:cl)
  (:import-from #:ooparts/utf8 #:encode-utf8)
  (:import-from #:ooparts/document #:element #:render-html5)
  (:import-from #:ooparts/pod #:parse-pod #:pod-to-html5)
  (:export #:run-tests))
(in-package #:ooparts-tests/pod)

(defun check-html-generation ()
  (let* ((source "=head1 A & B

B<one I<two>> L<link|https://example.org/?a=1&b=2>")
         (fragment "<h1>A &amp; B</h1><p><strong>one <em>two</em></strong> <a href=\"https://example.org/?a=1&amp;b=2\">link</a></p>")
         (page (concatenate 'string
                            "<!doctype html><html><head><meta charset=\"utf-8\"><title>"
                            "&lt;title&gt;</title></head><body>" fragment "</body></html>")))
    (assert (equal (render-html5 (parse-pod source) :fragment t) fragment))
    (assert (equal (pod-to-html5 (encode-utf8 source) :title "<title>") page)))
  (assert (equal (pod-to-html5 "" :fragment t) ""))
  (assert (equal (pod-to-html5 "skip

=note Q<raw>

Q<ok>" :embedded t :fragment t
             :block-commands (list (cons "note" (lambda (s) (element :aside nil s))))
             :inline-commands (list (cons "Q" (lambda (xs) (list :element :mark nil xs)))))
                 "<aside>Q&lt;raw&gt;</aside><p><mark>ok</mark></p>"))
  (let ((tree (element :div '((:attr :class "a&b") (:attr :title "\"c\""))
                       (element :br nil) (element :hr nil)
                       (element :a '((:attr :href "JavaScript:alert(1)") (:attr :id "ok")) "x"))))
    (assert (equal (render-html5 tree :fragment t)
                   "<div class=\"a&amp;b\" title=\"&quot;c&quot;\"><br><hr><a id=\"ok\">x</a></div>")))
  (dolist (bad (list (element :br nil "bad") (element :hr nil "bad")
                     (element :script nil "x") (element :p '((:attr :onclick "x")))
                     (element :a '((:attr :href "https://example.org" "extra")))
                     '(:element :div nil ?children)))
    (assert (handler-case (progn (render-html5 bad) nil) (error () t)))))

(defun check-character-grammar ()
  (assert (equal (pod-to-html5 "B<<< a > I<b> >>> L<B<x>|/local> E<0x26>"
                               :fragment t)
                 "<p><strong>a &gt; <em>b</em></strong> <a href=\"/local\"><strong>x</strong></a> &amp;</p>"))
  (assert (equal (pod-to-html5 "source

=pod

first
line
=cut
skip

=head2 More" :embedded t :fragment t)
                 "<p>first line</p><h2>More</h2>"))
  (assert (equal (pod-to-html5 "=over

=item Term

definition

=item Other

=back" :fragment t)
                 "<dl><dt>Term</dt><dd><p>definition</p></dd><dt>Other</dt><dd></dd></dl>"))
  (dolist (s '("E<0>" "E<0xD800>" "E<bad>" "B<<bad>>" "B<<< x >>"))
    (assert (handler-case (progn (parse-pod s) nil) (error () t))))
  (dolist (href '("JavaScript:bad" "x:y" "bad:" "foo\\bar" "https://bad url" "data:text/html,bad"))
    (assert (equal (render-html5 (element :a (list (list :attr :href href)) "x") :fragment t)
                   "<a>x</a>")))
  (dolist (href '("HTTPS://example.org/" "mailto:a@example.org" "#section" "../index"))
    (assert (equal (render-html5 (element :a (list (list :attr :href href)) "x") :fragment t)
                   (format nil "<a href=\"~A\">x</a>" href)))))

(defun run-tests ()
  (check-character-grammar)
  (check-html-generation)
  (assert (equal (parse-pod "L<x|https://example.org>")
                 '(:element :document nil
                   ((:element :p nil
                     ((:element :a ((:attr :href "https://example.org")) ("x"))))))))
  (assert (equal (render-html5 (parse-pod "=over

quoted

=back") :fragment t)
                 "<blockquote><p>quoted</p></blockquote>"))
  (let* ((calls 0)
         (handlers (list (cons "note" (lambda (s) (incf calls) s)))))
    (assert (equal (parse-pod "=begin note

=begin raw

B<source>

=end raw

=end note" :block-commands handlers)
                   '(:element :document nil ("=begin raw

B<source>

=end raw"))))
    (assert (= calls 1))
    (assert (handler-case (progn (parse-pod "=note unused

=back" :block-commands handlers) nil)
              (error () t)))
    (assert (= calls 1)))
  (dolist (bad '("=item * orphan" "=over

=item * a

=item 2. b

=back" "=begin a

=begin b

=end a

=end b" "B<< x >"))
    (assert (handler-case (progn (parse-pod bad) nil) (error () t))))
  (when (> char-code-limit #x65e5)
    (let* ((name (string (code-char #x65e5)))
           (source (format nil "ignored~%~%=~A ~A~%~%=cut" name name))
           (tree (parse-pod (encode-utf8 source) :embedded t
                            :block-commands (list (cons name (lambda (s) (element :p nil s)))))))
      (assert (equal tree (element :document nil (element :p nil name))))))
  (let ((tree (parse-pod "=head1 Title

B<hi I<x>> C<< a > b >> E<amp>

=note here

Q<ok>

=cut
ignored"
                :inline-commands (list (cons "Q" (lambda (xs) (list :element :mark nil xs))))
                :block-commands (list (cons "note" (lambda (s) (element :aside nil s)))))))
    (assert (equal (first (fourth tree)) '(:element :h1 nil ("Title"))))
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
                 '(:element :document nil ("a & b" "hello" (:element :p nil ("A" "B"))))))
  (dolist (s '("B<oops" "=over" "=back" "Q<not registered>" "=begin x

=end y"))
    (assert (handler-case (progn (parse-pod s) nil) (error () t))))
  t)
