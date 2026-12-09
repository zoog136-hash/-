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
## Release cooked-63fb1355-v2-r8 (zoog136-hash/Twm), cook run 48219868827 from
## game code 76dcbcac, kinds npc,town,class,transform,effect,doll,relic,
## lossless: 4,146 bundles / 9,717 entries (town 153), 3.88 GB; one npc bundle
## (3136, original_sp2_layout_unsupported_by_decoder) failed (r6: 28). r8 holds
## every bundle of the former r6 add-on addon1 (5ef7f8b5, 26/26 by name), so no
## cooked add-on pack is carried next to it. The previous releases stay published.
## Identity of the cooked pack (every part's source523_part.json pack_id).
const COOKED_ID := "f03e2776337e757b87fc819107f1e8be9be220bf2dc20711c908c18c4bf12660"
## SHA-256 of each cooked ZIP part -> [part, parts, file name].
const PARTS := {
	"c8ca6ea2a3d8724dea839e860804fb4a48c1516971ad4c10e7d9eff80da0d318": [1, 3, "twilight523-cooked-1of3.zip"],
	"3ee6dd32fc62d31fff9e71d73de05ddafce7554f25781fccf197a805f316b0b1": [2, 3, "twilight523-cooked-2of3.zip"],
	"03330e129f8c3c045f521a412cba2f0216a50e468e893ca257b2f7740c61db75": [3, 3, "twilight523-cooked-3of3.zip"],
}
## Cooked add-on packs carried by the game pack next to the main cooked pack
## (same format and bank, no file name overlap). None with r8.
## Cooked id -> {SHA-256 of each part -> [part, parts, file]}.
const ADDON_PACKS := {}
## Game pack seal (tools/pack/build_game_pack.py): the same cooked members,
## carried inside the game pack parts instead of the ZIPs above, are accepted
## only when the installer's digest over their verified rows (sorted
## "path\0bytes\0sha256\n" of r8 and every ADDON_PACKS member: 4,148 members,
## 3,876,284,642 bytes, computed from the pinned parts) equals this pin.
const MEMBERS_DIGEST := "957b10971ea4b87118e5bad39c48987f9374e50c2f8f5c39cab8cab2238a68a5"
## Tests substitute their fixture's pins.
static var cooked_id: String = COOKED_ID
static var parts: Dictionary = PARTS
static var members_digest: String = MEMBERS_DIGEST
