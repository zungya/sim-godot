#!/usr/bin/env bash
# Import resources and run verification from any working directory.
set -euo pipefail

task_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
task_native=false
for task_arg in "$@"; do
  case "$task_arg" in
    --native) task_native=true ;;
    --help|-h)
      printf 'Usage: %s [--native]\n' "$0"
      printf 'SIM_FRONT_GODOT selects the Godot executable; --native also checks desktop windows.\n'
      exit 0
      ;;
    *) printf 'Unknown argument: %s\n' "$task_arg" >&2; exit 2 ;;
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

task_log_dir="$task_root/.godot/verification"
mkdir -p "$task_log_dir"
task_failures=0

run_check() {
  local task_name="$1"
  shift
  local task_log="$task_log_dir/$task_name.log"
  local task_status=0
  "$task_godot" --path "$task_root" "$@" > "$task_log" 2>&1 || task_status=$?
  if [[ "$task_status" -ne 0 ]] || grep -Eq '(^|[[:space:]])(SCRIPT ERROR:|ERROR:)' "$task_log"; then
    printf 'FAIL %s (exit %s)\n' "$task_name" "$task_status" >&2
    cat "$task_log" >&2
    task_failures=$((task_failures + 1))
  else
    printf 'PASS %s\n' "$task_name"
    grep -E 'verification:|checks.*failures' "$task_log" || true
  fi
}

run_check import --headless --editor --import --quit
if [[ "$task_failures" -ne 0 ]]; then
  printf 'Resource import failed; logs: %s\n' "$task_log_dir" >&2
  exit 1
fi

task_checks=(headless project display project_manager basemap_loader grid_calibration grid_window_layout map_tabs workspace_preview scene_layers scene_context terrain_panel terrain_editing terrain_shapes terrain_inspector terrain_occupancy scene_codec project_store node_document_ui scene_documents document_edgecases strict_json scene_model node_codec project_storage editor_state)
for task_check in "${task_checks[@]}"; do
  run_check "$task_check" --headless -s "res://tests/verify_$task_check.gd"
done

if [[ "$task_native" == true ]]; then
  run_check native_grid_calibration -s res://tests/verify_grid_calibration.gd -- --native
  run_check native_grid_window_layout -s res://tests/verify_grid_window_layout.gd
  run_check native_map_tabs -s res://tests/verify_map_tabs.gd
  run_check native_scene_layers -s res://tests/verify_scene_layers.gd -- --native
  run_check native_scene_context -s res://tests/verify_scene_context.gd -- --native
  run_check native_terrain_panel -s res://tests/verify_terrain_panel.gd -- --native
  run_check native_terrain_editing -s res://tests/verify_terrain_editing.gd -- --native
  run_check native_terrain_shapes -s res://tests/verify_terrain_shapes.gd -- --native
  run_check native_terrain_inspector -s res://tests/verify_terrain_inspector.gd -- --native
  run_check native_terrain_occupancy -s res://tests/verify_terrain_occupancy.gd -- --native
  run_check native_node_document_ui -s res://tests/verify_node_document_ui.gd -- --native
  run_check native_scene_documents -s res://tests/verify_scene_documents.gd
  run_check native_display -s res://tests/verify_display.gd -- --native
  run_check native_editor_state -s res://tests/verify_editor_state.gd
fi

printf 'Verification complete: %s failed suites. Logs: %s\n' "$task_failures" "$task_log_dir"
[[ "$task_failures" -eq 0 ]]
