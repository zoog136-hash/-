extends RefCounted
## Pins of the cooked actor pack this build accepts (private Twm release
## `cooked-<pack id 8>-<FORMAT_TAG>`, made by .github/workflows/cook-actors.yml
## in zoog136-hash/Twm from the original pack named below).
##
## Integrity (docs/RESOURCE_INTEGRITY_POLICY.md, 2026-11-16 user approval
## "변환 시 1회 검증 + 변환물 SHA 고정"): the originals are verified once by the
## cook run (bank manifest pin + every SP2 member SHA-256 through the runtime
## bank); each cooked ZIP part is then pinned here by SHA-256 and checked once
## when it is installed. A part whose SHA-256 is not listed is rejected.
## Changing the cooked pack means changing these pins in a reviewed PR.
const COOKED_DIR := "cooked"
## Original pack the cooked pack was made from (informational: cooked actors
## are matched by content, the bank manifest SHA-256 below, so the same bank in
## pack-b2162b06 (28 parts) or its repack pack-63fb1355 (8 parts) both work).
const SOURCE_PACK_ID := "63fb13551f0335bcc83efcde79170ec0deebc850a3138fa3b90493af879a357c"
const SOURCE_BANK_MANIFEST_SHA256 := "587b419b38fd9e66639b315788011c986439a005b2525942162ff71febc81eeb"
## Release cooked-63fb1355-v2-r4 (zoog136-hash/Twm, private), cook run 46267749250
## from game code 23a43b55 (main cf65aa49 + #1071 cook NPC filter): 3,396
## bundles / 8,906 entries, 3.24 GB. Adds 22 NPC bodies whose bank declares no
## damaged action (질풍의 거대 드레이크 16248 and other field bosses, #1048) and
## records original attr128 as multiply itself (the legacy correction in
## cooked_actor_store.gd is bound to the previous cooked id).
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "ae957733c41691c3bf673ba1d948768ffea3aa5e027a28f9d02e0fd104cbc6f4"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"158e33e91fdfe3a7d4988e4401c7751db90e0ca5080a303c1834416f9a0772e0": [1, 2, "twilight523-cooked-1of2.zip"],
	"8d9d0275fd1fab5a072934ee89cf80b0c23cdc7f99178cdcf3fc3a234116a8de": [2, 2, "twilight523-cooked-2of2.zip"],
}
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
