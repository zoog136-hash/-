#!/usr/bin/env python3
"""Fail if old or self-made pictures can come back.

User decisions: 2026-11-10 (old pack removed) and 2026-11-17 ("자체 이미지화는
하나도 하지 마. 연결 안 됐으면 차라리 그냥 비워놔"). The game shows only the
original 523 resources from the separately installed resource pack; an
unconnected slot stays empty.

1. Committed files: under assets/ only the font, the Android launcher icons
   (assets/boot/twilight_icon*, kept by user decision 2026-11-17) and shader
   code are allowed. No picture is committed anywhere else (no screenshots in
   docs/ or tests/). external_map_packs/ and samples/ must be empty.
2. Code (scripts/, addons/, scenes/, Main.tscn) names no retired res://assets/
   file, and never calls ResourceLoader.exists() directly: an OTA update pack
   cannot delete files an older APK still carries, so an exists() check would
   bring the removed art back. Code asks scripts/resources/retired_assets.gd.
3. Bypass rules (user decision 2026-12-08 "우회 경로도 막아"):
   - A load() of a path held in a variable or data field (for example a
     res://assets/ path read from data/*.json) asks the retirement gate
     (usable()/retired()) earlier in the same function. Loads of
     UPPER_CASE constants and res://scripts/ paths are code, not pictures.
   - Code that asks item_icon_identity for an icon also checks its
     "approximation" mark: a TWILIGHT 근사 pairing (another item's original
     icon) is never shown.
   - No same-category picture borrowing ("approx_same_category").
4. Old maps (2026-12-09, original 523 only): the old native PNG, remake,
   authored and base508 test map/render/spawn modules and their data stay
   deleted (RETIRED_MAP_PATHS), and code names neither those paths nor their
   class/registry names (RETIRED_MAP_CODE).
5. Old catalogs (2026-12-09, original 523 only): catalog_v19.json,
   game_db_v17.json, catalog_image_index_v19.json and
   lineagem_verified_base_options.json are deleted (OLD_CATALOG_PATHS) and
   stay deleted; no code in scripts/, addons/, scenes/, tests/ or tools/
   names them outside a comment. Items come from the original 523 pack,
   cards from the original BuffCard decks.
"""
import json
import re
import subprocess
import sys

ALLOWED_PREFIXES = ("assets/fonts/", "assets/boot/twilight_icon")
ALLOWED_SUFFIXES = (".gdshader", ".gdshader.uid")
FORBIDDEN_ROOTS = ("external_map_packs/", "samples/")
PICTURE_SUFFIXES = (".png", ".jpg", ".jpeg", ".webp", ".gif", ".svg", ".bmp", ".tga", ".ktx", ".ctex", ".l1jpng")
CODE_ROOTS = ("scripts/", "addons/", "scenes/", "Main.tscn")
CODE_SUFFIXES = (".gd", ".tscn", ".tres")
GATE = "scripts/resources/retired_assets.gd"
ASSET_FILE = re.compile(r'res://(assets/[^"\'\s%]+\.[A-Za-z0-9]+)["\']')
EXISTS = re.compile(r"ResourceLoader\.exists\(")
VARIABLE_LOAD = re.compile(r"(?<![\w.])(?:ResourceLoader\.)?load\(\s*([^)\"\s][^)]*)")
CONSTANT_ARG = re.compile(r"^(?:str\()?(?:[A-Z][A-Z0-9_]*\.)?[A-Z][A-Z0-9_]*(?:\[|\)|$)")
FUNCTION_START = re.compile(r"^\s*(?:static\s+)?func\s")
GATE_CALL = re.compile(r"\b(?:usable|retired)\(")
ICON_IDENTITY_CALL = re.compile(r"\.icon_identity\(")
ICON_IDENTITY_OWNER = "scripts/ui/source523_item_identity.gd"
RETIRED_MAP_PATHS = (
    "scripts/maps/native_png_field.gd", "scripts/maps/native_png_renderer.gd",
    "scripts/maps/native_png_registry.gd", "scripts/monsters/native_png_spawns.gd",
    "scripts/maps/png_world_scale.gd", "scripts/maps/domination_png_gameplay.gd",
    "scripts/maps/remake_registry.gd", "scripts/maps/remake_renderer.gd",
    "scripts/maps/aden_png_chunk.gd", "scripts/maps/authored_remake_renderer.gd",
    "scripts/maps/authored_remake_field.gd", "scripts/maps/authored_collision_overlay.gd",
    "scripts/maps/source_png_game_registry.gd", "scripts/maps/source_png_review_pack.gd",
    "scripts/maps/png_review_layout.gd", "scripts/monsters/renewed_map_spawns.gd",
    "scripts/maps/base508_game_mode.gd", "scripts/maps/base508_game_field.gd",
    "scripts/maps/base508_game_renderer.gd", "scripts/maps/base508_source_edge_field.gd",
    "scripts/maps/base508_registered_navigation.gd", "scripts/maps/base508_walk_review.gd",
    "scenes/maps/base508_walk_review.tscn",
    "scripts/maps/host_portal_navigation.gd",
    "data/maps/native_png_", "data/maps/aden_faith_png_", "data/maps/domination_",
    "data/maps/oman_png_pack.json", "data/maps/png_map_sources.json", "data/maps/remake_",
    "data/maps/field_index.json", "data/maps_v18.json",
    "data/monsters/native_png_spawn_layout.json", "data/monsters/aden_faith_png_spawn_layout.json",
    "data/monsters/world_spawn_profiles.json",
    # L1J (Lineage 1 Java server) world: drops, shops, visuals, SPX actors and
    # the old addon folder (retired 2026-12-09; the 523 route search moved to
    # scripts/maps/source_navigation.gd).
    "addons/twilight_l1j/", "data/l1j/",
    "scripts/loot/source3_reviewed_drop.gd", "data/monsters/source3_reviewed_drops.json",
    "data/monsters/source3_drop_extensions.json",
)
RETIRED_MAP_CODE = re.compile(
    r"\b(?:NativePngField|NativePngRenderer|AuthoredRemakeField|RemakeSourceRenderer|"
    r"REMAKE_REGISTRY|NATIVE_PNG|BASE508_TEST|SOURCE_PNG_GAME|HOST_PORTALS|host_portal|"
    r"TwilightL1J\w*|SOURCE3_REVIEWED|EXTERNAL_SPX)\b|twilight_l1j|"
    r"res://(?:" + "|".join(re.escape(p) for p in RETIRED_MAP_PATHS) + r")")

