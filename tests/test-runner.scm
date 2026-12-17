;;; Generated from docs/tests.org. Do not edit directly.
(use-modules (srfi srfi-64))
(use-modules (plum parser) (plum stream))
(use-modules (plum html))

(define runner (test-runner-simple))
(test-runner-current runner)

(test-begin "Plum")
(test-equal "Guile major version is 3"
  3
  (string->number (substring (version) 0 1)))

(test-equal "stream normalizes CRLF and lone CR without a phantom line"
  '((1 . "one") (2 . "") (3 . "three"))
  (string->lines "one\r\n\rthree\r"))

(test-equal "empty stream has no lines"
  '()
  (string->lines ""))

(test-equal "metadata keys are lowercase and values trimmed"
  '((metadata ("title" . "Plum") ("title" . "Second"))
    (ast)
    (diagnostics))
  (parse "#+TITLE:  Plum  \n#+title: Second\n"))

(test-equal "paragraphs join lines and retain source spans"
  '((metadata . ())
    (ast (paragraph "first\nsecond" 1 2)
         (paragraph "third" 4 4))
    (diagnostics . ()))
  (parse "first\nsecond\n\nthird\n"))

(test-equal "headings nest under the nearest preceding lower-depth heading"
  '((metadata . (("title" . "Demo")))
    (ast (heading 1 "Top" 3
                  ((paragraph "Intro" 4 4)
                   (heading 2 "Child" 5
                            ((paragraph "child text" 6 6)))))
         (heading 1 "Next" 7 ()))
    (diagnostics . ()))
  (parse "#+TITLE: Demo\n\n* Top\nIntro\n** Child\nchild text\n* Next"))

(test-equal "malformed metadata produces a line-accurate diagnostic"
  '((metadata ("title" . "Ok"))
    (ast (paragraph "ordinary text" 4 4))
    (diagnostics
     (diagnostic 3 1 "error" "malformed metadata directive")))
  (parse "#+TITLE: Ok\n\n#+BROKEN\nordinary text"))

(test-equal "HTML renders headings and paragraph children"
  "<h1>Title</h1>\n<p>Body</p>"
  (render-document (parse "* Title\nBody")))

(test-equal "HTML escapes all text markup characters"
  "<p>&amp; &lt; &gt; &quot; &#39;</p>"
  (render-document (parse "& < > \" '")))

(test-equal "HTML rendering an empty parser result returns an empty fragment"
  ""
  (render-document (parse "")))

(test-equal "HTML rendering a minimal AST ignores parser metadata"
  "<p>Body</p>"
  (render-document (parse "#+TITLE: Not emitted\nBody")))

(test-equal "HTML clamps heading depths above six"
  "<h1>Top</h1>\n<h6>Deep</h6>"
  (render-document (parse "* Top\n******* Deep")))
(test-end)

(exit (if (zero? (test-runner-fail-count runner)) 0 1))
