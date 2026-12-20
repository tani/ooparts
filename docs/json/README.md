# JSON

Load `ooparts/json` with ASDF. `parse-json` accepts a string or UTF-8 octets
and consumes one complete value. Errors signal Lisp conditions.

```lisp
(ooparts/json:parse-json "{\"a\":[1,true,null],\"b\":{}}")
;; => (:object ((:field "a" (:array (1 :true :null))) (:field "b" (:object nil))))
```

JSON and [TOML](../toml/README.md) share ground terms in the native
Prolog term model. Objects are `(:object fields)` and arrays are
`(:array values)`. Both arguments are proper lists. Each field is
`(:field key value)`, with a string key. The JSON reader preserves order
and duplicate keys. Empty objects, empty arrays, false and null have distinct
representations, respectively `(:object nil)`, `(:array nil)`,
`:false` and `:null`. Integers are exact. Fractional and exponent forms
use double floats and are subject to host limits. The decimal scale is
limited to 10,000 in magnitude and nesting to 256. Unpaired surrogates fail.

## Grammar

The [production DCG](../../src/json.lisp) lives in a private
`ooparts/prolog` database. The lexer validates numbers with
`ooparts/regexp` and decodes strings. The `value` rule synthesizes
the tree while consuming the entire token stream via `phrase`.
For example, the object production binds the list of key/value pairs.

~~~lisp
(--> (value (:object ?pairs)) '(:open-object) ! (members ?pairs) '(:close-object))
~~~

Separate rules for the first element and the comma tail disallow trailing
commas. The cut after the opening brace discards the remaining value
alternatives. The DCG output is returned directly.
Token lists and the intermediate tree add memory overhead for large documents.

Validated on SBCL with `ooparts-tests/json` and the 283 required acceptance
and rejection cases in JSONTestSuite revision 1ef36fa.

## Matching the result

Use a DCG terminal pattern to extract values from either reader. Bind
string keys to variables and compare them with `equal` in Lisp. Independent
strings with identical content need not be identical native Prolog atoms.

~~~lisp
(let ((tree (ooparts/json:parse-json "{\"x\":[1,2]}")))
  (ooparts/prolog:phrase
   ''((:object ((:field ?key (:array (?a ?b))))))
   (list tree) nil :database (ooparts/prolog:make-database)))
;; => (((?KEY . "x") (?A . 1) (?B . 2)))
~~~
