;;;; -*- Mode: LISP; Syntax: COMMON-LISP; coding: utf-8 -*-
;;;;
;;;; Polyfill manifest for Miser: the Quicklisp projects whose release
;;;; does not know Miser yet, each at the commit that adds it.  The set is
;;;; the one the common-lisp.net edition of the Miser image carries
;;;; (cl-docker-images/miser, CLNET-EDITION.md).  See egcl.sexp for what
;;;; the fields mean.
;;;;
;;;; Most commits are the heads of open pull requests, so the :source is
;;;; the upstream repository itself and the :commit a full SHA: no branch
;;;; there reaches it, and GitHub serves it by name.  A pull request that
;;;; moves on is taken by changing the :commit here and bumping :version.

(:lisp "miser"
 :version "2026-12-22"
 :feature :miser
 :note "Upstream repositories at the pull requests that add Miser, or at the merge."
 :entries
 (;; --- merged upstream, not in a Quicklisp release yet ---
  (:project "trivial-features" :source "https://github.com/trivial-features/trivial-features" :commit "a0cac2580de8e4a129485ccf08276a996958fdc0"
   :why "accepts Miser, which has the features it asks for" :upstream "merged: trivial-features/trivial-features#30"
   :retire-when "the stock release loads on miser")
  (:project "trivial-garbage" :source "https://github.com/trivial-garbage/trivial-garbage" :commit "888b2d64a1c615b3e8dcaee0de244374641a0357"
   :why "weak pointers, weak hash tables and finalizers" :upstream "merged: trivial-garbage/trivial-garbage#30"
   :retire-when "the stock release loads and its tests pass on miser")
  ;; --- open pull requests ---
  (:project "bordeaux-threads" :source "https://github.com/sionescu/bordeaux-threads" :commit "4db742535e286da0b5c8329c54f70568921ae407"
   :why "adds Miser to both APIs; the stock release stops with 'This implementation is unsupported'" :upstream "open: sionescu/bordeaux-threads#141"
   :retire-when "the stock release loads and its tests pass on miser")
  (:project "cffi" :source "https://github.com/cffi/cffi" :commit "ae9588fb361ea0e91088548191fe24bf4632d453"
   :why "the Miser backend, structures by value included" :upstream "open, still changing in review: cffi/cffi#447"
   :retire-when "the stock release loads and its tests pass on miser")
  (:project "cl-fad" :source "https://github.com/edicl/cl-fad" :commit "f270954b78999535a81bde27ba5f5f12b2212435"
   :why "directory functions and temporary files" :upstream "open: edicl/cl-fad#42"
   :retire-when "the stock release loads and its tests pass on miser")
  (:project "global-vars" :source "https://github.com/sharplispers/global-vars" :commit "5f58d7f12900eeca35213d3f3bbe15921b10d333"
   :why "Miser's global variables" :upstream "open: sharplispers/global-vars#2"
   :retire-when "the stock release loads on miser")
  (:project "trivial-backtrace" :source "https://github.com/hraban/trivial-backtrace" :commit "93e33b4b30b2b23d8ef12c5905c87855a37c2985"
   :why "Miser's backtraces" :upstream "open: hraban/trivial-backtrace#18"
   :retire-when "the stock release loads and its tests pass on miser")
  (:project "trivial-gray-streams" :source "https://github.com/trivial-gray-streams/trivial-gray-streams" :commit "8dd66ad7ce9bd755d7ed8a7c6b1cdb7207a525a7"
   :why "Gray streams" :upstream "open: trivial-gray-streams/trivial-gray-streams#21"
   :retire-when "the stock release loads and its tests pass on miser")
  (:project "usocket" :source "https://github.com/usocket/usocket" :commit "6b3d728eaa75ce93531db357b3b42bd4a97e0fee"
   :why "the Miser backend and the socket timeouts Hunchentoot sets" :upstream "open: usocket/usocket#155"
   :retire-when "the stock release loads and its tests pass on miser")
  ;; --- candidates without a public home yet (listed, not built) ---
  (:project "hunchentoot" :source nil :commit "cl-docker-images/miser a18a208, clnet-libraries/hunchentoot.patch"
   :why "sets a connection's timeouts on Miser; without it Hunchentoot loads and listens, then fails on the first connection with 'SET-TIMEOUTS is not yet implemented'" :upstream :not-submitted
   :retire-when "published somewhere public, then: the stock release loads and serves a page on miser")))
