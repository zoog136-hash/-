# tests/ GDScript 조사 (2026-12-22)

기준: main `3245e3f5`의 .gd 1,846개. 그 뒤에 추가된 테스트는 빠져 있다. 파일별 결과는 `tests_survey.csv`에 있다. 이 표는 조사 결과이며, 아무것도 삭제하지 않았다.

CI 미등록 테스트는 팩 없이 한 번(제한 120초), 팩이 필요해 보이는 225개는 원본 523 팩으로 한 번(제한 240초) 돌렸다. CI 등록 테스트의 시간은 CI 기록 값이다.

> **정정 (2026-12-22 16시 UTC):** 로컬에서 쓴 원본 팩에는 캐릭터·몬스터 그림 자료(`bank/`)가 목록 파일만 있고 내용이 없었다. 그래서 3번(팩이 있어도 실패)에는 이 때문에 실패한 것이 섞여 있을 수 있고, 4번의 "팩으로 통과"도 그림까지 확인한 결과가 아니다. 둘은 전체 팩이 있는 CI에서 다시 돌려야 확정된다. 1번(삭제 후보)의 근거는 코드와 파일이라 영향이 없다. `ground_loot_system_test`는 main bd705cca에서 통과한다.

## 분류

| 분류 | 파일 | 줄 |
|---|---:|---:|
| A CI 등록 | 908 | 161,694 |
| A CI 등록(다른 작업) | 3 | 286 |
| B 없어진 기능(source84 지도 팩) | 13 | 874 |
| B 없어진 기능(옛 PNG 지도) | 14 | 1,684 |
| B 없어진 기능(옛 몬스터 그림) | 57 | 4,043 |
| C 고쳐야 읽힘(기능은 남음) | 38 | 3,875 |
| D 정상·미등록(팩 없이) | 172 | 20,180 |
| D 정상·미등록(팩 필요) | 54 | 6,163 |
| E 실패(검사 불일치) | 77 | 8,428 |
| E 실패(스크립트 오류) | 12 | 1,765 |
| E 실패(오류 뒤 멈춤) | 51 | 5,787 |
| F 시간 초과(오류 없음) | 1 | 140 |
| H 도우미 | 49 | 5,297 |
| P 별도 입력 필요 | 285 | 37,127 |
| T 수동 도구 | 112 | 14,897 |
| 합계 | 1846 | 272,240 |

## 1. 삭제 후보: 보는 기능이 없어진 것 (84개, 6,601줄)

모두 CI 밖이라 지워도 CI 시간은 줄지 않는다.

### 없어진 기능(옛 몬스터 그림) 57개

`assets/actors`가 없고 게임 코드에도 참조가 없다. 같은 기반의 테스트는 `d7736a8b`에서 삭제됐다.

`original_based_albino_frog_gameplay_test`, `original_based_albino_giant_crab_gameplay_test`, `original_based_ancient_penguin_gameplay_test`, `original_based_asitagio_gameplay_test`, `original_based_basilisk_gameplay_test`, `original_based_bone_dragon_gameplay_test`, `original_based_boss_skill_helper`, `original_based_bugbear_gameplay_test`, `original_based_canvas_test`, `original_based_cockatrice_gameplay_test`, `original_based_crabman_gameplay_test`, `original_based_cyclops_gameplay_test`, `original_based_dire_wolf_gameplay_test`, `original_based_ettin_gameplay_test`, `original_based_fire_egg_gameplay_test`, `original_based_ghost_gameplay_test`, `original_based_ghoul_gameplay_test`, `original_based_harpy_gameplay_test`, `original_based_horn_cerberus_gameplay_test`, `original_based_ice_golem_gameplay_test`, `original_based_ice_man_gameplay_test`, `original_based_iron_golem_gameplay_test`, `original_based_king_bugbear_gameplay_test`, `original_based_kraken_transform_gameplay_test`, `original_based_lava_golem_gameplay_test`, `original_based_lizard_gameplay_test`, `original_based_lycanthrope_gameplay_test`, `original_based_mummy_lord_gameplay_test`, `original_based_ogre_gameplay_test`, `original_based_pan_gameplay_test`, `original_based_pose_review_helper`, `original_based_raziel_watcher_gameplay_test`, `original_based_reaper_gameplay_test`, `original_based_reaper_male_gameplay_test`, `original_based_saber_tiger_gameplay_test`, `original_based_salah_gameplay_test`, `original_based_sand_worm_gameplay_test`, `original_based_scorpion_gameplay_test`, `original_based_seer_boss_gameplay_test`, `original_based_snowman_gameplay_test`, `original_based_spear_captain_gameplay_test`, `original_based_spear_guard_gameplay_test`, `original_based_spear_guard_green_gameplay_test`, `original_based_spear_guard_red_gameplay_test`, `original_based_succubus_gameplay_test`, `original_based_temporal_main_test`, `original_based_transform_batch_test`, `original_based_transform_temporal_main_test`, `original_based_yeti_gameplay_test`, `pr100_direction_gameplay_test`, `run_original_based_batch`, `run_original_based_boss_batch`, `run_original_based_transform_batch`, `run_private_spx_main_review`, `run_remaining106_style_compare`, `run_remaining106_transform_visual_review`, `run_remaining106_visual_review`

### 없어진 기능(옛 PNG 지도) 14개

`f7c4758b`에서 지도 코드와 도우미 파일이 삭제됐다.

