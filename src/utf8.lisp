(uiop:define-package #:ooparts/utf8
  (:use #:cl)
  (:export #:encode-utf8 #:decode-utf8 #:scalar-p #:as-string
           #:utf8-error #:utf8-error-position))
(in-package #:ooparts/utf8)

(define-condition utf8-error (error)
  ((position :initarg :position :reader utf8-error-position))
  (:report (lambda (condition out)
             (format out "Invalid UTF-8 or unsupported scalar at index ~D."
                     (utf8-error-position condition)))))

(defun scalar-p (n)
  (and (typep n '(integer 0 #x10ffff)) (not (<= #xd800 n #xdfff))))

(defun encode-utf8 (s)
  "Encode a string to a fresh octet vector without a BOM."
  (check-type s string)
  (let ((out (make-array (length s) :element-type '(unsigned-byte 8)
                                     :adjustable t :fill-pointer 0)))
    (flet ((put (byte) (vector-push-extend byte out)))
      (loop for c across s for i from 0 for n = (char-code c)
            for extra = (cond ((< n #x80) 0) ((< n #x800) 1) ((< n #x10000) 2) (t 3))
            do (unless (scalar-p n) (error 'utf8-error :position i))
               (put (logior (aref #(0 #xc0 #xe0 #xf0) extra) (ash n (* -6 extra))))
               (loop for k downfrom (1- extra) to 0
                     do (put (logior #x80 (ldb (byte 6 (* k 6)) n))))))
    (subseq out 0)))

(defun decode-utf8 (bytes)
  "Reject malformed, truncated, overlong and non-scalar sequences."
  (check-type bytes vector)
  (let ((i 0) (end (length bytes)))
    (with-output-to-string (out)
      ;; Keep every read inside its bounds check, including on CLISP.
      (loop while (< i end) do
        (let* ((start i)
               (first (aref bytes i))
               (extra (typecase first
                        ((integer 0 127) 0) ((integer #xc2 #xdf) 1)
                        ((integer #xe0 #xef) 2) ((integer #xf0 #xf4) 3)
                        (t (error 'utf8-error :position start))))
               (n (logand first (aref #(#x7f #x1f #xf #x7) extra))))
          (incf i)
          (when (> (+ i extra) end)
            (error 'utf8-error :position start))
          (loop repeat extra do
            (let ((b (aref bytes i)))
              (unless (typep b '(integer #x80 #xbf))
                (error 'utf8-error :position start))
              (setf n (+ (ash n 6) (logand b 63)))
              (incf i)))
          (unless (and (>= n (aref #(0 #x80 #x800 #x10000) extra))
                       (scalar-p n) (< n char-code-limit) (code-char n))
            (error 'utf8-error :position start))
          (write-char (code-char n) out))))))

(defun as-string (input)
  "Accept a native string or a UTF-8 octet vector."
  (if (stringp input) input (decode-utf8 input)))
