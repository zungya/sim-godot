#!/usr/bin/env bash
# Import resources and run verification from any working directory.
set -euo pipefail

task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
task_native=false
task_display=false
task_selected=()

task_usage() {
  printf 'Usage: %s [--native] [--display] [suite ...]\n' "$0"
  printf '  no suite names   run every headless suite, several at a time\n'
  printf '  suite ...        run only the named suites, e.g. scene_model editor_state\n'
  printf '  --native         also run the desktop-window variants of the selected suites\n'
  printf '  --display        also run the window-mode transitions (slow; toggles fullscreen)\n'
  printf 'SIM_FRONT_GODOT selects the Godot executable; SIM_FRONT_JOBS sets parallel headless runs.\n'
  printf 'Node.js is required for pysim browser tests; SIM_FRONT_NODE overrides the PATH lookup.\n'
  printf 'pysim runs uv/pytest, including at least 120 random real Godot parity sessions.\n'
  printf 'SIM_FRONT_PYSIM_TIMEOUT sets the separate pysim limit (default 600 seconds).\n'
  printf 'Optional torch tests: uv run --project pysim --extra torch --locked pytest pysim/torch_tests\n'
  printf 'SIM_FRONT_TIMEOUT is the limit in seconds for one suite (default 120); a stuck suite fails.\n'
}

for task_arg in "$@"; do
  case "$task_arg" in
    --native) task_native=true ;;
    --display) task_display=true ;;
    --help|-h) task_usage; exit 0 ;;
    -*) printf 'Unknown argument: %s\n' "$task_arg" >&2; exit 2 ;;
    *) task_selected+=("$task_arg") ;;
  esac
done

task_godot="${SIM_FRONT_GODOT:-}"
if [[ -z "$task_godot" ]]; then
  task_godot="$(command -v godot || true)"
  if [[ -z "$task_godot" && -x /Applications/Godot.app/Contents/MacOS/Godot ]]; then
    task_godot=/Applications/Godot.app/Contents/MacOS/Godot
  fi
fi
if [[ ! -x "$task_godot" ]]; then
  printf 'Godot executable not found. Set SIM_FRONT_GODOT to its full path.\n' >&2
  exit 2
fi

task_checks=(headless project display portability project_manager basemap_loader grid_calibration grid_window_layout new_map map_tabs workspace_preview scene_layers scene_context terrain_panel terrain_editing terrain_shapes terrain_inspector terrain_occupancy node_document_ui scene_documents document_edgecases strict_json i18n_contract i18n i18n_ui scene_model node_codec project_storage editor_state editor_actions_ui analyse_mode_ui analysis_ui analysis_thread_ui analysis_settings_ui analysis_timeline_ui workspace_slice scene_export scene_export_ui object_placement camera_placement logic_rules signal_gateway signal_gateway_ui logic_rules_ui logic_editor_ui logic_templates_ui object_signals character character_vision character_vision_ui simulation simulation_ui simulation_phase_2 simulation_phase_2_ui sim_observation sim_protocol sim_runner sim_interface_ui settings_ui gateway_launcher_ui marker_layout character_indicator analysis analysis_thread analysis_dynamic analysis_polish analysis_polish_high analysis_polish_ui analysis_settings behavior_format behavior_format_ui behavior_runtime navigation behavior_simulation behavior_ui behavior_tree_ui route_ui interaction_rules interaction_protocol interaction_rules_ui interaction_rules_phase_2_ui pysim)
# Suites with a desktop-window variant; names ending in ":flag" pass --native to the script.
task_native_checks=(i18n_ui:flag grid_calibration:flag grid_window_layout new_map map_tabs scene_layers:flag scene_context:flag terrain_panel:flag terrain_editing:flag terrain_shapes:flag terrain_inspector:flag terrain_occupancy:flag node_document_ui:flag scene_documents document_edgecases:flag editor_state editor_actions_ui:flag analyse_mode_ui:flag analysis_ui:flag analysis_thread_ui:flag analysis_polish_ui:flag analysis_settings_ui:flag analysis_timeline_ui:flag workspace_slice:flag scene_export_ui:flag object_placement:flag camera_placement:flag signal_gateway_ui:flag logic_rules_ui:flag logic_editor_ui:flag logic_templates_ui:flag object_signals:flag character:flag character_vision_ui:flag simulation_ui:flag simulation_phase_2_ui:flag sim_interface_ui:flag settings_ui:flag gateway_launcher_ui:flag marker_layout:flag character_indicator:flag behavior_format_ui:flag behavior_ui:flag behavior_tree_ui:flag route_ui:flag interaction_rules_ui:flag interaction_rules_phase_2_ui:flag)

if [[ "${#task_selected[@]}" -gt 0 ]]; then
  for task_name in "${task_selected[@]}"; do
    if [[ " ${task_checks[*]} " != *" $task_name "* ]]; then
      printf 'Unknown suite: %s\nAvailable: %s\n' "$task_name" "${task_checks[*]}" >&2
      exit 2
    fi
  done
  task_checks=("${task_selected[@]}")
fi

