#!/usr/bin/env bash
#
# JO test runner — runs every regression gate headlessly, one command.
#
# Each gate is a self-checking Godot probe/scene that exits non-zero on failure.
# This script runs them all, prints a short summary per gate, and exits non-zero
# if ANY gate fails — so it doubles as the CI entry point.
#
# Usage:
#   ./run_tests.sh                         # uses `godot` on PATH (CI image)
#   GODOT=/home/me/bin/godot ./run_tests.sh   # point at a local Godot binary
#
# Notes:
#   - The e2e regression suite (and the model/skill checks inside it) read the
#     real .jo home (skills, models, config). .jo is user/runtime data, so run
#     this where that data exists (a dev checkout), or see test.yml for the CI
#     caveats around committing it.
#   - Gates that need the network or a display are intentionally excluded.

set -u

GODOT="${GODOT:-godot}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT" || exit 1

if ! command -v "$GODOT" >/dev/null 2>&1; then
	echo "run_tests: Godot binary not found ('$GODOT'). Set GODOT=/path/to/godot." >&2
	exit 2
fi

pass=0
fail=0
failed_names=""
tmp_log="$(mktemp)"
trap 'rm -f "$tmp_log"' EXIT

# run_gate <label> <cmd...> — runs one gate, shows its tail, tallies the result.
run_gate() {
	local label="$1"; shift
	echo "── $label"
	"$@" >"$tmp_log" 2>&1
	local code=$?
	# Surface the gate's own summary/verdict lines, not the engine noise.
	grep -E "checks, [0-9]+ failures|FAIL |== |probe:" "$tmp_log" | tail -8 \
		|| tail -8 "$tmp_log"
	if [ "$code" -eq 0 ]; then
		pass=$((pass + 1))
		echo "   ✓ pass"
	else
		fail=$((fail + 1))
		failed_names="$failed_names $label"
		echo "   ✗ FAIL (exit $code)"
	fi
}

# --- SceneTree gates (run via --script; they quit(<code>) themselves) --------
run_gate "model refactor / handler surface" \
	"$GODOT" --headless --path . --script res://test/model_refactor_probe.gd
run_gate "tooling core" \
	"$GODOT" --headless --path . --script res://test/tooling_core_probe.gd
run_gate "tooling catalog" \
	"$GODOT" --headless --path . --script res://test/tooling_catalog_probe.gd
run_gate "tooling registry" \
	"$GODOT" --headless --path . --script res://test/tooling_registry_probe.gd
run_gate "tooling routes" \
	"$GODOT" --headless --path . --script res://test/tooling_routes_probe.gd
run_gate "tooling panel" \
	"$GODOT" --headless --path . --script res://test/tooling_panel_probe.gd
run_gate "onboarding" \
	"$GODOT" --headless --path . --script res://test/onboarding_probe.gd
run_gate "home args (--home / --name)" \
	"$GODOT" --headless --path . --script res://test/home_args_probe.gd
run_gate "auto-update" \
	"$GODOT" --headless --path . res://test/auto_update_probe.tscn
run_gate "home seeding" \
	"$GODOT" --headless --path . --script res://test/seed_probe.gd
run_gate "web browser whitelist" \
	"$GODOT" --headless --path . --script res://test/web_browser_probe.gd
run_gate "update modal" \
	"$GODOT" --headless --path . res://test/update_modal_probe.tscn
run_gate "summary parse" \
	"$GODOT" --headless --path . --script res://test/summary_parse_probe.gd
run_gate "feed parse" \
	"$GODOT" --headless --path . --script res://test/feed_parse_probe.gd
run_gate "config dialog form rows" \
	"$GODOT" --headless --path . --script res://test/config_dialog_probe.gd
run_gate "setup flow (onboarding foundation)" \
	"$GODOT" --headless --path . --script res://test/setup_flow_probe.gd
run_gate "backdrop appearance" \
	"$GODOT" --headless --path . --script res://test/backdrop_probe.gd

# --- Node-scene gates (run via .tscn; they get_tree().quit(<code>)) ----------
run_gate "e2e regression (UI)" \
	"$GODOT" --headless --path . res://test/e2e_regression.tscn
run_gate "introductions chat sizing" \
	"$GODOT" --headless --path . res://test/intro_chat_probe.tscn
run_gate "on-screen keyboard" \
	"$GODOT" --headless --path . res://test/keyboard_probe.tscn

echo "=============================================="
echo "gates passed: $pass   failed: $fail"
if [ "$fail" -gt 0 ]; then
	echo "failed gates:$failed_names"
	exit 1
fi
exit 0