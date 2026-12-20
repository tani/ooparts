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

## Translating POD to HTML5

The POD DCGs parse paragraphs and inline commands into a document term.
The [HTML5 DCG](../../src/document.lisp) then runs in generation mode.
Use the combined entry point or keep the intermediate term for another
consumer.

~~~lisp
(ooparts/pod:pod-to-html5 "B<Hello> & I<world>" :fragment t)
;; => "<p><strong>Hello</strong> &amp; <em>world</em></p>"

(let ((tree (ooparts/pod:parse-pod "B<Hello> & I<world>")))
  (ooparts/document:render-html5 tree :title "Greeting"))
~~~

The combined entry point passes `:embedded`, `:block-commands` and
`:inline-commands` to `parse-pod`, then `:title` and `:fragment` to
`render-html5`. Both paths use the same intermediate term.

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

The [POD grammar](../../src/pod.lisp) runs in a private Prolog database.
Lisp reads physical lines. The `lines` and `paragraphs` DCGs classify them,
switch between source and documentation, and combine continuations.
The `tokens` grammar recognizes commands with `ooparts/regexp` and Prolog
predicates. The `document` grammar validates blocks, nesting, region names
and list kinds through the end marker. A cut then commits to this structure
before the `translate` grammar generates document nodes.

The common `=over` prefix introduces both lists and quotations. A second
decision after that prefix distinguishes them. List items use a difference
list so their inline label can share a tail with the translated block body.
Definition lists instead emit adjacent `dt` and `dd` elements.

Inline rules consume characters. Opening and closing delimiters share
a width represented by one list cell per angle bracket. A lookahead
predicate leaves the input tail unchanged. Prolog clauses map formatting
codes to elements, resolve entities and dispatch registered handlers.
The link DCG separates a formatted label from its literal destination.

Callbacks receive native Lisp values. A malformed block structure prevents
handler invocation. Individual inline commands are processed while generating
the document, so callbacks should tolerate a later inline error.

## Generating HTML with a DCG

The HTML grammar takes a ground tree and a page mode. Calling
`phrase` with an unbound output list and an empty remainder produces
strings and characters in document order. The same variable carries the validated
tag name from the opening tag to the closing tag. Attributes and children
are separate recursive productions. For example, the ordinary element rule
generates these terminals and nonterminals.

~~~lisp
(--> (node (:element ?tag ?attrs ?children)) !
     (do (tag-name ?tag ?name))
     '("<" ?name) (attributes ?attrs) '(">")
     (content ?tag ?name ?children))
~~~

The transparent document rule precedes this rule. The content rules for
`br` and `hr` commit before checking that the child list is empty.
Prolog predicates restrict element and attribute names. An href DCG checks
the scheme and every remaining character. Unsafe hrefs produce no terminals.
A text span with no HTML metacharacters can pass through unchanged. The
escape DCG handles other spans. Only the selected answer is written to
the result string.
