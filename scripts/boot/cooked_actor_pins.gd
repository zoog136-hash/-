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
## Release cooked-63fb1355-v2-r5 (zoog136-hash/Twm, private), cook run 46536219473
## from game code 7e77c64 (main + #1120 cook effect sole-action fallback):
## 3,502 bundles / 9,014 entries, 3.28 GB. Same members as r4 (byte-identical
## CRC/size) plus 106 effect bundles the runtime selects through the sole
## original action when EffectSpriteActionNo is not one of the sprite's
## actions (큐어 포이즌 871, 인카네이션 24944, 토마호크 28375 ...), which the
## phone composed from the original SP2 at runtime before; 2 effect bundles
## gain such an entry. The previous releases stay published.
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "65e9ba9f5dd6a35f09948668682684299051d581e4425e1675f7be041f60acdf"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"2a1701b66071dc28e68dce02b8df7b88219f8ab290dfacb48bfff70571db1a79": [1, 2, "twilight523-cooked-1of2.zip"],
	"5d1976f6311f42511234774d96053d92f816fa8d63ad26f4f84beaf9333c9fff": [2, 2, "twilight523-cooked-2of2.zip"],
}
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
