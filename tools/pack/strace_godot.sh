#!/bin/bash
# Godot wrapper for the pack usage trace (pass it as tools/ci_core.py --godot).
# Runs the real Godot under strace (file-path syscalls only), then reduces the
# trace to the pack members it touched or asked for (tools/pack/trace_members.py)
# and deletes the raw trace. Exit status is Godot's.
#   PACK_TRACE_GODOT  real Godot binary
#   PACK_TRACE_DIR    folder for the per-run JSON reductions
#   PACK_TRACE_ROOTS  space separated NAME=DIR pack roots (e.g. "pack=/x/source523")
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mkdir -p "$PACK_TRACE_DIR"
id="$(date +%s%N)-$$"
trace="$PACK_TRACE_DIR/$id.strace"
strace -f -qq --seccomp-bpf -e trace=openat,open,stat,newfstatat,statx,access,faccessat,faccessat2,readlink -e signal=none \
  -o "$trace" "$PACK_TRACE_GODOT" "$@"
status=$?
roots=()
for root in $PACK_TRACE_ROOTS; do roots+=(--root "$root"); done
python3 "$here/trace_members.py" "$trace" "${roots[@]}" --out "$PACK_TRACE_DIR/$id.json" 2>/dev/null || echo "PACK_TRACE_REDUCE_FAILED $id" >&2
rm -f "$trace"
exit $status
