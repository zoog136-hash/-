# Reusing startup data after an OTA

The release can include a small `startup_bake_reuse.json` alongside the existing
`startup_bake_pin.json`. It proves equivalence to particular prior cache files.
With matching original inputs, a player who already has those device caches
can use them after the update. A fresh profile still builds missing data from
its installed originals. An absent, unreadable or inapplicable proof uses the
usual regeneration path.

## Export an OTA

The Android Playtest workflow runs `startup_ota.py release` with public build
inputs. Its receipt records `omitted` and `private_inputs_missing`, with the
size and SHA-256 of the ordinary OTA. It checks those values against the
generated update feed.

In the authorized private build, run the release command from the same
imported, version-stamped checkout used to export the OTA. Supply the retained
previous release feed and PCK whose pin authorized the actual installed seed,
the verified installation directory from the resource chooser, and the exact
original selection used to build it. Keep those inputs and temporary storage
outside the export checkout.

```sh
python3 tools/android/startup_ota.py release \
  --godot "$GODOT" --output "$OUT/twilight-update.pck" \
  --status "$OUT/startup-ota-status.json" \
  --previous-feed "$PREVIOUS_FEED" --previous-pack "$PREVIOUS_PCK" \
  --previous-install "$VERIFIED_INSTALL" --source523-pack "$ORIGINAL_PACK" \
  --source "$VERIFIED_SOURCE_KEY"
```

The command exports a plain candidate, compiles its cache in an isolated
profile through the shipped Updater, and compares it with the verified
installed shards. The original selection for the candidate comes from the
unpacked original pack with no installed `startup_bakes`. Every pinned shard
and its stored payload must verify. Only matching product bytes are included
in the fresh proof. The second export is accepted when every plain member
matches and the embedded proof bytes match their SHA-256. The receipt records
both PCK digests and the proof digest. The release command uses only a proof
generated during that invocation and clears any inherited private APK seed pin
from both OTA exports.

Incomplete inputs produce `omitted`, and incompatible or damaged inputs or
exports produce `rejected` with the stage and reason in the receipt. Both
select the same plain PCK. A previous public OTA with an empty seed pin has
no installed shards to authorize under this path. Keep the original files,
prepared archives, temporary profiles and saves in the private builder.

## Generate device-cache metadata for a standalone audit

1. Export the previous and candidate versions with the production Godot and
   AndroidUpdatePack preset. Run each compiled version against the same verified
   original input selection and an isolated app profile. Let the original boot
   and field preparation finish. For the candidate run, start with a fresh
   profile and no installed seed, compatibility proof or imported device bakes.
   For the previous run, use the supported build's verified device cache. Keep
   the boot receipts and SHA-256s of both exports. The benchmark under
   tools/boot/benchmark_full_startup.gd can be run as an external SceneTree
   script against the compiled build. For a PCK overlay, start with its matching
   base resources and mount the verified update via the updater before selecting
   the original inputs. Record first accepted field movement when timing the
   full start.
2. Use the selected pack's tables SHA and effective manifest pin for each
   selected section, including any add-ons. `Source523Pack._startup_source_key`
   hashes this sorted JSON dictionary. For a release without that helper,
   derive the same fingerprint from its verified source descriptors. Use
   the compiled runtime engine version string and commit hash joined by `|`.
3. For Android OTA packaging, prepare a device-cache ticket from the exact
   previous official feed and PCK, the candidate PCK before adding a proof,
   and the two quiescent cache directories. The tool streams and checks every
   cache file it compares. The ticket contains SHA-256 metadata only.

   ```bash
   python3 tools/android/startup_ota.py prepare \
     --previous-feed "$PREVIOUS_FEED" --previous-pack "$PREVIOUS_PCK" \
     --previous-cache "$PREVIOUS_USER_DIR/current523_bake" --previous-source "$PREVIOUS_SOURCE_SHA" \
     --candidate-pack "$PLAIN_PCK" --candidate-cache "$CURRENT_USER_DIR/current523_bake" \
     --candidate-source "$CURRENT_SOURCE_SHA" --engine "$ENGINE_IDENTITY" \
     --output "$OUT/startup-ota-ticket.json"
   ```

   For the native item template alone, add `--native-item-templates-only` to
   `prepare`. Run the production item registrar against the compiled packs
   and the same verified original selection in two separate profiles. This
   requires and hashes the complete template from both profiles without
   requiring equipment, quest, or map bakes.

If the actual preceding pinned seed archive is available and should also
be reusable, the separate seed workflow uses the sealed outputs of
`build_startup_bakes.py` with `build_startup_bake_reuse.py`. The Android OTA
ticket here covers device caches. It cannot change the keys of an installed seed.

## Validate an unpublished OTA with an explicit ticket

The separate `export --ticket` command can audit a previously generated
SHA-only ticket. Run it in an isolated checkout with the regular Android
export preset and its normal `build_info.json`. Keep originals, saves and
generated cache files in the approved build environment.

