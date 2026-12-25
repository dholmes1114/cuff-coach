#!/usr/bin/env bash
# Narrated check for the clip motion code and the app logic.
# It changes no project files and sends nothing anywhere.
# Scratch files go in a temporary folder and are removed at the end.
# The app logic step keeps its build scratch in app-logic/.build, which git ignores.
#
# Optional third step (compile the board program) runs only if you set:
#   ARDUINO_CLI     path to arduino-cli
#   ARDUINO_FQBN    the board name, for example adafruit:nrf52:feather52840
#   ARDUINO_CONFIG  (optional) path to an arduino-cli config file
#   CLIP_BUILD_DIR  (optional) where the compile may put its scratch files

set -u
cd "$(dirname "$0")"

CXX_BIN="${CXX:-}"
if [ -z "$CXX_BIN" ]; then
  if command -v g++ >/dev/null 2>&1; then CXX_BIN=g++
  elif command -v clang++ >/dev/null 2>&1; then CXX_BIN=clang++
  else echo "✗ No C++ compiler found (g++ or clang++). Look at: setup."; exit 1; fi
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/clip-motion-check.XXXXXX")"
LOG="$WORK/step.log"
FAILED=""

cleanup() {
  rm -f "$WORK/test_motion" "$LOG" 2>/dev/null
  rmdir "$WORK" 2>/dev/null
}
trap cleanup EXIT

# run_step "name" "nursing comparison" command...
run_step() {
  local name="$1" like="$2"; shift 2
  printf '\n%s\n  %s\n  ' "$name" "$like"
  local start=$SECONDS
  "$@" >"$LOG" 2>&1 &
  local pid=$!
  while kill -0 "$pid" 2>/dev/null; do printf '.'; sleep 0.5; done
  wait "$pid"; local code=$?
  local took=$((SECONDS - start))
  if [ $code -eq 0 ]; then
    printf ' ✓ (%ss)\n' "$took"
  else
    printf ' ✗ (%ss)\n' "$took"
    sed 's/^/    /' "$LOG" | tail -n 20
    [ -z "$FAILED" ] && FAILED="$name"
  fi
  return $code
}

echo "Cuff Coach check"

run_step "Step 1 of 4: Compile the clip tests" \
  "Like reading back a medication order: every line has to make sense before anything is given." \
  "$CXX_BIN" -std=c++17 -Wall -Wextra -Werror -O1 -o "$WORK/test_motion" clip-motion/tests/test_motion_logic.cpp

if [ -z "$FAILED" ]; then
  run_step "Step 2 of 4: Run the clip tests" \
    "Like a skills check-off: each case is shown a situation and has to give the right answer." \
    "$WORK/test_motion"
  if [ -f "$LOG" ]; then grep -E '^[0-9]+ passed' "$LOG" | sed 's/^/  /'; fi
fi

if [ -z "$FAILED" ]; then
  if command -v swift >/dev/null 2>&1; then
    run_step "Step 3 of 4: Run the app logic tests" \
      "Like a second nurse checking the drip math: the same numbers in must give the same answer out." \
      swift test --package-path app-logic
    if [ -f "$LOG" ]; then grep -E 'Test run with [0-9]+ tests' "$LOG" | sed -E 's/^.*(Test run with [0-9]+ tests).*(passed|failed).*$/  \1 \2/'; fi
  else
    printf '\nStep 3 of 4: Run the app logic tests\n  Skipped: Swift is not installed here. It needs a Mac with Xcode.\n'
  fi
fi

if [ -z "$FAILED" ]; then
  if [ -n "${ARDUINO_CLI:-}" ] && [ -n "${ARDUINO_FQBN:-}" ]; then
    BUILD="${CLIP_BUILD_DIR:-${TMPDIR:-/tmp}/clip-motion-board-build}"
    mkdir -p "$BUILD"
    ARGS=(compile --fqbn "$ARDUINO_FQBN" --build-path "$BUILD"
          --build-property "compiler.cpp.extra_flags=-DUSE_COLOR_PIXEL=${CLIP_COLOR_PIXEL:-0}")
    [ -n "${ARDUINO_CONFIG:-}" ] && ARGS=(--config-file "$ARDUINO_CONFIG" "${ARGS[@]}")
    run_step "Step 4 of 4: Build the board program (nothing is uploaded)" \
      "Like packing the go-bag: everything is put together and zipped, but it stays by the door." \
      "$ARDUINO_CLI" "${ARGS[@]}" clip-motion
  else
    printf '\nStep 4 of 4: Build the board program\n  Skipped: board tools are not set up here. Steps 1 to 3 still count.\n'
  fi
fi

echo
if [ -z "$FAILED" ]; then
  echo "All clear."
  exit 0
else
  echo "Look at: $FAILED"
  exit 1
fi
