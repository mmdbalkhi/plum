;;; Generated from docs/tests.org. Do not edit directly.
(use-modules (srfi srfi-64))
(use-modules (plum parser) (plum stream))
(use-modules (plum html))
(use-modules (plum template))
(use-modules (plum site))
(use-modules (plum feeds))
(use-modules (ice-9 ftw) (ice-9 textual-ports))

(define runner (test-runner-simple))
(test-runner-current runner)

(define (site-test-parent path)
  (let ((length (string-length path)))
    (let loop ((index (- length 1)))
      (if (<= index 0)
          "/"
          (if (char=? (string-ref path index) #\/)
              (substring path 0 index)
              (loop (- index 1)))))))

(define (site-test-mkdir* path)
  (if (and (file-exists? path) (file-is-directory? path))
      path
      (begin
        (site-test-mkdir* (site-test-parent path))
        (mkdir path)
        path)))

(define (site-test-write-file path text)
  (site-test-mkdir* (site-test-parent path))
  (call-with-output-file path
    (lambda (port) (display text port))))

(define (site-test-read-file path)
  (call-with-input-file path get-string-all))

(define (site-test-contains? text needle)
  (let ((text-length (string-length text))
        (needle-length (string-length needle)))
    (let loop ((start 0))
      (and (<= (+ start needle-length) text-length)
           (or (string=? (substring text start (+ start needle-length)) needle)
               (loop (+ start 1)))))))

(define (site-test-write-config root config)
  (call-with-output-file (string-append root "/config.scm")
    (lambda (port) (write config port))))

(define (site-test-field record key)
  (cdr (assq key record)))

(define (site-test-page-by-url pages url)
  (let loop ((rest pages))
    (if (null? rest)
        (error "site test page not found" url)
        (if (string=? (site-test-field (car rest) 'url) url)
            (car rest)
            (loop (cdr rest))))))

(define (site-test-raises? thunk)
  (catch #t
    (lambda () (thunk) #f)
    (lambda arguments #t)))

(define (site-test-remove-tree path)
  (let ((attributes (lstat path)))
    (if (eq? (stat:type attributes) 'directory)
        (begin
          (for-each
           (lambda (name)
             (if (not (or (string=? name ".") (string=? name "..")))
                 (site-test-remove-tree (string-append path "/" name))))
           (scandir path))
          (rmdir path))
        (delete-file path))))

(define (site-test-project)
  (let ((root (mkdtemp "/tmp/plum-site-test-XXXXXX")))
    (site-test-mkdir* (string-append root "/content"))
    root))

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

(test-equal "template preserves plain HTML outside expressions"
  "<main><p>Plain & HTML</p></main>"
  (render-template "<main><p>Plain & HTML</p></main>"
                   '((page . ()) (site . ()) (helpers . ()))))

(test-equal "template escapes all five special characters in string expressions"
  "<p>&amp; &lt; &gt; &quot; &#39;</p>"
  (render-template "<p>{{ page.value }}</p>"
                   '((page . ((value . "& < > \" '")))
                     (site . ())
                     (helpers . ()))))

(test-equal "template serializes SXML elements, attributes, and HTML void tags"
  "<div class=\"box\">A &amp; &lt; &gt; &quot; &#39;<br><img alt=\"&quot;&#39;\"></div>"
  (let ((tree '(div (@ (class "box"))
                    "A & < > \" '"
                    (br)
                    (img (@ (alt "\"'"))))))
    (render-template "{{ page.fragment }}"
                     `((page . ((fragment . ,tree)))
                       (site . ())
                       (helpers . ())))))

(test-equal "template helpers receive only resolved page and site values"
  "Plum at Garden"
  (render-template "{{ helpers.label(page.title, site.name) }}"
                   `((page . ((title . "Plum")))
                     (site . ((name . "Garden")))
                     (helpers . ((label . ,(lambda (title name)
                                             (string-append title " at " name))))))))

(test-equal "template inserts explicitly marked raw HTML without escaping"
  "<strong>A & B</strong>"
  (render-template "{{ page.fragment }}"
                   `((page . ((fragment . ,(raw-html "<strong>A & B</strong>"))))
                     (site . ())
                     (helpers . ()))))

(test-assert "template rejects unclosed expressions"
  (catch #t
    (lambda ()
      (render-template "{{ page.title"
                       '((page . ()) (site . ()) (helpers . ())))
      #f)
    (lambda arguments #t)))

(test-assert "template rejects Scheme forms instead of evaluating them"
  (catch #t
    (lambda ()
      (render-template "{{ (system \"false\") }}"
                       '((page . ()) (site . ()) (helpers . ())))
      #f)
    (lambda arguments #t)))

(test-equal "site uses config defaults and writes a complete page"
  '("/about/" "about/index.html" "About" #f
    "<!doctype html>\n<html><head><meta charset=\"utf-8\"><title>About</title></head><body><h1>About heading</h1>\n<p>Hello</p></body></html>\n"
    #f #f)
  (let ((root (site-test-project)))
    (site-test-write-file
     (string-append root "/content/about.org")
     "#+TITLE: About\n\n* About heading\nHello\n")
    (let* ((pages (build-site root))
           (page (car pages))
           (result
            (list (site-test-field page 'url)
                  (site-test-field page 'output-path)
                  (site-test-field page 'title)
                  (site-test-field page 'template)
                  (site-test-read-file
                   (string-append root "/output/about/index.html"))
                  (file-exists? (string-append root "/output/sitemap.xml"))
                  (file-exists? (string-append root "/output/feed.xml")))))
      (site-test-remove-tree root)
      result)))

(test-equal "site maps pages for all URL styles"
  '(("/about/" "about/index.html")
    ("/about" "about")
    ("/about.html" "about.html"))
  (let ((root (site-test-project)))
    (site-test-write-file
     (string-append root "/content/about.org")
     "#+TITLE: About\n")
    (let ((result
           (map
            (lambda (style)
              (site-test-write-config root `((url-style . ,style)))
              (let ((page (car (build-site root))))
                (list (site-test-field page 'url)
                      (site-test-field page 'output-path))))
            '(directory extensionless html))))
      (site-test-remove-tree root)
      result)))

(test-equal "site URL metadata overrides the route and joins canonical base URL"
  '("/company/team/" "company/team/index.html"
    "https://example.test/company/team/")
  (let ((root (site-test-project)))
    (site-test-write-config
     root
     '((url-style . directory)
       (base-url . "https://example.test/")))
    (site-test-write-file
     (string-append root "/content/about.org")
     "#+PLUM_URL: /company/team\n#+TITLE: Team\n")
    (let* ((page (car (build-site root)))
           (result
            (list (site-test-field page 'url)
                  (site-test-field page 'output-path)
                  (site-test-field page 'canonical-url))))
      (site-test-remove-tree root)
      result)))

(test-equal "site excludes drafts, copies static files, and removes stale output"
  '(1 #f "body { color: red; }\n" #f #f)
  (let ((root (site-test-project)))
    (site-test-write-file
     (string-append root "/content/published.org")
     "#+TITLE: Published\n#+DATE: 2026-12-01\n\nBody\n")
    (site-test-write-file
     (string-append root "/content/draft.org")
     "#+TITLE: Draft\n#+DRAFT: yes\n\nNot published\n")
    (site-test-write-file
     (string-append root "/static/assets/site.css")
     "body { color: red; }\n")
    (site-test-write-file (string-append root "/output/stale.txt") "stale")
    (site-test-write-file (string-append root "/output/old/page.html") "old")
    (let* ((pages (build-site root))
           (page (car pages))
           (result
            (list (length pages)
                  (site-test-field page 'draft?)
                  (site-test-read-file
                   (string-append root "/output/assets/site.css"))
                  (file-exists? (string-append root "/output/stale.txt"))
                  (file-exists? (string-append root "/output/old/page.html")))))
      (site-test-remove-tree root)
      result)))

(test-assert "site rejects invalid or malformed configuration before cleaning"
  (let ((root (site-test-project)))
    (site-test-write-file (string-append root "/output/stale.txt") "keep")
    (site-test-write-config root '((url-style . "directory")))
    (let ((invalid-style? (site-test-raises? (lambda () (build-site root)))))
      (site-test-write-config root '((unknown-key . "value")))
      (let ((unknown-key? (site-test-raises? (lambda () (build-site root)))))
        (site-test-write-file (string-append root "/config.scm") "(")
        (let ((malformed? (site-test-raises? (lambda () (build-site root))))
              (stale-remains? (file-exists? (string-append root "/output/stale.txt"))))
          (site-test-remove-tree root)
          (and invalid-style? unknown-key? malformed? stale-remains?))))))

(test-assert "site refuses unsafe output paths without deleting project files"
  (let ((root (site-test-project)))
    (site-test-write-file (string-append root "/keep.txt") "safe")
    (let ((unsafe-paths
           (map
            (lambda (path)
              (site-test-write-config root `((output-dir . ,path)))
              (site-test-raises? (lambda () (build-site root))))
            '("." "/" ".."))))
      (site-test-write-config root '((output-dir . "output-link")))
      (symlink (string-append root "/content")
               (string-append root "/output-link"))
      (let ((symlink-rejected?
             (site-test-raises? (lambda () (build-site root))))
            (project-file-remains?
             (file-exists? (string-append root "/keep.txt"))))
        (site-test-remove-tree root)
        (and (not (memq #f unsafe-paths))
             symlink-rejected?
             project-file-remains?)))))

(test-assert "site rejects unsafe feed paths and missing feed base URLs before cleaning"
  (let ((root (site-test-project)))
    (site-test-write-file (string-append root "/output/stale.txt") "keep")
    (site-test-write-config root '((sitemap-enabled . #t)))
    (let ((missing-base?
           (site-test-raises? (lambda () (build-site root)))))
      (site-test-write-config
       root
       '((base-url . "https://example.test")
         (sitemap-enabled . #t)
         (sitemap-path . "../outside.xml")))
      (let ((unsafe-path?
             (site-test-raises? (lambda () (build-site root))))
            (stale-remains?
             (file-exists? (string-append root "/output/stale.txt"))))
        (site-test-write-config
         root
         '((base-url . "https://example.test")
           (sitemap-enabled . #t)
           (sitemap-path . "about/index.html")))
        (site-test-write-file
         (string-append root "/content/about.org")
         "#+TITLE: About\n")
        (let ((collision?
               (site-test-raises? (lambda () (build-site root))))
              (stale-still-remains?
               (file-exists? (string-append root "/output/stale.txt"))))
          (site-test-remove-tree root)
          (and missing-base? unsafe-path? stale-remains?
               collision? stale-still-remains?))))))

(test-equal "sitemap escapes canonical URLs and omits invalid lastmod values"
  (string-append
   "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
   "<urlset xmlns=\"http://www.sitemaps.org/schemas/sitemap/0.9\">\n"
   "  <url>\n"
   "    <loc>https://example.test/a?one=1&amp;two=&quot;&lt;tag&gt;&apos;</loc>\n"
   "    <lastmod>2026-06-02</lastmod>\n"
   "  </url>\n"
   "  <url>\n"
   "    <loc>https://example.test/invalid</loc>\n"
   "  </url>\n"
   "</urlset>\n")
  (generate-sitemap
   '((sitemap-enabled . #t))
   (list
    '((canonical-url . "https://example.test/a?one=1&two=\"<tag>'")
      (date . "2026-06-02"))
    '((canonical-url . "https://example.test/invalid")
      (date . "2026-02-31")))))

(test-equal "disabled sitemap and RSS generators return #f"
  '(#f #f)
  (list
   (generate-sitemap '((sitemap-enabled . #f)) '())
   (generate-rss '((rss-enabled . #f)) '())))

(test-equal "RSS sorts newest first, applies its limit, escapes XML, and formats UTC dates"
  (string-append
   "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
   "<rss version=\"2.0\">\n"
   "  <channel>\n"
   "    <title>News &amp; &quot;Posts&quot;</title>\n"
   "    <link>https://example.test</link>\n"
   "    <description>Site &lt;updates&gt; &apos;weekly&apos;</description>\n"
   "    <item>\n"
   "      <title>New &amp; &lt;Post&gt; &quot;ok&quot; &apos;yes&apos;</title>\n"
   "      <link>https://example.test/new?one=1&amp;two=&quot;&lt;x&gt;&apos;</link>\n"
   "      <description>A &amp; B &lt;C&gt; &quot;D&quot; &apos;E&apos;</description>\n"
   "      <pubDate>Tue, 02 Jun 2026 00:00:00 GMT</pubDate>\n"
   "    </item>\n"
   "    <item>\n"
   "      <title>Middle</title>\n"
   "      <link>https://example.test/middle/</link>\n"
   "      <description></description>\n"
   "      <pubDate>Thu, 01 Jan 2026 00:00:00 GMT</pubDate>\n"
   "    </item>\n"
   "  </channel>\n"
   "</rss>\n")
  (generate-rss
   '((rss-enabled . #t)
     (rss-limit . 2)
     (site-title . "News & \"Posts\"")
     (site-description . "Site <updates> 'weekly'")
     (base-url . "https://example.test"))
   (list
    '((canonical-url . "https://example.test/old/")
      (title . "Old")
      (date . "2025-01-02")
      (description . #f))
    '((canonical-url . "https://example.test/new?one=1&two=\"<x>'")
      (title . "New & <Post> \"ok\" 'yes'")
      (date . "2026-06-02")
      (description . "A & B <C> \"D\" 'E'"))
    '((canonical-url . "https://example.test/middle/")
      (title . "Middle")
      (date . "2026-01-01")
      (description . #f))
    '((canonical-url . "https://example.test/invalid/")
      (title . "Invalid")
      (date . "2026-02-31")
      (description . "not published")))))

(test-assert "site writes enabled feeds to configured paths and excludes drafts"
  (let ((root (site-test-project)))
    (site-test-write-config
     root
     '((base-url . "https://example.test")
       (site-title . "Example")
       (site-description . "Example updates")
       (sitemap-enabled . #t)
       (sitemap-path . "metadata/sitemap.xml")
       (rss-enabled . #t)
       (rss-path . "feeds/posts.xml")
       (rss-limit . 1)))
    (site-test-write-file
     (string-append root "/content/published.org")
     "#+TITLE: Published\n#+DATE: 2026-06-02\n\nPublished body\n")
    (site-test-write-file
     (string-append root "/content/draft.org")
     "#+TITLE: Draft\n#+DATE: 2026-06-03\n#+DRAFT: yes\n\nDraft body\n")
    (let* ((pages (build-site root))
           (sitemap
            (site-test-read-file
             (string-append root "/output/metadata/sitemap.xml")))
           (rss
            (site-test-read-file
             (string-append root "/output/feeds/posts.xml")))
           (result
            (and (= (length pages) 1)
                 (site-test-contains? sitemap "https://example.test/published/")
                 (not (site-test-contains? sitemap "/draft/"))
                 (site-test-contains? rss "Published")
                 (not (site-test-contains? rss "Draft")))))
      (site-test-remove-tree root)
      result)))

(test-end)

(exit (if (zero? (test-runner-fail-count runner)) 0 1))
