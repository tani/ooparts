(uiop:define-package #:ooparts-tests/toml
  (:use #:cl)
  (:import-from #:ooparts/toml #:parse-toml)
  (:export #:run-tests))
(in-package #:ooparts-tests/toml)

(defun run-tests ()
  (assert (equalp (parse-toml "a.'b.c' = [0x1f, 1_000, {x=true}, # comment
  1.5,]
[[fruit]]
name='kiwi'
[fruit.info]
date=2024-02-29
[[fruit]]
name=\"\"\"apple\"\"\"")
                  '(("a" ("b.c" . #(31 1000 (("x" . :true)) 1.5d0)))
                    ("fruit" . #((("name" . "kiwi") ("info" ("date" . "2024-02-29")))
                                 (("name" . "apple")))))))
  (assert (equal (parse-toml "a = \"\"\"
one \\
  two\"\"\"") '(("a" . "one two"))))
  (dolist (s '("x=01" "x=2025-02-29" "x={a=1,}" "x=2 x=3" "a=1
a=2" "a={}
a.b=1" "[a]
[a]" "a.b=1
[a]"))
    (assert (handler-case (progn (parse-toml s) nil) (error () t))))
  t)
