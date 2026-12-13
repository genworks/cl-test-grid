;;;; -*- Mode: LISP; Syntax: COMMON-LISP; indent-tabs-mode: nil; coding: utf-8; show-trailing-whitespace: t -*-
;;;; Copyright (C) 2011 Anton Vodonosov (avodonosov@yandex.ru)
;;;; See LICENSE for details.

;;;; This package provides means to run lisp code in separate
;;;; process for various Common Lisp implementatons. The API
;;;; serves only the minimal needs sufficient for test-grid agent.
;;;; We do not try to formulate generic API suitable for 3rd party
;;;; projects (although useful implementation pieces may probably
;;;; be found in this package would someone need similar functionality).

;;;
;;; Interface
;;;

(defpackage #:lisp-exe
  (:use #:cl)
  (:export #:lisp-exe ;; the base class for a CL implementation executable

           ;; lisp-exe classes for particular CL implementations
           ;; which we know how to run
           #:clisp
           #:clisp-asdf3
           #:asdf3-path ;; clisp-asdf3 slot accessor
           #:ccl
           #:abcl
           #:java-exe-path ; abcl slot accessor
           #:abcl-jar-path ; abcl slot accessor
           #:sbcl
           #:cmucl
           #:acl
           #:ecl
           #:compiler ; ecl slot accessor
           #:lispworks
           #:clasp
           #:abcl-launcher
           #:dotcl
           #:egcl
           #:clysm
           #:miser

           ;; a lisp-exe run in a Docker container
           #:docker
           #:image          ; docker slot accessors
           #:docker-lisp
           #:volumes
           #:docker-exe-path
           #:docker-run-args

           ;; the main function of interest for test-grid agent
           #:run-with-timeout
           #:lisp-process-timeout ; timeout condition
           #:seconds              ; the condition slot accessor
           #:hibernation-detected ; another condition

           ;; the directory where temporary files
           ;; used to interact with child lisp processes
           ;; are to be stored
           #:*temp-dir*

           ;; forms put before the agent's in a dotcl child
           #:*prelude-forms*
           ))


(in-package #:lisp-exe)

(defgeneric run-with-timeout (timeout-seconds lisp-exe &rest forms)
  (:documentation "Starts lisp process, executes the specified forms
and exits the process. What happens in case of errors in forms (syntax or runtime errors),
entering debugger and other problems is not specified. For example some lisps
just exit in case debugger is entered in batch mode, other lisps really
enter interactive debugger and hang waiting for input. The function doesn't
even allow to test exit status of the process. It is responsibility
of the lisp code in FORMS to provide handling of problematic situations
and deliver response to the parent process (e.g. by storing the result
value in a temporary file - if the temporary file is absent the parent
knows something is wrong).

If the lisp porcess does not finish in the specified TIMEOUT-SECONDS,
the process is killed together with it's possible child processes, a
LISP-PROCESS-TIMEOUT condition is signalled and the function returns NIL.

If while waiting for the process to finish it is detected that
the machive was hibernated and then woken up, HIBERNATION-DETECTED
conditon is signalled (which is not a SERIOUS-CONDITION subclass),
and the hibernation duration is excluded from the time accounted
for the timeout.

If the calller thinks the hibernation may affect the results
of the lisp process (e.g. because network connections
were terminated) he can handle the HIBERNATION-DETECTED
condition; for example by running the process again.
Otherwise he may just ignore the condition."))

(define-condition lisp-process-timeout (condition) ;; should it inherit from ERROR?
  ((seconds :accessor seconds
            :initarg :seconds
            :type number
            :initform (error ":seconds is required"))))

(define-condition hibernation-detected (condition) ())

(defclass lisp-exe () ())

;;; lisp-exe classes for particlar lisps
(defclass single-exe-lisp-exe (lisp-exe)
  ((exe-path :type string
             :accessor exe-path
             :initarg :exe-path
             :initform (error "exe-path must be specified"))))

(defclass clisp (single-exe-lisp-exe) ())
(defclass clisp-asdf3 (clisp)
  ((asdf3-path :type (or string pathname)
               :accessor asdf3-path
               :initarg :asdf3-path
               :initform (error "asdf3-path must be specified"))))

(defclass ccl (single-exe-lisp-exe) ())
(defclass abcl (lisp-exe)
  ((java-exe-path :type string
                  :accessor java-exe-path
                  :initarg :java-exe-path
                  :initform (error "java-exe-path must be specified"))
   (abcl-jar-path :type string
                  :accessor abcl-jar-path
                  :initarg :abcl-jar-path
                  :initform (error "abcl-jar-path must be specified"))))

(defclass sbcl (single-exe-lisp-exe) ())
(defclass cmucl (single-exe-lisp-exe) ())

;; ECL provides two compilers: bytecode and lisp-to-c.
;; What of two compilers to use should be specified
;; explicitly as a constructor paraemter.
;;
;; Note, .fas files already compiled are loaded
;; if found by cl:load, even if they are compiled
;; by different compiler that is currently enabled.
;; Therefore you need to preform fresh
;; recomplilation of the code if you want to be sure
;; you are running the code really compiled by the
;; compiler you specified.
(defclass ecl (single-exe-lisp-exe)
  ((compiler :type symbol
             :accessor compiler
             :initarg :compiler
             :initform (error "compiler must be either :bytecode or :lisp-to-c. Can not be NIL"))))

(defclass acl (single-exe-lisp-exe) ())
;; Lispwork was not verified, as I don't have a license,
;; and the free personal edition doesn't have
;; a command line executable, only GUI.
(defclass lispworks (single-exe-lisp-exe) ())

(defclass clasp (single-exe-lisp-exe) ())

;; ABCL started through a launcher script that knows the JVM
;; options, such as the abcl script of the clfoundation/abcl images;
;; use the ABCL class above to start java yourself.
(defclass abcl-launcher (single-exe-lisp-exe) ())

(defclass dotcl (single-exe-lisp-exe) ())
(defclass egcl (single-exe-lisp-exe) ())
;; clysm under Node.js, its command as its npm package installs it
(defclass clysm (single-exe-lisp-exe) ())
;; Miser's miser executable, which holds its own world
(defclass miser (single-exe-lisp-exe) ())

;; A lisp run in a Docker container, a fresh container for every child
;; process; for example the images of https://hub.docker.com/u/clfoundation,
;; one implementation each.  DOCKER-LISP is a lisp-exe for the
;; implementation inside the image, its exe-path as seen in the
;; container: (make-instance 'sbcl :exe-path "sbcl").
;;
;; The child process loads the agent's source files and writes its
;; results into the agent's work directory by absolute paths, so every
;; directory in VOLUMES is mounted into the container at the same path
;; it has here.  When the agent itself runs in a container and reaches
;; the Docker daemon through its socket, those directories must have
;; the same paths on the Docker host as well.
(defclass docker (lisp-exe)
  ((image :type string
          :accessor image
          :initarg :image
          :initform (error "image must be specified"))
   (docker-lisp :type lisp-exe
                :accessor docker-lisp
                :initarg :docker-lisp
                :initform (error "docker-lisp must be specified"))
   (volumes :type list
            :accessor volumes
            :initarg :volumes
            :initform '())
   (docker-exe-path :type string
                    :accessor docker-exe-path
                    :initarg :docker-exe-path
                    :initform "docker")
   ;; more arguments to "docker run", for example ("--memory" "4g")
   (docker-run-args :type list
                    :accessor docker-run-args
                    :initarg :docker-run-args
                    :initform '())))
;;;
;;; Implementation
;;;

;; dependencies: tg-utils, log4cl, trivial-features, external-program... anything else?

(defclass process ()
  ((native-process :reader native-process
                   :initarg :native-process
                   :initform (error ":native-process is required"))
   (script :reader script
           :initarg :script
           :initform nil)
   ;; For a lisp run in a Docker container: the command that stops
   ;; the container.  Killing the docker client leaves it running.
   (container-kill-command :reader container-kill-command
                           :initarg :container-kill-command
                           :initform nil)))

(defun process-id (process)
  ;; on CCL external-program:process-id returns process handle
  ;; instead of process id. See http://trac.clozure.com/ccl/ticket/983.
  #+(and ccl windows)
  (lisp-exe-ccl::win-process-handle-to-id (external-program:process-id (native-process process)))
  ;; we haven't tested on other lisps, but hope it will be the process id
  #-(and ccl windows)
  (external-program:process-id (native-process process)))

(defun cleanup (process)
  (let ((script (script process)))
    (when (and script (probe-file script))
      (handler-case (delete-file script)
        (file-error (e)
          (log:warn "Error deleting temporary script ~A: ~A" script e))))))

;; escaping of parameters passed to
;; external-program:run is not required
;; by the external-program specification,
;; but sometimes necessary due to implementations
;; bugs, like http://trac.clozure.com/ccl/ticket/858.
(defun escape-process-parameter (param-str)
  (if (and (member :windows *features*)
           (member :ccl *features*)
           ;; the bug is fixed in CCL 1.9
           ;; :ccl-1.9 will be present in *features* even
           ;; in later versions, like 1.10, 1.11
           (not (member :ccl-1.9 *features*)))
      (with-output-to-string (s)
        (princ #\" s)
        (loop for ch across param-str
           do (progn
                (when (member ch '(#\" #\\) :test #'char=)
                  (princ #\\ s))
                (princ ch s)))
        (princ #\" s))
      param-str))

;; small wrapper around external-program:run
(defun exec (program-path argument-strings)
  (let ((args (mapcar #'escape-process-parameter argument-strings)))
    (log:info "running command: ~A ~{~A~^ ~}" program-path args)
    (external-program:run program-path args)))

;; small wrapper around external-program:start
(defun start (program-path argument-strings)
  (let ((args (mapcar #'escape-process-parameter argument-strings)))
    (log:info "starting command: ~A ~{~A~^ ~}" program-path args)
    (external-program:start program-path args :input t)))

(defgeneric start-lisp-process (lisp-exe &rest forms))

;;; default implementation of start-lisp-process
(defgeneric make-command-line (lisp-exe form-strings)
 (:documentation "Returns a list of strings. The first string is the
command, the rest strings are the command arguments."))

(defun code-str (lisp-code)
  "Formats lisp code so that it can be read back by lisp reader."
  (let ((*print-case* :downcase))
    (prin1-to-string lisp-code)))

(defmethod start-lisp-process ((lisp-exe lisp-exe) &rest forms)
  (let ((command-line (make-command-line lisp-exe (mapcar #'code-str forms))))
    (make-instance 'process
                   :native-process (start (first command-line)
                                          (rest command-line)))))

(defvar *container-name-random-state* (make-random-state t)
  "Seeded at load: a fresh CCL starts every process from the same
*RANDOM-STATE*, so agents started together drew the same container
names in the same order, and the second docker run of a name failed at
once with no response file (the NO-RESPONSE at an agent's start-up
check, which cost a whole pass).")

(defmethod start-lisp-process ((lisp-exe docker) &rest forms)
  (let* ((container-name (format nil "test-grid-~D-~36R"
                                 (get-universal-time)
                                 (random #.(expt 36 6) *container-name-random-state*)))
         (volume-args (mapcan (lambda (dir)
                                (let ((path (string-right-trim "/" (namestring (truename dir)))))
                                  (list "--volume" (format nil "~A:~A" path path))))
                              (volumes lisp-exe)))
         (inner-command-line (make-command-line (docker-lisp lisp-exe)
                                                (mapcar #'code-str forms))))
    (make-instance 'process
                   :native-process (start (docker-exe-path lisp-exe)
                                          (append (list "run" "--rm" "--interactive"
                                                        "--name" container-name)
                                                  volume-args
                                                  (docker-run-args lisp-exe)
                                                  (list (image lisp-exe))
                                                  inner-command-line))
                   :container-kill-command (list (docker-exe-path lisp-exe)
                                                 "kill" container-name))))

(defun prepend-each (prepend-what list)
  (mapcan (lambda (elem) (list prepend-what elem))
          list))

(assert (equal (prepend-each "--eval" '(1 2))
               '("--eval" 1 "--eval" 2)))

(defmethod make-command-line ((lisp-exe clisp) form-strings)
  (cons (exe-path lisp-exe)
        `("-norc"
          "-m" "100MB"
          ,@(prepend-each "-x" form-strings))))

(defmethod make-command-line ((lisp-exe clisp-asdf3) form-strings)
  (call-next-method lisp-exe
                    (cons (format nil
                                  "(load ~S)"
                                  (namestring (truename (asdf3-path lisp-exe))))
                          form-strings)))

(defmethod make-command-line ((lisp-exe ccl) form-strings)
  (cons (exe-path lisp-exe)
        `("--no-init"
          ,@(prepend-each "--eval" form-strings)
          "--eval" "(ccl:quit)")))

(defmethod make-command-line ((lisp-exe abcl) form-strings)
  (cons (java-exe-path lisp-exe)
        `("-XX:MaxPermSize=256m"
          "-jar"
          ,(abcl-jar-path lisp-exe)
          "--noinit"
          "--nosystem"
          "--batch"
          "--eval" "(require :abcl-contrib)"
          ,@(prepend-each "--eval" form-strings))))

(defmethod make-command-line ((lisp-exe sbcl) form-strings)
  (cons (exe-path lisp-exe)
        `("--noinform"
          "--end-runtime-options"
          "--no-sysinit"
          "--no-userinit"
          ,@(prepend-each "--eval" form-strings)
          "--eval" "(sb-ext:quit)")))

(defmethod make-command-line ((lisp-exe cmucl) form-strings)
  (cons (exe-path lisp-exe)
        `("-noinit"
          "-nositeinit"
          ,@(prepend-each "-eval" form-strings)
          "-eval" "(quit)")))

(defmethod make-command-line ((lisp-exe ecl) form-strings)
  (cons (exe-path lisp-exe)
        `("-norc"
          "-eval" ,(ecase (compiler lisp-exe)
                          (:bytecode "(ext::install-bytecodes-compiler)")
                          (:lisp-to-c "(require :cmp)"))
          ;; we may replace (require :cmp) by (ext:intall-c-compiler),
          ;; but it is relatevely new function and is absent in old versions
          ;; of ECL. Also ext::install-bytecodes-compiler is not
          ;; exported from the ext package in old ECL versions.
          ,@(prepend-each "-eval" form-strings)
          "-eval" "(ext:quit)")))

;; escapes parameters for the -ee option of Allegro,
;; as described here:
;; http://www.franz.com/support/documentation/6.2/doc/startup.htm#spec-ee-note
;;
;; Why we need this: because on Windows, even if we include
;; the parameter into quotas, and escape the inner qoutas
;; by \, Allegro recevies the full command line including
;; all the quotas (i.e. the quotas are unescaped back
;; by external-program or by Windows). And in result
;; Allegro can't read the parameter propertly.
(defun escape-process-parameter-for-allegro (param)
  (with-output-to-string (s)
    (loop for char across param
       do (if (and (< (char-code char) 256)
                   (not (alphanumericp char)))
              (format s "%~(~2,'0x~)" (char-code char))
              (princ char s)))))

(defmethod make-command-line ((lisp-exe acl) form-strings)
  ;; docs: http://www.franz.com/support/documentation/6.2/doc/startup.htm#command-line-args-1
  (cons (exe-path lisp-exe)
        `(#+windows "+c" ;; no console window
          #+windows "+B" ;; no splash screen
          "-qq" ;; don't read any initialization files
          "-batch"
          ,@(prepend-each "-ee" (mapcar #'escape-process-parameter-for-allegro
                                        form-strings))
          "-ee" ,(escape-process-parameter-for-allegro "(excl:exit 0)"))))

(defmethod make-command-line ((lisp-exe lispworks) form-strings)
  (log:warn "lisp-exe for lispworks hasn't been tested, may fail; creating command line for lispworks...")
  ;; docs: http://www.lispworks.com/documentation/lw60/LW/html/lw-484.htm
  (cons (exe-path lisp-exe)
        `("-init" "-"     ;; don't read
          "-siteinit" "-" ;; any initialization files
          "-eval" "(load-all-patches)"
          ,@(prepend-each "-eval" form-strings)
          "-eval" "(lispworks:quit)")))

(defmethod make-command-line ((lisp-exe clasp) form-strings)
  (cons (exe-path lisp-exe)
        `("--norc"
          #+(or) "--eval (setq clasp-cleavir::*use-ast-interpreter* nil)"
          ,@(prepend-each "--eval" form-strings)
          "--eval" "(core:quit)")))

(defmethod make-command-line ((lisp-exe abcl-launcher) form-strings)
  (cons (exe-path lisp-exe)
        `("--noinit"
          "--nosystem"
          "--batch"
          "--eval" "(require :abcl-contrib)"
          ,@(prepend-each "--eval" form-strings))))

(defvar *prelude-forms* '()
  "Forms, as strings, evaluated in a dotcl child before the agent's
own: bound by the driver around a pass that must keep dotcl's own
Quicklisp dist out (the QL-SETUP preset).  Only dotcl's command line
honors it.")

;; dotcl exits after the last --eval.
(defmethod make-command-line ((lisp-exe dotcl) form-strings)
  (cons (exe-path lisp-exe)
        `("--no-init"
          ,@(prepend-each "--eval" (append *prelude-forms* form-strings)))))

;; EGCL 0.0.11 takes one --eval (given several, it evaluates the last
;; one that many times), so the forms go in one PROGN; it exits after it.
(defmethod make-command-line ((lisp-exe egcl) form-strings)
  (cons (exe-path lisp-exe)
        `("--no-init"
          "--eval" ,(format nil "(progn ~{~A~^ ~})" form-strings))))

;; clysm's eval command takes the forms as its arguments, reads each
;; after the one before has run, and exits after the last: with the
;; status Lisp asks for, 2 when a form signals an unhandled error.
(defmethod make-command-line ((lisp-exe clysm) form-strings)
  (list* (exe-path lisp-exe) "eval" "--no-userinit" form-strings))

;; Miser evaluates its -e forms in order, reading each after the one
;; before has run, and exits after the last: with the status Lisp asks
;; for, 1 when a form signals an unhandled error.  It reads no init file.
(defmethod make-command-line ((lisp-exe miser) form-strings)
  (cons (exe-path lisp-exe) (prepend-each "-e" form-strings)))

;;; Timeouts: waiting for the process and killing the process tree on timeout;
;;; also detecting the machine hibernation while the process is running.

(defun wait (seconds lisp-process)
  "If the process is not finished upon the SECONDS timeout
signal LISP-PROCESS-TIMEOUT conditios and exit (the process
remains running). If the process is finished, returns its
external-program:process-status, otherwize returns NIL."
  (let* ((last-active-time (get-universal-time))
         (end-time (+ seconds last-active-time)))
    (loop
       (when (not (eq :running
                      (external-program:process-status (native-process lisp-process))))
         (return (external-program:process-status (native-process lisp-process))))
       (let ((now (get-universal-time)))
         (when (> now (+ last-active-time 7))
           (signal 'hibernation-detected)
           (incf end-time (- now last-active-time)))
         (setf last-active-time now)
         (when (< end-time now)
           (signal 'lisp-process-timeout :seconds seconds)
           (return)))
       (sleep 1))))

(defun windows-proc-tree-kill-command (process)
  (list "taskkill" "/F" "/T" "/PID" (prin1-to-string (process-id process))))

(defun unix-proc-tree-kill-command (process)
  (list "/bin/sh"
        (asdf:system-relative-pathname :test-grid-agent "agent/killproctree.sh")
        (prin1-to-string (process-id process))
        "9"))

(defun unix-kill-process (process)
  (handler-case
      (external-program:signal-process (native-process process) 9)
    (serious-condition (c)
      ;; If the process is already terminated, when we ask CCL to kill it,
      ;; CCL signals a SIMPLE-ERROR "No such process".
      ;; see http://trac.clozure.com/ccl/ticket/1015
      ;;
      ;; Handle serious conditions, check the process status.
      ;; If it is already finished, just continue. If the status
      ;; is :running, log a warning and continue anyway,
      ;; because we know that CCL do not synchronize
      ;; the process status immediately, so the :running
      ;; value may be just outdated information.
      (let ((status (external-program:process-status (native-process process))))
        (when (eq :running status)
          (log:warn "~A \"~A\" is signalled when killing the process. external-program:process-status still returns :running for the process, but this value may be outdated, so we hope that the error is signalled because the process is already terminated."
                    (type-of c) c))))))

(defun try-to-kill-process-tree (process)
  (log:info "Trying to kill the process tree of ~A" process)
  (let ((command-line (container-kill-command process)))
    (when command-line
      (log:info "Stopping the container of ~A first" process)
      (exec (car command-line) (cdr command-line))))
  (let ((command-line (if (member :windows *features*)
                          (windows-proc-tree-kill-command process)
                          ;; does non-windows always mean unix-like? :)
                          (unix-proc-tree-kill-command process))))
    (multiple-value-bind (status exit-code)
        (exec (car command-line) (cdr command-line))
      (when (not (and (eq :exited status)
                      (= 0 exit-code)))
        (log:warn "The result of the process tree kill command is ~A, ~A. Probably the process tree is not killed"
                  status exit-code)
        (unless (member :windows *features*)
          (log:info "As the process tree kill failed, fallback to just killing the process by signal 9...")
          (unix-kill-process process))))))

(defmethod run-with-timeout (timeout-seconds lisp-exe &rest forms)
  (let ((p (apply #'start-lisp-process lisp-exe forms)))
    (unwind-protect
         (handler-case (let ((status (wait timeout-seconds p)))
                         (when (not (eq :exited status))
                           (log:warn "Lisp process ~A ~S finished with stauts ~S. Trying to kill the process and its possible child processes"
                                     lisp-exe forms status)
                           (try-to-kill-process-tree p)))
           (lisp-process-timeout (c)
             (log:warn "Lisp process ~A ~S exceeded the timeout of ~A seconds. Trying to kill the process and its possible child processes"
                       lisp-exe forms timeout-seconds)
             (try-to-kill-process-tree p)
             (signal c)))
      (cleanup p))))

(defparameter *temp-dir* nil)

(defun temp-file (template)
  "TEMPLATE must be a format string with one ~A."
  (let* ((file-name (format nil template (random #.(1- (expt 2 64))))))
    (if *temp-dir*
        (merge-pathnames file-name *temp-dir*)
        (let ((*package* (find-package :keyword)))
          (log:warn "~S is not set, temporary file ~A will be created in the default directory."
                    '*temp-dir* file-name)
          file-name))))

(defmethod start-lisp-process ((lisp-exe lispworks) &rest forms)
  ;; the :windows feature is put into *features* by trivial-features
  (if (not (member :windows *features*))
      (call-next-method)
      ;; On Windows we pass Lisp code via temporary file,
      ;; because LispWorks command line parser is buggy:
      ;; https://groups.google.com/d/msg/cl-test-grid/VH4oHb47riU/blEPk2M5G2EJ
      (let* ((script (temp-file "script~A.lisp")))
        (log:info "Writing code ~{~S~} to temporary file ~A" forms script)
        (with-open-file (stream (ensure-directories-exist script)
                                :direction :output
                                :if-exists :supersede
                                :if-does-not-exist :create
                                :element-type tg-utils::*utf-8-compatible-character-type*
                                :external-format tg-utils::*utf-8-external-format*)
          (write-string "(win32:dismiss-splash-screen t)" stream)
          (terpri stream)
          (write-string "(load-all-patches)" stream)
          (terpri stream)
          (format stream "~{~S~%~}" forms)
          (write-string "(lw:quit)" stream))
        (let ((native-process (start (exe-path lisp-exe)
                                     `("-init" ,(namestring (truename script)) "-siteinit" "-"))))
          (make-instance 'process
                         :native-process native-process
                         :script script)))))