# The private quest equipment view (its file, pins and command-line route)
# is retired: quest gear reads the compiled original rules model (2026-12-09).
RETIRED_QUEST_VIEW = re.compile(r"--quest-equipment-view|twilight-quest-equipment-view-v1|build_quest_equipment_view")
# The private equipment-rules file install is retired (2026-12-10): the rules
# are compiled from the installed original 523 definitions only. Its
# environment path, user:// active pointer, store, GUI installer and the
# catalog_v19-bound Python builder never come back in scripts/, tests/, tools/.
# Neither does the GradeID -> craftsman-level table (craftsman_weapon_rule):
# craftsman qualification is the original equipment/probability group rows.
RETIRED_RULES_FILE = re.compile(r"TWILIGHT_PATCH523_EQUIPMENT_(?:RULES|SHA256)|patch523-equipment-active\.json|patch523_pack_store|install_patch523_equipment_file|build_patch523_rules|규칙 팩 설치·교체|craftsman_weapon_rule")


# The CI test that boots Main over a leftover pointer names them on purpose.
RETIRED_RULES_FILE_PROBE = "tests/retired_rules_file_main_test.gd"


def retired_rules_file_violations(name, text):
    if name in OLD_CATALOG_SELF or name == RETIRED_RULES_FILE_PROBE:
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip().startswith(("#", "##")) and RETIRED_RULES_FILE.search(line):
            bad.append("%s:%d retired private equipment-rules file path %s (rules compile from the original pack)" % (name, number, RETIRED_RULES_FILE.search(line).group(0)))
    return bad


# The 523 drop-ZIP install path is retired (2026-12-10): drops and items are
# read from the original 523 definition tables only (patch523_monster_drops
# data(), input_kind current523_original_reference_rows). Its user:// store,
# the dev root argument, the drop/native-pack test ZIP arguments and both
# install UIs (settings drop ZIP, information-screen craft-item ZIP) never come
# back in scripts/, tests/, tools/.
RETIRED_DROP_ZIP = re.compile(
    r"lineagem_patch523_drops|--patch523-drop-root|--equipment523-native-drop-zip|--equipment523-pending-native-zip|"
    r"TWILIGHT_PATCH523_DROP_(?:UI_)?ZIP|InstallPatch523DropPack|Patch523InstallCraftCatalog|Patch523CraftCatalogDialog|"
    r"install_patch523_craft_catalog_zip|드랍 ZIP 설치|드랍 자료 ZIP|제작 아이템 자료 ZIP")
# The CI test that boots Main over a leftover drop store names it on purpose.
RETIRED_DROP_ZIP_PROBE = "tests/retired_drop_store_main_test.gd"


def retired_drop_zip_violations(name, text):
    if name in OLD_CATALOG_SELF or name == RETIRED_DROP_ZIP_PROBE:
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip().startswith(("#", "##")) and RETIRED_DROP_ZIP.search(line):
            bad.append("%s:%d retired 523 drop-ZIP path %s (drops come from the original definition tables)" % (name, number, RETIRED_DROP_ZIP.search(line).group(0)))
    return bad


