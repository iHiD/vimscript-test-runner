#!/usr/bin/env bash

# Synopsis:
# Check a student's program for syntax errors once, before any run.
# Vim only finds most mistakes when it reaches them, after the lines before
# them have run, so vim-vimlparser parses the whole program first.

# Arguments:
# $1: path to the directory that holds main.vim

# Output:
# On a syntax error, an @error_raised event on the calls pipe, the message and
# its line on stderr, and exit code 1.

# Example:
# ./bin/build-program.sh path/to/program/directory/

if [ -z "$1" ]; then
    >&2 echo "usage: ./bin/build-program.sh path/to/program/directory/"
    exit 1
fi

if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.structured_errors\n' >&9
fi

# vim-vimlparser reads legacy Vim script only, so a Vim9 script program is
# left to Vim.
export WORLDS_PARSER="${VIMLPARSER_DIR:-/opt/vim-vimlparser}"
if [ ! -f "${WORLDS_PARSER}/autoload/vimlparser.vim" ] \
    || grep -v -m 1 -E '^[[:space:]]*("|$)' "$1/main.vim" 2> /dev/null | grep -q -E '^[[:space:]]*vim9s'; then
    exit 0
fi

runner_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$1" || exit 1
exec vim -Nu NONE -i NONE -n -es --not-a-term -S "${runner_dir}/lib/check-syntax.vim" < /dev/null
