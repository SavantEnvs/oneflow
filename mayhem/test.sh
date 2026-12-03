#!/usr/bin/env bash
#
# mayhem/test.sh — run the gtest suite mayhem/build.sh built with normal flags:
# upstream's own oneflow/core/common/*_test.cpp (Shape, Maybe, Optional, bfloat16, data-type
# converters, nd-index helpers, ...) plus mayhem/harnesses/parser_known_answers_test.cpp, which
# asserts parsed values for the SBP string, node device descriptor and Job text-format parsers.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SRC:=/mayhem}"
cd "$SRC"

emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

RUNNER="$SRC/build-mayhem/oneflow_parser_tests"
if [ ! -x "$RUNNER" ]; then
  echo "test.sh: $RUNNER missing — run mayhem/build.sh first" >&2
  emit_ctrf gtest 0 1
  exit 1
fi

log=$(mktemp)
"$RUNNER" --gtest_color=no >"$log" 2>&1
rc=$?
cat "$log"
# gtest prints one "[       OK ]" / "[  FAILED  ]" / "[  SKIPPED ]" line per test.
passed=$(grep -c '^\[       OK \]' "$log")
failed=$(grep -cE '^\[  FAILED  \] [A-Za-z_0-9]+\.[A-Za-z_0-9/]+ \(' "$log")
skipped=$(grep -c '^\[  SKIPPED \] [A-Za-z_0-9]' "$log")
ran=$(sed -nE 's/^\[==========\] ([0-9]+) tests? from .* ran\..*/\1/p' "$log")
rm -f "$log"
# A runner that dies, exits non-zero, or runs fewer tests than it reported counts as a failure.
if [ "$rc" -ne 0 ] || [ -z "$ran" ] || [ "$ran" -ne $(( passed + failed + skipped )) ] || [ "$passed" -eq 0 ]; then
  [ "$failed" -gt 0 ] || failed=1
fi
emit_ctrf gtest "$passed" "$failed" "$skipped"