# Test-only item records (tests/support/original_item_fixture.gd) for runs
# without the original pack. The runtime never reads them or their mark: a
# missing original item stays missing, never a fixture fallback.
TEST_FIXTURE_CODE = re.compile(r"tests/support/|source_test_fixture")
# Original PvP rows apply only against AI users (user decision 2026-12-10):
# no switch, projection or table may turn a PvP row into a PvE number, in the
# runtime (scripts/) or in the generators that bake data (tools/).
PVP_TO_PVE_SWITCH = re.compile(
    r"\b(?:pvp_bonus_in_pve|pvp_numeric_to_pve|project_pvp_to_pve|existing_single_player_pvp_to_pve|"
    r"_apply_pvp_only_catalog|_pvp_only_catalog_log|SINGLE_PLAYER_PVP)\b|PvP ?(?:→|->) ?PvE")
# A PvP BonusType name mapped to a lowercase key that is not a PvP key.
PVP_TO_PVE_MAPPING = re.compile(
    r"[\"'](?:Pierce|Ignore)?PVP\w*[\"']\s*:\s*[\[(]?\s*[\"'](?!pvp|source_pvp)([a-z_][\w:]*)[\"']")
PVP_TO_PVE_SUFFIXES = (".gd", ".py")
# Skill passive receivers (data/skills/*.json) are data, not code: a PvP row's
# receiver stat must stay a PvP stat, and a typed or PvE-only percent
# reduction must never land in the shared received-reduction bucket (it would
# reduce every attack kind, or AI users' hits). 2026-12-10, combat audit B.
SKILL_RECEIVER_FILES = "data/skills/"
PVP_RECEIVER = re.compile(
    r"[\"](?:Pierce|Ignore)?PVP\w*[\"]\s*:\s*\{[^{}]*?[\"]stat[\"]\s*:\s*[\"](?!pvp)([A-Za-z_][\w:]*)[\"]")
TYPED_REDUCTION_RECEIVER = re.compile(
    r"[\"]((?:Melee|Range|Magic|PVE)DamageReductionPercent)[\"]\s*:\s*\{[^{}]*?[\"]stat[\"]\s*:\s*[\"]receivedReductionPct[\"]")


def skill_receiver_violations(name, text):
    if not name.startswith(SKILL_RECEIVER_FILES) or not name.endswith(".json"):
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        for mapped in PVP_RECEIVER.finditer(line):
            bad.append("%s:%d PvP receiver mapped to non-PvP stat %s (PvP rows apply only against AI users)" % (name, number, mapped.group(1)))
        for mapped in TYPED_REDUCTION_RECEIVER.finditer(line):
            bad.append("%s:%d %s mapped to the shared receivedReductionPct (typed / PvE-only reductions apply only to their own hits)" % (name, number, mapped.group(1)))
    return bad


def pvp_to_pve_violations(name, text):
    if not name.startswith(("scripts/", "tools/")) or not name.endswith(PVP_TO_PVE_SUFFIXES) or name == "tools/check_no_legacy_resources.py":
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith("#"):
            continue
        switch = PVP_TO_PVE_SWITCH.search(line)
        if switch:
            bad.append("%s:%d PvP -> PvE switch or projection %s (PvP rows apply only against AI users)" % (name, number, switch.group(0)))
        for mapped in PVP_TO_PVE_MAPPING.finditer(line):
            bad.append("%s:%d PvP row mapped to non-PvP key %s (PvP rows apply only against AI users)" % (name, number, mapped.group(1)))
    return bad


# The Inven catalog (catalog_v19) and its runtime were removed 2026-12-09:
# its enrichment, name/ID index and the TWILIGHT accessory/armor enchant
# approximations never come back in scripts/.
RETIRED_INVEN_CODE = re.compile(
    r"\b(?:_enrich_inven_catalog|_stash_inven_raw_options|inven_record_index|"
    r"accessory_fallback|NAMED_ACCESSORY_TABLES|ACCESSORY_TYPE_FAMILIES)\b")
# Non-original enchant tables removed 2026-12-10 (original 523 only): the
# plaync 룸티스 guidebook table and the Inven 도펠겡어 ring table. Original
# items take enchant values only from their own ItemEnchantBonus rows.
RETIRED_ENCHANT_TABLE_CODE = re.compile(
    r"\b(?:_roomtis|ROOMTIS_SOURCE|DOPPEL_SOURCE|ARMOR_SOURCE|GENERIC_SOURCE|"
    r"generic_weapon_armor|GENERIC_WEAPON_ARMOR_PENDING)\b|game_item_roomtis|"
    r"game_item_enchant\.html|lineagem\.inven\.co\.kr/db/item/665|"
    r"\(\s*(?:rank|level|lv)\s*-\s*9\s*\)\s*\*\s*2")
