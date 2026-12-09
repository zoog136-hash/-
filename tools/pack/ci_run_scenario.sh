#!/bin/bash
# One part of the representative scenarios (tools/pack/usage_scenarios.gd) on
# the actual Main, under tools/pack/strace_godot.sh.
#   ci_run_scenario.sh <windows|classes|items|phone|lands-N> <output dir>
# Env: PACK_TRACE_GODOT, PACK_TRACE_DIR, PACK_TRACE_ROOTS (pack=DIR [cooked=DIR]),
#      SCENARIO_LAND_SLICES ("a:b c:d ...", indexed by N).
set -uo pipefail
part=$1; out=$2
mkdir -p "$out"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
pack=""; cooked=""
for root in $PACK_TRACE_ROOTS; do
  case "$root" in pack=*) pack="${root#pack=}";; cooked=*) cooked="${root#cooked=}";; esac
done
args=(--source523-pack="$pack")
if [ -n "$cooked" ] && [ -d "$cooked" ]; then args+=(--twilight-cooked-actors="$cooked"); fi
profile="$(mktemp -d)"
export XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache"
display=(--headless)
case "$part" in
  windows) args+=(--phases=windows,worldmap,tables,equipment523,lobby,guardian523,lobby_render,guardian_render,lands --lands=0:3); display=(--rendering-driver opengl3) ;;
  classes) args+=(--phases=classes) ;;
  items) args+=(--phases=items) ;;
  phone) args+=(--phone=1 --phases=classes,lands,cooked_diff --lands=0:200 --land-frames=60) ;;
  lands-*)
    read -r -a slices <<< "${SCENARIO_LAND_SLICES:-0:}"
    args+=(--phases=lands "--lands=${slices[${part#lands-}]}" --land-frames=60) ;;
  *) echo "unknown part $part" >&2; exit 2 ;;
esac
command=("$here/strace_godot.sh" "${display[@]}" --path "$PWD" -s res://tools/pack/usage_scenarios.gd -- "${args[@]}")
if [ "$part" = windows ]; then
  timeout 16000 xvfb-run -a -s "-screen 0 1280x720x24" "${command[@]}" > "$out/scenario.log" 2>&1
else
  timeout 16000 "${command[@]}" > "$out/scenario.log" 2>&1
fi
status=$?
grep -a "^USAGE_SCENARIO" "$out/scenario.log" | cut -c1-2000 || true
python3 "$here/log_signals.py" "$out/scenario.log" --out "$out/log-signals.json"
echo "SCENARIO_EXIT $part $status"
exit $status
