#!/usr/bin/env bash

# Synopsis:
# Test bin/run-program.sh by running a program with a stand-in for the caller
# on the other end of the two named pipes.

# Output:
# The result of each test, and a non-zero exit code if any test fails.

# Example:
# ./bin/run-program-tests.sh

exit_code=0
temp_dir=$(mktemp -d) || exit 1
trap 'rm -rf "${temp_dir}"' EXIT

mkfifo "${temp_dir}/calls" "${temp_dir}/replies"
export INTEROP_CALLS="${temp_dir}/calls"
export INTEROP_REPLIES="${temp_dir}/replies"
exec 3<> "${INTEROP_CALLS}" 4<> "${INTEROP_REPLIES}"

# Runs a program and answers each of its calls with the next reply given.
run_program() {
    local program_dir="$1"
    shift

    bin/run-program.sh "${program_dir}" > "${temp_dir}/stdout" 2> "${temp_dir}/stderr" &
    local pid=$!

    : > "${temp_dir}/received"
    local reply call
    for reply in "$@"; do
        # An event such as @launched gets no reply, so the reply goes to the next call.
        local answered=""
        while IFS= read -r -t 5 call <&3; do
            echo "${call}" >> "${temp_dir}/received"
            case "${call}" in @*) ;; *) answered=yes; break ;; esac
        done
        [ -n "${answered}" ] || break
        printf '%b\n' "${reply}" >&4
    done

    wait "${pid}"
    status=$?
    calls=$(tr '\t\n' ' ,' < "${temp_dir}/received")
    stdout=$(tr '\n' ' ' < "${temp_dir}/stdout")
    stderr=$(< "${temp_dir}/stderr")
}

check() {
    local name="$1" actual="$2" expected="$3"
    if [[ "${actual}" == ${expected} ]]; then
        echo "ok: ${name}"
    else
        echo "FAILED: ${name}"
        echo "  expected: ${expected}"
        echo "  actual:   ${actual}"
        exit_code=1
    fi
}

run_program program-tests/maze ok ok ok 'ok\ttrue' ok
check "each call arrives with its line" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout,program_started 1,move 5,move 5,can_move 11,turn_left 12,"
check "the program's messages go to stdout" "${stdout}" " start end"
check "a program that ends exits with 0" "${status}" 0

run_program program-tests/maze ok ok ok 'ok\tfalse'
check "a reply's value reaches the program" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout,program_started 1,move 5,move 5,can_move 11,"

run_program program-tests/maze ok ok 'error\tYou walked into a wall'
check "a failed call stops the program" "${stdout}" " start"
check "a failed call exits with 1" "${status}" 1

run_program program-tests/maze ok ok ok done
check "a completed run stops the program" "${stdout}" " start"
check "a completed run exits with 0" "${status}" 0

run_program program-tests/broken ok ok
check "an error stops the program" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout,program_started 1,move 3,"
check "an error is printed with its line" "${stderr}" "*E121: Undefined variable: missing*main.vim, line 4"
check "an error exits with 1" "${status}" 1

exit ${exit_code}