# Non-original equipment blessing values removed 2026-12-10 (original 523 only):
# the TWILIGHT per-grade blessing bonus tables and the placeholder success
# percents used while no original was installed. Blessing bonuses come only
# from a record's original ItemBlessBonus, rates only from BlessSuccessRate.
RETIRED_BLESSING_TABLE_CODE = re.compile(
    r"\b(?:SUCCESS_CHANCES|WEAPON_BONUSES|ARMOR_BONUSES|ACCESSORY_BONUSES|PLACEHOLDER_BASIS)\b|blessing_success_pct")
BLESSING_POLICY_PATH = "data/crafting/patch523_enhancement_policy.json"
# The local weapon-block / final-blow numbers removed 2026-12-10: titles and
# card collections share one model on the original ConstantData constants
# (scripts/combat/original_block_final_blow.gd).
RETIRED_BLOCK_FINAL_CODE = re.compile(
    r"\b(?:final_blow_multiplier|weapon_block_reduction|weapon_block_remaining_damage_scale|"
    r"final_blow_base_multiplier|weapon_block_enabled|final_blow_enabled)\b")
# Lines still reading a `source == "inven"` record (old saves, shop and craft
# identities), per file, frozen 2026-12-09: a file may lose them, never gain
# one, and no other runtime file may start reading Inven records.
INVEN_SOURCE_LINES = {
    "scripts/crafting/patch523_enhance_source_book.gd": 1,
    "scripts/crafting/patch523_enhancement.gd": 1,
    "scripts/crafting/patch523_item_use.gd": 1,
    "scripts/crafting/patch523_rules.gd": 3,
    "scripts/crafting/patch523_rules_projection.gd": 2,
    "scripts/expedition/reward_bridge.gd": 1,
    "scripts/inven_option_adapter.gd": 1,
    "scripts/loot/current523_catalog_stack.gd": 2,
    "scripts/loot/legacy_item_migration523.gd": 3,
    "scripts/loot/patch523_monster_drops.gd": 2,
    "scripts/mastery/mastery_runtime.gd": 1,
    "scripts/protection/protection523_runtime.gd": 1,
    "scripts/shop/source523_cash_packages.gd": 4,
    "scripts/shop/source523_shop_runtime.gd": 3,
    "scripts/ui/quickslot_item_search.gd": 1,
    "scripts/world.gd": 6,
}
# Original InvokeOption rows the runtime does not register yet, listed one per
# row (2026-12-10). The list may only shrink: its entry count is pinned here
# and lowered as rows are implemented. Only tests read it, never scripts/.
INVOKE_UNSUPPORTED_PATH = "data/equipment/original_invoke_unsupported523.json"
INVOKE_UNSUPPORTED_MAX = 32
INVOKE_UNSUPPORTED_FIELDS = {"item_class_id": int, "item": str, "enchant_level": int, "bonus_row": int,
                             "application": list, "probability": (int, float), "reason": str}
INVOKE_UNSUPPORTED_CODE = re.compile(r"original_invoke_unsupported523")


def invoke_unsupported_violations(text, limit=None):
    """Entries well formed, unique per (item, enchant level, row), count <= pin."""
    limit = INVOKE_UNSUPPORTED_MAX if limit is None else limit
    try:
        data = json.loads(text)
    except ValueError as error:
        return ["%s is not JSON (%s)" % (INVOKE_UNSUPPORTED_PATH, error)]
    entries = data.get("entries") if isinstance(data, dict) else None
    if not isinstance(entries, list):
        return ["%s has no entries list" % INVOKE_UNSUPPORTED_PATH]
    bad = []
    seen = set()
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict) or set(entry) != set(INVOKE_UNSUPPORTED_FIELDS):
            bad.append("%s entry %d needs exactly %s" % (INVOKE_UNSUPPORTED_PATH, index, sorted(INVOKE_UNSUPPORTED_FIELDS)))
            continue
        for key, kind in INVOKE_UNSUPPORTED_FIELDS.items():
            if not isinstance(entry[key], kind) or isinstance(entry[key], bool):
                bad.append("%s entry %d: %s is not %s" % (INVOKE_UNSUPPORTED_PATH, index, key, kind))
        application = entry["application"]
        if not (isinstance(application, list) and len(application) == 2 and all(isinstance(v, int) and not isinstance(v, bool) for v in application)):
            bad.append("%s entry %d: application must be [type, id]" % (INVOKE_UNSUPPORTED_PATH, index))
        if isinstance(entry["reason"], str) and not entry["reason"].strip():
            bad.append("%s entry %d: empty reason" % (INVOKE_UNSUPPORTED_PATH, index))
        key = (entry.get("item_class_id"), entry.get("enchant_level"), entry.get("bonus_row"))
        if key in seen:
            bad.append("%s entry %d duplicates %s" % (INVOKE_UNSUPPORTED_PATH, index, key))
        seen.add(key)
    if len(entries) > limit:
        bad.append("%s lists %d unsupported original InvokeOption rows, pinned at %d (the list may only shrink)" % (INVOKE_UNSUPPORTED_PATH, len(entries), limit))
    return bad


