# TOML

Load `ooparts/toml` with ASDF. `parse-toml` accepts a string or UTF-8
octets, returning ordered alists with string keys.

```lisp
(ooparts/toml:parse-toml "[server]
ports = [80, 443]
enabled = true")
;; => (("server" ("ports" . #(80 443)) ("enabled" . :TRUE)))
```

Arrays and arrays of tables become simple vectors. Booleans are `:true`
and `:false`. Dates and times retain their original strings, including
fractional precision and offset spelling. Special floats are `:inf`, `:-inf`
and `:nan`. Finite numeric values follow the [JSON reader](../json/README.md).
The parser tracks implicit, dotted and explicit tables and rejects duplicate
keys and conflicting extensions. It targets TOML 1.0. No serializer is included.

SBCL validation included `ooparts-tests/toml` and the TOML 1.0 manifest
of toml-test revision 96fd088. All 208 valid documents parsed and all 509
invalid documents failed. Value comparisons account for timestamp spelling
and the representations above. Invalid byte sequences may fail during decoding.