Use the same staged project and build identity for the plain export, for the
ticket preparation above, and for the no-publish test below. Use a staging URL
in the generated feed for local verification.

```bash
godot --headless --path . --export-pack AndroidUpdatePack "$PLAIN_PCK"
```

```bash
python3 tools/android/startup_ota.py export \
  --ticket "$OUT/startup-ota-ticket.json" --output "$OUT/twilight-update.pck" \
  --status "$OUT/startup-ota-status.json"
python3 tools/android/update_pack.py feed --pack "$OUT/twilight-update.pck" \
  --base-url "$OTA_BASE_URL" --output "$OUT/update.json"
```

The exporter first creates a plain PCK. It matches the ticket to the exact
compiled member digests and compatibility key. The two version-stamped
members, `build_info.json` and `project.binary`, can differ from the ticket's
original export. The compatibility key covers the project configuration
without its version line. An item-template-only ticket also keeps the paths
and lengths of generated exported scenes and the UID cache. Their bytes can
differ between imports. The template reader still requires the exact
scripts/data key, verified original selection, and complete cached file hash.
During the same packaging run, every member of the plain PCK, including the
generated scenes, UID cache, build metadata and seed pin, must have the same
bytes in the second PCK. The second PCK must add exactly the approved proof
JSON. Only that verified result is eligible for the `included` status.

The `omitted` or `rejected` status accompanies the unchanged plain PCK. This
keeps the normal regeneration path when there is no reviewed ticket, the
packaged content differs, or the second export does not match. The status
JSON records which PCK was selected. An included status describes packaging.
Startup improvement depends on the player's stored keys and original input
selection. Retain the ticket only for the verified source selection and
compiled content.

For an unpublished PCK, verify the full member set and compare the embedded
proof against the exact previous published build:

```bash
python3 tools/android/startup_ota.py verify \
  --ticket "$OUT/startup-ota-ticket.json" --plain "$PLAIN_PCK" \
  --pack "$OUT/twilight-update.pck" --previous-feed "$PREVIOUS_FEED" \
  --previous-pack "$PREVIOUS_PCK"
```

## Check the resulting export

Run the packaging regression tests from the repository root.

```bash
python3 -m unittest discover -s tools/android -p 'test_startup_ota.py' -v
```

These tests exercise packaging with synthetic fixtures. Measure first install
separately with an empty profile and the normal game entry point.

Use the same saved profile snapshot to compare the official OTA and candidate.
Test a second profile with no prepared pack or local caches. Confirm candidate
cache hits with `reused=true` in `boot_progress.log` and check that the existing
save remains readable. A missing or wrong proof, changed producer key or
damaged cache must use the normal miss path. A damaged original must still
fail its original verification. Removing the candidate OTA should allow the
previous release to load an untouched matching generation. Repeat with the
actual target APK/OTA and original selection before making device performance
claims.
# Private build-time startup data

The Android and AndroidUpdatePack presets compile shipped skill reference
JSON alongside the existing built-in data. The caller still checks the JSON
identity and uses it if the binary companion is unavailable.

Private builds with the complete approved 523 selection can also compile the
items, equipment, skills, shops, quests, and pack inventories that normally
populate the storage cache on the first launch. Use an imported checkout
and the same Godot 4.7.2 engine and stamped source tree used for the export.

```sh
python3 tools/boot/prepare_private_startup.py \
  --godot "$GODOT" --source523-pack "$EXTRACTED_ORIGINAL_PACK" \
  --output "$PRIVATE_DIR/prepared"
```

The command runs the compiled Android preset through the loading screen,
character selection, and Main in an isolated profile. It packages only
allowlisted static cache outputs. The build has to produce the required item,
equipment, skills, shop, crafting, dungeon, UI-image and map caches. The
command checks the same pin and compiled producers in both Android preset
outputs. It exercises the resource chooser and installer on a staging copy of
the selected pack. A fresh process with an empty device cache verifies that the
installed seed supplies core startup bakes and the player can move. The
temporary profile and test save do not leave the build workspace. This smoke
test uses desktop Godot and the compiled Android PCK.

The private output contains `twilight-private-android.pck`,
`twilight-private-update.pck`, the ZIP files, `source523_seed.json`, and a
size, digest and smoke-test receipt in `verification.json`. An APK still
needs the usual Android export and signing steps. Set
`TWILIGHT_PRIVATE_STARTUP_SEED_PIN` to that exact pin when exporting the APK
from the same staged revision. The build embeds only the pin. Install the
separate ZIP files from the title or settings resource chooser after selecting
the matching original pack. Each part is smaller than 100,000,000 bytes.
The installer preserves the original, UI and cooked actor selection. Restart
after installation. Local
cache generations still take precedence. Missing, mismatched or damaged
entries use the normal storage-cache path and retain the original validation.