`aden_building_test`, `aden_courtyard_test`, `aden_ground_continuity_test`, `aden_png_source_integration_test`, `aden_shoreline_test`, `aden_source_routes_test`, `aden_terrain_polish_test`, `aden_world_systems_test`, `aden_world_visuals_test`, `field_world_test`, `original_world_runtime_test`, `qa_rendered_prop_clearance_test`, `source_first_map_test`, `source_pack_guard_test`

### 없어진 기능(source84 지도 팩) 13개

`source_map_runtime.gd`가 `REMOVED=true`이고 `supports()`는 항상 false다.

`source3_map_spawn_test`, `source84_main_stream_roundtrip_test`, `source84_renderer_stream_test`, `source84_texture_store_test`, `source_map_equal_collision_test`, `source_map_final_main_test`, `source_map_local_pack_failure_test`, `source_map_local_policy_test`, `source_map_review_pack_test`, `source_map_runtime_field_test`, `source_map_runtime_main_test`, `source_map_save_validation_owner_test`, `source_map_verification_cache_test`

`source_map_save_migration_test`는 저장 보존을 다루므로 후보에서 뺐다.

## 2. 고칠 대상: 읽히지 않는 것 (38개)

기능은 남아 있고, 바뀐 이름이나 없어진 도우미 파일 때문에 읽히지 않는다.

`aden_boss_special_test`, `authored_state_motion_test`, `card_pack_items_test`, `card_reveal_catalog_test`, `enhancement_reveal_render_test`, `monster_attack_profiles_test`, `native_awakening_aura_bridge_test`, `native_awakening_aura_pixels_test`, `native_awakening_status_test`, `native_awakening_test`, `native_card_acquisition_test`, `native_doll_innate_invoke_test`, `native_doll_subslot_test`, `native_doll_unlock_item_test`, `native_option_awakening_test`, `native_option_combat_test`, `native_option_economy_test`, `native_relic_combat_test`, `native_relic_reward_box_test`, `option_awakening_field_render_test`, `option_slot_definitions_test`, `original_skill_reduction_test`, `original_skill_summon_test`, `original_skill_system_test`, `original_skill_target_state_test`, `original_turn_undead_rewards_test`, `original_turn_undead_test`, `patch523_merged_slot_catalog_test`, `patch523_new_cards_test`, `relic_subslot_runtime_test`, `shop_consumables_gameplay_test`, `skill_awakening_growth_runtime_test`, `skill_element_integration_smoke_test`, `source523_inventory_ticket_ui_test`, `source523_inventory_tickets_main_test`, `source523_inventory_tickets_restart_test`, `source523_skill_books_main_test`, `source523_wisdom_main_test`

## 3. 원인을 확인할 대상: 팩이 있어도 실패 (140개)

테스트가 낡은 것인지 게임 결함인지는 아직 가리지 않았다. 실패는 삭제 이유가 아니다. 시간 제한에 걸린 51개는 느린 것이 아니라 스크립트 오류 뒤 종료하지 못한 것이다.