# Catalog records must carry an original identity (2026-12-10). The records
# still without one are listed in a shrink-only file; the runtime test
# tests/catalog_original_identity_test.gd fails on any record not listed.
# A literal currency record in scripts/ must name its original identity or be
# built by currency_drops.wallet_record (the one wallet constructor).
NON_ORIGINAL_PENDING_PATH = "data/catalog/non_original_records_pending.json"
NON_ORIGINAL_PENDING_MAX = 0
CURRENCY_LITERAL = re.compile(r'"slot"\s*:\s*"currency"')
CURRENCY_IDENTITY = re.compile(r'"(source_item_class_id|sourceId|source_wallet_item_class_id|source_intangible_id|source_currency_id)"\s*:')
CURRENCY_CONSTRUCTOR = "scripts/loot/currency_drops.gd"


def non_original_pending_violations(text, limit=None):
    """Entries {name, origin}, unique names, count <= pin (the list may only shrink)."""
    limit = NON_ORIGINAL_PENDING_MAX if limit is None else limit
    try:
        data = json.loads(text)
    except ValueError as error:
        return ["%s is not JSON (%s)" % (NON_ORIGINAL_PENDING_PATH, error)]
    entries = data.get("entries") if isinstance(data, dict) else None
    if not isinstance(entries, list):
        return ["%s has no entries list" % NON_ORIGINAL_PENDING_PATH]
    bad = []
    seen = set()
    for index, entry in enumerate(entries):
        if not isinstance(entry, dict) or set(entry) != {"name", "origin"} or not all(isinstance(entry[k], str) and entry[k].strip() for k in ("name", "origin")):
            bad.append("%s entry %d needs a non-empty name and origin" % (NON_ORIGINAL_PENDING_PATH, index))
            continue
        if entry["name"] in seen:
            bad.append("%s entry %d duplicates %s" % (NON_ORIGINAL_PENDING_PATH, index, entry["name"]))
        seen.add(entry["name"])
    if len(entries) > limit:
        bad.append("%s lists %d identity-less catalog records, pinned at %d (the list may only shrink)" % (NON_ORIGINAL_PENDING_PATH, len(entries), limit))
    return bad


def currency_identity_violations(name, text):
    """A literal currency record names its original identity."""
    if not name.startswith("scripts/") or not name.endswith(".gd") or name == CURRENCY_CONSTRUCTOR:
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith(("#", "##")) or not CURRENCY_LITERAL.search(line) or "{" not in line:
            continue
        if not CURRENCY_IDENTITY.search(line):
            bad.append("%s:%d currency record without an original identity (use currency_drops.wallet_record)" % (name, number))
    return bad


# Percent damage-reduction ignore keeps its original meaning only (user
# decision 2026-12-10, final): it lowers the target's percent reduction at the
# reduction step. The former damage-amplifier mode, its display-only switch and
# the symbol's ignore-to-damage scale may not come back. Runtime may only drop
# a stale "typed_percent_ignore" entry (.erase), never read it.
PERCENT_IGNORE_SWITCH = re.compile(r"style_amplifier|typed_percent_ignore|ignore_percent_damage_scale|outgoing_percent_cap|weapon_mastery\.damage_amplification\(|ignore_percent_policy|existing_single_player_amplification|monsterbook523_runtime\.outgoing_percent\(")
PERCENT_IGNORE_FILES = ("scripts/", "data/config/", "data/growth/", "data/monsterbook523_balance.json")


def percent_ignore_switch_violations(name, text):
    """No amplifier mode or switch for Ignore*DamageReductionPercent."""
    if not name.startswith(PERCENT_IGNORE_FILES) or not name.endswith((".gd", ".json")):
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith(("#", "##")) or not PERCENT_IGNORE_SWITCH.search(line):
            continue
        if name.endswith(".gd") and stripped == 'balance_config.erase("typed_percent_ignore")':
            continue
        bad.append("%s:%d percent damage-reduction ignore switch/amplifier %s (original meaning only, 2026-12-10)" % (name, number, PERCENT_IGNORE_SWITCH.search(line).group(0)))
    return bad


# No producer or runtime table may map an original Ignore*DamageReductionPercent
# (equipment 지배의 룬, cards, card collections, monster book, enchant rows) to a
# damage amplifier key: it is a reduction-step ignore only (2026-12-10).
IGNORE_PERCENT_MAPPING = re.compile(r"""Ignore(?:Melee|Range|Magic)?DamageReductionPercent['"]\s*:\s*[(\[]?\s*['"]([A-Za-z_]+)['"]""")
IGNORE_PERCENT_AMP = re.compile(r"amp|amplif")
IGNORE_PERCENT_SELF = ("tools/check_no_legacy_resources.py",)


