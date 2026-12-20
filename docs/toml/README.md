# TOML

Load `ooparts/toml` with ASDF. `parse-toml` accepts a string or UTF-8
octets, returning the [same Prolog terms as JSON](../json/README.md).

```lisp
(ooparts/toml:parse-toml "[server]
ports = [80, 443]
enabled = true")
;; => (:object ((:field "server"
;;               (:object ((:field "ports" (:array (80 443)))
;;                         (:field "enabled" :true))))))
```

Arrays and arrays of tables use `(:array values)`. Booleans are `:true`
and `:false`. Dates and times retain their original strings, including
fractional precision and offset spelling. Special floats are `:inf`, `:-inf`
and `:nan`. Finite numeric values follow the [JSON reader](../json/README.md).
The parser tracks implicit, dotted and explicit tables and rejects duplicate
keys and conflicting extensions. It targets TOML 1.0. No serializer is included.

SBCL validation included `ooparts-tests/toml` and the TOML 1.0 manifest
of toml-test revision 96fd088. All 208 valid documents parsed and all 509
invalid documents failed. Value comparisons account for timestamp spelling
and the representations above. Invalid byte sequences may fail during decoding.

## Grammar

The [DCG](../../src/toml.lisp) uses a private Prolog database. The lexer
distinguishes key spelling from value spelling so that in `1.2 = 1.2`
the left side supplies two key tokens and the right side one float.
The document rule synthesizes ordered bindings and table declarations.
Array and inline-table productions enforce their separate comma and newline
rules. After a complete parse, a semantic pass checks declaration history,
resolves array-of-table ownership and emits ordered object terms. Each
table maintains a key index and a separate insertion order. Cuts following
distinct header tokens select the declaration kind. Inside an array a
comma allows a closing bracket, while inside an inline table it requires
another binding.
