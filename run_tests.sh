#!/usr/bin/env bash
# VHDL test runner for task1/task2 using GHDL + optional GTKWave.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESULTS_DIR="$SCRIPT_DIR/results"

OPEN_WAVE=0
GTKW_FILE=""
TARGET="all"
CLEAN=0
FAILURES=0

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_usage() {
  cat <<'EOF'
VHDL test runner

Usage:
  ./run_tests.sh [task1|task2|all] [-w] [-g FILE] [-c] [-h]

Options:
  -w, --wave        Open GTKWave after simulation
  -g, --gtkw FILE   GTKWave save file (.gtkw)
  -c, --clean       Clean results directory before running
  -h, --help        Show this help

Examples:
  ./run_tests.sh task1
  ./run_tests.sh task2 -w
  ./run_tests.sh task2 -w -g task2/waves.gtkw
  ./run_tests.sh -c all
  ./run_tests.sh all
EOF
}

log_info() {
  printf "${BLUE}[INFO]${NC} %s\n" "$1"
}

log_ok() {
  printf "${GREEN}[PASS]${NC} %s\n" "$1"
}

log_fail() {
  printf "${RED}[FAIL]${NC} %s\n" "$1"
}

log_warn() {
  printf "${YELLOW}[WARN]${NC} %s\n" "$1"
}

clean_results() {
  log_info "Cleaning $RESULTS_DIR"
  rm -rf "$RESULTS_DIR"
}

check_dependencies() {
  local missing=0

  if ! command -v ghdl >/dev/null 2>&1; then
    log_fail "ghdl not found. Install GHDL to run tests."
    missing=1
  fi

  if [[ "$OPEN_WAVE" -eq 1 ]] && ! command -v gtkwave >/dev/null 2>&1; then
    log_warn "gtkwave not found, waveform viewer will be skipped"
    OPEN_WAVE=0
  fi

  return "$missing"
}

open_wave() {
  local vcd_file="$1"

  if [[ "$OPEN_WAVE" -ne 1 ]]; then
    return 0
  fi

  if [[ ! -f "$vcd_file" ]]; then
    log_warn "No VCD file found at $vcd_file"
    return 0
  fi

  if [[ -n "$GTKW_FILE" && -f "$GTKW_FILE" ]]; then
    log_info "Opening GTKWave with save file: $GTKW_FILE"
    gtkwave "$vcd_file" "$GTKW_FILE" >/dev/null 2>&1 &
  else
    if [[ -n "$GTKW_FILE" && ! -f "$GTKW_FILE" ]]; then
      log_warn "Requested .gtkw file not found: $GTKW_FILE"
    fi
    log_info "Opening GTKWave"
    gtkwave "$vcd_file" >/dev/null 2>&1 &
  fi
}

run_task1() {
  local build_dir="$RESULTS_DIR/build_task1"
  local vcd_file="$RESULTS_DIR/task1_tb.vcd"

  rm -rf "$build_dir"
  mkdir -p "$build_dir"

  log_info "Compiling task1"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task1/switch_debounce.vhd"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task1/switch_debounce_tb.vhd"
  ghdl -e --std=08 --workdir="$build_dir" switch_debounce_tb

  log_info "Running task1 testbench"
  set +e
  ghdl -r --std=08 --workdir="$build_dir" switch_debounce_tb --vcd="$vcd_file" --stop-time=2us
  local sim_rc=$?
  set -e

  if [[ "$sim_rc" -eq 0 ]]; then
    log_ok "task1 passed"
  else
    log_fail "task1 failed (exit code $sim_rc)"
    FAILURES=$((FAILURES + 1))
  fi

  log_info "Waveform: $vcd_file"
  open_wave "$vcd_file"

  return 0
}

run_task2() {
  local build_dir="$RESULTS_DIR/build_task2"
  local vcd_file="$RESULTS_DIR/task2_tb.vcd"

  rm -rf "$build_dir"
  mkdir -p "$build_dir"

  log_info "Compiling task2"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task2/tlc_pkg.vhd"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task2/daytime_clock.vhd"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task2/tlc_core.vhd"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task2/tlc_top.vhd"
  ghdl -a --std=08 --workdir="$build_dir" "$SCRIPT_DIR/task2/tlc_top_tb.vhd"
  ghdl -e --std=08 --workdir="$build_dir" tlc_top_tb

  log_info "Running task2 testbench"
  set +e
  ghdl -r --std=08 --workdir="$build_dir" tlc_top_tb --vcd="$vcd_file" --stop-time=20us
  local sim_rc=$?
  set -e

  if [[ "$sim_rc" -eq 0 ]]; then
    log_ok "task2 passed"
  else
    log_fail "task2 failed (exit code $sim_rc)"
    FAILURES=$((FAILURES + 1))
  fi

  log_info "Waveform: $vcd_file"
  open_wave "$vcd_file"

  return 0
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      task1|task2|all)
        TARGET="$1"
        shift
        ;;
      -w|--wave)
        OPEN_WAVE=1
        shift
        ;;
      -g|--gtkw)
        if [[ $# -lt 2 ]]; then
          log_fail "Missing argument for $1"
          print_usage
          exit 1
        fi
        GTKW_FILE="$2"
        shift 2
        ;;
      -c|--clean)
        CLEAN=1
        shift
        ;;
      -h|--help)
        print_usage
        exit 0
        ;;
      *)
        log_fail "Unknown argument: $1"
        print_usage
        exit 1
        ;;
    esac
  done
}

main() {
  parse_args "$@"

  if [[ "$CLEAN" -eq 1 ]]; then
    clean_results
  fi

  mkdir -p "$RESULTS_DIR"

  if ! check_dependencies; then
    exit 1
  fi

  case "$TARGET" in
    task1)
      run_task1
      ;;
    task2)
      run_task2
      ;;
    all)
      run_task1
      run_task2
      ;;
  esac

  if [[ "$FAILURES" -eq 0 ]]; then
    log_ok "Done"
    exit 0
  fi

  log_fail "Done with $FAILURES failing task(s)"
  exit 1
}

main "$@"
