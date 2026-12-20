(uiop:define-package #:ooparts-tests/toml
  (:use #:cl)
  (:import-from #:ooparts/json #:parse-json)
  (:import-from #:ooparts/toml #:parse-toml)
  (:export #:run-tests))
(in-package #:ooparts-tests/toml)

(defun run-tests ()
  ;; Equivalent JSON and TOML data have the same ground term.
  (assert (equal (parse-toml "1.2 = [1.2, {a.b = [true,]}]")
                 (parse-json "{\"1\":{\"2\":[1.2,{\"a\":{\"b\":[true]}}]}}")))
  (assert (equal (parse-toml "") '(:object nil)))
  (dolist (s '("x=[1,,2]" "x={a=1
,b=2}" "x={a=1,a=2}" "[[a]" "a..b=2"))
    (assert (handler-case (progn (parse-toml s) nil) (error () t))))
  (assert (equalp (parse-toml "a.'b.c' = [0x1f, 1_000, {x=true}, # comment
  1.5,]
[[fruit]]
name='kiwi'
[fruit.info]
date=2024-02-29
[[fruit]]
name=\"\"\"apple\"\"\"")
                  '(:object
                    ((:field "a" (:object ((:field "b.c" (:array (31 1000 (:object ((:field "x" :true))) 1.5d0))))))
                     (:field "fruit"
                      (:array ((:object ((:field "name" "kiwi")
                                         (:field "info" (:object ((:field "date" "2024-02-29"))))))
                               (:object ((:field "name" "apple"))))))))))
  (assert (equal (parse-toml "a = \"\"\"
one \\
  two\"\"\"") '(:object ((:field "a" "one two")))))
  (dolist (s '("x=01" "x=2025-02-29" "x={a=1,}" "x=2 x=3" "a=1
a=2" "a={}
a.b=1" "[a]
[a]" "a.b=1
[a]"))
    (assert (handler-case (progn (parse-toml s) nil) (error () t))))
  t)
