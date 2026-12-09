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
## Release cooked-63fb1355-v2-r6 (zoog136-hash/Twm, private), cook run 46617400580
## from game code 6ac6101 (main after #1131), kinds npc,class,transform,effect
## plus doll,relic: 3,813 bundles / 9,325 entries, 3.37 GB. The same npc / class /
## transform / effect entry counts as r5 plus the summoned bodies of every non-test
## magic doll card (167) and relic card (144). Those were not cooked before, so
## the phone drew each companion from the original SP2 every physics tick
## (523.1093 in town: preview.cached 132 calls / 153 ms of CPU per second).
## The previous releases stay published.
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "27b0ca6b03c0ed9ddb195e3c7fbdac72e9cdaf75a9bc94281850e6e0cb64085a"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"a6188a3bb12413dd5c28545782dc4c4f1a934b8e7de6608ddd4fa67af892268b": [1, 2, "twilight523-cooked-1of2.zip"],
	"9eb3d57e84bec7f5c7e069cc0cac9d65d3b3c0b0719af06eabb0481f679cdf38": [2, 2, "twilight523-cooked-2of2.zip"],
}
## Game pack seal (tools/pack/build_game_pack.py): the same cooked members,
## carried inside the game pack parts instead of the two ZIPs above, are
## accepted only when the installer's digest over their verified rows
## (sorted "path\0bytes\0sha256\n", 3,815 members, 3,372,845,366 bytes,
## computed from the two pinned parts) equals this pin.
const MEMBERS_DIGEST := "fbfe58929a27d607719e2a8d9ff733233c2345ccb18dcce3fe1f96e34081ff3a"
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
static var members_digest: String = MEMBERS_DIGEST
