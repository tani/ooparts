# UTF-8

Load `ooparts/utf8` with ASDF. The codec uses native character codes as
Unicode scalar values. The available repertoire depends on the host Lisp.

~~~lisp
(ooparts/utf8:encode-utf8 "abc")  ; => #(97 98 99)
(ooparts/utf8:decode-utf8 #(97 98 99))  ; => "abc"
~~~

`as-string` passes through a string or decodes an octet vector.
Neither conversion changes line endings, normalizes text or removes a BOM.
NUL is a valid scalar. Overlong sequences, truncation, invalid continuations,
surrogates and out-of-range values signal `utf8-error`.
`utf8-error-position` gives the zero-based index of the offending character
or the leading byte of the malformed sequence.

The [regexp](../regexp/README.md), [JSON](../json/README.md),
[TOML](../toml/README.md) and [POD](../pod/README.md) readers accept both
input representations. Run the boundary and malformed sequence tests with
`(ooparts-tests/utf8:run-tests)` after loading the matching test system.
