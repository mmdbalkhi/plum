EMACS ?= emacs
GUILE ?= guile

.PHONY: tangle test

tangle:
	$(EMACS) --batch -Q --eval '(progn (require (quote org)) (require (quote ob-tangle)) (let ((org-confirm-babel-evaluate nil)) (dolist (file (directory-files-recursively "docs" "\\.org$$")) (org-babel-tangle-file file))))'

test: tangle
	$(GUILE) -L lib --no-auto-compile tests/test-runner.scm