| 이름 | 종류 | 처음 나온 오류 |
|---|---|---|
| `aden_bonfire_main_test` | 실패(검사 불일치) | BONFIRE_RESULT {"changed":79,"failures":["bank art retained"],"visible":false} |
| `ain_exp_progression_test` | 실패(검사 불일치) | AIN_EXP_PROGRESSION_FAIL: equipped doll and weapon stack |
| `animation_restore_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'profile_id' on a base object of type 'Nil'. |
| `authored_frames_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid type in function 'apply' in base 'RefCounted (TwilightActorMotion)'. Cannot convert argument 2 from Nil to Vector2. |
| `authored_skill_vfx_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'key' on a base object of type 'Dictionary'. |
| `auto_hunting523_merge_save_guards_test` | 실패(검사 불일치) | AUTO_HUNT_MERGE_FAIL: existing Aden destination passes production checks |
| `base508_inactive_spawn_filter_test` | 실패(검사 불일치) |  |
| `base508_monster_context_test` | 실패(검사 불일치) |  |
| `base508_monster_strict_inheritance_test` | 실패(검사 불일치) |  |
| `blessing_scroll_ui_flow_test` | 실패(검사 불일치) | BLESSING_SCROLL_UI_FAIL: real physical equipment ID |
| `boss_first_attack_frames_test` | 실패(검사 불일치) | BOSS_FIRST_ATTACK_FRAMES_RESULT {"failures":["albino_unicorn/published-v02/SpriteFrames.tres missing attack_0","albino_unicorn/published-v02/SpriteFra |
| `catalog_card_ownership_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'visible_cards' on a base object of type 'Nil'. |
| `catalog_full_browser_smoke_test` | 실패(검사 불일치) | CATALOG_BROWSER_FAIL: transformation encyclopedia was lost |
| `character_equipment_refresh_main_test` | 실패(검사 불일치) | CHARACTER_EQUIPPED_TAP_DETAIL_FAIL real reopen plays entrance |
| `clear_drops_ground_map_main_test` | 실패(검사 불일치) | CLEAR_DROPS_MAP_FAIL drops recorded on the ground owner's map |
| `collection_reference_ui_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'name' on a base object of type 'Dictionary'. |
| `collision_stream_chunk_cache_test` | 실패(검사 불일치) | COLLISION_STREAM_CACHE_FAIL: aden_world source field loads |
| `combat_hud_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Out of bounds get index '0' (on base: 'Array') |
| `combat_timeline_lifecycle_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'has_animation' on a null value. |
| `companion_detail_ui_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'active' on a base object of type 'Nil'. |
| `consumable_auto_safety_test` | 실패(검사 불일치) | CONSUMABLE_AUTO_FAIL: Low HP consumes exactly one |
| `consumable_smoke_test` | 실패(검사 불일치) | CONSUMABLE FAIL: Element scroll did not consume |
| `critical_damage_bonus_test` | 실패(검사 불일치) | ERROR: CRITICAL_DAMAGE_FAIL: flat melee bonus added after base crit |
| `current_official_skill_supplement_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'local_design' on a base object of type 'Dictionary'. |
| `eight_direction_animation_test` | 실패(검사 불일치) | EIGHT_DIRECTION_FAIL: 40 native tracks transform:46 |
| `eight_interactions_test` | 실패(검사 불일치) | EIGHT_INTERACTIONS_FAIL three distinct physical equipment fixtures |
| `enhancement_feedback_gameplay_test` | 실패(검사 불일치) | ENHANCEMENT_GAMEPLAY_FAIL: two physically independent swords |
| `equipment_blessing_smoke_test` | 실패(검사 불일치) | BLESSING FAIL: normal weapon HP |
| `equipment_category_ui_test` | 실패(검사 불일치) | CATEGORY_UI_FAIL: use a real current catalog high-grade weapon |
| `equipment_collection_bindings_test` | 실패(검사 불일치) | COLLECTION_BINDING_FAIL: 339 verified data+capability collections; no unsupported substitutions |
| `fusion_reference_layout_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key '_cards' on a base object of type 'Nil'. |
| `ground_drop_smoke_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'is_queued_for_deletion' on a null value. |
| `ground_loot_system_test` | 실패(검사 불일치) | GROUND_LOOT FAIL: inaccessible endpoint is skipped |
| `guardian_authored_presentation_test` | 실패(검사 불일치) |  |
| `hp_mp_unique_effects_smoke_test` | 실패(검사 불일치) | HP_MP_UNIQUE_EFFECT_FAIL: Taros Spear should enable absorption |
| `inventory_db_smoke_test` | 실패(검사 불일치) | INVENTORY DB FAIL: local game DB equipment was not merged into catalog |
| `inventory_order_sort_button_test` | 실패(검사 불일치) | INVENTORY_ORDER_RESULT {"failures":["sort button order wrong: [\"사과\", \"전설검\", \"가죽\", \"영웅반지\", \"갑옷\"]","re-acquired item did not stack at the end: |
| `inventory_registry_automatic_ui_test` | 실패(검사 불일치) | REGISTRY_AUTO_UI_FAIL: blessing stack resolves as the base row's original variant 무기 마법 주문서 · 원본#137 · 축복 |
| `inventory_supplier523_main_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'cancel_button' on a base object of type 'Nil'. |
| `item_buff_description_smoke_test` | 실패(검사 불일치) | ITEM BUFF FAIL: 정복자의 서클릿 DB record missing |
| `item_options_runtime_smoke_test` | 실패(검사 불일치) | ITEM_OPTIONS_FAIL: inventory weight rules should load from DB |
| `item_use523_owned_elixir_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'name' on a base object of type 'Dictionary'. |
| `lineage_inventory_ui_smoke_test` | 실패(검사 불일치) | INVENTORY UI FAIL: gold indicator mismatch |
| `lineage_side_ui_smoke_test` | 실패(검사 불일치) | SIDE UI FAIL: expected fifteen routes including quests and close, got 17 |
| `minimap_geography_cache_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid assignment of property or key 'data' with value of type 'Nil' on a base object of type 'RefCounted (PlayableField)'. |
| `monster_spawn_physics_sync_test` | 실패(검사 불일치) | MONSTER_SPAWN_SYNC FAIL: crowded field spawned its population (0) |
| `monster_visual_parking_test` | 실패(검사 불일치) | MONSTER_VISUAL_PARKING_RESULT {"failures":["a populated field parks far sleeping monsters"],"monsters":0,"parked":0,"restored":false} |
| `native_card_ui_state_contract_test` | 실패(검사 불일치) |  |
| `native_elemental_smith_bag_test` | 실패(검사 불일치) | ELEMENTAL_SMITH_FAIL: native stock and equipment issued through the regular owner: 사용할 수 없는 물품입니다. |
| `native_relic_subslot_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'counts' on a base object of type 'Dictionary'. |
| `native_reusable_teleport_bag_test` | 실패(검사 불일치) | NATIVE_REUSABLE_TELEPORT_FAIL original bag selects 유일한 순간이동 주문서 (각인) · 원본#203402@@@5d325b7535a3132b0b7e1bc280d950c0 |
| `non_skill_options_smoke_test` | 실패(검사 불일치) | NON_SKILL_OPTION_FAIL: weapon +10 damage |
| `normal_attack_status_hit_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'motion' on a base object of type 'Nil'. |
| `official_roster_registry_test` | 실패(검사 불일치) | ROSTER_REGISTRY_FAIL 147 existing and 332 publicly documented skills retain their IDs |
| `official_shared_magic_main_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'class_filter' on a base object of type 'Nil'. |
| `official_speed_passives_main_test` | 실패(검사 불일치) | OFFICIAL_SPEED_FAIL reviewed local skills retain their existing runtime owner |
| `option_awakening_world_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'experience' on a base object of type 'Dictionary'. |
| `option_finalize_smoke_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid call. Nonexistent function 'apply_element_management (via call)' in base 'Node (TwilightConsumableService)'. |
| `original_bag_linked_actions_main_test` | 실패(검사 불일치) | SOURCE_INVENTORY_CONTROLS_FAIL older sword carries its exact registered ItemClass |
| `original_lineagem_effects_smoke_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid cast: could not convert value to 'Dictionary'. |
| `original_skill_audio_test` | 실패(검사 불일치) | SKILL_AUDIO FAIL: play authored WAV 에너지 볼트 |
| `original_skill_learning_conditions_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'resolved_grade' on a base object of type 'Dictionary'. |
| `original_skill_provenance_test` | 실패(검사 불일치) | PROVENANCE FAIL: inferred grade and activation are labeled beside their values |
| `original_skill_status_coexistence_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'id' on a base object of type 'Dictionary'. |
| `original_ui_blend_framebuffer_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Trying to assign value of type 'Nil' to a variable of type 'Dictionary'. |
| `original_ui_loading_bar_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'manifest_sha256' on a base object of type 'Nil'. |
| `original_ui_menu_input_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'manifest_sha256' on a base object of type 'Nil'. |
| `passive_skill_smoke_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'legacy_skills_db' on a base object of type 'Node2D (TwilightWorld)'. |
| `patch523_card_collections_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'source:m508:98:20441' on a base object of type 'Dictionary'. |
| `patch523_effect_runtime_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid call. Nonexistent function 'final_blow' in base 'RefCounted (collection_runtime.gd)'. |
| `patch523_elemental_flat_main_test` | 실패(검사 불일치) | PATCH523_ENHANCE_FAIL: actual elemental typed sum for exact rank/bless { "id": "226892", "bless": 1, "rank": 1 }water |
| `patch523_equipment_numeric_main_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'INVEN_OPTIONS' on a base object of type 'Node2D (TwilightWorld)'. |
| `patch523_extra_target_contract_test` | 실패(검사 불일치) | PATCH523_EXTRA_FAIL: actual native view missing |
| `patch523_hp_interval_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'totals_body' on a base object of type 'Nil'. |
| `patch523_local_effect_contract_test` | 실패(검사 불일치) | PATCH523_LOCAL_EFFECT_CONTRACT_RESULT {"checks":9,"failures":["disabled typed projection not disclosed"],"synthetic_interface_fixture":true} |
| `patch523_native_buff_handoff_main_test` | 실패(스크립트 오류) | SCRIPT ERROR: Out of bounds get index '0' (on base: 'Array') |
| `patch523_native_craft_contract_main_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'outputs' on a base object of type 'Dictionary'. |
| `patch523_native_equipment_spell_main_test` | 실패(스크립트 오류) | SCRIPT ERROR: Trying to assign value of type 'Nil' to a variable of type 'Dictionary'. |
| `patch523_npc_combat_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'next' on a base object of type 'Dictionary'. |
| `patch523_portal_arrival_test` | 실패(검사 불일치) | PORTAL_ARRIVAL_FAIL: verified50-record handoff loads |
| `per_instance_enchantments_smoke_test` | 실패(검사 불일치) | PER_INSTANCE_FAIL: Same-name equipment copies must have 2 distinct instance IDs |
| `player_checklist_items_main_test` | 실패(검사 불일치) | PLAYER_CHECKLIST_ITEMS_RESULT {"checks":132,"failures":["authored category sort shows currency, gear and consumables in ItemClass order: [\"명예 코인\", \ |
| `playtest_catalog_drag_test` | 실패(검사 불일치) | PLAYTEST_UI_FAIL: Scrolls grant 10 via world inventory |
| `potion_feedback_gameplay_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'get_parent' on a null value. |
| `pr80_resource_assets_test` | 실패(검사 불일치) | ERROR: PR80_RESOURCE_ASSETS_FAIL atlas missing for transform:393 |
| `presentation_audio_main_test` | 실패(검사 불일치) | PRESENTATION_AUDIO_MAIN FAIL: successful ground spawn emits drop feedback |
| `presentation_audio_test` | 실패(검사 불일치) | PRESENTATION_AUDIO FAIL: valid world event attack |
| `presentation_catalog_compact_test` | 실패(검사 불일치) | COMPACT_CATALOG_FAIL description has readable height 변신 |
| `quest_current523_card_reward_use_test` | 실패(검사 불일치) | QUEST_CARD_FAIL fresh physical modern receipt from production quest grant |
| `quest_regen523_metadata_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'tick_interval' on a base object of type 'Dictionary'. |
| `quest_skillbook523_identity_test` | 실패(검사 불일치) | QUEST_BOOK_IDENTITY_FAIL: untouched actual811 source-issued seed |
| `quickslot_owned_item_main_test` | 실패(검사 불일치) | QUICKSLOT_REGISTER_FAIL: down swipe does not spend or automate a one-use box |
| `quickslot_smoke_test` | 실패(검사 불일치) | QUICKSLOT FAIL: item assignment failed |
| `reference_object_placement_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'props' on a base object of type 'Dictionary'. |
| `relic_reference_ui_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'active' on a base object of type 'Nil'. |
| `remake_map_population_test` | 실패(검사 불일치) | REMAKE_MAP_POPULATION_FAIL real map contains an occupied ordinary slot |
| `remake_ui_presentation_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'get_script' on a null value. |
| `road_surface_mesh_test` | 실패(검사 불일치) | ROAD_MESH_FAIL: all 25 TWILIGHT maps tested |
| `shop_authority_test` | 실패(검사 불일치) | SHOP_AUTHORITY_FAIL: legacy stock retained and consumables expanded |
| `skill_awakening_ground_world_test` | 실패(검사 불일치) |  |
| `skill_awakening_transaction_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'gold' on a base object of type 'Dictionary'. |
| `skill_common523_main_test` | 실패(검사 불일치) | SKILL_COMMON523_FAIL 사이클론 ON is not refused while an attack is pending (idle false, busy false) |
| `skill_effect_export_inventory_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Trying to assign value of type 'Nil' to a variable of type 'Dictionary'. |
| `skill_mechanism_smoke_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'legacy_skills_db' on a base object of type 'Node2D (TwilightWorld)'. |
| `source201_transform_main_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access of index '0' on a base object of type: 'Array'. |
| `source523_npc_definitions_test` | 실패(검사 불일치) |  |
| `source523_regional_purchase_restart_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'item_class_id' on a base object of type 'Dictionary'. |
| `source523_restoration_stack_main_test` | 실패(검사 불일치) |  |
| `source523_return_supply_restart_test` | 실패(검사 불일치) |  |
| `source523_shared_packages_main_test` | 실패(검사 불일치) | SKILL_CARD_DECK_FAIL: both original packs grant their complete 변신 draws |
| `source523_shop_runtime_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid call. Nonexistent function '_catalog_item_from_source_id' in base 'Node (Host)'. |
| `source523_startup_consumption_test` | 실패(검사 불일치) |  |
| `source_awakening_pickup_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key '2' on a base object of type 'Dictionary'. |
| `source_card_collection_notice_rows_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Trying to assign value of type 'Nil' to a variable of type 'Dictionary'. |
| `source_collection_consumers_test` | 실패(검사 불일치) |  |
| `source_item_icon_scene_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'nodeTree' on a base object of type 'Dictionary'. |
| `source_map_save_migration_test` | 실패(검사 불일치) | 저장 보존 검사라 삭제 후보에서 제외; MAP_MIGRATION_FAIL actual admitted art and directional grid |
| `source_map_touch_door_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'local_doors' on a base object of type 'Nil'. |
| `source_reference_exclusions_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Trying to assign value of type 'Nil' to a variable of type 'Dictionary'. |
| `source_spx_skill_effect_test` | 실패(검사 불일치) | SOURCE_SKILL_SPX_FAIL name-matched effect not emitted |
| `source_texture_cache_test` | 실패(검사 불일치) | SOURCE_TEXTURE_CACHE_FAIL committed source atlas available |
| `source_weapon_banks_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'source_sprite_id' on a base object of type 'Dictionary'. |
| `speed_option_smoke_test` | 실패(검사 불일치) | SPEED FAIL: move-speed options were not stacked correctly |
| `stage5_save_compatibility_test` | 실패(검사 불일치) | STAGE5_SAVE_FAIL: Legacy inventory gains exactly two physical sword IDs |
| `startup_seed_definition_tables_test` | 실패(검사 불일치) |  |
| `store_window_lazy_rows_main_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key '_bag_lines_built' on a base object of type 'RefCounted (source_main_store_window.gd)'. |
| `targeting_runtime_optimization_test` | 실패(검사 불일치) | TARGET_PERF_REGRESSION_FAIL minimap static geometry prepared on map entry |
| `totem_visibility_test` | 실패(스크립트 오류) | SCRIPT ERROR: Invalid access to property or key 'PATCH523_ENHANCE' on a base object of type 'Node (Arena)'. |
| `ui_fidelity_regression_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Out of bounds get index '0' (on base: 'Array') |
| `ui_merged_presentation_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'scroll_icon' on a base object of type 'null instance'. |
| `ui_navigation_preservation_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'get_instance_id' on a null value. |
| `ui_pointer_transfer_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'HP 물약' on a base object of type 'Dictionary'. |
| `ui_remaining_states_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'get_v_scroll_bar' on a null value. |
| `ui_renewal_integration_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'custom_minimum_size' on a base object of type 'Nil'. |
| `ui_selection_detail_sheet_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access of index '0' on a base object of type: 'Array'. |
| `ui_stage4_item_instance_test` | 실패(검사 불일치) | UI_STAGE4_FAIL: Two physical swords should have two IDs |
| `ui_transfer_detail_sheet_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Invalid access to property or key 'details' on a base object of type 'VBoxContainer (renewal_warehouse.gd)'. |
| `ui_workshop_flow_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Out of bounds get index '0' (on base: 'Array[String]') |
| `volley_motion_test` | 실패(검사 불일치) | VOLLEY FAIL: triple command rejected |
| `world_structure_test` | 실패(오류 뒤 멈춤) | SCRIPT ERROR: Cannot call method 'get_node_or_null' on a null value. |

오류 없이 시간 제한에 걸린 것: `auto_inventory_ui_test` (AUTO_UI_FAIL: actual pointer registers target)

## 4. 등록 여부를 정할 대상: 통과하지만 CI에 없는 것 (226개)

팩 없이 통과 172개:

`actor_motion_test`, `ainhasad_smoke_test`, `animation_cache_ownership_test`, `auto_hunting523_local_policy_test`, `auto_hunting523_local_ui_test`, `auto_hunting523_main_ui_test`, `auto_target_search_budget_test`, `base508_boss_numeric_contract_test`, `base508_boss_vfx_payload_test`, `boot_guard_test`, `boss_missing_hit_action_test`, `card_collection_policy_test`, `card_draw_fusion_test`, `card_fusion_view_test`, `card_manual_reveal_test`, `card_result_portrait_test`, `card_reveal_fallback_note_main_test`, `card_selection_save_test`, `catalog_item_lookup_test`, `catalog_quickslot_item_main_test`, `clan_original_touch_main_test`, `combat_resolution_equivalence_test`, `competition_dungeon523_test`, `consumable_definition_cache_test`, `cooked_player_warm_pages_test`, `currency_drops_smoke_test`, `current523_native_fields_accessor_test`, `current523_native_precedence_test`, `current523_source_bank_shared_tables_test`, `current523_source_gzip_test`, `current523_source_input_cache_test`, `current523_source_portal_provider_test`, `current523_static_picture_test`, `death523_clock_floor_test`, `dispatch_item_capacity_main_test`, `drag_select_click_hold_test`, `dragon_pearl_stack_main_test`, `draw_lightning_test`, `dungeon_execution_contract_test`, `enchant_stat_reuse523_test`, `enhancement_reveal_test`, `equipment_category_selection_test`, `equipment_collection_stats_test`, `equipment_record_cache_test`, `equipment_slot_smoke_test`, `expedition523_completion_test`, `field_read_equivalence523_test`, `field_skill_lock_main_test`, `field_skill_stat_actions_main_test`, `frozen_exchange_main_test`, `frozen_exchange_test`, `general_save_reservation_test`, `gpu_actor_texture_test`, `ground_floor_icon_test`, `ground_original_item_links_main_test`, `growth_presentation_test`, `growth_progression_test`, `guardian_followup_test`, `guardian_source523_test`, `hit_feedback_test`, `honing_consumption_boundary_test`, `honing_durable_attempt_test`, `honing_outcome_policy_test`, `honing_ownership_test`, `input_routing_test`, `inventory_automatic_execution_test`, `inventory_automation_test`, `inventory_hidden_refresh_test`, `inventory_maintenance_test`, `inventory_virtual_window_test`, `item_appellation_memo_test`, `item_buff_tick_publish_test`, `items523_chain_sword_ice_eruption_main_test`, `job_smoke_test`, `lineage_inventory_state_cache_test`, `lineage_inventory_virtual_window_test`, `lineagem_ui_visual_smoke_test`, `loading_tables_check_test`, `local_tower_objective_drop_test`, `main_debug_crafting_blessing_test`, `main_debug_input_bindings_test`, `main_scene_preload_test`, `mastery523_effects_repair_test`, `mastery523_progression_test`, `mastery523_test`, `minimap_static_layer_test`, `mobile_map_texture_quality_test`, `mobile_scroll_smoke_test`, `monster_ai_leash_path_test`, `monster_combat_caption_test`, `monster_pool_retirement_test`, `native_card_collections_test`, `native_line_sample_cache_test`, `original_client_contract_p0_p2_test`, `original_client_m110_m123_test`, `original_client_m47_m81_test`, `original_client_m82_m109_test`, `original_client_p2_layers_cache_test`, `original_client_p3_map_input_test`, `original_client_p4_motion_effect_curve_test`, `original_client_p5_ui_state_test`, `original_client_p6_p7_scene_test`, `original_client_test_base`, `original_client_timing_wiring_test`, `original_client_wiring_m81_m87_m100_test`, `original_client_wiring_test`, `original_counter_probability_test`, `original_item_book_controls_main_test`, `original_item_book_effect_market_main_test`, `original_item_book_enhance_main_test`, `original_item_book_shortcuts_main_test`, `original_name_card_test`, `original_production_lookup_main_test`, `original_skill_restore_guard_test`, `original_skill_warehouse_migration_test`, `original_ui_loading_fx_scope_test`, `original_world_coordinates_test`, `patch523_calendar_conditions_test`, `patch523_enhancement_guard_test`, `patch523_equipment_flags_test`, `player_skills523_recovery_negative`, `potion_feedback_test`, `pr93_landing_bounds_test`, `production_reopen_reuse_main_test`, `promo_code_test`, `protection523_clock_floor_test`, `remake_coordinates_and_state_test`, `rest_card_selection_boundary_test`, `runtime_index_repair_main_test`, `schedule_report_test`, `scoped_player_hud_test`, `shield_rules_smoke_test`, `skill_growth_readiness_test`, `skill_impact_work_test`, `skill_row_digest_public_memo_test`, `skill_static_index_test`, `skill_transform_scope523_test`, `source523_card_collection_completion_main_test`, `source523_cash_daily_main_test`, `source523_cash_market_test`, `source523_icon_scene_selection_test`, `source523_image_pack_contract_test`, `source523_shop_catalog_test`, `source523_town_npcs_test`, `source_accessory_enchant_effects_main_test`, `source_actor_timing_test`, `source_card_presentation_boundary_test`, `source_inventory_main_routing_test`, `source_item_bless_fx_test`, `source_line_endpoint_test`, `source_spawn_active_memo_test`, `source_spx_timing_test`, `spawn_retry_backoff_test`, `spawn_safe_memo_test`, `sprite_frames_missing_dependency_test`, `symbol_history_main_ui_test`, `terrain_variation_texture_test`, `time_content_part2_test`, `time_content_rotation_test`, `totem_effect_ownership_test`, `transform_source_alias_clock`, `transform_weighted_locomotion_clock`, `unconfirmed523_challenge_test`, `unconfirmed523_host_test`, `unconfirmed523_jade_grail_test`, `unconfirmed523_source_test`, `unconfirmed523_ui_choices_test`, `unconfirmed523_ui_service_test`, `visible_gameplay_smoke_test`, `warehouse_persistence_test`, `weapon_rules_smoke_test`, `weapon_size_damage_test`

팩으로 통과 54개:

`auto_cart_native_main_test`, `auto_hunting523_gem_test`, `awakening_invoke_label_main_test`, `bag_new_mark_new_stacks_main_test`, `card_draw_world_atomicity_test`, `chaos_trade_main_test`, `character_equipment_slots_main_test`, `combat_timing_test`, `domination_reward_touch_main_test`, `equipment_pages_effects_main_test`, `expedition523_reward_inventory_test`, `expedition_storage_touch_main_test`, `field_memory_order_main_test`, `field_status_board_main_test`, `field_ui52_main_test`, `item_use523_native_half_elixir_test`, `mastery523_installed_pack_test`, `mastery523_native_payment_main_test`, `mobile_ui_state_regression_test`, `native_awakening_supply_test`, `native_relic_unlock_item_test`, `official_wizard_gap_runtime_test`, `original_ui_map_favorites_main_test`, `original_ui_minimap_memory_main_test`, `original_ui_quickslot_release_main_test`, `orim_source_entry_main_test`, `patch523_conditional_effects_main_test`, `patch523_final_blow_main_test`, `patch523_live_card_effects_test`, `patch523_local_status_main_test`, `patch523_local_typed_hits_main_test`, `patch523_source_portal_bridge_test`, `quickslot_auto_active_skills_main_test`, `schedule_aden_main_test`, `schedule_presets_main_test`, `schedule_supply_notice_main_test`, `skill_awakening_book_policy_test`, `skill_awakening_growth_reservation_test`, `skill_awakening_growth_test`, `skill_profile_sharing_main_test`, `skill_record_sharing_main_test`, `source523_seal_scroll_bag_test`, `source523_shop_link_columns_test`, `source_card_keypad_main_test`, `source_field_recovery_main_test`, `source_quickslot_bless_fx_main_test`, `spell_group_conversion_test`, `symbol_unit_bag_stack_main_test`, `system_loot_box_main_test`, `ui_consume_transfer_main_test`, `urakan523_main_test`, `village_support_main_test`, `warehouse_native_stack_fold_main_test`, `warehouse_own_stock_main_test`

## 5. 겹치는 테스트

내용이 완전히 같은 파일은 0개다. 비슷한 쌍은 모두 핵심 CI 밖에 있고, 각각 다른 검사가 있어 지금 근거로는 삭제 후보가 아니다.

- `audits/unconfirmed523_custom_form_host_test` / `unconfirmed523_host_test` 0.85
- `capture_presentation_ui` / `capture_ui_reference` 0.82
- `quest_equipment523_weapon_test` / `quest_weapon248_test` 0.80
- `capture_ui_fidelity` / `capture_ui_reference` 0.71
- `source_map_runtime_main_test`는 `source_map_final_main_test`에 포함된다. 둘 다 1번에 들어 있다.

## 6. 오래 걸리는 상위 30개 (CI 등록)

| 이름 | 팩 없이(초) | 팩(초) |
|---|---:|---:|
| `quickslot_ui_paths523_main_test` | 70.4 | 1378.4 |
| `shop_all_items523_test` | 13.7 | 604.2 |
| `android_critical_effect_field_main_test` | 10.5 | 577.4 |
| `clan_merchant_purchase_main_test` | 15.8 | 439.9 |
| `boss_body_visual_test` | 9.4 | 423.0 |
| `release_screens_developer_text_main_test` | 71.1 | 314.1 |
| `quickslot_every_bag_item_test` | 115.4 | 313.0 |
| `stationary_boss_combat_test` | 9.9 | 299.2 |
| `skill_material_engraved_main_test` | 36.4 | 276.7 |
| `current523_walk_jitter_test` | 50.9 | 241.9 |
| `field_hotspots523_main_test` |  | 238.3 |
| `quickslot_engraved_box523_main_test` | 41.5 | 226.5 |
| `skill_window_player_view_test` | 66.1 | 211.1 |
| `card_gacha_pack_flip_test` | 17.3 | 209.5 |
| `auto_hunt_busy_field_profile_test` | 10.5 | 206.4 |
| `quickslot_all_items_audit_main_test` | 30.2 | 205.5 |
| `growth_package_once_per_character_main_test` |  | 197.1 |
| `item_use523_ui_grant_matrix_test` | 2.9 | 188.1 |
| `small_obstacle_walk_main_test` |  | 186.5 |
| `dungeon_special_entry523_test` | 8.3 | 176.0 |
| `belief_tower_portal_main_test` |  | 173.4 |
| `eva_auto_potion523_main_test` | 2.5 | 168.9 |
| `skill_effect_cooldown_sweep_main_test` | 69.9 | 167.9 |
| `coin3252_drop_main_test` |  | 166.1 |
| `accessory_enchant_stats_test` | 54.9 | 164.5 |
| `warehouse_busy_retry_test` | 22.1 | 163.1 |
| `quickslot_item_auto523_main_test` | 15.8 | 161.8 |
| `character_account_route_main_test` | 20.4 | 161.4 |
| `skill_effect_handler_coverage_test` | 38.2 | 161.4 |
| `skill_usage_sweep_main_test` | 55.6 | 159.7 |

같은 팩 테스트 5개를 원본 표 캐시 없이 돌리면 평균 186초, 캐시를 미리 넣으면 63초였다. 5개 모두 통과했고 검사 수도 같았다. CI 전체 절감량과 캐시(약 914 MB) 복사 시간은 재지 않았다. 첫 실행이나 캐시 생성을 보는 테스트는 캐시 없이 돌려야 한다.

## 7. 원본 표나 콘텐츠 전체를 훑는 테스트 (CI 등록)

저장소 전체 파일을 훑는 GDScript 테스트는 `road_surface_mesh_test`뿐이고 CI 밖이다. 아래 조건은 제안이며, 조건부로 바꾸더라도 배포 전 한 번은 전부 돌리는 것이 전제다.

| 이름 | 팩(초) | 잡는 것 | 언제 돌리면 되는가 |
|---|---:|---|---|
| `quickslot_ui_paths523_main_test` | 1378.4 | 가방 물건을 퀵슬롯에 넣는 모든 방법 | 퀵슬롯·가방 코드나 팩이 바뀔 때 |
| `shop_all_items523_test` | 604.2 | 모든 NPC·암시장 상품 구매 | 상점·상품표가 바뀔 때 |
| `clan_merchant_purchase_main_test` | 439.9 | 혈맹 상인 상품 구매 | 상점·혈맹이 바뀔 때 |
| `boss_body_visual_test` | 423.0 | 모든 보스 몸 그림 | 보스 그림·표가 바뀔 때 |
| `release_screens_developer_text_main_test` | 314.1 | 모든 화면의 개발용 문구 | 화면이면 어디든 걸리므로 매번 보는 가치가 큼 |
| `quickslot_every_bag_item_test` | 313.0 | 모든 가방 물건의 퀵슬롯 등록 | 퀵슬롯·가방이 바뀔 때 |
| `skill_material_engraved_main_test` | 276.7 | 재료를 쓰는 모든 스킬 | 스킬·재료가 바뀔 때 |
| `skill_window_player_view_test` | 211.1 | 모든 직업의 모든 스킬 창 | 스킬 창·표가 바뀔 때 |
| `quickslot_all_items_audit_main_test` | 205.5 | 모든 물건의 퀵슬롯 점검 | 퀵슬롯이 바뀔 때 |
| `item_use523_ui_grant_matrix_test` | 188.1 | 사용하면 지급되는 물건 전체 | 물건 사용이 바뀔 때 |
| `skill_effect_cooldown_sweep_main_test` | 167.9 | 모든 스킬 효과·쿨타임 | 스킬이 바뀔 때 |
| `accessory_enchant_stats_test` | 164.5 | 장신구 강화 수치 전체 | 강화·표가 바뀔 때 |
| `skill_effect_handler_coverage_test` | 161.4 | 모든 스킬 효과 처리기 유무 | 스킬이 바뀔 때 |
| `skill_usage_sweep_main_test` | 159.7 | 모든 스킬 사용 | 스킬이 바뀔 때 |
| `skill_target_effect_sweep_main_test` | 155.0 | 모든 스킬의 대상 효과 | 스킬이 바뀔 때 |
| `quickslot_bag_parity523_main_test` | 150.6 | 가방과 퀵슬롯 결과 일치 | 퀵슬롯·가방이 바뀔 때 |
| `option_awakening_all_cards_test` | 145.3 | 모든 카드 옵션 각성 | 카드·각성이 바뀔 때 |
| `original_skill_catalog_runtime_test` | 138.4 | 스킬 목록 전체 | 스킬표가 바뀔 때 |
| `inventory_floor_drop_kinds523_test` | 136.9 | 물건 종류별 바닥에 버리기 | 버리기·바닥 물건이 바뀔 때 |
| `delete_any_item_main_test` | 124.1 | 모든 물건 삭제 | 가방이 바뀔 때 |
| `ground523_original_sprites_test` | 122.5 | 바닥 물건 그림 전체 | 바닥 물건 그림·표가 바뀔 때 |
| `skill_material_native_grant_main_test` | 118.2 | 스킬 재료 지급 전체 | 스킬·재료가 바뀔 때 |
| `catalog_original_identity_test` | 114.4 | 물건 목록과 원본 일치 전체 | 물건표·팩이 바뀔 때 |

합계 1.7시간 / CI 등록 팩 테스트 전체 15.4시간(기계 시간 합계).

## 8. 테스트가 아니거나 따로 돌리는 것

도우미 49개, 수동 도구 112개, 별도 입력(원본 경로·렌더러·저장 증거 등)이 필요한 것 285개. 이름은 CSV의 분류 열에 있다. 별도 입력이 필요한 것은 통과 여부를 확인하지 못했다.
