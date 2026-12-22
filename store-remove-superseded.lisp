;;;; -*- Mode: LISP; Syntax: COMMON-LISP; indent-tabs-mode: nil; coding: utf-8; show-trailing-whitespace: t -*-
;;;; See LICENSE for details.
;;;;
;;;; Removes single projects' results from the runs of the "main"
;;;; storage where a later run of the same lisp on the same lib-world has
;;;; results for them: for a few projects tested again after a mistake in
;;;; the harness, without repeating the full pass.  The rest of the older
;;;; run stays, and so does a result that no later run replaces.
;;;; store-remove-superseded.sh runs this in a container.
;;;;
;;;; Settings, from the environment:
;;;;
;;;;   TEST_GRID_SUPERSEDED_LIB_WORLD  required: a dist, "quicklisp 2026-11-29";
;;;;                                   the lib-worlds made on it (polyfills,
;;;;                                   overlays) are included
;;;;   TEST_GRID_SUPERSEDED_PROJECTS   required: comma-separated projects
;;;;   TEST_GRID_SUPERSEDED_APPLY      "yes" to remove; anything else only
;;;;                                   lists what would be removed
;;;;   CL_TEST_GRID_TOKEN              a write token, required to remove
;;;;   CL_TEST_GRID_STORE_URL          the server; the default is the public one
;;;;   TEST_GRID_WORK_DIR              where Quicklisp is kept for this program

(defparameter *this-dir*
  (make-pathname :name nil :type nil :defaults *load-truename*))

(defun env (name &optional default)
  (let ((value #+ccl (ccl:getenv name)
               #+sbcl (sb-ext:posix-getenv name)
               #-(or ccl sbcl) (error "env is written for CCL and SBCL")))
    (if (and value (plusp (length value)))
        value
        default)))

(defparameter *work-dir*
  (let ((dir (env "TEST_GRID_WORK_DIR")))
    (if dir
        (pathname (if (char= #\/ (char dir (1- (length dir)))) dir (concatenate 'string dir "/")))
        (merge-pathnames "work-dir/reports/" *this-dir*))))

(load (merge-pathnames "agent/require-quicklisp.lisp" *this-dir*))
(tg-require-quicklisp:require :agent-work-dir *work-dir*)

(let ((asdf:*central-registry* (cons *this-dir* asdf:*central-registry*)))
  (ql:quickload '(:test-grid-storage) :silent t))

(defparameter *dist*
  (or (env "TEST_GRID_SUPERSEDED_LIB_WORLD")
      (error "TEST_GRID_SUPERSEDED_LIB_WORLD is not set")))

(defparameter *projects*
  (or (loop for name in (uiop:split-string (env "TEST_GRID_SUPERSEDED_PROJECTS" "") :separator ",")
            for trimmed = (string-trim " " name)
            unless (string= "" trimmed)
              collect (intern (string-upcase trimmed) :keyword))
      (error "TEST_GRID_SUPERSEDED_PROJECTS is not set")))

(defparameter *apply* (string-equal "yes" (env "TEST_GRID_SUPERSEDED_APPLY" "no")))

(when (and *apply* (not (env "CL_TEST_GRID_TOKEN")))
  (error "CL_TEST_GRID_TOKEN is not set"))

(defun on-dist-p (run)
  (let ((lib-world (getf (getf run :descr) :lib-world)))
    (or (string= lib-world *dist*)
        (uiop:string-prefix-p (concatenate 'string *dist* " + ") lib-world))))

(defun has-result-p (run project)
  (getf (find project (getf run :results) :key (lambda (r) (getf r :libname)))
        :status))

(defun later-run-p (run other)
  "Whether OTHER is a later run of RUN's lisp on RUN's lib-world."
  (let ((descr (getf run :descr))
        (other-descr (getf other :descr)))
    (and (string= (getf descr :lisp) (getf other-descr :lisp))
         (string= (getf descr :lib-world) (getf other-descr :lib-world))
         (< (getf descr :time) (getf other-descr :time)))))

(defun superseded-projects (run runs)
  (let ((later (remove-if-not (lambda (other) (later-run-p run other)) runs)))
    (remove-if-not (lambda (project)
                     (and (has-result-p run project)
                          (some (lambda (other) (has-result-p other project)) later)))
                   *projects*)))

(defparameter *replica* (tg-storage:get-replica "main" :snapshot-directory *work-dir*))
(tg-storage:sync *replica*)

(let* ((runs (remove-if-not #'on-dist-p (getf (tg-storage:data *replica*) :runs)))
       (work (loop for run in runs
                   for projects = (superseded-projects run runs)
                   when projects collect (cons run projects))))
  (format t "~&Store at version ~A; ~D run~:P on ~A.~%"
          (tg-storage:version *replica*) (length runs) *dist*)
  ;; the runs that have results for these projects
  (dolist (run (remove-if-not (lambda (run) (some (lambda (p) (has-result-p run p)) *projects*)) runs))
    (let ((kept (set-difference (remove-if-not (lambda (p) (has-result-p run p)) *projects*)
                                (rest (assoc run work :test #'eq))))
          (descr (getf run :descr)))
      (format t "~&~A on ~A (~(~A~)):~%    superseded: ~:[none~;~:*~{~(~A~)~^, ~}~]~%    kept: ~:[none~;~:*~{~(~A~)~^, ~}~]~%"
              (getf descr :lisp) (getf descr :lib-world) (getf descr :coverage)
              (rest (assoc run work :test #'eq))
              (sort (copy-list kept) #'string<))))
  (cond ((null work)
         (format t "~&Nothing to remove.~%"))
        ((not *apply*)
         (format t "~&Nothing removed: this only lists.  With --apply, ~D results go from ~D run~:P.~%"
                 (loop for (nil . projects) in work sum (length projects))
                 (length work)))
        (t
         (let ((log (tg-storage::make-transaction-log "main")))
           (loop for (run . projects) in work
                 for descr = (getf run :descr)
                 do (sptm:record-transaction log 'test-grid-data:remove-lib-results
                                             ;; :time tells the older run from the later
                                             (list (list :lisp (getf descr :lisp)
                                                         :lib-world (getf descr :lib-world)
                                                         :time (getf descr :time))
                                                   projects)))
           (format t "~&Removed; the store is at version ~A.~%"
                   (sptm::max-transaction-version log))))))
