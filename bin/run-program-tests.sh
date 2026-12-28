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
    # Events sent after the last call, such as an error.
    while IFS= read -r -t 0.2 call <&3; do
        echo "${call}" >> "${temp_dir}/received"
    done
    events=$(tr '\t\n' ' ,' < "${temp_dir}/received")
    calls=$(grep -v -E '^@error_' "${temp_dir}/received" | tr '\t\n' ' ,')
    stdout=$(tr '\n' ' ' < "${temp_dir}/stdout")
    stderr=$(< "${temp_dir}/stderr")
}

# Checks a program before it runs, as the engine does once for all its runs.
build_program() {
    bin/build-program.sh "$1" > "${temp_dir}/stdout" 2> "${temp_dir}/stderr"
    status=$?
    : > "${temp_dir}/received"
    local event
    while IFS= read -r -t 0.2 event <&3; do
        echo "${event}" >> "${temp_dir}/received"
    done
    events=$(tr '\t\n' ' ,' < "${temp_dir}/received")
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
check "each call arrives with its line" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout programs.structured_errors,program_started 1,move 5,move 5,can_move 11,turn_left 12,"
check "the program's messages go to stdout" "${stdout}" " start end"
check "a program that ends exits with 0" "${status}" 0

run_program program-tests/maze ok ok ok 'ok\tfalse'
check "a reply's value reaches the program" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout programs.structured_errors,program_started 1,move 5,move 5,can_move 11,"

run_program program-tests/maze ok ok 'error\tYou walked into a wall'
check "a failed call stops the program" "${stdout}" " start"
check "a failed call exits with 1" "${status}" 1

run_program program-tests/maze ok ok ok done
check "a completed run stops the program" "${stdout}" " start"
check "a completed run exits with 0" "${status}" 0

run_program program-tests/broken ok ok
check "an error stops the program" "${calls}" "@launched tests.results_per_test tests.task_ids programs.stdout programs.structured_errors,program_started 1,move 3,"
check "an error is printed with its line" "${stderr}" "*E121: Undefined variable: missing*main.vim, line 4"
check "an error exits with 1" "${status}" 1

run_program program-tests/broken ok ok
check "an error is sent with its type and line" "${events}" "*,@error_raised runtime 4 E121 Undefined variable: missing file main.vim raw Vim(echo):E121: Undefined variable: missing,@error_frame_added 4 main.vim ,"

run_program program-tests/nested-error ok ok
check "an error in a function is sent with a frame for each function" "${events}" "*,@error_raised runtime 4 E121 Undefined variable: missing file main.vim raw Vim(echo):E121: Undefined variable: missing,@error_frame_added 4 main.vim Inner,@error_frame_added 8 main.vim Outer,@error_frame_added 12 main.vim ,"

build_program program-tests/maze
check "a program with no syntax error builds" "${status}" 0

build_program program-tests/syntax
check "a syntax error is sent before the program runs" "${events}" "@launched tests.results_per_test tests.task_ids programs.stdout programs.structured_errors,@error_raised syntax 4 * file main.vim start_column 12 raw *"
check "a syntax error is printed with its line" "${stderr}" "*main.vim, line 4"
check "a syntax error exits with 1" "${status}" 1

exit ${exit_code}
