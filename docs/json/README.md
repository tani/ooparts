# JSON

Load `ooparts/json` with ASDF. `parse-json` accepts a string or UTF-8 octets
and consumes one complete value. Errors signal Lisp conditions.

```lisp
(ooparts/json:parse-json "{\"a\":[1,true,null],\"b\":{}}")
;; => (("a" . #(1 :TRUE :NULL)) ("b"))
```

Objects are ordered alists with string keys. Duplicate keys are preserved.
Use `assoc` with `:test #'equal` to find the first pair. Arrays are simple
vectors. Empty objects, arrays, false and null are respectively `nil`, `#()`,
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
(--> (value (:object ?pairs)) '(:open-object) (members ?pairs) '(:close-object))
~~~

Separate rules for the first element and the comma tail disallow trailing
commas. A final traversal maps the tagged tree to alists and vectors.
Token lists and the intermediate tree add memory overhead for large documents.

Validated on SBCL with `ooparts-tests/json` and the 283 required acceptance
and rejection cases in JSONTestSuite revision 1ef36fa.
