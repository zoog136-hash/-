#!/usr/bin/env bash
# Reseal tools/android/published_startup_ticket.json for the checked-out commit.
#
# The ticket proves that the OTA built from this tree starts on the published
# startup archive (the Twm release named by --release-tag). Any change to the
# shipped tree supersedes it (replay_published_startup.py seal-state), and CI
# then publishes an unsealed dev OTA. This script redoes the manual reseal:
#
#   1. editor import of this checkout (with the ticket's producer .import);
#   2. a pinned APK at version code --apk-code, its assets packed byte for byte
#      into the "android shell" PCK (tools/android/pack_shell.gd) and a feed;
#   3. published_startup.py at --candidate-code against the hosted archive
#      ZIPs and the original-pack selections;
#   4. replay_published_startup.py seal -> <out>/ticket.json.
#
# It needs the original 523 pack selections, which are never committed and
# never available to CI, so it runs only on a machine that has them. Commit
# <out>/ticket.json as tools/android/published_startup_ticket.json in a PR of
# its own; the ticket's reference version code must not exceed the main CI
# run number that will build it.
#
#   tools/android/reseal.sh --godot <godot> --seed-dir <dir> --release-tag startup-523.N \
#       --selection <source key>=<dir> --selection <source key>=<dir> --out <dir> \
#       --apk-code <N> --candidate-code <N> [--addon-name aN --addon-report <addon_pack_report.json>] \
#       [--retired NAME] [--allow-older-seed]
#
# --addon-name and --addon-report name the add-on that carries the archive, so
# the loading screen can say which file to install while it is missing. Without
# them the notice names no file.
#
# The two codes are the version codes of the pinned APK and of the sealed
# candidate (the ticket's reference). Pick them just above the current main
# run number (e.g. 1548 and 1549 when main CI is at 1547): the main run that
# builds the merged ticket must not be numbered below the candidate code.
#
# An archive baked before this commit is refused, with the names of what it
# lacks: phones would compute those products themselves at the first start.
# --allow-older-seed seals it anyway.
# A build that did not make a product the archive holds is always refused: seal
# again, or name a product this commit no longer makes with --retired NAME.
#
# --seed-dir holds the published archive: source523_seed.json and zips/*.zip.
# It may be a base seed that phones already have (its ZIPs unchanged, first)
# followed by a ZIP of only the products that changed since: the later ZIP
# replaces a name, and together they must hold every product of this commit.
# --addon-name then names the add-on with all of those ZIPs: a phone without
# the base needs it. The notice cannot name the small add-on beside it.
# ANDROID_HOME and JAVA_HOME must point at the Android SDK (build-tools with
# apksigner) and a JDK 17+. The checkout must be clean; every file the export
# touches is restored on exit.
set -euo pipefail

usage() { awk 'NR == 1 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"; exit 2; }
GODOT="" SEED="" TAG="" OUT="" APK_CODE="" CANDIDATE_CODE=""
SELECTIONS=() ADDON=() ADDON_NAME="" ADDON_REPORT="" OLDER=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --godot) GODOT=$2; shift 2 ;;
    --seed-dir) SEED=$2; shift 2 ;;
    --release-tag) TAG=$2; shift 2 ;;
    --selection) SELECTIONS+=(--selection "$2"); shift 2 ;;
    --out) OUT=$2; shift 2 ;;
    --apk-code) APK_CODE=$2; shift 2 ;;
    --candidate-code) CANDIDATE_CODE=$2; shift 2 ;;
    --addon-name) ADDON_NAME=$2; shift 2 ;;
    --addon-report) ADDON_REPORT=$2; shift 2 ;;
    --allow-older-seed) OLDER+=(--allow-older-seed); shift ;;
    --retired) OLDER+=(--retired "$2"); shift 2 ;;
    -h|--help) usage ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
