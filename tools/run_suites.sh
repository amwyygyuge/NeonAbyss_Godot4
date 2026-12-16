#!/usr/bin/env bash
# 依次运行全部无头回归套件；任意一套失败即以非零退出。
#   ./tools/run_suites.sh
#   GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot ./tools/run_suites.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
SUITES="m1 m2 combat_feel boss_acts protocols san_tempo coach tutorial balance p2"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	echo "找不到 Godot：$GODOT_BIN（用 GODOT_BIN=... 指定）" >&2
	exit 1
fi

for suite in $SUITES; do
	echo "===== ${suite} ====="
	"$GODOT_BIN" --headless --path "$ROOT" "res://tests/${suite}_suite.tscn"
done

echo "全部套件通过。"