if [[ " ${task_checks[*]} " == *" pysim "* ]] && ! command -v uv > /dev/null 2>&1; then
  printf 'uv executable not found; install uv to run pysim verification.\n' >&2
  exit 2
fi

task_node="${SIM_FRONT_NODE:-$(command -v node || true)}"
if [[ " ${task_checks[*]} " == *" pysim "* ]] && [[ ! -x "$task_node" ]]; then
  printf 'Node.js executable not found. Set SIM_FRONT_NODE to its full path for browser verification.\n' >&2
  exit 2
fi

task_jobs="${SIM_FRONT_JOBS:-}"
if [[ -z "$task_jobs" ]]; then
  task_jobs="$(sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || printf '4')"
  if [[ "$task_jobs" -gt 6 ]]; then task_jobs=6; fi
fi

# A script error can leave a suite running without ever reaching finish(); stop it instead of waiting.
task_timeout="${SIM_FRONT_TIMEOUT:-120}"
task_limit=()
if command -v perl > /dev/null 2>&1; then
  task_limit=(perl -e 'alarm shift @ARGV; exec @ARGV' "$task_timeout")
fi

task_log_dir="$task_root/.godot/verification"
mkdir -p "$task_log_dir"
task_failures=0

# Runs one Godot invocation; the exit status is stored next to the log for later reporting.
start_check() {
  local task_name="$1"
  shift
  local task_status=0
  ${task_limit[@]+"${task_limit[@]}"} "$task_godot" --path "$task_root" "$@" > "$task_log_dir/$task_name.log" 2>&1 || task_status=$?
  printf '%s\n' "$task_status" > "$task_log_dir/$task_name.status"
}

report_check() {
  local task_name="$1"
  local task_check_timeout="${2:-$task_timeout}"
  local task_log="$task_log_dir/$task_name.log"
  local task_status
  task_status="$(cat "$task_log_dir/$task_name.status")"
  rm -f "$task_log_dir/$task_name.status"
  if [[ "$task_status" -ne 0 ]] || grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:)' "$task_log"; then
    if [[ "$task_status" -eq 142 ]]; then
      printf 'FAIL %s (no result after %s s; stopped)\n' "$task_name" "$task_check_timeout" >&2
    else
      printf 'FAIL %s (exit %s)\n' "$task_name" "$task_status" >&2
    fi
    cat "$task_log" >&2
    task_failures=$((task_failures + 1))
  else
    printf 'PASS %s\n' "$task_name"
    grep -E 'verification:|checks.*failures|[0-9]+ passed' "$task_log" || true
  fi
}

run_check() {
  local task_name="$1"
  start_check "$@"
  report_check "$task_name"
}

run_check import --headless --editor --import --quit
if [[ "$task_failures" -ne 0 ]]; then
  printf 'Resource import failed; logs: %s\n' "$task_log_dir" >&2
  exit 1
fi

# Headless suites are independent processes with their own temporary folders.
for task_check in "${task_checks[@]}"; do
  if [[ "$task_check" == pysim ]]; then continue; fi
  while [[ "$(jobs -rp | wc -l)" -ge "$task_jobs" ]]; do sleep 0.05; done
  start_check "$task_check" --headless -s "res://tests/verify_$task_check.gd" &
done
wait
for task_check in "${task_checks[@]}"; do
  if [[ "$task_check" == pysim ]]; then continue; fi
  report_check "$task_check"
done

if [[ " ${task_checks[*]} " == *" pysim "* ]]; then
  task_python_status=0
  task_python_timeout="${SIM_FRONT_PYSIM_TIMEOUT:-600}"
  task_python_limit=()
  if command -v perl > /dev/null 2>&1; then
    task_python_limit=(perl -e 'alarm shift @ARGV; exec @ARGV' "$task_python_timeout")
  fi
  SIM_FRONT_GODOT="$task_godot" PYSIM_REQUIRE_GODOT=1 SIM_FRONT_NODE="$task_node" PYSIM_REQUIRE_NODE=1 \
    ${task_python_limit[@]+"${task_python_limit[@]}"} uv run --project "$task_root/pysim" --locked pytest "$task_root/pysim/tests" \
    > "$task_log_dir/pysim.log" 2>&1 || task_python_status=$?
  printf '%s\n' "$task_python_status" > "$task_log_dir/pysim.status"
  report_check pysim "$task_python_timeout"
fi

if [[ "$task_native" == true ]]; then
  for task_entry in "${task_native_checks[@]}"; do
    task_check="${task_entry%%:*}"
    if [[ " ${task_checks[*]} " != *" $task_check "* ]]; then continue; fi
    if [[ "$task_entry" == *":flag" ]]; then
      run_check "native_$task_check" -s "res://tests/verify_$task_check.gd" -- --native
    else
      run_check "native_$task_check" -s "res://tests/verify_$task_check.gd"
    fi
  done
fi

if [[ "$task_display" == true ]]; then
  run_check native_display -s res://tests/verify_display.gd -- --native
fi

printf 'Verification complete: %s failed suites. Logs: %s\n' "$task_failures" "$task_log_dir"
[[ "$task_failures" -eq 0 ]]