done
[[ -n "$GODOT" && -n "$SEED" && -n "$TAG" && -n "$OUT" && "$APK_CODE" =~ ^[0-9]+$ && "$CANDIDATE_CODE" =~ ^[0-9]+$ ]] || usage
if [[ -n "$ADDON_NAME$ADDON_REPORT" ]]; then
  [[ -n "$ADDON_NAME" && -f "$ADDON_REPORT" ]] || { echo "give --addon-name and an existing --addon-report together" >&2; exit 2; }
  ADDON=(--addon-name "$ADDON_NAME" --addon-report "$(readlink -f "$ADDON_REPORT")")
fi
(( APK_CODE < CANDIDATE_CODE )) || { echo "--apk-code must be below --candidate-code" >&2; exit 2; }
# A public OTA replays two selections, or one when the game pack's startup key
# is the same with and without its add-ons (published_startup.py checks it).
[[ ${#SELECTIONS[@]} -eq 2 || ${#SELECTIONS[@]} -eq 4 ]] || { echo "give one or two --selection" >&2; exit 2; }
[[ -n "${ANDROID_HOME:-}" && -n "${JAVA_HOME:-}" ]] || { echo "set ANDROID_HOME and JAVA_HOME" >&2; exit 2; }
[[ -f "$SEED/source523_seed.json" && -d "$SEED/zips" ]] || { echo "--seed-dir needs source523_seed.json and zips/" >&2; exit 2; }
APKSIGNER=$(ls -d "$ANDROID_HOME"/build-tools/*/apksigner 2>/dev/null | sort -V | tail -1)
[[ -x "$APKSIGNER" ]] || { echo "apksigner not found under $ANDROID_HOME/build-tools" >&2; exit 2; }

ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"
[[ -z "$(git status --porcelain --untracked-files=no)" ]] || { echo "the checkout has local changes" >&2; exit 2; }
GODOT=$(readlink -f "$GODOT"); SEED=$(readlink -f "$SEED")
mkdir -p "$OUT"; OUT=$(readlink -f "$OUT")
COMMIT=$(git rev-parse HEAD)
T0=$(date +%s); log() { echo "[$(( $(date +%s) - T0 ))s] $*"; }

reset_version() {
  git checkout -q -- export_presets.cfg project.godot
  rm -f build_info.json
}
restore() {
  git checkout -q -- . 2>/dev/null || true
  rm -f build_info.json prepared_startup/builtin_startup_proof.json
}
trap restore EXIT
log "sealing $(git log --oneline -1)"

# 1) import, with the producer import the ticket was sealed with
python3 - <<'PY'
import json
from pathlib import Path
ticket = json.loads(Path("tools/android/published_startup_ticket.json").read_text())
Path("data/lineagem_base508/monster_full/monster_missing_members.csv.import").write_text(ticket["producer_import"])
PY
timeout 10800 "$GODOT" --headless --editor --path . --import > "$OUT/import.log" 2>&1 || true
git ls-files -m | { grep 'monster_missing_members.*translation' || true; } | xargs -r git restore
log "import done (script errors: $(grep -c 'SCRIPT ERROR' "$OUT/import.log" || true))"

set_version() {
  python3 - "$1" <<'PY'
import re, sys
from pathlib import Path
run = int(sys.argv[1]); name = f"523.{run}"
preset = Path("export_presets.cfg")
text = re.sub(r"^version/code=.*$", f"version/code={run}", preset.read_text(), flags=re.M)
preset.write_text(re.sub(r"^version/name=.*$", f'version/name="{name}"', text, flags=re.M))
project = Path("project.godot")
text = re.sub(r"^config/version=.*\n", "", project.read_text(), flags=re.M)
project.write_text(text.replace("[application]\n", f'[application]\nconfig/version="{name}"\n', 1))
PY
  python3 tools/android/update_pack.py build-info --version-code "$1" --version-name "523.$1" \
    --commit "$COMMIT" --godot-version "$("$GODOT" --version)" > /dev/null
}

# Export settings: SDK paths and the playtest keystore (tools/android).
python3 - <<'PY'
import os, re
from pathlib import Path
for name in ("editor_settings-4.tres", "editor_settings-4.7.tres"):
    path = Path.home() / ".config/godot" / name
    path.parent.mkdir(parents=True, exist_ok=True)
    data = path.read_text() if path.exists() else '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
    for key, value in (("export/android/android_sdk_path", os.environ["ANDROID_HOME"]),
                       ("export/android/java_sdk_path", os.environ["JAVA_HOME"])):
        entry = f'{key} = "{value}"'
        pattern = r"^" + re.escape(key) + r"\s*=.*$"
        data = re.sub(pattern, lambda _: entry, data, flags=re.M) if re.search(pattern, data, re.M) else data + "\n" + entry + "\n"
    path.write_text(data)
PY
for kind in RELEASE DEBUG; do
  export "GODOT_ANDROID_KEYSTORE_${kind}_PATH=$ROOT/tools/android/twilight-playtest.keystore"
  export "GODOT_ANDROID_KEYSTORE_${kind}_USER=twilight" "GODOT_ANDROID_KEYSTORE_${kind}_PASSWORD=twilight-playtest"
done

# 2) pinned APK -> android shell PCK and its feed
APK="$OUT/TWILIGHT-startup-523.$APK_CODE.apk"
set_version "$APK_CODE"
TWILIGHT_PRIVATE_STARTUP_SEED_PIN="$SEED/source523_seed.json" timeout 3600 \
  "$GODOT" --headless --path . --export-release "Android" "$APK" > "$OUT/export_apk.log" 2>&1 \
  || { tail -40 "$OUT/export_apk.log"; exit 1; }
"$APKSIGNER" verify "$APK"
PIN=$(unzip -p "$APK" assets/prepared_startup/source523_seed.json | sha256sum | cut -c1-64)
[[ "$PIN" == "$(sha256sum "$SEED/source523_seed.json" | cut -c1-64)" ]] || { echo "the APK does not carry the seed pin" >&2; exit 1; }
log "pinned APK $(stat -c %s "$APK") bytes"
SHELL_DIR=$(mktemp -d); trap 'rm -rf "$SHELL_DIR"; restore' EXIT
(cd "$SHELL_DIR" && unzip -q "$APK" 'assets/*')
"$GODOT" --headless -s tools/android/pack_shell.gd -- "$SHELL_DIR/assets" "$OUT/shell.pck" 2>&1 | grep PACKED
python3 tools/android/update_pack.py feed --pack "$OUT/shell.pck" --base-url https://example.invalid --output "$OUT/feed.json"
reset_version

# 3) candidate replayed on the published archive
set_version "$CANDIDATE_CODE"
mkdir -p "$OUT/res"
python3 tools/android/published_startup.py --godot "$GODOT" --timeout 3600 \
  --prepared-apk "$APK" --prepared-apk-sha256 "$(sha256sum "$APK" | cut -c1-64)" \
  --android-shell "$OUT/shell.pck" --previous-feed "$OUT/feed.json" --previous-pack "$OUT/shell.pck" \
  --archive-dir "$SEED/zips" --release-tag "$TAG" "${SELECTIONS[@]}" "${ADDON[@]}" "${OLDER[@]}" \
  --output "$OUT/res/verified.pck" --status "$OUT/res/status.json" > "$OUT/run.log" 2>&1 \
  || { tail -30 "$OUT/run.log"; exit 1; }
python3 - "$OUT/res/status.json" <<'PY'
import json, sys
status = json.load(open(sys.argv[1]))
if status["status"] != "included": sys.exit(f"not sealed: {status.get('reason')}")
for source, row in status["selections"].items():
    print(f"{source[:8]}: {row['entries']} products proved, left out {len(row['left_out'])} {row['left_out']}")
PY
log "published_startup done"

# 4) the ticket
python3 tools/android/replay_published_startup.py seal --verified "$OUT/res/verified.pck" \
  --status "$OUT/res/status.json" --output "$OUT/ticket.json"
log "sealed: $OUT/ticket.json (for $COMMIT)"
