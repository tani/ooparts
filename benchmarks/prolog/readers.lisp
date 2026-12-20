;;; Load with ASDF available and the repository on the source registry.
(dolist (name '("ooparts/json" "ooparts/toml" "ooparts/pod"))
  (asdf:load-system name))

(uiop:define-package #:ooparts-benchmarks/prolog/readers
  (:use #:cl)
  (:import-from #:ooparts/json #:parse-json)
  (:import-from #:ooparts/toml #:parse-toml)
  (:import-from #:ooparts/pod #:parse-pod))
(in-package #:ooparts-benchmarks/prolog/readers)

(defun measure (name reader input)
  (funcall reader input)
  (let ((times nil) (sizes nil))
    (dotimes (sample 7)
      #+sbcl (sb-ext:gc :full t)
      (let (#+sbcl (bytes (sb-ext:get-bytes-consed))
            (start (get-internal-run-time)))
        (dotimes (i 3) (funcall reader input))
        (push (/ (* 1000.0 (- (get-internal-run-time) start))
                 3 internal-time-units-per-second) times)
        #+sbcl (push (round (- (sb-ext:get-bytes-consed) bytes) 3) sizes)))
    (format t "~&~A: ~,2F CPU ms~@[ / ~D bytes allocated~] per parse~%"
            name (nth 3 (sort times #'<)) (nth 3 (sort sizes #'<)))))

(measure :json #'parse-json
         (format nil "[~{~A~^,~}]" (loop repeat 150 collect "{\"x\":[1,true,null]}")))
(measure :toml #'parse-toml
         (with-output-to-string (out)
           (dotimes (i 100) (format out "key~D = [{x=1},true]~%" i))))
(measure :pod #'parse-pod
         (with-output-to-string (out)
           (dotimes (i 80) (format out "=over~%~%=item * B<a I<b>>~%~%=back~%~%"))))
