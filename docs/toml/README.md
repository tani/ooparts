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

The [character DCG](../../src/toml.lisp) chooses the key or value
production from the syntactic context. In `1.2 = 1.2` the left side
produces two path components and the right side one float. JSON and TOML
share [lexical rules](../../src/parsing.lisp). TOML also handles multiline
strings, line folding, comments and calendar constraints. Arrays permit
trailing commas. Inline tables require a binding after each comma.

`rows` threads the current header path and the root table through the
document. `change` turns a statement into an edit. The `table-edit` DCG
consumes the old field list and synthesizes a new one. Keys are character
lists during this step, so unification recognizes equal spellings, including
escaped keys. The cut following a matching field prevents a failed update
from being retried as a fresh insertion. A Prolog relation checks which
table states can be extended. The final DCG emits ordered fields with string
keys and reverses the internal newest-first order of table arrays.

An edit scans up to the matching field and shares the remaining suffix.
Inserting many distinct keys in one wide table takes quadratic work.
