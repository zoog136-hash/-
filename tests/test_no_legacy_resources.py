import importlib.util
import pathlib
import unittest

SPEC = importlib.util.spec_from_file_location("check", pathlib.Path(__file__).resolve().parents[1] / "tools" / "check_no_legacy_resources.py")
CHECK = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(CHECK)


class NoLegacyResources(unittest.TestCase):
    def test_allowed(self):
        self.assertEqual(CHECK.violations(["assets/fonts/NotoSansKR.ttf", "assets/boot/twilight_icon.png",
                                           "assets/boot/twilight_icon_192.png", "assets/maps/aden/ground.gdshader",
                                           "docs/README.md"]), [])

    def test_old_art_fails(self):
        for path in ["assets/external_l1j/items/1.png", "assets/catalog/a.png", "assets/skills/icons/x.png", "external_map_packs/source84_v3/maps/a.json", "samples/twilight-ui/dist/a.png", "assets/effects/awakening/lightning_arc_frames.png"]:
            self.assertEqual(CHECK.violations([path]), [path])

    def test_self_made_loading_backdrop_fails(self):
        self.assertEqual(CHECK.violations(["assets/boot/twilight_loading.png"]), ["assets/boot/twilight_loading.png"])

    def test_screenshots_anywhere_fail(self):
        for path in ["docs/object-placement-20261011/evidence/after/a.jpg", "tests/evidence/x.png", "docs/skills/vfx/y.webp"]:
            self.assertEqual(CHECK.violations([path]), [path])

    def test_code_naming_retired_file_fails(self):
        bad = CHECK.code_violations("scripts/hud.gd", 'var p := "res://assets/ui/potionRed.png"\n')
        self.assertEqual(len(bad), 1)
        self.assertIn("assets/ui/potionRed.png", bad[0])
        self.assertEqual(len(CHECK.code_violations("scripts/skills/x.gd", 'const S = "res://assets/skills/styled_icons/a.svg"')), 1)

    def test_code_exists_check_fails(self):
        # Both the exists() check and the ungated variable load are reported.
        bad = CHECK.code_violations("scripts/ui/x.gd", "if ResourceLoader.exists(path): load(path)")
        self.assertEqual(len(bad), 2)
        self.assertTrue(any("ResourceLoader.exists()" in line for line in bad))
        self.assertEqual(CHECK.code_violations(CHECK.GATE, "return ResourceLoader.exists(path, type_hint)"), [])

    def test_code_kept_files_and_prefixes_pass(self):
        text = ('const F = preload("res://assets/fonts/NotoSansKR.ttf")\n'
                'shader = load("res://assets/maps/aden/ground.gdshader")\n'
                'if path.begins_with("res://assets/l1j/verified/"): return null\n')
        self.assertEqual(CHECK.code_violations("scripts/ui/x.gd", text), [])

    def test_variable_load_without_gate_fails(self):
        # monster_art.gd before 2026-12-08: a data-file atlas path loaded ungated.
        text = 'static func t(plate):\n\tvar pixels = load(str(plate.path)) as Texture2D\n'
        self.assertEqual(len(CHECK.code_violations("scripts/monsters/monster_art.gd", text)), 1)
        text = 'func c(field):\n\tatlas = load(str(field.data["foreground"]["prop_atlas"]))\n'
        self.assertEqual(len(CHECK.code_violations("scripts/maps/field_renderer.gd", text)), 1)

    def test_variable_load_with_gate_passes(self):
        text = ('func t(path):\n\tif not RETIRED.usable(path): return null\n\t# comment\n'
                '\tvar frames = load(path)\n')
        self.assertEqual(CHECK.code_violations("scripts/x.gd", text), [])
        text = 'func c(p):\n\tatlas = load(p) as Texture2D if RETIRED_ASSETS.usable(p) else null\n'
        self.assertEqual(CHECK.code_violations("scripts/x.gd", text), [])

    def test_gate_in_another_function_does_not_count(self):
        text = ('func a(path):\n\treturn RETIRED.usable(path)\n'
                'func b(path):\n\treturn load(path)\n')
        self.assertEqual(len(CHECK.code_violations("scripts/x.gd", text)), 1)

    def test_constant_and_script_loads_pass(self):
        text = ('func a():\n\tload(STYLE_PATH)\n\tload(str(FEATURE_WINDOW_PATHS[key]))\n'
                '\tload(CURRENT523_HOST.RENDERER_PATH)\n'
                'func b(key):\n\tvar path: String = "res://scripts/unconfirmed523/%s.gd" % key\n\tload(path).new()\n'
                'func c(path):\n\tif not path.begins_with("res://scripts/"): return null\n\treturn load(path)\n')
        self.assertEqual(CHECK.code_violations("scripts/x.gd", text), [])

    def test_same_category_borrowing_fails(self):
        text = 'func s():\n\treturn {"basis":"approx_same_category"}\n'
        self.assertEqual(len(CHECK.code_violations("scripts/loot/x.gd", text)), 1)

    def test_icon_identity_without_approximation_refusal_fails(self):
        self.assertEqual(len(CHECK.code_violations("scripts/ui/x.gd", "func f(r):\n\tvar m = IDENTITY.icon_identity(r)\n")), 1)
        ok = 'func f(r):\n\tvar m = IDENTITY.icon_identity(r)\n\tif m.get("approximation", false) == true: return {}\n'
        self.assertEqual(CHECK.code_violations("scripts/ui/x.gd", ok), [])

    def test_retired_old_map_files_fail(self):
        self.assertEqual(CHECK.violations(["scripts/maps/native_png_field.gd", "data/maps/native_png_plan.json",
                                           "data/maps_v18.json", "data/monsters/world_spawn_profiles.json",
                                           "scripts/maps/source_renderer.gd", "data/maps/source_map_runtime.json"]),
                         ["scripts/maps/native_png_field.gd (retired old map file)", "data/maps/native_png_plan.json (retired old map file)",
                          "data/maps_v18.json (retired old map file)", "data/monsters/world_spawn_profiles.json (retired old map file)"])

    def test_retired_l1j_files_fail(self):
        self.assertEqual(CHECK.violations(["addons/twilight_l1j/twilight_runtime_assets.gd", "data/l1j/live_visual_bindings.json",
                                           "scripts/loot/source3_reviewed_drop.gd", "scripts/maps/source_navigation.gd"]),
                         ["addons/twilight_l1j/twilight_runtime_assets.gd (retired old map file)",
                          "data/l1j/live_visual_bindings.json (retired old map file)",
                          "scripts/loot/source3_reviewed_drop.gd (retired old map file)"])

    def test_code_naming_l1j_modules_fails(self):
        for line in ['\tvar n: TwilightL1JSourceNavigation\n', '\tconst S = preload("res://addons/twilight_l1j/twilight_reviewed_shops.gd")\n',
                     '\tvar t = "res://data/l1j/source3_item_links.json"\n', '\tLOOT_DROP.SOURCE3_REVIEWED.identity(r)\n',
                     '\tEXTERNAL_SPX.frames(id)\n']:
            with self.subTest(line=line):
                self.assertEqual(len(CHECK.code_violations("scripts/x.gd", "func f():\n" + line)), 1)
        ok = "## Moved from addons/twilight_l1j.\nfunc f():\n\tvar n: OriginalSourceNavigation\n"
        self.assertEqual(CHECK.code_violations("scripts/x.gd", ok), [])

    def test_code_naming_retired_map_modules_fails(self):
        for line in ['\tif field_map is NativePngField: pass\n', '\tvar r = preload("res://scripts/maps/remake_registry.gd")\n',
                     '\tNATIVE_PNG.canonical(id)\n', '\tvar t = "res://data/maps/field_index.json"\n']:
            with self.subTest(line=line):
                self.assertEqual(len(CHECK.code_violations("scripts/x.gd", "func f():\n" + line)), 1)
        # Comments may name the removed modules; the kept RemakePlayableField base is allowed.
        ok = "## The native PNG field (NativePngField) was removed.\nfunc f(field):\n\treturn field is RemakePlayableField\n"
        self.assertEqual(CHECK.code_violations("scripts/x.gd", ok), [])

    def test_deleted_old_catalogs_stay_deleted(self):
        for path in CHECK.OLD_CATALOG_PATHS:
            with self.subTest(path=path):
                self.assertEqual(CHECK.violations([path]), [path + " (deleted old catalog)"])

    def test_old_catalog_reads_fail_everywhere(self):
        line = 'var c = JSON.parse_string(FileAccess.get_file_as_string("res://data/catalog_v19.json"))\n'
        self.assertEqual(len(CHECK.code_violations("scripts/cards/new_card_reader.gd", line)), 1)
        self.assertEqual(len(CHECK.code_violations("scripts/x.gd", 'const P = "res://data/game_db_v17.json"\n')), 1)
        # No reader is exempt any more (step D deleted the files).
        for name in ["scripts/world.gd", "scripts/resources/built_in_startup_data.gd",
                     "scripts/resources/current523_bake_producers.gd", "scripts/ui/item_visual_resolver.gd"]:
            self.assertEqual(len(CHECK.code_violations(name, line)), 1, name)
        # Tests and tools are covered too, with or without res://.
        self.assertEqual(len(CHECK.old_catalog_violations("tests/x_test.gd", line)), 1)
        self.assertEqual(len(CHECK.old_catalog_violations("tools/x.py", "db = json.load(open('data/game_db_v17.json'))\n")), 1)
        self.assertEqual(len(CHECK.old_catalog_violations("tools/x.py", "p = 'data/lineagem_verified_base_options.json'\n")), 1)
        self.assertEqual(len(CHECK.old_catalog_violations("tools/x.py", "p = 'data/catalog_image_index_v19.json'\n")), 1)
        # Comments may name them.
        self.assertEqual(CHECK.code_violations("scripts/x.gd", '# res://data/catalog_v19.json was retired\n'), [])
        self.assertEqual(CHECK.old_catalog_violations("tools/x.py", '# data/catalog_v19.json was retired\n'), [])


    def test_retired_quest_equipment_view_fails(self):
        self.assertEqual(len(CHECK.code_violations("scripts/quests/quest_equipment523.gd", 'if arg.begins_with("--quest-equipment-view="):pass\n')), 1)
        self.assertEqual(len(CHECK.code_violations("tools/ci_core.py", "    ('t', ['--quest-equipment-view=user://x.json']),\n")), 1)
        self.assertEqual(len(CHECK.code_violations("scripts/x.gd", 'if v.get("schema")=="twilight-quest-equipment-view-v1": pass\n')), 1)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# the --quest-equipment-view route was retired\n"), [])

    def test_retired_private_rules_file_fails(self):
        for name, line in [("scripts/world.gd", 'var p: String = OS.get_environment("TWILIGHT_PATCH523_EQUIPMENT_RULES")\n'),
                           ("scripts/world.gd", 'const S = preload("res://scripts/crafting/patch523_pack_store.gd")\n'),
                           ("scripts/ui/x.gd", 'var b := UI.button("규칙 팩 설치·교체", f)\n'),
                           ("tests/x_test.gd", 'OS.unset_environment("TWILIGHT_PATCH523_EQUIPMENT_SHA256")\n'),
                           ("tools/x.py", "from build_patch523_rules import read_source\n"),
                           ("scripts/x.gd", 'if FileAccess.file_exists("user://patch523-equipment-active.json"): pass\n'),
                           ("scripts/world.gd", 'var original: Dictionary = patch523_equipment.craftsman_weapon_rule(record)\n')]:
            self.assertEqual(len(CHECK.retired_rules_file_violations(name, line)), 1, line)
        self.assertEqual(len(CHECK.code_violations("scripts/world.gd", 'world.install_patch523_equipment_file(p, s)\n')), 1)
        self.assertEqual(CHECK.retired_rules_file_violations("scripts/x.gd", "# the private rules file (TWILIGHT_PATCH523_EQUIPMENT_RULES) was retired\n"), [])
        self.assertEqual(CHECK.retired_rules_file_violations("tools/check_no_legacy_resources.py", "TWILIGHT_PATCH523_EQUIPMENT_RULES\n"), [])

    def test_retired_drop_zip_path_fails(self):
        for name, line in [("scripts/loot/x.gd", 'const STORE = "user://lineagem_patch523_drops"\n'),
                           ("scripts/loot/x.gd", 'if arg.begins_with("--patch523-drop-root="): pass\n'),
                           ("tests/x_test.gd", 'if arg.begins_with("--equipment523-native-drop-zip="): pass\n'),
                           ("tests/x_test.gd", 'if arg.begins_with("--equipment523-pending-native-zip="): pass\n'),
                           ("tests/x_test.gd", 'var zip: String = OS.get_environment("TWILIGHT_PATCH523_DROP_ZIP")\n'),
                           ("scripts/ui/x.gd", 'choose.name = "InstallPatch523DropPack"\n'),
                           ("scripts/ui/x.gd", 'choose.text = "523 원본 아이템·드랍 ZIP 설치"\n'),
                           ("scripts/ui/x.gd", 'var b: Button = UI.button("제작 아이템 자료 ZIP 설치", f)\n'),
                           ("scripts/ui/x.gd", 'b.name = "Patch523InstallCraftCatalog"\n'),
                           ("scripts/world.gd", 'func install_patch523_craft_catalog_zip(path: String) -> bool:\n'),
                           ("tools/x.py", "ROOT = 'user://lineagem_patch523_drops'\n")]:
            self.assertEqual(len(CHECK.retired_drop_zip_violations(name, line)), 1, line)
        self.assertEqual(len(CHECK.code_violations("scripts/loot/x.gd", 'const STORE = "user://lineagem_patch523_drops"\n')), 1)
        self.assertEqual(CHECK.retired_drop_zip_violations("scripts/x.gd", "# the drop-ZIP store (lineagem_patch523_drops) was retired\n"), [])
        self.assertEqual(CHECK.retired_drop_zip_violations("tests/retired_drop_store_main_test.gd", 'const STORE := "user://lineagem_patch523_drops"\n'), [])
        self.assertEqual(CHECK.retired_drop_zip_violations("tools/check_no_legacy_resources.py", "lineagem_patch523_drops\n"), [])
        self.assertEqual(CHECK.retired_drop_zip_violations("scripts/ui/x.gd", 'status.name = "Patch523CraftCatalogStatus"\n'), [])

    def test_runtime_never_reads_the_test_item_fixture(self):
        self.assertEqual(len(CHECK.code_violations("scripts/x.gd", 'const F = preload("res://tests/support/original_item_fixture.gd")\n')), 1)
        self.assertEqual(len(CHECK.code_violations("scripts/x.gd", 'if record.get("source_test_fixture", false): pass\n')), 1)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# tests/support/ holds test-only records\n"), [])

    def test_removed_inven_runtime_fails(self):
        for code in ("_enrich_inven_catalog()\n", "var inven_record_index: Dictionary = {}\n",
                     "_stash_inven_raw_options()\n", "return accessory_fallback(record, rank)\n"):
            self.assertEqual(len(CHECK.code_violations("scripts/x.gd", code)), 1, code)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# _enrich_inven_catalog was removed\n"), [])

    def test_removed_enchant_tables_fail(self):
        for code in ("var roomtis: Dictionary = _roomtis(name_value, rank)\n",
                     'const ROOMTIS_SOURCE: String = "x"\n',
                     'const DOPPEL_SOURCE: String = "https://lineagem.inven.co.kr/db/item/665"\n',
                     'const S = "https://rc-wstatic.plaync.co.kr/lineagem/guidebook/game_item_roomtis.html"\n'):
            self.assertGreaterEqual(len(CHECK.code_violations("scripts/x.gd", code)), 1, code)
        for code in ('return {"damage":rank if rank <= 9 else 9 + (rank - 9) * 2, "accuracy":rank}\n',
                     "return generic_weapon_armor(kind, rank)\n",
                     'const GENERIC_SOURCE: String = "https://rc-wstatic.plaync.co.kr/lineagem/guidebook/game_item_enchant.html"\n'):
            self.assertGreaterEqual(len(CHECK.code_violations("scripts/x.gd", code)), 1, code)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# the _roomtis table was removed\n"), [])
        self.assertEqual(CHECK.code_violations("tests/x.gd", "_roomtis()\n"), [])

    def test_removed_blessing_tables_fail(self):
        for code in ('const WEAPON_BONUSES: Dictionary = {"영웅": {"damage":1}}\n',
                     "return (ARMOR_BONUSES.get(grade, {}) as Dictionary).duplicate()\n",
                     "const SUCCESS_CHANCES: Dictionary = {}\n",
                     'settings.get("blessing_success_pct", {})\n'):
            self.assertEqual(len(CHECK.code_violations("scripts/x.gd", code)), 1, code)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# WEAPON_BONUSES was removed\n"), [])
        self.assertEqual(CHECK.code_violations("tests/x.gd", "WEAPON_BONUSES\n"), [])

    def test_local_block_final_blow_numbers_fail(self):
        for code in ('var m = float(policy_values.final_blow_multiplier)\n',
                     'policy.get("weapon_block_remaining_damage_scale",0.5)\n',
                     'const DEFAULTS = {"weapon_block_reduction":100.0}\n'):
            self.assertEqual(len(CHECK.code_violations("scripts/x.gd", code)), 1, code)
        self.assertEqual(CHECK.code_violations("scripts/x.gd", "# final_blow_multiplier was removed\n"), [])

    def test_inven_source_reads_are_frozen(self):
        line = 'if record.get("source") == "inven": pass\n'
        self.assertEqual(len(CHECK.code_violations("scripts/new_reader.gd", line)), 1)
        self.assertEqual(CHECK.code_violations("scripts/crafting/patch523_item_use.gd", line), [])
        self.assertEqual(len(CHECK.code_violations("scripts/crafting/patch523_item_use.gd", line * 2)), 1)


    def test_percent_ignore_switch(self):
        rule = CHECK.percent_ignore_switch_violations
        self.assertEqual(len(rule("scripts/mastery/mastery_runtime.gd", 'if balance_config.get("typed_percent_ignore") != "style_amplifier": return 0.0\n')), 1)
        self.assertEqual(len(rule("data/config/mastery523_balance.json", '  "typed_percent_ignore": "style_amplifier",\n')), 1)
        self.assertEqual(len(rule("data/growth/symbol_combat_policy.json", '  "ignore_percent_damage_scale": 1.0,\n')), 1)
        self.assertEqual(len(rule("scripts/world.gd", 'var a = weapon_mastery.damage_amplification(kind, 1)\n')), 1)
        self.assertEqual(rule("scripts/mastery/mastery_runtime.gd", '\tbalance_config.erase("typed_percent_ignore")\n'), [])
        self.assertEqual(rule("scripts/mastery/mastery_runtime.gd", '## a stale "typed_percent_ignore" entry is dropped\n'), [])
        self.assertEqual(rule("tests/mastery523_main_test.gd", 'stale["typed_percent_ignore"] = "style_amplifier"\n'), [])
        self.assertEqual(len(rule("data/monsterbook523_balance.json", '  "ignore_percent_policy": "existing_single_player_amplification",\n')), 1)
        self.assertEqual(len(rule("scripts/world.gd", 'x += monsterbook523_runtime.outgoing_percent(kind)\n')), 1)

    def test_ignore_as_gain(self):
        rule = CHECK.ignore_as_gain_violations
        self.assertEqual(len(rule("scripts/world.gd", "\tnormal_damage+=PATCH523_EQUIPMENT_COMBAT.fear_flat_ignore(self,target,by_spell)\n")), 1)
        self.assertEqual(len(rule("scripts/skills/skill_service.gd", '\tif world.job_class in ["x"]: amount += int(stat("referenceReductionIgnore"))\n')), 1)
        self.assertEqual(len(rule("data/skills/source_approx523.json", '    "PierceMeleeEvasion": {"stat": "meleeHit", "unit": "Value"},\n')), 1)
        self.assertEqual(len(rule("data/skills/source_approx523.json", '    "PierceRangeEvasion": {"stat": "rangedHit", "unit": "Value"},\n')), 1)
        self.assertEqual(len(rule("scripts/cards/collection_runtime.gd", "\treturn world.card_collections.avoidance_after_pierce(a,k)\n")), 1)
        self.assertEqual(len(rule("scripts/world.gd", 'func _melee_accuracy_stat() -> int:\n\treturn level + int(_equipped_numeric_sum("melee_evasion_ignore")) + 10\n')), 1)
        self.assertEqual(rule("data/skills/source_approx523.json", '    "PierceMeleeEvasion": {"stat": "meleeEvasionIgnore", "unit": "Value"},\n'), [])
        self.assertEqual(rule("scripts/world.gd", 'func _melee_accuracy_stat() -> int:\n\treturn level + 10\n'), [])
        self.assertEqual(rule("scripts/skills/skill_service.gd", '\tignore += maxi(0, int(stat("referenceReductionIgnore")))\n'), [])
        self.assertEqual(rule("scripts/world.gd", "\t## old: fear_flat_ignore(world) was damage\n"), [])

    def test_ignore_percent_amp_mapping(self):
        rule = CHECK.ignore_percent_amp_violations
        self.assertEqual(len(rule("scripts/cards/active_card_options523.gd", '\t"IgnoreDamageReductionPercent":"damage_amp_pct",\n')), 1)
        self.assertEqual(len(rule("scripts/monsterbook/monsterbook523_runtime.gd", '{"IgnoreMeleeDamageReductionPercent":"melee_damage_amp_pct"}\n')), 1)
        self.assertEqual(len(rule("scripts/cards/collection.gd", '"IgnoreMagicDamageReductionPercent":"pve_damage_amplification",\n')), 1)
        self.assertEqual(len(rule("tools/equipment/build_five_systems.py", "    'IgnoreRangeDamageReductionPercent':('damage_amp_pct',3,10000),\n")), 1)
        self.assertEqual(len(rule("scripts/loot/x.gd", '"IgnoreDamageReductionPercent":["damage_amp_pct","Percentage"],\n')), 1)
        self.assertEqual(rule("scripts/loot/x.gd", '"IgnoreDamageReductionPercent":["reduction_ignore_pct","Percentage"],\n'), [])
        self.assertEqual(rule("scripts/cards/c.gd", '"IgnoreDamageReductionPercent":"damage_reduction_ignore",\n'), [])
        self.assertEqual(rule("tests/old_test.gd", '"IgnoreDamageReductionPercent":"damage_amp_pct",\n'), [])

    def test_non_original_pending_list(self):
        text = lambda entries: CHECK.json.dumps({"entries": entries})
        entry = {"name": "화살", "origin": "ammo"}
        self.assertEqual(CHECK.non_original_pending_violations(text([entry]), limit=1), [])
        bad = CHECK.non_original_pending_violations(text([entry, {"name": "총알", "origin": "ammo"}]), limit=1)
        self.assertEqual(len(bad), 1)
        self.assertIn("may only shrink", bad[0])
        self.assertTrue(CHECK.non_original_pending_violations(text([entry, entry]), limit=2))
        self.assertTrue(CHECK.non_original_pending_violations(text([{"name": "화살", "origin": ""}]), limit=1))
        self.assertTrue(CHECK.non_original_pending_violations("{}", limit=1))

    def test_currency_identity(self):
        rule = CHECK.currency_identity_violations
        old = 'var record: Dictionary = {"name":name,"grade":"일반","slot":"currency","type":"화폐","weight":0}\n'
        self.assertEqual(len(rule("scripts/shop/source523_shop_runtime.gd", old)), 1)
        bound = '{"name":name,"type":"화폐","slot":"currency","source_item_class_id":id}\n'
        self.assertEqual(rule("scripts/dungeons/dungeon_economy.gd", bound), [])
        self.assertEqual(rule("scripts/loot/currency_drops.gd", old), [])
        self.assertEqual(rule("scripts/x.gd", '# {"slot":"currency"}\n'), [])
        self.assertEqual(rule("tests/x.gd", old), [])

    def test_invoke_unsupported_list(self):
        entry = {"item_class_id": 226328, "item": "분노의 룬", "enchant_level": 1, "bonus_row": 100,
                 "application": [10, 5], "probability": 300, "reason": "InvokeOptionType 7 not run"}
        text = lambda entries: CHECK.json.dumps({"entries": entries})
        self.assertEqual(CHECK.invoke_unsupported_violations(text([entry]), limit=1), [])
        # Count above the pin fails: the list may only shrink.
        bad = CHECK.invoke_unsupported_violations(text([entry, dict(entry, bonus_row=101)]), limit=1)
        self.assertEqual(len(bad), 1)
        self.assertIn("may only shrink", bad[0])
        self.assertTrue(CHECK.invoke_unsupported_violations(text([entry, entry]), limit=2))
        self.assertTrue(CHECK.invoke_unsupported_violations(text([dict(entry, reason="")]), limit=1))
        self.assertTrue(CHECK.invoke_unsupported_violations(text([dict(entry, application=[10])]), limit=1))
        missing = dict(entry)
        del missing["probability"]
        self.assertTrue(CHECK.invoke_unsupported_violations(text([missing]), limit=1))
        self.assertTrue(CHECK.invoke_unsupported_violations("{}", limit=1))
        # Runtime code never reads it; tests do.
        self.assertEqual(len(CHECK.code_violations("scripts/world.gd", 'load("res://data/equipment/original_invoke_unsupported523.json")')), 1)
        self.assertEqual(CHECK.code_violations("tests/accessory_enchant_stats_test.gd", 'const P = "res://data/equipment/original_invoke_unsupported523.json"'), [])

    def test_skill_receivers_keep_pvp_and_typed_reductions(self):
        # data/skills receivers (combat audit B, 2026-12-10).
        bad = CHECK.skill_receiver_violations
        f = "data/skills/source_approx523.json"
        self.assertEqual(len(bad(f, '    "PVPDamageReduction": {"stat": "pveDamageReduction", "unit": "Value", "scale": 1},')), 1)
        self.assertEqual(len(bad(f, '    "MeleeDamageReductionPercent": {"stat": "receivedReductionPct", "unit": "Percentage"},')), 1)
        self.assertEqual(len(bad(f, '    "PVEDamageReductionPercent": {"stat": "receivedReductionPct", "unit": "Percentage"},')), 1)
        self.assertEqual(bad(f, '    "PVPDamageReduction": {"stat": "pvpDamageReduction", "unit": "Value", "scale": 1},'), [])
        self.assertEqual(bad(f, '    "MeleeDamageReductionPercent": {"stat": "receivedMeleeReductionPct", "unit": "Percentage"},'), [])
        self.assertEqual(bad(f, '    "DamageReductionPercent": {"stat": "receivedReductionPct", "unit": "Percentage"},'), [])
        # Only data/skills JSON is scanned by this rule.
        self.assertEqual(bad("data/cards/x.json", '"PVPDamageReduction": {"stat": "pveDamageReduction"}'), [])

    def test_pvp_rows_never_become_pve(self):
        # Original PvP rows apply only against AI users (2026-12-10).
        bad = CHECK.pvp_to_pve_violations
        self.assertEqual(len(bad("scripts/titles/item_appellation523.gd", '\t"PVPDamageReduction":["pve_damage_reduction",1],')), 1)
        self.assertEqual(len(bad("scripts/mastery/mastery_runtime.gd", 'm.merge({"PVPMeleeAdditionDamage":"meleeDamage","PiercePVPDamageReduction":"damage_reduction_ignore"})')), 2)
        self.assertEqual(len(bad("tools/import_symbol523.py", '    "PVPDamageReduction": ("pve_damage_reduction:flat", 1),')), 1)
        self.assertEqual(len(bad("tools/build_patch523_cards.py", "PVP_PERCENT={'IgnorePVPDamageReductionPercent':'damage_reduction_ignore'}")), 1)
        self.assertEqual(len(bad("scripts/titles/title_runtime523.gd", 'return 0 if policy.get("pvp_bonus_in_pve",false) else 1')), 1)
        self.assertEqual(len(bad("scripts/protection/protection523_runtime.gd", 'var p = {"project_pvp_to_pve":true}')), 1)
        self.assertEqual(len(bad("scripts/ui/x.gd", 'UI.label("기존 PvP\u2192PvE 규칙")')), 1)
        self.assertEqual(len(bad("scripts/world.gd", "\t_apply_pvp_only_catalog()")), 1)
        # PvP keys, labels, comments and files outside scripts/ and tools/ pass.
        self.assertEqual(bad("scripts/titles/item_appellation523.gd", '\t"PVPDamageReduction":["pvp_damage_reduction",1],'), [])
        self.assertEqual(bad("scripts/crafting/p.gd", '"PiercePVPDamageReduction":["source_pvp_flat_reduction_ignore",1],'), [])
        self.assertEqual(bad("scripts/ui/p.gd", 'labels.merge({"PVPDamageReduction":"PVP 대미지 리덕션"})'), [])
        self.assertEqual(bad("scripts/cards/r.gd", 'const F = {"PVPDamageReduction":"pvpDamageReduction"}'), [])
        self.assertEqual(bad("scripts/world.gd", "# reverting the old PvP -> PvE projection"), [])
        self.assertEqual(bad("tests/some_test.gd", '"PVPDamageReduction":["pve_damage_reduction",1]'), [])

    def test_fishing_is_removed(self):
        # 낚시 is not in TWILIGHT (user decision 2026-12-10).
        bad = CHECK.fishing_violations
        for path in ["docs/FISHING523.md", "scripts/fishing/fishing523_runtime.gd", "tools/import_fishing523.py", "tests/fishing523_source_test.gd"]:
            self.assertEqual(len(bad(path)), 1, path)
            self.assertEqual(CHECK.violations([path]), bad(path))
        self.assertEqual(len(bad("scripts/ui/renewal_hud.gd", '\t"fishing": open_fishing()')), 1)
        self.assertEqual(len(bad("tools/x.py", 'PACK = os.environ["TWILIGHT_FISHING523_PACK"]')), 1)
        self.assertEqual(len(bad("docs/MENU.md", "user://private_content/fishing523.json 설치")), 1)
        # Original data that names fishing is not the feature; tests may assert its removal.
        self.assertEqual(bad("scripts/world.gd", '"fishing_rod":"낚싯대"'), [])
        self.assertEqual(bad("scripts/unconfirmed523/events_domain.gd", 'return kind == "fishing_success"'), [])
        self.assertEqual(bad("tests/unconfirmed523_host_test.gd", 'runtime.observe_staged_owner({"fishing523":{}})'), [])
        self.assertEqual(bad("data/cards/patch523_collections.json"), [])

if __name__ == "__main__":
    unittest.main()
