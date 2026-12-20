# POD and document trees

Load `ooparts/pod` with ASDF. `parse-pod` takes a string or UTF-8 octets.
Use `:embedded t` to skip source before the first command. The standalone
default starts in documentation mode. Separate commands with blank lines.

```lisp
(let ((tree (ooparts/pod:parse-pod
              "=head1 Intro

Q<B<Important>>

=note Review this"
              :inline-commands
              (list (cons "Q" (lambda (children) (list :element :mark nil children))))
              :block-commands
              (list (cons "note" (lambda (s) (ooparts/document:element :aside nil s)))))))
  (ooparts/document:render-html5 tree :fragment t))
;; => "<h1>Intro</h1><p><mark><strong>Important</strong></mark></p><aside>Review this</aside>"
```

Each handler returns one node. Inline commands are single uppercase ASCII
letters and receive parsed children. Block handlers receive the raw argument
string, or the paragraph content of a matching `=begin`/`=end` or `=for`
target. Registrations apply only to the current call. Unknown targets are
skipped, including raw HTML. Unknown ordinary commands signal errors.

Supported constructs include headings 1 through 6, ordinary and verbatim
paragraphs, nested `=over`/`=item`/`=back` lists, `=pod`, `=cut`, `=encoding`
(input already decoded), and nested B, I, C, F, S, L, E, X and Z codes.
Multiple angle delimiters require surrounding whitespace. X and Z have
empty visible output. S produces a `pod-nobr` class for stylesheet use.
Entity support covers numeric references, lt, gt, amp, quot, sol, verbar
and nbsp. Links use literal targets. Perl manual and section resolution,
a full named entity catalog and lossless POD round trips are outside this subset.

## Reusing the tree

`ooparts/document` loads independently. A node is a string or
a fixed-arity Prolog term `(:element tag attributes children)`. Both
attributes and children are proper lists. Each attribute is an
`(:attr name value)` term with a keyword name and a string value.
The transparent root is `(:element :document nil children)`. The HTML5
writer consumes these terms directly.

```lisp
(ooparts/document:render-html5
 (ooparts/document:element :p '((:attr :class "intro")) "a & b")
 :title "Example")
```

The renderer emits a full HTML5 document by default. It escapes text, titles
and attributes, restricts elements and attributes to a fixed vocabulary,
and drops unsafe hrefs. Supported schemes are HTTP, HTTPS and mailto.
Handlers are trusted Lisp functions. Tests in `ooparts-tests/pod` cover
tree shape, escaping, UTF-8 commands, nesting, extensions and malformed input.

## Grammar

Two entry rules in the [DCG](../../src/pod.lisp) handle block structure
and inline markup. The block rules share logic variables for matching region
names and consistent list kinds. Raw regions retain paragraph spans so
handlers can access their original markup. Inline rules match opening and
closing widths and synthesize nested formatting nodes. Each phrase runs in
a private grammar database. Handlers run when projecting the chosen tree,
outside Prolog backtracking.

The block grammar cuts after the common `=over` token and then chooses
between a list and a quotation. Cutting to a list on `=over` alone would
incorrectly reject quotations.
