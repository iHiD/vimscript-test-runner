#!/usr/bin/env bash

# Synopsis:
# Run a student's program once.
# The caller sets INTEROP_CALLS and INTEROP_REPLIES to the paths of two named
# pipes, and the program's library uses them.

# Arguments:
# $1: path to the directory that holds main.vim

# Output:
# The program's messages on stdout, an uncaught error on stderr, and the
# program's exit code.

# Example:
# ./bin/run-program.sh path/to/program/directory/

if [ -z "$1" ]; then
    >&2 echo "usage: ./bin/run-program.sh path/to/program/directory/"
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\n' >&9
fi

runner_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$1" || exit 1
exec vim -Nu NONE -i NONE -n -es --not-a-term -S "${runner_dir}/lib/run-program.vim" < /dev/null
