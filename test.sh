#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# test.sh: run all automatic tests in the emulator and print a summary.
# Exits with 1 if any test failed. Needs the same setup as run.sh.
set -uo pipefail
cd "$(dirname "$0")"

export MUNINN_TIMEOUT=${MUNINN_TIMEOUT:-30} # seconds per run; a busy machine needs more than run.sh's 10
FAILED=0

# report NAME OK OUTPUT: one summary line; the output only if it failed.
report() {
    if (( $2 )); then
        printf '%-24s ok\n' "$1"
    else
        printf '%-24s FAILED\n' "$1"
        sed 's/^/    /' <<< "$3"
        FAILED=1
    fi
}

# check NAME EXIT_CODE TEXT ARGS...: ./run.sh ARGS must end with EXIT_CODE and
# print TEXT.
check() {
    local name=$1 expected=$2 text=$3 output status ok=0
    shift 3
    output=$(./run.sh "$@" 2>&1)
    status=$?
    [[ $status -eq $expected && $output == *"$text"* ]] && ok=1
    report "$name" "$ok" "$output"
}

# fault NAME TEXT: the deliberate fault NAME must be reported with TEXT.
fault() {
    check "fault: $1" 1 "$2" --tests -define:FAULT_TEST="$1"
}

check "kernel tests" 0 "all tests passed" --tests

fault trap           "FAULT: trap"
fault prefetch       "FAULT: prefetch abort"
fault alignment      "(alignment)"
fault bounds         "FAULT: trap"
fault null_call      "FAULT: prefetch abort"
fault odd_call       "FAULT: undefined instruction"
fault null_read      "address: 0x00000000 (translation"
fault write_code     "(permission"
fault stack_overflow "(permission"
fault assert         "runtime assertion: deliberate failure"
fault panic          "panic: deliberate panic"

check "MuninnOS" 0 "MuninnOS: hello"
check "MuninnOS, device build" 0 "software reset" --device

for probe in baseline calibrate cached fault mmu caches address0; do
    ok=0
    output=$(./build.sh --probe "$probe" 2>&1) && ok=1
    report "probe builds: $probe" "$ok" "$output"
done


if (( FAILED )); then
    echo "SOME TESTS FAILED"
else
    echo "all passed"
fi
exit "$FAILED"