def ignore_percent_amp_violations(name, text):
    """Ignore*DamageReductionPercent never maps to an amplification key."""
    if name in IGNORE_PERCENT_SELF or not name.startswith(("scripts/", "tools/")) or not name.endswith((".gd", ".py")):
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        for match in IGNORE_PERCENT_MAPPING.finditer(line):
            if IGNORE_PERCENT_AMP.search(match.group(1)):
                bad.append("%s:%d %s maps to damage amplifier %s (reduction-step ignore only, 2026-12-10)" % (name, number, match.group(0).split(":")[0].strip("'\" "), match.group(1)))
    return bad


# Reduction and evasion ignores are never damage or accuracy (decision a-2,
# 2026-12-10): a reduction ignore lowers the target's reduction at the
# reduction step and an evasion ignore lowers its DG/ER at the avoidance step,
# both floored at 0. These retired consumers must not come back.
IGNORE_AS_GAIN_SELF = ("tools/check_no_legacy_resources.py", "tests/test_no_legacy_resources.py")
IGNORE_AS_GAIN_LINES = (
    (re.compile(r"fear_flat_ignore\("), "fear-conditional reduction ignore added as damage (use fear_reduction_ignore at the reduction step)"),
    (re.compile(r"(?:amount|damage)\s*\+=.*referenceReductionIgnore"), "skill reduction ignore added to damage"),
    (re.compile(r"""['"]Pierce(?:Melee|Range)Evasion['"]\s*:\s*\{\s*['"]stat['"]\s*:\s*['"](?:melee|ranged|range)Hit['"]"""), "evasion ignore received as accuracy"),
    (re.compile(r"avoidance_after_pierce\("), "second evasion-ignore helper (use world._avoidance_after_evasion_ignore)"),
)
ACCURACY_WITH_EVASION_IGNORE = re.compile(r"func _(?:melee|ranged)_accuracy_stat\(\)[^\n]*\n[^\n]*evasion_ignore")


def ignore_as_gain_violations(name, text):
    """Reduction/evasion ignores never become damage or accuracy."""
    if name in IGNORE_AS_GAIN_SELF or not name.startswith(("scripts/", "tools/", "data/")) or not name.endswith((".gd", ".py", ".json")):
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        if line.strip().startswith(("#", "##")):
            continue
        for pattern, label in IGNORE_AS_GAIN_LINES:
            if pattern.search(line):
                bad.append("%s:%d %s (decision a-2, 2026-12-10)" % (name, number, label))
    if ACCURACY_WITH_EVASION_IGNORE.search(text):
        bad.append("%s evasion ignore summed into accuracy (lower the target DG/ER instead, decision a-2, 2026-12-10)" % name)
    return bad


OLD_CATALOG_PATHS = ("data/catalog_v19.json", "data/game_db_v17.json",
                     "data/catalog_image_index_v19.json", "data/lineagem_verified_base_options.json")
OLD_CATALOG_FILE = re.compile(r"data/(?:catalog_v19|game_db_v17|catalog_image_index_v19|lineagem_verified_base_options)\.json")
# The old-catalog rule also covers test and tool code (a deleted catalog must
# not come back through a test fixture or a producer script).
OLD_CATALOG_SUFFIXES = CODE_SUFFIXES + (".py",)
OLD_CATALOG_SELF = ("tools/check_no_legacy_resources.py", "tests/test_no_legacy_resources.py")


# 낚시 is not in TWILIGHT (user decision 2026-12-10: "낚시: 넣지 않습니다. 남아
# 있는 낚시 문서와 잔여 참조를 삭제하고, 검사기로 막아 주세요"). No fishing
# feature file and no reference to its private pack, importer or policy in
# runtime, tool or doc text. Original 523 data that names fishing (item
# options, the fishing_rod equipment slot, NPC rows) is not the feature.
FISHING_FILE = re.compile(r"(?:^|/)[^/]*fishing[^/]*\.(?:gd|py|md|json|tscn)$", re.IGNORECASE)
FISHING_CODE = re.compile(r"fishing523|TWILIGHT_FISHING523_PACK|private_content/fishing|import_fishing|audit_fishing|fishing_policy\.json|fishing_contest_runtime|open_fishing")
FISHING_TEXT_ROOTS = ("scripts/", "tools/", "docs/")
FISHING_SELF = ("tools/check_no_legacy_resources.py", "tests/test_no_legacy_resources.py")


