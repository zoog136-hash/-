# Game pack (one-pick install)

The game pack replaces the separate inputs a fresh install needed (original
pack parts, the UI / world-links / smelt add-ons, the cooked actor parts, the
combat feedback sidecar and the startup seed shards). The player picks all of
its parts once in the app; nothing is downloaded at run time.

## Build

`tools/pack/build_game_pack.py` (Twm workflow `build-game-pack.yml`, draft
release `game-<id8>`). Inputs are the published ZIPs; each is checked against
the pins in the game code it is run with:

| group    | source                         | installed path                                  | pin checked at build                  |
|----------|--------------------------------|-------------------------------------------------|---------------------------------------|
| original | `pack-*` parts                 | unchanged (`tables/`, `bank/`, `images/`, ...)  | `TABLES_SHA`, every manifest SHA      |
| addon    | add-on ZIPs                    | descriptor sections (same roots and manifests)  | `WORLD_LINKS_SHA`, manifest SHA       |
| startup  | `startup-*` shards             | `startup_bakes/<index sha>/<name>.bin`          | stored digest of every entry          |
| feedback | combat feedback sidecar        | `cooked-feedback/<ARCHIVE_SHA>/<name>`          | `ARCHIVE_SHA`, `FILES`                |
| cooked   | `cooked-*` parts               | unchanged (`cooked/...`)                        | `PARTS` (whole-ZIP SHA-256)           |

Section manifests keep their bytes, so the manifest pins, the startup source
key, the cooked bank pin and every producer key are unchanged. `--used-set`
(`{"members": [...]}`, from the missing-resource gate) may leave out original
members; manifests and the tables ZIP are always kept.

Parts: `twilight523-game-<id8>-<n>of<N>.zip`, at most 1.9e9 bytes and 60,000
entries (no ZIP64). Every part starts with `source523/source523_part.json`
(`"game": true`, member rows `[path, bytes, sha256]`); part 1 then holds the
descriptor with a `game_pack` block (`schema`, per-group member count, bytes
and digest, cooked identity, feedback folder, startup index SHA-256s). The
fewest parts allowed by both limits are filled evenly (largest members first,
each into the lightest part with room), so no part is left small by the entry
limit; within a part members are sorted by group then path. Text and startup
seeds are deflated, the rest stored. The same inputs give byte-identical parts.

Group digest: SHA-256 over the group's sorted rows `path\0bytes\0sha256\n`.

Identical files travel once: an original or add-on member with the same
SHA-256 and size as an earlier one is not stored again. The part carrying the
first one lists `copies: [[target, source], ...]` and the installer writes a
real file at each target (no links: read speed comes first). Real 63fb1355
inputs: 17,049 copies, 1.16 GB, 8 parts -> 7 parts (12.92 GB in total).

## Install (`scripts/boot/source523_pack.gd`)

1. Each picked part is copied, mounted and extracted into `user://source523`;
   every member's size and SHA-256 must match its row; the copy is deleted.
2. The cooked rows of all parts, sorted by path, must hash to
   `cooked_actor_pins.MEMBERS_DIGEST`; the feedback files must match `FILES`.
3. Only then the descriptor becomes active, the cooked pack is recorded as
   installed and `user_data_gc.gd` removes leftovers.

## Add-ons (`tools/pack/make_addon_pack.py`, Twm `make-addon.yml`)

`source523_addon.json` schema `twilight-game-addon-v2`: `addon_id`,
`requires_pack_id`, `members` `[[path, bytes, sha256]]`, optional `sections`
and `startup` (seed index SHA-256s). It installs through the add-on picker into
the same root, only on the game pack it names. A member the base pack already
holds is allowed only with identical bytes. When a producer's code key
changes, its regenerated startup shard becomes an add-on (`--startup-zip`).

## User data GC (`scripts/boot/user_data_gc.gd`)

At install end and once per start: copied ZIPs and download leftovers,
`*.pending`, older cooked / feedback / startup generations, and (start only)
bake generations and `*.part` files the bake metadata does not point to.
Saves, settings, the installed pack, OTA updates and the boot guard's
moved-aside caches are never touched.

## Measured (523.1187 startup seeds, 385 entries)

| | bytes | decode |
|---|---|---|
| single `var_to_bytes` values (326) | 92.1 MB | 811 ms |
| same as JSON | 126.7 MB (+38 %) | 1,952 ms; 0 / 326 round-trip exactly |
| record files (59) | 870.7 MB | — |
| all, stored on device | 962.7 MB | — |
| all, deflated in the pack | 104 MB | — |
| all, zstd (`godot-zstd.v1` compact) | 69.0 MB | 600 ms (desktop) |
