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
## any pack with bank 9c95ea69 works). pack-bdc7c281 is pack-4d97efbf with its
## bank 91a136fd slimmed by slim_bank_candidates.py (Twm slim-bank run
## 50484792588): the audit-only raw candidate bodies moved to bank/audit.
const SOURCE_PACK_ID := "bdc7c281d74fa6ada9f6e8bf655a805e8e4fc56649f3cff293caabacb2a359bf"
const SOURCE_BANK_MANIFEST_SHA256 := "9c95ea69d6f72beb841d7491c9416a7a273cc9903eaa721a05c8acaedbf018ed"
## Release cooked-bdc7c281-v2-r11 (zoog136-hash/Twm), cook run 50489282748 from
## game code ecc21be8, kinds npc,town,class,transform,effect,doll,relic,
## lossless: 4,356 bundles / 9,998 entries, 4.06 GB, the same set as r10 on the
## unslimmed bank. 3 bundles / 4 npc entries are not cooked
## (original_sp2_layout_unsupported_by_decoder; the runtime cannot draw them
## from the original either).
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "547617092b10ba9d44d78b5aa024d35552a4311f6c4b45e550b55287c455a820"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"d52a08ed29cc36a3963c404071516608775c06ad86680d6a845bac2f0fb638b9": [1, 3, "twilight523-cooked-1of3.zip"],
	"72d80735fffb76da9093f6e8adb4edcfe0786fea332964f27d42569259019093": [2, 3, "twilight523-cooked-2of3.zip"],
	"59b7432e9cb235858b7edfa90c1e5bc2b45f61f43f84f5ab006ff10971fc3096": [3, 3, "twilight523-cooked-3of3.zip"],
}
## Cooked add-on packs carried by the game pack next to the main cooked pack
## (same format and bank, no file name overlap). None with r11.
## Cooked id -> {SHA-256 of each part -> [part, parts, file]}.
const ADDON_PACKS := {}
## Game pack seal (tools/pack/build_game_pack.py): the same cooked members,
## carried inside the game pack parts instead of the ZIPs above, are accepted
## only when the installer's digest over their verified rows (sorted
## "path\0bytes\0sha256\n" of r11 and every ADDON_PACKS member: 4,358 members,
## 4,059,316,633 bytes, computed from the pinned parts) equals this pin.
const MEMBERS_DIGEST := "a7d0b8d56bd3167ddbf6d14bf8c346aa9cbbfd6a5d77af220085a3182c81914e"
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
static var members_digest: String = MEMBERS_DIGEST