def fishing_violations(name, text=None):
    if name in FISHING_SELF:
        return []
    if text is None:
        return [name + " (removed fishing feature, user decision 2026-12-10)"] if FISHING_FILE.search(name) else []
    bad = []
    if name.startswith(FISHING_TEXT_ROOTS):
        for number, line in enumerate(text.splitlines(), 1):
            if FISHING_CODE.search(line):
                bad.append("%s:%d removed fishing feature %s (user decision 2026-12-10)" % (name, number, FISHING_CODE.search(line).group(0)))
    return bad


def tracked(root, *paths):
    out = subprocess.run(["git", "-C", root, "ls-files", "-z", "--", *paths],
                         stdout=subprocess.PIPE, check=True).stdout
    return [p for p in out.decode("utf-8").split("\0") if p]


def kept_asset(path):
    return path.startswith(ALLOWED_PREFIXES) or path.endswith(ALLOWED_SUFFIXES)


def violations(paths):
    bad = []
    for path in paths:
        if path.startswith(FORBIDDEN_ROOTS):
            bad.append(path)
        elif path.startswith("assets/"):
            if not kept_asset(path):
                bad.append(path)
        elif path.lower().endswith(PICTURE_SUFFIXES):
            bad.append(path)
        elif path.startswith(RETIRED_MAP_PATHS):
            bad.append(path + " (retired old map file)")
        elif path in OLD_CATALOG_PATHS:
            bad.append(path + " (deleted old catalog)")
        bad.extend(fishing_violations(path))
    return bad


def code_violations(name, text):
    if name == GATE:
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        for match in ASSET_FILE.finditer(line):
            if not kept_asset(match.group(1)):
                bad.append("%s:%d retired file %s" % (name, number, match.group(1)))
        if EXISTS.search(line):
            bad.append("%s:%d ResourceLoader.exists() (use retired_assets.gd usable())" % (name, number))
        if not line.strip().startswith(("#", "##")) and RETIRED_MAP_CODE.search(line):
            bad.append("%s:%d retired old map module %s" % (name, number, RETIRED_MAP_CODE.search(line).group(0)))
        if name.startswith("scripts/") and not line.strip().startswith(("#", "##")) and RETIRED_INVEN_CODE.search(line):
            bad.append("%s:%d removed Inven catalog runtime %s" % (name, number, RETIRED_INVEN_CODE.search(line).group(0)))
        if not line.strip().startswith(("#", "##")) and TEST_FIXTURE_CODE.search(line):
            bad.append("%s:%d runtime reads the test-only item fixture (%s)" % (name, number, TEST_FIXTURE_CODE.search(line).group(0)))
        if name.startswith("scripts/") and not line.strip().startswith(("#", "##")) and RETIRED_ENCHANT_TABLE_CODE.search(line):
            bad.append("%s:%d non-original enchant table %s (use the item's original ItemEnchantBonus rows)" % (name, number, RETIRED_ENCHANT_TABLE_CODE.search(line).group(0)))
        if name.startswith("scripts/") and not line.strip().startswith(("#", "##")) and RETIRED_BLOCK_FINAL_CODE.search(line):
            bad.append("%s:%d local weapon-block/final-blow number %s (use scripts/combat/original_block_final_blow.gd)" % (name, number, RETIRED_BLOCK_FINAL_CODE.search(line).group(0)))
        if name.startswith("scripts/") and not line.strip().startswith(("#", "##")) and RETIRED_BLESSING_TABLE_CODE.search(line):
            bad.append("%s:%d non-original blessing value %s (use the record's original ItemBlessBonus and BlessSuccessRate)" % (name, number, RETIRED_BLESSING_TABLE_CODE.search(line).group(0)))
        if name.startswith("scripts/") and not line.strip().startswith(("#", "##")) and INVOKE_UNSUPPORTED_CODE.search(line):
            bad.append("%s:%d runtime reads the test-only unsupported InvokeOption list" % (name, number))
        if not line.strip().startswith(("#", "##")) and RETIRED_QUEST_VIEW.search(line):
            bad.append("%s:%d retired private quest equipment view %s (use the compiled rules model)" % (name, number, RETIRED_QUEST_VIEW.search(line).group(0)))
    if name.startswith("scripts/"):
        inven_lines = sum(1 for line in text.splitlines() if '"inven"' in line)
        if inven_lines > INVEN_SOURCE_LINES.get(name, 0):
            bad.append("%s reads Inven (source \"inven\") records on %d lines, frozen at %d (catalog_v19 is deleted)" % (name, inven_lines, INVEN_SOURCE_LINES.get(name, 0)))
    return bad + old_catalog_violations(name, text) + bypass_violations(name, text) + retired_rules_file_violations(name, text) + retired_drop_zip_violations(name, text)


def old_catalog_violations(name, text):
    if name in OLD_CATALOG_SELF:
        return []
    bad = []
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip().startswith("#") and OLD_CATALOG_FILE.search(line):
            bad.append("%s:%d deleted old catalog %s (original 523 only)" % (name, number, OLD_CATALOG_FILE.search(line).group(0)))
    return bad


