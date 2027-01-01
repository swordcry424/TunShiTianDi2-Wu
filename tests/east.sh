#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
GODOT="${GODOT:-$HOME/Library/Application Support/TunShiTianDi2.Godot/Godot.app/Contents/MacOS/Godot}"
if [ ! -e override.cfg ]; then
  printf '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="FC2-Wu-Rewrite-Test"\n' >override.cfg
fi
grep -qx 'config/custom_user_dir_name="FC2-Wu-Rewrite-Test"' override.cfg
grep -qx 'config/use_custom_user_dir=true' override.cfg
if [ ! -d .godot/imported ]; then "$GODOT" --headless --import; fi
run_scene() {
  "$GODOT" --headless --path "$PWD" --script "tests/$1.gd"
}
case "${1:-test}" in
  play) exec "$GODOT" --path "$PWD" ;;
  fan|xiangyang|retake|gate|palace|start|luoyang) exec "$GODOT" --path "$PWD" --windowed --script tests/east_demo.gd -- "$@" ;;
  live)
    run_scene east_live
    "$GODOT" --headless --script tests/east_live.gd -- --counties ;;
  trained) "$GODOT" --headless --script tests/east_balance.gd -- --trained ;;
  balance|compare|walk|loot|prepare|scenes|villagers|magic|strategy|council) run_scene "east_$1" ;;
  test)
    run_scene return_departing_gear
    run_scene east
    run_scene east_prepare
    run_scene east_scenes
    run_scene east_council
    run_scene east_villagers
    run_scene east_walk
    ./tests/east.sh live
    run_scene east_magic
    run_scene east_strategy
    run_scene east_loot
    for site in start luoyang fan xiangyang retake gate palace; do
      "$GODOT" --headless --script tests/east_demo.gd -- "$site" --check
    done
    run_scene east_balance ;;
  *) echo "用法 $0 [test|trained|scenes|villagers|magic|strategy|council|prepare|walk|live|loot|balance|compare|play|start|luoyang|fan|xiangyang|retake|gate|palace]" >&2; exit 2 ;;
esac
