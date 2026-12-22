#!/bin/sh
# Removes projects' results from older runs where a later run of the same
# lisp on the same lib-world replaces them: see
# store-remove-superseded.lisp.  Without --apply it only lists them.
# --apply needs a write token: agent.env beside this file is read for it.
# Usage:
#
#   ./store-remove-superseded.sh "<dist>" <project>,<project>... [--apply]

set -e
cd "$(dirname "$0")"
SRC=$(pwd)

# agent.env is read for the token and the server; a value already in
# the environment wins over it (the agent wrapper does the same)
for v in TEST_GRID_WORK_DIR CL_TEST_GRID_TOKEN CL_TEST_GRID_STORE_URL DOCKER DOCKER_HOST; do
    eval "if [ -n \"\${$v+set}\" ]; then keep_$v=\"\$$v\"; kept_$v=1; fi"
done
[ -f agent.env ] && . ./agent.env
for v in TEST_GRID_WORK_DIR CL_TEST_GRID_TOKEN CL_TEST_GRID_STORE_URL DOCKER DOCKER_HOST; do
    eval "if [ -n \"\${kept_$v:-}\" ]; then $v=\"\$keep_$v\"; fi; if [ -n \"\${$v+set}\" ]; then export $v; fi"
done
: "${TEST_GRID_WORK_DIR:=$SRC/work-dir/reports}"
: "${TEST_GRID_AGENT_IMAGE:=clfoundation/ccl:1.14-trixie}"
: "${DOCKER:=docker}"
usage="usage: $0 \"<dist>\" <project>,<project>... [--apply]"
TEST_GRID_SUPERSEDED_LIB_WORLD="${1:?$usage}"
TEST_GRID_SUPERSEDED_PROJECTS="${2:?$usage}"
case "${3:-}" in
    "") TEST_GRID_SUPERSEDED_APPLY=no ;;
    --apply) TEST_GRID_SUPERSEDED_APPLY=yes ;;
    *) echo "$usage" >&2; exit 2 ;;
esac
mkdir -p "$TEST_GRID_WORK_DIR" "$TEST_GRID_WORK_DIR/home"

exec "$DOCKER" run --rm --name test-grid-remove-superseded \
    --ulimit nofile=1024:1048576 \
    --user "$(id -u):$(id -g)" \
    --volume "$SRC:$SRC" \
    --volume "$TEST_GRID_WORK_DIR:$TEST_GRID_WORK_DIR" \
    --env HOME="$TEST_GRID_WORK_DIR/home" \
    --env TEST_GRID_WORK_DIR="$TEST_GRID_WORK_DIR" \
    --env TEST_GRID_SUPERSEDED_LIB_WORLD="$TEST_GRID_SUPERSEDED_LIB_WORLD" \
    --env TEST_GRID_SUPERSEDED_PROJECTS="$TEST_GRID_SUPERSEDED_PROJECTS" \
    --env TEST_GRID_SUPERSEDED_APPLY="$TEST_GRID_SUPERSEDED_APPLY" \
    --env CL_TEST_GRID_STORE_URL --env CL_TEST_GRID_TOKEN \
    "$TEST_GRID_AGENT_IMAGE" \
    ccl --batch --load "$SRC/store-remove-superseded.lisp" --eval "(ccl:quit)"
