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

The reader uses `ooparts/regexp` for number syntax and recursive descent
for containers. The independent grammar in
[tests/json.lisp](../../tests/json.lisp) demonstrates regexp tokenization
and `ooparts/prolog` DCGs for nested integer arrays. This approach works
for structural recognition. The direct reader avoids building a second
token list, tracks the input position and keeps Prolog out of the runtime
dependencies. TOML table declarations require additional state, and POD
handlers construct nodes as they consume paragraphs.

Validated on SBCL with `ooparts-tests/json` and the 283 required acceptance
and rejection cases in JSONTestSuite revision 1ef36fa.