def _script_path(argument, window):
    """The loaded variable is a script path: checked with
    begins_with("res://scripts/") or assigned from a res://scripts/ literal."""
    if not re.match(r"^[A-Za-z_]\w*$", argument):
        return False
    name = re.escape(argument)
    return bool(re.search(name + r'\.begins_with\("res://scripts/"\)', window)
                or re.search(r"\b" + name + r'\b[^=\n]*=\s*"res://scripts/', window))


def bypass_violations(name, text):
    if name == GATE or not name.endswith(".gd"):
        return []
    bad = []
    lines = text.splitlines()
    for index, line in enumerate(lines):
        if line.strip().startswith("#"):
            continue
        for match in VARIABLE_LOAD.finditer(line):
            argument = match.group(1).strip()
            if CONSTANT_ARG.match(argument):
                continue
            start = index
            while start > 0 and not FUNCTION_START.match(lines[start]):
                start -= 1
            window = "\n".join(lines[start:index + 1])
            if GATE_CALL.search(window) or _script_path(argument, window):
                continue
            bad.append("%s:%d load(%s) of a data path without the retirement gate" % (name, index + 1, argument[:40]))
        if "approx_same_category" in line:
            bad.append("%s:%d same-category picture borrowing" % (name, index + 1))
    if name != ICON_IDENTITY_OWNER and ICON_IDENTITY_CALL.search(text) and '"approximation"' not in text:
        bad.append("%s icon_identity() used without refusing TWILIGHT 근사 (\"approximation\") pairings" % name)
    return bad


def main():
    root = sys.argv[sys.argv.index("--root") + 1] if "--root" in sys.argv else "."
    paths = tracked(root)
    bad = violations(paths)
    code = [p for p in paths if p.startswith(CODE_ROOTS) and p.endswith(CODE_SUFFIXES)]
    for path in code:
        with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
            bad.extend(code_violations(path, handle.read()))
    for path in paths:
        if path.startswith(("tests/", "tools/")) and path.endswith(OLD_CATALOG_SUFFIXES):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                text = handle.read()
                bad.extend(old_catalog_violations(path, text))
                bad.extend(retired_rules_file_violations(path, text))
                bad.extend(retired_drop_zip_violations(path, text))
        if path.startswith(("scripts/", "tools/")) and path.endswith(PVP_TO_PVE_SUFFIXES):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                text = handle.read()
                bad.extend(pvp_to_pve_violations(path, text))
                bad.extend(ignore_percent_amp_violations(path, text))
    for path in paths:
        if path.startswith(SKILL_RECEIVER_FILES) and path.endswith(".json"):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                bad.extend(skill_receiver_violations(path, handle.read()))
    for path in paths:
        if path.startswith(("scripts/", "tools/", "data/skills/")) and path.endswith((".gd", ".py", ".json")):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                bad.extend(ignore_as_gain_violations(path, handle.read()))
        if path.startswith(PERCENT_IGNORE_FILES) and path.endswith((".gd", ".json")):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                bad.extend(percent_ignore_switch_violations(path, handle.read()))
    for path in paths:
        if path.startswith(FISHING_TEXT_ROOTS) and path.endswith(CODE_SUFFIXES + (".py", ".md")):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                bad.extend(fishing_violations(path, handle.read()))
    if BLESSING_POLICY_PATH in paths:
        with open("%s/%s" % (root, BLESSING_POLICY_PATH), encoding="utf-8") as handle:
            if "blessing_success_pct" in handle.read():
                bad.append("%s non-original blessing value blessing_success_pct (rates come only from the original BlessSuccessRate)" % BLESSING_POLICY_PATH)
    if INVOKE_UNSUPPORTED_PATH in paths:
        with open("%s/%s" % (root, INVOKE_UNSUPPORTED_PATH), encoding="utf-8") as handle:
            bad.extend(invoke_unsupported_violations(handle.read()))
    if NON_ORIGINAL_PENDING_PATH in paths:
        with open("%s/%s" % (root, NON_ORIGINAL_PENDING_PATH), encoding="utf-8") as handle:
            bad.extend(non_original_pending_violations(handle.read()))
    else:
        bad.append("%s is missing (the shrink-only list of identity-less catalog records)" % NON_ORIGINAL_PENDING_PATH)
    for path in paths:
        if path.startswith("scripts/") and path.endswith(".gd"):
            with open("%s/%s" % (root, path), encoding="utf-8", errors="replace") as handle:
                bad.extend(currency_identity_violations(path, handle.read()))
    if bad:
        print("OLD OR SELF-MADE PICTURES (%d):" % len(bad))
        for line in bad[:80]:
            print("  " + line)
        return 1
    print("NO_LEGACY_RESOURCES ok tracked=%d code=%d" % (len(paths), len(code)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