Pass `--compact` to test a smaller private installation with a matching
APK and OTA. Large cache members that benefit from compression use seekable
Godot Zstandard blocks. The builder verifies every decoded member against
the original cache digest. Installation verifies both representations before
publishing the index. Later starts verify the stored bytes and open the
decoded files through Godot's file reader. The original cache keys and bytes
are identical. Without `--compact`, the tool emits the existing raw members.
Only runtimes supporting the compact encoding can use these private archives.
The definition reader still accepts the verified raw tables and relation
indexes from the prior production reader when their original archive and
recorded producer key match.

The source manifests, original inputs, and installed cache members still
receive their existing SHA checks. Per-cell collision, rendering and GPU
uploads, loading a character's save, and binding live scene nodes remain
runtime operations. A regular export embeds a blank optional pin. Older
single-archive seeds and the OTA equivalence proof retain their own rules.
Private build outputs and original input packs must stay out of the public
build and repository.

### Reuse already published ZIPs from a compatible OTA

An authorized build can use `tools/android/published_startup.py` instead of
an ordinary optional-proof export. It takes the exact prepared APK with its
expected SHA-256, a Godot verification shell made from that APK's assets, the
prior official feed and PCK, and the two or more existing ZIPs from the given
Twm release tag. The command verifies those inputs and compiles each explicit
original selection from scratch through the existing APK updater and first
world movement. Each reusable entry must match the archive's canonical length
and SHA-256. The proof records the exact current producer key for that
selection. Each alternate selection needs its own independent build.

Pass `--prepared-apk`, `--prepared-apk-sha256`, `--android-shell`,
`--previous-feed`, `--previous-pack`, `--archive-dir`, `--release-tag`, and
`--selection ORIGINAL_SHA=/verified/originals` for each selection. Use
`--output` and `--status` outside all input directories. A compatible higher
version and the existing Android update preset are required. The final export
must differ from the tested ordinary PCK by exactly the two authenticated
metadata members. A rejected optional proof leaves an ordinary PCK.

An archive baked before the commit is refused, with the names it lacks and
the names whose contents differ: phones would compute those products
themselves at the first start. Bake a new archive, or pass
`--allow-older-seed` (also to `tools/android/reseal.sh`) to seal it anyway.

A build that did not make a product the archive holds is refused as well, with
its name: the proof would leave it out and phones would make it again. Seal
again; for a product the commit no longer makes, pass `--retired NAME`.
`--allow-older-seed` does not skip this check.

The release may hold a base seed that phones already have, with its ZIPs
unchanged and first, and then a ZIP of only the products that are new or whose
contents changed. A later ZIP replaces the earlier contents of a name; the
same contents in two ZIPs are refused, and so is a ZIP whose products are not
the ones its index lists. Together they must hold every product
of the commit, or the seal is refused as above. The proof lists each name once,
in the ZIP that holds its current contents, because the game rejects a proof
that lists a name twice.

On Android, the matching mounted OTA can download any missing authorized
shard directly from the existing Twm release. The preparation screen can be
skipped. The download uses the game's private directory and the same ZIP,
index, canonical payload, and producer checks as the manual installer. A
missing, corrupt or unavailable shard falls back to the normal game boot.
The OTA adds only approval metadata. Don't add original inputs, user saves,
ZIPs or credentials to the repository or public workflow. Local and PR exports
can produce an ordinary OTA when private verification inputs are unavailable.

The public Android workflow replays the checked-in `published_startup_ticket.json`
for the exact shipped checkout it certifies. The ticket carries hashes, keys,
lengths and one generated import setting. It contains no prepared archive or
original resource data. Before import, the workflow restores the verified UID
for the CSV metadata included in the global producer key, then restores the
tracked translation products that a cold import rewrites. It verifies the
compiled runtime against the ticket before binding the proof to the workflow's
current version and commit. Only the version stamp and the known generated
Godot IDs can vary. Changes to the shipped runtime require a newly verified
ticket on main. Before replacing `playtest-latest`, the publish job reads the
staged PCK, feed and any APKs and verifies the build commit, artifact identity
and approval for both source selections. A failed check preserves the existing
public release.

Only a sealed build with a startup ticket the public feed does not have yet
replaces `playtest-latest` (`update.json`, the OTA pack and both APKs). An
unsealed main build, or a sealed one that repeats the published ticket, keeps
its files as workflow artifacts and changes nothing public. Installed games
wait for the next sealed build; its higher version code also updates a phone
that took an unsealed build earlier. When the compatibility key changes,
installed APKs are asked to install the new APK once the first sealed build of
that line is published.

Within the publication lock, the job compares the candidate against the current
GitHub release feed and its referenced PCK digest before uploading. A lower
version and a repeat with the same version and PCK digest leave the release
as it is. The same version with different bytes fails the job. Before the
first feed exists, an already uploaded PCK also sets a version floor.

The matched release and debug APKs carry the same approval under a dedicated
APK resource path. The build verifies the APK producer bytes, approval and
build stamp against the verified OTA. A fresh APK can offer the existing Twm
shards during first launch. A mounted OTA uses its own approval and file
verification.
