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
## Release cooked-63fb1355-v2-r9 (zoog136-hash/Twm), cook run 48417414100 from
## game code 1ea2286a (PR #1502), kinds npc,town,class,transform,effect,doll,relic,
## lossless: 4,337 bundles / 9,919 entries, 4.05 GB. Over r8 it adds the bodies
## without a walk action (109 non-boss sprites / NpcClass 267) and the Orim NPCs.
## Of 9,922 cook jobs 3 are not cooked (npc 148, npc 3136, orim npc 79492:
## original_sp2_layout_unsupported_by_decoder; the runtime cannot draw them from
## the original either). r9 holds every bundle of the former r6 add-on addon1
## (5ef7f8b5, 26/26 by name). The previous releases stay published.
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "ca98677331b486611f8cdc356063523c93f4231555fa098287fe45c8aa6adac8"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"f564f822b26f13f22e20b42d75472f53cacf2d238b11e94f928d51a81ef2115b": [1, 3, "twilight523-cooked-1of3.zip"],
	"199e8a292304fcfba2d0b0ab6ebc8245519ab70dbe469d1cc5915f5812cbcc85": [2, 3, "twilight523-cooked-2of3.zip"],
	"931cdb6b6b5f358cd4dda660e4c59c2a646d423a9d212049b115812333b726d8": [3, 3, "twilight523-cooked-3of3.zip"],
}
## Cooked add-on packs carried by the game pack next to the main cooked pack
## (same format and bank, no file name overlap). None with r9.
## Cooked id -> {SHA-256 of each part -> [part, parts, file]}.
const ADDON_PACKS := {}
## Game pack seal (tools/pack/build_game_pack.py): the same cooked members,
## carried inside the game pack parts instead of the ZIPs above, are accepted
## only when the installer's digest over their verified rows (sorted
## "path\0bytes\0sha256\n" of r9 and every ADDON_PACKS member: 4,339 members,
## 4,050,929,024 bytes, computed from the pinned parts) equals this pin.
const MEMBERS_DIGEST := "a458fc7bf9383155a43d6bf1c049308113118e4770249ec86f4092b2b531a487"
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
static var members_digest: String = MEMBERS_DIGEST
