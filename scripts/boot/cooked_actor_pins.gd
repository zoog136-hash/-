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
## any pack with bank 91a136fd works). pack-4d97efbf is the rebuild-bank run
## 48789099869 (Twm, code 2d927b7d) bank with the six dummy-shadow transforms.
const SOURCE_PACK_ID := "4d97efbffc17e02c227449181e6886f9493faa37cd137a6db4854d11d94577c7"
const SOURCE_BANK_MANIFEST_SHA256 := "91a136fd3ba93e186006f5fb7976271a179189cd349e5438a823ac26fe6ad6d1"
## Release cooked-4d97efbf-v2-r10 (zoog136-hash/Twm), cook run 48809560616 from
## game code a88162df, kinds npc,town,class,transform,effect,doll,relic,
## lossless: 4,356 bundles / 9,998 entries, 4.06 GB. Over r9 it is cooked from
## the rebuilt bank 91a136fd (transforms 16975, 18672, 18674, 18676, 18678,
## 18692 now carry their actions). 3 bundles / 4 npc entries are not cooked
## (original_sp2_layout_unsupported_by_decoder, as npc 3136 in r9; the runtime
## cannot draw them from the original either). It also holds the ten combat
## feedback overlays byte-identical to the r10-feedback add-on (run 48809603751).
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "e69052649a4be0bdf5356c0d4976fb86e2387ee0f94ff97341f9f3874f2ce0d0"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"d191cbdbeb5ba3d30585e2bf088a4248ec79024bb8345d45d95b42dfd2ea8b6a": [1, 3, "twilight523-cooked-1of3.zip"],
	"9e7e7748c4e4e9bb1fb6811aff6da84c4c5e3a8bb53395e2077920879e8e347a": [2, 3, "twilight523-cooked-2of3.zip"],
	"7fd09446c7c0078ecdaf8c455a773cc0ab7b6360d0dfe8c885d5c96832a48dc1": [3, 3, "twilight523-cooked-3of3.zip"],
}
## Cooked add-on packs carried by the game pack next to the main cooked pack
## (same format and bank, no file name overlap). None with r10.
## Cooked id -> {SHA-256 of each part -> [part, parts, file]}.
const ADDON_PACKS := {}
## Game pack seal (tools/pack/build_game_pack.py): the same cooked members,
## carried inside the game pack parts instead of the ZIPs above, are accepted
## only when the installer's digest over their verified rows (sorted
## "path\0bytes\0sha256\n" of r10 and every ADDON_PACKS member: 4,358 members,
## 4,059,357,997 bytes, computed from the pinned parts) equals this pin.
const MEMBERS_DIGEST := "9f78e67ef9ae85c3c3620c0162a48f9d0f37a31b7de1339688e73bdd34884978"
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
static var members_digest: String = MEMBERS_DIGEST
