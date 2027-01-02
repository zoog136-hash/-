#!/usr/bin/env python3
"""Run the transition gate in a small, real-resource project, never player data.

Historical visual/map audits keep their own manual workflows. This gate checks
actual Main startup and current-map save compatibility, not visual equivalence.
The stage contains production code/data and the resource graph referenced by
production code, scenes and their runtime catalogs. Bytes come from this exact
Git revision; it creates no replacement art and never edits the source tree.
"""
from __future__ import annotations
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tempfile
from threading import Event, Lock
import time

TEXT = {'.gd', '.tscn', '.tres', '.json', '.godot', '.cfg', '.gdshader'}
REFERENCE = re.compile(r'["\']((?:res://)?(?:assets|data|scripts|scenes|tests|docs|addons|shaders)/[^"\'\n]+)["\']')
EQUIPMENT_RULE_BUILDERS = ['tools/equipment/' + name + '.py' for name in (
    'build_five_systems', 'build_five_effects', 'five_smith_smelt', 'five_alchemy', 'five_set_invoke')]
CHECKS = [
    ('shop_skill_book_contract_cache_test', []),
    ('general_store_class_filter_test', []),
    ('equipment_packed_scan_test', []),
    ('equipment_catalog_scan_test', []),
    ('source_preview_copy_free_test', []),
    ('source_preview_copy_free_test', ['--cached-frames']),
    ('actor_frame_composite_cache_test', []),
    ('cooked_actor_pack_test', []),
    ('cooked_page_prepare_test', []),
    ('awakening_body_effect_domain_test', []),
    ('skill_source_effect_selection_test', []),
    ('source_girtas_screen_copy_guard_test', []),
    ('lobby_spine_android_blend_test', []),
    ('equipment_binding_fusion_test', []),
    ('current523_weight_bulk_expansion_test', []),
    ('cash_install_lookup_scope_test', []),
    ('source523_shop_startup_scope_test', []),
    ('auto_original_action_art_main_test', []),
    ('skill_condition_notices_main_test', []),
    ('ai_user_critical_effect_main_test', []),
    ('ui_fidelity_regression_test', []),
    ('original_proc_warrior_main_test', []),
    ('rules523_weight_main_test', []),
    ('rules523_world_main_test', []),
    ('rules523_drop0_main_test', []),
    ('rules523_procs_main_test', []),
    ('rules523_range_main_test', []),
    ('rules523_npcattack_main_test', []),
    ('rules523_debuffview_main_test', []),
    ('gunner_spells523_main_test', []),
    ('rules523_newrules_main_test', []),
    ('rules523_statfx_main_test', []),
    ('schedule_gem_start_main_test', []),
    ('schedule_every_ground_main_test', []),
    ('schedule_adena_spend_main_test', []),
    ('schedule_away_stop_main_test', []),
    ('patch523_native_population_main_test', []),
    ('auto_hunting523_main_ui_test', []),
    ('auto_hunting523_local_main_test', []),
    ('death523_main_test', []),
    ('auto_hunting523_gem_main_test', []),
    ('monsterbook523_local_game_test', []),
    ('skill_original_effects_main_test', []),
    ('skill_card_stages_main_test', []),
    ('skill_level_keep_main_test', []),
    ('rules523_weaponrange_main_test', []),
    ('rules523_consum_main_test', []),
    ('rules523_worn_main_test', []),
    ('pvp_card_collection_main_test', []),
    ('item_book_pvp_main_test', []),
    ('static_field_original_main_test', []),
    ('box_substitute_retired_main_test', []),
    ('original_proc_elf_main_test', []),
    ('reaper_card_skills_main_test', []),
    ('rules523_collect_main_test', []),
    ('unread_item_names_main_test', []),
    ('use_success_text_main_test', []),
    ('speed_group_single_main_test', []),
    ('held_passives_original_main_test', []),
    ('original_proc_berserker_main_test', []),
    ('basic_passives_original_main_test', []),
    ('ground_loot_system_test', []),
    ('source523_shop_runtime_test', []),
    ('relic_spell_remaining_main_test', []),
    ('relic_spell_effects_main_test', []),
    ('window_text_details_main_test', []),
    ('power_saving_mode_main_test', []),
    ('original_proc_reaper_main_test', []),
    ('current523_reward_bag_retention_test', []),
    ('quest_reward_bag_stacks_test', []),
    ('inventory_acquisition_notice_identity_test', []),
    ('current523_definition_row_lookup_test', []),
    ('original_storable_relic_unlock_gate_test', []),
    ('current523_npc_input_projection_test', []),
    ('current523_npc_catalog_publish_test', []),
    ('current523_npc_actor_projection_cache_test', []),
    ('current523_npc_relation_index_test', []),
    ('source523_town_npc_bodies_test', []),
    ('town_npc_regions_store_test', []),
    ('npc_direct_open_test', []),
    ('town_npc_far_tap_main_test', []),
    ('current523_card_subslot_summon_test', []),
    ('companion_placement523_test', []),
    ('companion_follow_surge523_test', []),
    ('current523_map_images_test', []),
    ('monster_context_shared_lookup_test', []),
    ('merchant_cart_weight_main_test', []),
    ('shop_while_hunting_main_test', []),
    ('world_tree_craft_main_test', []),
    ('save_refusal_recovers_main_test', []),
    ('reconnect_vitals_main_test', []),
    ('field_hotspots523_test', []),
    ('past_talking_island_main_test', []),
    ('field_hotspot_landing_main_test', []),
    ('field_hotspots523_instant_test', []),
    ('field_hotspots523_main_test', []),
    ('original_proc_thunder_main_test', []),
    ('missing_original_skills_main_test', []),
    ('field_hotspots523_beside_main_test', []),
    ('kent_siege_main_test', []),
    ('kent_castle_war_main_test', []),
    ('skill_event_pictures_main_test', []),
    ('kent_castle_benefits_main_test', []),
    ('equipment_rules_packed_test', []),
    ('dungeon_time_spent_main_test', []),
    ('clan_raid_weekly_main_test', []),
    ('dungeon_boss_rules523_main_test', []),
    ('vanguard_weak_flying_main_test', []),
    ('land_time_every_way_main_test', []),
    ('target_body_main_test', []),
    ('reference_sp2_packed_tables_test', []),
    ('current523_spawn_frame_budget_test', []),
    ('joystick_stalled_center_tap_main_test', []),
    ('player_turnback_main_test', []),
    ('original_proc_rune_main_test', []),
    ('current523_compact_records_test', []),
    ('item_icon_bless_variant_test', []),
    ('bag_wallet_icon_test', []),
    ('catalog_original_identity_test', []),
    ('return_scroll_original_identity_test', []),
    ('optional_role_probe_memo_test', []),
    ('source_body_view_recovery_test', []),
    ('monster_without_picture_test', []),
    ('far_monsters_return_main_test', []),
    ('summon_helpers_wait_test', []),
    ('kaspa_elder_ground_main_test', []),
    ('cook_npc_hit_absent_filter_test', []),
    ('cook_town_npc_job_test', []),
    ('table_effect_sprites523_test', []),
    ('warehouse_wallet_currency_main_test', []),
    ('bodiless_npc_spawn_test', []),
    ('spawn_kind_share_test', []),
    ('names_tokens_exchange_main_test', []),
    ('bodiless_quest_goals_complete_test', []),
    ('definition_store_format_test', []),
    ('original_index_bytes_test', []),
    ('current523_bake_cache_atomic_test', []),
    ('startup_bake_pack_test', []),
    ('startup_bake_carry_test', []),
    ('startup_seed_cleanup_test', []),
    ('startup_seed_adoption_test', []),
    ('startup_seed_device_missed_tables_test', []),
    ('world_boot_frames_test', []),
    ('craft_button_reason_main_test', []),
    ('craft_bag_weight_main_test', []),
    ('coin_pot_touch_main_test', []),
    ('selection_trail_polygon_test', []),
    ('town_npc_special_dungeon_main_test', []),
    ('npc_own_destination_main_test', []),
    ('scattered_landing523_main_test', []),
    ('npc_effect_budget523_test', []),
    ('portal_cells523_census_test', []),
    ('competition_dungeon523_test', []),
    ('tower_village_first_main_test', []),
    ('tower_schedule_scroll_main_test', []),
    ('schedule_bought_scroll_main_test', []),
    ('original_boss_presence_main_test', []),
    ('girtas_raid523_main_test', []),
    ('domination_stones523_main_test', []),
    ('domination_stone_restart_main_test', []),
    # 월드·마스터 던전: a picture on every card, one card for a name; needs the original UI pack.
    ('dungeon_card_list_main_test', []),
    # 기란 성·아덴 성 공성전; the calendar runs without the original pack.
    ('castle_sieges523_main_test', []),
    # CannotUseSiegeZone of every skill on the three siege grounds; needs the original pack.
    ('siege_spell_ban_main_test', []),
    ('boss_route_main_test', []),
    ('boss_change_target_main_test', []),
    ('original_second_form_main_test', []),
    ('current523_source_portal_walk_main_test', []),
    ('world_load_game_frames_test', []),
    ('login_saved_spot_main_test', []),
    ('original_proc_venom_main_test', []),
    ('world_load_split_states_main_test', ['--state=gludin']),
    ('world_load_split_states_main_test', ['--state=other']),
    ('world_load_split_states_main_test', ['--state=dungeon']),
    ('world_load_split_states_main_test', ['--state=special']),
    ('world_load_split_states_main_test', ['--state=hotspot']),
    ('world_load_split_states_main_test', ['--state=dead']),
    ('world_load_split_states_main_test', ['--state=blocked']),
    ('card_gacha_reopen_frames_test', []),
    ('manual_item_use_pacing_main_test', []),
    ('boot_rss_attribution_test', []),
    ('boot_rss_detail_tables_check_test', []),
    ('loading_tables_memo_test', []),
    ('boot_loading_path_memory_main_test', []),
    ('system_font_memory_main_test', []),
    ('startup_seed_pack_adoption_test', []),
    ('built_in_startup_data_test', []),
    ('solvent_target_dead_bag_main_test', []),
    ('startup_optional_ui_test', []),
    ('window_script_warm_test', []),
    ('definition_used_tables_test', []),
    ('frame_hitch_probe_alive_test', []),
    ('ain_hud_report_field_test', []),
    ('icon_slot_contract_reuse_test', []),
    ('source_layout_facts_test', []),
    ('card_gacha_face_rebind_test', []),
    ('inventory_build_memory_probe_test', []),
    ('world_render_scale_test', []),
    ('field_camera_scale_test', []),
    ('spawn_pacing_detail_window_test', []),
    ('resume_saved_spot_lands_main_test', []),
    ('error_record_test', []),
    ('rows_matching_index_test', []),
    ('hot_checks_test', []),
    ('kill_path_test', []),
    ('hud_potion_slot_auto_use_main_test', []),
    ('shop_keypad_purchase_limit_main_test', []),
    ('elemental_weapon_original_main_test', []),
    ('repeat_shot_publish_main_test', []),
    ('quickslot_toggle_read_main_test', []),
    ('gacha_craft_window_update_main_test', []),
    ('original_proc_dark_main_test', []),
    ('delete_any_item_main_test', []),
    ('quest_gear_dispose523_main_test', []),
    ('quest_gear_sale523_main_test', []),
    ('knight_berserker_thunder_original_main_test', []),
    ('elf_original_skills_main_test', []),
    ('summon_body523_main_test', []),
    ('pride_faith_tower_main_test', []),
    ('belief_tower_portal_main_test', []),
    ('flame_sanctuary_portals_main_test', []),
    ('pass_adena_draw_mission_main_test', []),
    ('original_proc_saint_main_test', []),
    ('warehouse_batch_one_save_main_test', []),
    ('warehouse_cart523_main_test', []),
    ('original_storage_transfer_main_test', []),
    ('warehouse_lines523_main_test', []),
    ('bulk_quantity523_main_test', []),
    ('sellable_list523_main_test', []),
    ('store_sale_list523_main_test', []),
    ('shop_points523_main_test', []),
    ('rules523_shoplimit_main_test', []),
    ('auto_native_stacks523_main_test', []),
    ('auto_sale_question_characters_main_test', []),
    ('gender_change523_main_test', []),
    ('player_notice_names_test', []),
    ('orim_return_home_main_test', []),
    ('urakan523_main_test', []),
    ('orim_entry_main_test', []),
    ('orim523_rules_main_test', []),
    ('orim523_skills_main_test', []),
    ('orim523_effects_main_test', []),
    ('urakan_camouflage_main_test', []),
    ('orim_skill_cards_main_test', []),
    ('orim_run_hud_main_test', []),
    ('orim_cut_in_main_test', []),
    ('orim_result_main_test', []),
    ('orim_achievements_main_test', []),
    ('orim_season_shop_main_test', []),
    ('restage_keeps_place_main_test', []),
    ('covering_window_touch_main_test', []),
    ('blocked_original_skills_main_test', []),
    ('death_levelup_save_main_test', []),
    ('rules523_exp523_main_test', []),
    ('floor_expiry_save_main_test', []),
    ('offline_reward523_main_test', []),
    ('card_release_message_main_test', []),
    ('shop_draw_keypad_max_main_test', []),
    ('shop_book_bag_key_main_test', []),
    ('shop_consumable_wallet_key_main_test', []),
    ('nemesis_general_craft_wallet_main_test', []),
    ('craft_result_523_key_main_test', []),
    ('save_copy_export_test', []),
    ('ai_users_test', []),
    ('pvp_only_pve_damage_test', []),
    ('hunt_event_index_test', []),
    ('map_usage_cost_test', []),
    ('content_reward_items_usable_main_test', []),
    ('map_usage_async_test', []),
    ('previous_save_check_test', []),
    ('cooked_effect_index_test', []),
    ('frame_plan_limit_test', []),
    ('ui_scope_cache_test', []),
    ('quest_payload_original_rows_test', []),
    ('inventory_instance_order_test', []),
    ('item_instance_sync_skip_test', []),
    ('potion_use_signature_main_test', []),
    ('definition_archive_resolve_once_test', []),
    ('pass_attendance_progress_main_test', []),
    ('possession_lands_per_class_test', []),
    ('save_trim_memo_test', []),
    ('trade_box_hitch_budget_test', []),
    ('preadmit_map_kinds_test', []),
    ('drop_membership_prewarm_test', []),
    ('map_entry_work_test', []),
    ('map_transition_entry_budget_test', []),
    ('enhance_results_main_test', []),
    ('flash_sonic_leap_main_test', []),
    ('elf_phoenix_overheat_main_test', []),
    ('field_population_scope_pin_test', []),
    ('trial_tower_closed_main_test', []),
    ('summit_scroll_drop_main_test', []),
    ('settings_quickpage_main_test', []),
    ('map_spawn_original_rules_test', []),
    ('dark_training_monsters_main_test', []),
    ('original_skill_catalog_runtime_test', []),
    ('map_skill_given_spell_test', []),
    ('boss_body_prewarm_test', []),
    ('boss_first_picture_test', []),
    ('boss_body_visual_test', []),
    ('chance_craft_owned_result_main_test', []),
    ('stationary_boss_combat_test', []),
    ('auto_hunt_busy_field_profile_test', []),
    ('android_critical_effect_field_main_test', []),
    ('small_obstacle_pass_test', []),
    ('small_obstacle_worker_test', []),
    ('small_obstacle_walk_main_test', []),
    ('tower_walls_main_test', []),
    ('auto_hunt_stall_watch_test', []),
    ('auto_hunt_obstacle_stall_main_test', []),
    ('original_actor_cell_origin_test', []),
    ('walk_exact_diagonal_leg_test', []),
    ('critical_effect_undrawn_notice_test', []),
    ('content_window_actions_main_test', []),
    ('critical_effect_pixels_gl_test', []),
    ('critical_screen_probe_gl_test', []),
    ('critical_screen_probe_covered_gl_test', []),
    ('crash_trail_test', []),
    ('town_npc_advance_budget_test', []),
    ('town_npc_idle_due_test', []),
    ('hud_card_state_publish_test', []),
    ('skill_costs_summon_certificate_main_test', []),
    ('item_appellation_effects_main_test', []),
    ('frame_hitch_heartbeat_cost_test', []),
    ('source_text_same_test', []),
    ('meta_default_guard_test', []),
    ('source_combat_targets_test', []),
    ('protection_owner_contract_test', []),
    ('release_build_flags_test', []),
    ('current523_native_registration_scope_test', []),
    ('player_notice_wording_main_test', []),
    ('loading_profile_route_test', []),
    ('loading_progress_test', []),
    ('loading_screen_test', []),
    ('source_loading_scope_test', []),
    ('verified_stamps_test', []),
    ('skill_source_direct_bake_test', []),
    ('native_template_intern_test', []),
    ('cash_install_template_base_test', []),
    ('loading_world_readiness_test', []),
    ('dungeon_loading_test', []),
    ('source523_prebake_job_test', []),
    ('source523_prebake_handoff_test', []),
    ('source_native_attachment_bank_test', []),
    ('source_clothes_prefix_bank_test', []),
    ('source_attachment_instance_identity_test', []),
    ('source_subslot_attachment_retry_test', []),
    ('source_sp2_cell_plan_test', []),
    ('source_attachment_attributes_test', []),
    ('source_attachment_attribute_binding_test', []),
    ('source_attachment_render_projection_test', []),
    ('source_attachment_render_projection_test', ['--cached-frames']),
    ('source_effect_attachment_anchor_test', []),
    ('source_npc_effect_anchor_test', []),
    ('source_presentation_attachment_guard_test', []),
    ('source_sp2_compositor_test', []),
    ('source_multiply_blend_test', []),
    ('character_account_store_test', []),
    ('account_selected_state_once_test', []),
    ('save_path_cost_test', []),
    ('automatic_save_schedule_test', []),
    ('play_save_window_test', []),
    ('transaction_background_save_test', []),
    ('save_sync_paths_background_test', []),
    ('ownership_revision_check_test', []),
    ('staged_ownership_proof_test', []),
    ('shop_shared_bag_main_test', []),
    ('shop_under_draw_screen_main_test', []),
    ('use_precheck_full_scan_test', []),
    ('receipt_verdict_memo_test', []),
    ('pickup_candidate_alias_test', []),
    ('full_disk_save_test', []),
    ('full_disk_settings_test', []),
    ('scripts_before_update_test', []),
    ('save_background_test', []),
    ('background_writer_identity_test', []),
    ('warehouse_busy_retry_test', []),
    ('warehouse_item_forms_main_test', []),
    ('clan_merchant_ticket_main_test', []),
    ('save_owned_snapshot_test', []),
    ('save_snapshot_budget_test', []),
    ('save_kept_rows_main_test', []),
    ('stage5_save_compatibility_test', []),
    ('account_save_reuse_main_test', []),
    ('dormant_records_slim_main_test', []),
    ('ground_drop_frame_budget_test', []),
    ('background_save_shop_sha_test', []),
    ('character_lobby_test', []),
    ('release_boot_screens_developer_text_test', []),
    ('native_touch_line_edit_test', []),
    ('lobby_pack_installer_test', []),
    ('lobby_pack_install_dialog_test', []),
    ('character_save_profile_test', []),
    ('character_lobby_source_catalog_test', []),
    ('character_lobby_source_selection_test', []),
    ('character_lobby_presentation_test', []),
    ('character_spine_mesh_player_test', []),
    ('character_spine_mesh_factory_test', []),
    ('equipment_collection_native_identity_test', []),
    ('character_account_route_main_test', []),
    ('refused_save_list_main_test', []),
    ('character_account_field_save_test', []),
    ('reference_sp2_asset_sharing_test', []),
    ('reference_sp2_load_memo_test', []),
    ('reference_sp2_shared_exclusions_test', []),
    ('reference_sp2_hot_recheck_test', []),
    ('reference_sp2_attribute_memo_test', []),
    ('reference_sp2_parsed_payload_test', []),
    ('boot_progress_log_test', []),
    ('source523_texture_cache_test', []),
    ('frame_hot_paths_test', []),
    ('frame_hitch_log_test', []),
    ('frame_hitch_draw_phases_test', []),
    ('frame_hitch_draws_test', []),
    ('window_content_counts_main_test', []),
    ('performance_report_session_test', []),
    ('performance_report_critical_exit_test', []),
    ('capped_history_compaction_test', []),
    ('save_backup_marker_roundtrip_test', []),
    ('spawn_setup_trace_test', []),
    ('boss_catalog_admission_test', []),
    ('original_ui_bake_key_test', []),
    ('sp2_parse_cache_test', []),
    ('sp2_block_copy_test', []),
    ('current523_sp2_frame_renderer_test', []),
    ('bounded_weak_lru_test', []),
    ('static_cache_compaction_test', []),
    ('unread_fields_dropped_test', []),
    ('source523_image_pack_texture_cache_test', []),
    ('current523_definition_stream_test', []),
    ('current523_native_register_bounded_test', []),
    ('original_ui_page_cache_test', []),
    ('original_ui_page_cook_test', []),
    ('original_ui_frame_cook_test', []),
    ('original_ui_pack_memory_lifecycle_test', []),
    ('original_ui_pack_particle_cache_test', []),
    ('source_bitmap_text_updates_test', []),
    ('source_quickslot_row_work_test', []),
    ('source_quickslot_view_identity_test', []),
    ('source_bitmap_glyph_reuse_test', []),
    ('original_ui_premultiply_exact_test', []),
    ('original_ui_list_row_drag_test', []),
    ('original_ui_list_drag_distance_main_test', []),
    ('source_inventory_touch_scroll_test', []),
    ('original_ui_pma_cache_test', []),
    ('original_ui_hud_field_test', []),
    ('original_ui_character_empty_slot_test', []),
    ('original_ui_change_window_test', []),
    ('change_window_unowned_cards_test', []),
    ('catalog_open_budget_test', []),
    ('original_ui_pack_version_test', []),
    ('original_ui_quick_card_window_test', []),
    ('original_ui_half_elixir_default_test', []),
    ('original_ui_symbol_window_test', []),
    ('title_result_original_main_test', []),
    ('mastery_window_original_main_test', []),
    ('island_stone_craft_main_test', []),
    ('guardian_stone_wallet_main_test', []),
    ('field_status_board_main_test', []),
    ('riposte_original_main_test', []),
    ('original_item_book_effect_market_main_test', []),
    ('original_item_book_controls_main_test', []),
    ('craft_collection_register_main_test', []),
    ('quest_item_everywhere_main_test', []),
    ('quest_reward_uses_main_test', []),
    ('angling_removed_main_test', []),
    ('angling_quests_main_test', []),
    ('symbol_option_row_order_test', []),
    ('original_ui_card_collection_search_test', []),
    ('original_ui_card_grid_virtual_test', []),
    ('original_ui_card_awaken_mark_test', []),
    ('original_ui_mastery_window_test', []),
    ('original_ui_router_touch_enabled_test', []),
    ('original_ui_help_box_test', []),
    ('original_ui_guardian_window_test', []),
    ('original_ui_fusion_result_window_test', []),
    ('original_ui_card_change_window_test', []),
    ('original_ui_card_gacha_window_test', []),
    ('card_gacha_pack_flip_test', []),
    ('original_ui_skill_card_window_test', []),
    ('skill_card_original_texts_main_test', []),
    ('skill_merge_probability_main_test', []),
    ('card_fusion_probability_main_test', []),
    ('feature_window_world_release_main_test', []),
    ('original_ui_memory_window_test', []),
    ('ui_route_nodes523_test', []),
    ('original_ui_trial_dungeon_window_test', []),
    ('original_ui_schedule_window_test', []),
    ('schedule_ground_names_main_test', []),
    ('original_ui_attendance_window_main_test', []),
    ('original_ui_bitmap_font_bom_test', []),
    ('original_ui_post_window_main_test', []),
    ('original_ui_pass_window_main_test', []),
    ('original_ui_pvp_book_window_main_test', []),
    ('pvp_ranking_test', []),
    ('pvp_ranking_main_test', []),
    ('pvp_revenge_main_test', []),
    ('pvp_messages_test', []),
    ('pvp_messages_main_test', []),
    ('exp_ranking_test', []),
    ('exp_ranking_main_test', []),
    ('original_ui_approx523_test', []),
    ('original_ui_forge_window_test', []),
    ('forge_name_scroll_reference_test', []),
    ('original_ui_text_wrap_trailing_space_test', []),
    ('original_ui_checkbox_tap_test', []),
    ('original_ui_disabled_tap_notice_test', []),
    ('original_ui_mystery_card_window_test', []),
    ('original_ui_guardian_find_window_test', []),
    ('item_book523_test', []),
    ('item_book_register_publish_main_test', []),
    ('collection_order_main_test', []),
    ('load_game_stages_main_test', []),
    ('collection_registrable_notice_test', []),
    ('collection_partial_and_owned_test', []),
    ('collection_unusable_reason_test', []),
    ('legacy_twin_collection_main_test', []),
    ('user_save_same_item_keys_main_test', []),
    ('craft_awakening_fragment_autofill_main_test', []),
    ('original_ui_buff_info_window_test', []),
    ('hud_buff_strip_original_main_test', []),
    ('enchant_multi_test', []),
    ('enchant_multi_original_screen_main_test', []),
    ('enchant_multi_round_main_test', []),
    ('double_tap_skip_main_test', []),
    ('patch523_hp_interval_test', []),
    ('patch523_npc_combat_test', []),
    ('monster_spawn_physics_sync_test', []),
    ('skill_common523_main_test', []),
    ('enchant_single_after_multi_main_test', []),
    ('patch523_extra_target_contract_test', []),
    ('patch523_card_collections_test', []),
    ('skill_use_rules_original_main_test', []),
    ('native_elemental_smith_bag_test', []),
    ('quest_scroll_enchant_original_main_test', []),
    ('source523_restoration_stack_main_test', []),
    ('native_reusable_teleport_bag_test', []),
    ('patch523_effect_runtime_test', []),
    ('enchant_window_redraw_main_test', []),
    ('alchemy_redraw_main_test', []),
    ('enhancement_roll_reuse_main_test', []),
    ('craft_enchant_open_work_main_test', []),
    ('production_open_over_frames_main_test', []),
    ('hercules_potential_main_test', []),
    ('enchant_screen_rule_main_test', []),
    ('enchant_scroll_use_main_test', []),
    ('enchant_scroll_spends_chosen_main_test', []),
    ('inventory_registry_automatic_ui_test', []),
    ('toggle_skills_original_main_test', []),
    ('accessory_enchant_stats_test', []),
    ('accessory_dedicated_scroll_source_test', []),
    ('current523_map_retirement_test', []),
    ('normal_card_draw_budget_test', []),
    ('fallback_inventory_reopen_test', []),
    ('source_inventory_default_owner_test', []),
    ('current523_dream_background_render_test', []),
    ('current523_npc_enum_position_test', []),
    ('current523_npc_first_life_proof_test', []),
    ('field_minimap_overlay_title_test', []),
    ('current523_direct_floor_test', []),
    ('source_ui_owned_scope_test', []),
    ('source_window_suffix_index_test', []),
    ('original_ui_card_effect_extent_test', []),
    ('quest_einasad_main_test', []),
    ('retired_enhancement_items_main_test', []),
    ('item_label_retirement523_test', []),
    ('retired_item_consumers523_test', []),
    ('item_period_consolidation523_test', []),
    ('audited_item_disposition_main_test', []),
    ('audited_held_item_uses_main_test', []),
    ('selected_solvent523_main_test', []),
    ('native_secondary_summon_scroll_main_test', []),
    ('native_primary_card_scroll_main_test', []),
    ('audited_remaining_items_main_test', []),
    ('weapon_enchant_scroll523_main_test', []),
    ('counter_magic_scroll523_main_test', []),
    ('effect_rows523_main_test', []),
    ('use_refusal_text_main_test', []),
    ('eva_auto_potion523_main_test', []),
    ('catalog_quickslot_item_main_test', []),
    ('skill_material_native_grant_main_test', []),
    ('verified_worker_envelope_test', []),
    ('held_reward_catalog_prefix_test', []),
    ('town_idle_clock_test', []),
    ('dungeon_checkpoint_projection_test', []),
    ('dungeon_durable_cpu_test', []),
    ('dungeon_item_check_reads_no_tables_test', []),
    ('dungeon_durable_cpu_main_test', []),
    ('source523_exact_item_icon_diagnostic_test', []),
    ('enchant_direct_result_test', []),
    ('enchant_blessing_stays_open_test', []),
    ('craft_blessed_scroll_input_main_test', []),
    ('set_effect_tooltip_main_test', []),
    ('item_detail_rows_main_test', []),
    ('item_drop_info_main_test', []),
    ('enchant_bag_order_main_test', []),
    ('growth96_achievements_test', []),
    ('definitions_zip_sha_test', []),
    ('original_ui_skill_window_tabs_test', []),
    ('skill_window_slots_main_test', []),
    ('original_ui_basic_connections_test', []),
    ('craft_index_warm_test', []),
    ('original_ui_world_map_entry_test', []),
    ('craft_tabs523_test', []),
    ('craft_original_categories523_main_test', []),
    ('card_collection_incremental_test', []),
    ('original_ui_option_window_test', []),
    ('original_ui_option_rows_test', []),
    ('ui_overlaid_text_main_test', []),
    ('original_ui_death_alarm_test', []),
    ('original_ui_minimap_change_card_test', []),
    ('original_ui_oman_tower_window_test', []),
    ('original_ui_reward_select_window_test', []),
    ('original_ui_currency_window_test', []),
    ('original_ui_level_up_test', []),
    ('original_ui_gacha_entry_test', []),
    ('original_ui_chrome_input_block_test', []),
    ('original_ui_feature_windows_test', []),
    ('original_ui_doll_explore_test', []),
    ('doll_explore_routes_main_test', []),
    ('original_ui_change_dispatch_complete_main_test', []),
    ('original_ui_skills_books_complete_main_test', []),
    ('boot_original_row_span_test', []),
    ('original_ui_named_tree_duplicates_test', []),
    ('original_ui_stage_scene_reads_test', []),
    ('original_ui_boss_overhead_test', []),
    ('original_ui_refine_window_test', []),
    ('original_ui_refine_outcome_main_test', []),
    ('order_equipment_main_test', []),
    ('original_ui_clan_window_test', []),
    ('original_ui_storage_window_test', []),
    ('original_ui_store_window_test', []),
    ('store_bag_line_reuse_main_test', []),
    ('store_window_lazy_rows_main_test', []),
    ('store_sell523_test', []),
    ('hero_buyback523_test', []),
    ('quest_gear_adena_only523_main_test', []),
    ('item_sell_touch_main_test', []),
    ('original_ui_shop_full_list_test', []),
    ('shop_purchase523_test', []),
    ('shop_draw_bonus_one_reveal_test', []),
    ('original_ui_box_probability_window_test', []),
    ('original_ui_trade_window_test', []),
    ('feature_menu_touch523_test', []),
    ('original_commerce_subui_main_test', []),
    ('korean_amount_format_test', []),
    ('hud_wallet_long_amount_main_test', []),
    ('enchant_vaporize_powder_test', []),
    ('trade523_blessed_scrolls_test', []),
    ('trade523_memory_release_main_test', []),
    ('trade_pages_in_place_main_test', []),
    ('original_ui_dungeon_window_test', []),
    ('escaros_original_card_main_test', []),
    ('original_ui_dungeon_extras_window_test', []),
    ('dungeon_special_entry523_test', []),
    ('dungeon_tick_save_scope_test', []),
    ('original_ui_stat_detail_window_test', []),
    ('original_ui_teleport_window_test', []),
    ('original_ui_map_area_tab_test', []),
    ('original_ui_production_window_test', []),
    ('production_refresh_reuse_test', []),
    ('production_in_place_main_test', []),
    ('open_windows_follow_bag_main_test', []),
    ('craft_substitute_autoselect_test', []),
    ('craft_awakening_substitute_pack_test', []),
    ('craft_substitute_touch_main_test', []),
    ('extra_summon_slot_options_main_test', []),
    ('bag_skill_book_stack_main_test', []),
    ('quickslot_long_press_main_test', []),
    ('dungeon_collection_partial_main_test', []),
    ('awakening_collection523_main_test', []),
    ('rare_card_skill_awakening_entry_main_test', []),
    ('shop_all_items523_test', []),
    ('shop_original_rules523_main_test', []),
    ('growth_package_once_per_character_main_test', []),
    ('source523_cash_market_main_test', []),
    ('shop_currency_icon_main_test', []),
    ('cash_box_removed_items_main_test', []),
    ('diamond_accessory_box_scroll_main_test', []),
    ('original_ui_craft_result_window_test', []),
    ('craft_result_stamp_position_main_test', []),
    ('craft_progress_presentation_main_test', []),
    ('craft_result_window_layer_main_test', []),
    ('craft_result_info_counts_main_test', []),
    ('ui_blend_root_destination_alpha_main_test', []),
    ('quantity_review_original_main_test', []),
    ('original_ui_menu_tiles_test', []),
    ('original_ui_enchant_window_test', []),
    ('original_ui_skill_window_test', []),
    ('skill_navigation_focus_main_test', []),
    ('original_ui_inventory_snapshot_test', []),
    ('original_ui_menu_retirement_test', []),
    ('full_menu_five_columns_test', []),
    ('menu_original_routes_main_test', []),
    ('source_full_menu_shell_main_test', []),
    ('promo_code_menu_main_test', []),
    ('source_option_awakening_main_test', []),
    ('source_card_fusion_review_main_test', []),
    ('patch523_equipment_invokes_main_test', []),
    ('field_ui52_main_test', []),
    ('placed_npc_services_transaction_test', []),
    ('patch523_spawn_main_test', []),
    ('missing12_runtime_test', []),
    ('option_awakening_all_cards_test', []),
    ('native_advanced_powder_stock_main_test', []),
    ('native_advanced_powder_cold_bag_test', []),
    ('original_ui_sprite_copy_letterbox_test', []),
    ('original_ui_android_blend_test', []),
    ('source_ui_copy_policy_test', []),
    ('phone_drawing_switch_test', []),
    ('source_particle_one_item_test', []),
    ('source_ui_draw_refresh_test', []),
    ('source523_buff_evidence_mode_test', []),
    ('original_ui_quest_preparation_test', []),
    ('original_ui_node_scope_test', []),
    ('source_scope_track_copies_test', []),
    ('source_bitmap_font_lookup_test', []),
    ('quest_text_window_test', []),
    ('menu_page_reuse_test', []),
    ('quest_category_entries_test', []),
    ('quest_excluded_reward_main_test', []),
    ('quest_source523_main_test', []),
    ('quest_category_record_reads_test', []),
    ('player_skills523_policy_test', []),
    ('core_runtime_save_test', []),
    ('current523_aden_pack_test', []),
    ('current523_aden_review_unit_test', []),
    ('current523_aden_preferences_test', []),
    ('current523_aden_install_test', []),
    ('current523_aden_play_options_test', []),
    ('current523_aden_play_renderer_test', []),
    ('current523_static_frame_cache_test', []),
    ('current523_tile_gpu_test', []),
    ('current523_aden_play_controller_test', []),
    ('current523_long_teleport_test', []),
    ('current523_start_village_test', []),
    ('current523_move_speed_map_travel_test', []),
    ('current523_walk_jitter_test', []),
    ('obstacle_detour_test', []),
    ('s32_edge_walk_test', []),
    ('move_stop_log_test', []),
    ('heading_8dir_walk_run_test', []),
    ('walk_root_motion_test', []),
    ('transform_walk_root_motion_test', []),
    ('transform_forbidden_weapon_barehand_test', []),
    ('walk_run_playback_test', []),
    ('current523_prior_renderer_release_test', []),
    ('current523_aden_source_field_test', []),
    ('current523_aden_source_portals_test', []),
    ('current523_source_pack_test', []),
    ('current523_source_bank_shared_tables_test', []),
    ('current523_source_field_test', []),
    ('current523_shared_collision_chunks_test', []),
    ('current523_route_cell_memo_test', []),
    ('current523_auto_disconnected_target_test', []),
    ('current523_verified_route_verdict_test', []),
    ('current523_source_travel_test', []),
    ('save_identical_payload_test', []),
    ('deferred_save_gate_test', ['--gate-only']),
    ('legacy_item_migration523_test', []),
    ('kept_diamond_conversion_main_test', []),
    ('kept_diamond_conversion_accounts_main_test', []),
    ('counted_waters_main_test', []),
    ('counted_waters_accounts_main_test', []),
    ('bound_waters_store_main_test', []),
    ('shop_items_store_main_test', []),
    ('legacy_scroll_event_row_retarget_test', []),
    ('ai_user_freed_actor_test', []),
    ('aden_village_safe_zone_main_test', []),
    ('hunt_adena523_main_test', []),
    ('hunt_balance_main_test', []),
    ('hunt_diamond_main_test', []),
    ('no_twilight_only_grants_main_test', []),
    ('new_game_legacy_marker_main_test', []),
    ('old_map_save_relocation523_test', []),
    ('original_shop_price_rules_test', []),
    ('retired_rules_file_main_test', []),
    ('retired_drop_store_main_test', []),
    ('unlinked_bless_stack_enchant_window_test', []),
    ('damage_reduction_ignore_test', []),
    ('fear_reduction_ignore_test', []),
    ('original_card_sections_main_test', []),
    ('old_map_save_refusal_main_test', []),
    ('original_skill_damage523_test', []),
    ('npc_teleport_original_only_main_test', []),
    ('dash_adjacent_refusal_main_test', []),
    ('original_ui_required_gate_test', []),
    ('current523_field_monster_filter_test', []),
    ('current523_kill_experience_test', []),
    ('lineagem_pack_resolution_test', []),
    ('lineagem_pack_settings_main_test', ['--settings-test-snapshot523', '--lineagem-original-preview=user://settings-test-523.json']),
    ('presentation_settings_test', []),
    ('settings_lazy_sections_test', []),
    ('original_character_lobby_test', []),
    ('lobby_class_boxes_over_body_test', []),
    ('original_lobby_scope_test', []),
    ('lobby_character_pictures_main_test', []),
    ('lobby_character_body_original_test', []),
    ('original_lobby_texts_main_test', []),
    ('release_dev_tools_gate_main_test', []),
    ('repeat_attack_procs_main_test', []),
    ('release_screen_scrub_test', []),
    ('settings_memo_cache_test', []),
    ('symbol_source523_test', []),
    ('symbol_source523_main_ui_test', []),
    ('symbol_guardian_ui_budget_test', []),
    ('symbol_absolute_followup_test', []),
    ('symbol_travel_test', []),
    ('symbol_offline_combat_test', []),
    ('percent_reduction_ignore_sources_test', []),
    ('combat_skill_reduction_rules_test', []),
    ('ignore_semantics_test', []),
    ('original_class_crit_cap523_test', []),
    ('symbol_history_test', []),
    ('halphas_star_enchant_test', []),
    ('halphas_star_enchant_transaction_test', []),
    ('halphas_stage_values_test', []),
    ('mastery523_main_test', []),
    ('patch523_world_links_test', ['--patch523-game-field']),
    ('runtime_single_read_integrity_test', []),
    ('source523_verified_source_bytes_test', ['--source523-npc-pack=user://single_read_npc_missing.json']),
    ('patch523_spawn_policy_test', []),
    ('rules523_monster_main_test', []),
    ('dragon_valley_spawn_budget_test', []),
    ('auto_selection_order_test', []),
    ('deselect_out_of_view_main_test', []),
    ('auto_target_refresh_test', []),
    ('current523_auto_pursuit_reuse_test', []),
    ('patch523_monster_drops_test', []),
    ('drop_hotpath_test', []),
    ('rare_material_drop_rate_test', []),
    ('expedition523_catalog_test', []),
    ('expedition523_estimate_model_test', []),
    ('expedition523_cold_selection_test', []),
    ('monsterbook523_cold_selection_test', []),
    ('monsterbook523_paused_test', []),
    ('patch523_rules_cold_bake_test', []),
    ('craft_index_template_prefetch_test', []),
    ('craft523_server_sets_test', []),
    ('craft523_user_decisions_test', []),
    ('craft523_gacha_test', []),
    ('native_symbol_reward_bag_test', []),
    ('grant_path_item_use_matrix_test', []),
    ('item_use523_ui_grant_matrix_test', []),
    ('tutorial523_removal_test', []),
    ('craft523_approx_rest_test', []),
    ('craft523_leftovers_test', []),
    ('test_item_allowlist523_test', []),
    ('quest_payload523_pin_test', []),
    ('quest_repeat_reset523_test', []),
    ('quest_window_chapters523_main_test', []),
    ('screen_capture_opaque_test', []),
    ('cards_static_records_test', []),
    ('current523_bake_producer_key_test', []),
    ('native_item_templates_narrow_key_test', []),
    ('expedition523_main_ui_test', []),
    ('patch523_equipment_test', []),
    ('skill_craft_loot_exact_reads_test', []),
    ('patch523_equipment_main_test', []),
    ('equipment523_smith_smelt_test', []),
    ('equipment523_set_invoke_test', []),
    ('equipment523_alchemy_test', []),
    ('equipment523_service_test', []),
    ('native_smelt_inventory_main_test', []),
    ('area_proc_frames_main_test', []),
    ('equipment523_combat_test', []),
    ('equipment523_element_loss_test', []),
    ('equipment523_effect_store_test', []),
    ('equipment523_invoke_debuff_test', []),
    ('equipment523_set_effects_test', []),
    ('equipment523_set_lifecycle_test', []),
    ('equipment523_runtime_bridges_test', []),
    ('equipment523_spell_visuals_test', []),
    ('equipment523_native_catalog_test', []),
    ('items523_equipment_status_resistance_test', []),
    ('items523_equipment_carry_invoke_test', []),
    ('equipment_runtime_bonus523_test', []),
    ('itembonus523_defense_types_main_test', []),
    ('source_optimization_zip_rehash_test', []),
    ('item_possession_carry523_test', []),
    ('totem523_removal_test', []),
    ('items523_removal_test', []),
    ('market_dated_removal523_test', []),
    ('market_box_contents_open_main_test', []),
    ('rules523_boxes_main_test', []),
    ('tj_coupon_items523_test', []),
    ('defence_spell523_test', []),
    ('enchant_attack_spell523_test', []),
    ('enchant_aura523_test', []),
    ('debuff_time_decrease523_test', []),
    ('original_combat_misc523_test', []),
    ('items523_equipment_enchant_spell_test', []),
    ('items523_grade_presentation_test', []),
    ('ground523_original_sprites_test', []),
    ('inventory_drag_drop523_test', []),
    ('hud_pickup_nearby_test', []),
    ('auto_pickup_overweight_main_test', []),
    ('full_bag_held_stack_main_test', []),
    ('loot_settings_main_test', []),
    ('auto_hunt_settings_main_test', []),
    ('target_settings_main_test', []),
    ('output_settings_main_test', []),
    ('auto_search_range_main_test', []),
    ('auto_target_behind_wall_main_test', []),
    ('auto_far_ground_test', []),
    ('pickup_range_original_items_main_test', []),
    ('ground_pickup_shortlist_test', []),
    ('ground_loot_spatial_index_test', []),
    ('inventory_floor_drop_kinds523_test', []),
    ('items523_ammo_projectile_sprite_test', []),
    ('source_spell_ammo_main_test', []),
    ('source_land_bounds523_test', []),
    ('quickslot_picker_reach_main_test', []),
    ('quickslot_unowned_search_main_test', []),
    ('missed_effect_links_main_test', []),
    ('missing_original_skills_touch_main_test', []),
    ('quickslot_empty_tap_register_main_test', []),
    ('quickslot_item_auto523_main_test', []),
    ('item_icon_scene_failure_test', []),
    ('catalog_item_icon_cells_test', []),
    ('items523_equipment_typed_effects_test', []),
    ('equipment523_alchemy_pending_migration_test', []),
    ('source_spawn_admission_cache_test', []),
    ('quickslot_register523_main_test', []),
    ('ui_pointer_transfer_test', []),
    ('eight_interactions_test', []),
    ('bag_stays_open_with_windows_main_test', []),
    ('reward_select_outside_close_main_test', []),
    ('source_skill_scroll_drag_main_test', []),
    ('skill_drag_register_hitch_main_test', []),
    ('quickslot_slight_pull_test', []),
    ('revive_without_pack_main_test', []),
    ('quickslot_bag_parity523_main_test', []),
    ('quickslot_every_bag_item_test', []),
    ('quickslot_all_items_audit_main_test', []),
    ('character_account_main_test', []),
    ('quickslot_ui_paths523_main_test', []),
    ('quickslot_engraved_box523_main_test', []),
    ('quickslot_engraved_box_auto523_main_test', []),
    ('source523_pack_test', []),
    ('cooked_feedback_start_test', []),
    ('game_pack_install_test', []),
    ('current523_item_use_numeric_test', []),
    ('current523_draw_ticket_test', []),
    ('native_bag_ticket_target_main_test', []),
    ('source523_ticket_pool_preflight_test', []),
    ('source523_ticket_hud_publish_test', []),
    ('current523_item_lifetime_test', []),
    ('current523_card_item_test', []),
    ('current523_bless_rate_test', []),
    ('bless_refine523_test', []),
    ('dissolve_amount_bounds_test', []),
    ('stackable_spell523_test', []),
    ('honing523_test', []),
    ('card_deck_bonus523_test', []),
    ('card_class_variant523_test', []),
    ('cards523_reroll_skillcard_test', []),
    ('skill_card_extra_pools_main_test', []),
    ('skill_card_deck_main_test', []),
    ('skill_draw_pack_stock_main_test', []),
    ('item_use523_card_scrolls_test', []),
    ('quest_reward_cards523_test', []),
    ('clan_merchant_purchase_main_test', []),
    ('skill_merchant_host_books_main_test', []),
    ('skill_detail_original_route_test', []),
    ('skill_detail_original_main_test', []),
    ('guardian_skill_special_tab_main_test', []),
    ('summon_command_window_main_test', []),
    ('clan_merchant_goods_main_test', []),
    ('einasad523_test', []),
    ('items523_einasad_experience_test', []),
    ('items523_selection_boxes_test', []),
    ('heart_seeker_original_flight_main_test', []),
    ('skill_reference_effect_source_first_test', []),
    ('linked_effect_rows523_main_test', []),
    ('multi_hit_skills523_main_test', []),
    ('triple_arrow_device523_main_test', []),
    ('spell_flight_ground_track_test', []),
    ('triple_arrow_saved_device523_main_test', []),
    ('items523_bless_points_test', []),
    ('items523_storage_items_test', []),
    ('save_journal_trim_test', []),
    ('item_stacking523_test', []),
    ('stack_catalog_source_merge_test', []),
    ('native_stack_compact_test', []),
    ('native_stack_forget_proofs_test', []),
    ('native_stack_save_validation_budget_test', []),
    ('monsterbook523_effect_scan_test', []),
    ('native_bonus_stat_eye_main_test', []),
    ('elemental_weapon_auto_hunt_main_test', []),
    ('native_bonus_stat_cap_main_test', []),
    ('rules523_growth_main_test', []),
    ('quickslot_priority_switch_main_test', []),
    ('native_rune_slot_main_test', []),
    ('character_card_page_main_test', []),
    ('native_exact_experience_main_test', []),
    ('item_use523_stored_experience_test', []),
    ('native_firework_main_test', []),
    ('native_growth_catalyst_main_test', []),
    ('native_manual_scrolls_main_test', []),
    ('native_unique_growth_scroll_main_test', []),
    ('native_fusion_points_main_test', []),
    ('rules523_fusion_main_test', []),
    ('rules523_mystery_main_test', []),
    ('native_inventory_slot_names_main_test', []),
    ('native_timed_buff_publish_main_test', []),
    ('native_exact_card_choice_main_test', []),
    ('native_complex_card_boxes_main_test', []),
    ('selectable_reward_single_name_main_test', []),
    ('box_open_name_main_test', []),
    ('bag_box_quantity_main_test', []),
    ('shop_bag_openings_main_test', []),
    ('native_witch_mana_potions_main_test', []),
    ('native_auto_hp_potion_main_test', []),
    ('native_antidote_owner_main_test', []),
    ('native_trial_coin_main_test', []),
    ('native_timed_selection_boxes_main_test', []),
    ('native_growth_adena_potions_main_test', []),
    ('native_event_box_rewards_main_test', []),
    ('quest_only_retirement_main_test', []),
    ('buff_received_reduction_main_test', []),
    ('source_item_visible_action_main_test', []),
    ('save_provenance_trim_test', []),
    ('save_record_template_trim_test', []),
    ('map_time_lock523_test', []),
    ('map_time_recharge523_test', []),
    ('items523_location_teleport_test', []),
    ('item_scroll_arrival_waive523_test', []),
    ('travel_item_publish_main_test', []),
    ('left_land_release_main_test', []),
    ('items523_item_life_test', []),
    ('items523_invoke_replacement_test', []),
    ('items523_equipment_buff_test', []),
    ('items523_luckybag_approx_test', []),
    ('items523_luckybag_approx2_test', []),
    ('auto_hunt_return_main_test', []),
    ('exit_task_drain_test', []),
    ('unconfirmed523_item_contracts_bake_test', []),
    ('drop_idle_prewarm_main_test', []),
    ('einasad_untradable_drop_main_test', []),
    ('ground_neglect_lifetime_main_test', []),
    ('coin3252_drop_main_test', []),
    ('reload_drop_map_id_main_test', []),
    ('ground_drop_after_restart_main_test', []),
    ('ground_drop_new_process_main_test', []),
    ('gacha_craft_graph_cache_test', []),
    ('item_reference_parts_test', []),
    ('buff_forbidden_area_removed_main_test', []),
    ('trial_tower_area_switch_main_test', []),
    ('level_up_presentation_reuse_main_test', []),
    ('hud_publish_domains_test', []),
    ('hud_publish_stats_cost_test', []),
    ('hud_stat_memo_equivalence_test', []),
    ('current523_host_world_test', []),
    ('current523_main_ui_test', []),
    ('original_ui_blessing_tooltip_test', []),
    ('updater_test', []),
    ('current523_server_profile_test', []),
    ('current523_bank_objects_test', []),
    ('current523_bank_object_timing_test', []),
    ('current523_bank_object_layers_test', []),
    ('current523_bank_object_refresh_test', []),
    ('current523_bank_object_load_budget_test', []),
    ('current523_bank_object_inputs_off_main_test', []),
    ('current523_bank_object_cull_test', []),
    ('current523_bank_object_static_attributes_test', []),
    ('current523_map_frame_spread_test', []),
    ('current523_map_foreground_test', []),
    ('current523_map_motion_test', []),
    ('current523_map_streaming_work_test', []),
    ('current523_tile_metadata_test', []),
    ('current523_map_upload_budget_test', []),
    ('population_activity_context_test', []),
    ('monster_path_budget_test', []),
    ('current523_bank_animation_visits_test', []),
    ('source_inventory_selection_ack_test', []),
    ('source_inventory_tap_action_test', []),
    ('source_inventory_controls_main_test', []),
    ('source523_card_collection_completion_main_test', []),
    ('tower_clear_recovery_main_test', []),
    ('release_playtest_grants_removed_main_test', []),
    ('source_bag_detail_entry_main_test', []),
    ('original_bag_linked_actions_main_test', []),
    ('source_item_action_routes_main_test', []),
    ('source_inventory_header_refresh_test', []),
    ('source_inventory_chrome_stage_budget_test', []),
    ('source_inventory_virtual_rows_test', []),
    ('source_inventory_reopen_test', []),
    ('inventory_reopen_relayout_main_test', []),
    ('card_bag_open_work_main_test', []),
    ('source_inventory_class_fit_test', []),
    ('source_text_costs_test', []),
    ('source_material_display_updates_test', []),
    ('source_ui_timeline_selection_test', []),
    ('source_death_popup_main_test', []),
    ('death_stat_native_items_main_test', []),
    ('event_pictures523_main_test', []),
    ('source_ui_display_sync_test', []),
    ('source_monsterbook_grade_monsters_main_test', []),
    ('source_ui_process_lifecycle_test', []),
    ('current523_ti2_display_alpha_test', []),
    ('current523_ti2_display_diag_test', []),
    ('current523_ti2_inspector_test', []),
    ('current523_buff_effect_test', []),
    ('status_pictures523_main_test', []),
    ('item_use523_buffs_test', []),
    ('item_use523_infinite_buffs_test', []),
    ('item_icon_identity_test', []),
    ('held_item_own_icon_test', []),
    ('acceleration523_potion_test', []),
    ('full_menu_touch_test', []),
    ('retired_menu_sections_test', []),
    ('release_screen_text_test', []),
    ('release_screens_developer_text_main_test', []),
    ('original_ui_reward_item_info_test', []),
    ('dialog_touch_test', []),
    ('change_grade_sort_order_test', []),
    ('ground_item_sharp_test', []),
    ('current523_mastery_points_test', []),
    ('item_use523_scrolls_test', []),
    ('item_use523_legacy_skill_books_test', []),
    ('current523_installed_spawn_definitions_test', []),
    ('boot_index_once_test', []),
    ('hud_potion_select_test', []),
    ('awakening_result_ui_pack_test', []),
    ('enchant_awakening_tap_reveal_test', []),
    ('hud_charinfo_route_test', []),
    ('alignment_hud_main_test', []),
    ('alignment_buffs_main_test', []),
    ('stat_points_original_route_test', []),
    ('character_stat_page_complete_test', []),
    ('character_nickname_tab_test', []),
    ('combat_log_original_list_main_test', []),
    ('ui_navigation_preservation_test', []),
    ('back_key_main_test', []),
    ('original_ui_probe_character_inventory_test', []),
    ('character_equipped_tap_detail_main_test', []),
    ('character_equipment_refresh_main_test', []),
    ('bless_glint_screens_main_test', []),
    ('player_body_redraw_main_test', []),
    ('shop_card_detail_main_test', []),
    ('shop_tab_switch_main_test', []),
    ('shop_listing_kept_main_test', []),
    ('shop_holy_water_main_test', []),
    ('source_item_bless_fx_test', []),
    ('inventory_multi_dissolve_test', []),
    ('equipment_sets_test', []),
    ('elixir_production_tab_test', []),
    ('stat_detail_bookmark_test', []),
    ('source523_cash_box_open_test', []),
    ('item_use523_boxes_test', []),
    ('item_use523_box_remainders_test', []),
    ('item_use523_plain_balance_owners_test', []),
    ('item_use523_hp_class_interval_test', []),
    ('source523_image_pack_bake_test', []),
    ('skill_awakening_book_picture_main_test', []),
    ('skill_awakening_book_list_test', []),
    ('skill_awakening_book_list_main_test', []),
    ('card_awakening_hunt_exp_main_test', []),
    ('enchant_rank_options_main_test', []),
    ('item_identity_phone_parity_test', []),
    ('change_detail_card_front_test', []),
    ('original_item_tooltip_test', []),
    ('original_bag_item_detail_test', []),
    ('card_name_grade_colors_test', []),
    ('name_card_refont_test', []),
    ('bag_detail_buttons_phone_test', []),
    ('source_gender_selection_test', []),
    ('current523_sp2_bounds_rule_test', []),
    ('zip_table_rows_test', []),
    ('source523_prebake_test', []),
    ('domination_stone_test', []),
    ('domination_merge_probability_test', []),
    ('vfx_draw_transform_test', []),
    ('combat_vfx_test', []),
    ('flight_lifecycle_test', []),
    ('original_ui_domination_inventory_test', []),
    ('domination_dismantle_main_test', []),
    ('original_ui_orim_skill_test', []),
    ('routine523_test', []),
    ('routine523_approx_test', []),
    ('routine_claim_all_partial_main_test', []),
    ('acquisition_emblem523_test', []),
    ('original_ui_death_window_test', []),
    ('clan523_test', []),
    ('clan523_approx_test', []),
    ('clan523_society_test', []),
    ('clan_original_touch_main_test', []),
    ('spell_move523_test', []),
    ('polymorph_weapon_limit523_test', []),
    ('spell_move_polymorph523_main_test', []),
    ('skill523_source_hold_test', []),
    ('reference_skills523_main_test', []),
    ('clan_merchant_aura_main_test', []),
    ('exchange_spirit_crystal_learn_main_test', []),
    ('spirit_school_change_main_test', []),
    ('magic_master_choice_main_test', []),
    ('warrior_awakening_choice_main_test', []),
    ('spell_group_conversion_main_test', []),
    ('archived_exact_rows523_main_test', []),
    ('skill523_engine_test', []),
    ('skill523_approx_test', []),
    ('card_requirement523_test', []),
    ('skill523_receivers_test', []),
    ('combat_cost_registration_test', []),
    ('spell_group_bound_memo_test', []),
    ('skill_source_cooldown523_test', []),
    ('skill_success_explosion_test', []),
    ('effects_cooked_only_on_phone_test', []),
    ('frame_scan_reductions_test', []),
    ('skill_draw_level_map_test', []),
    ('incremental_checks_test', []),
    ('locked_bag_records_test', []),
    ('staged_bag_share_main_test', []),
    ('bag_change_publish_main_test', []),
    ('bag_tap_repaint_main_test', []),
    ('bag_digest_test', []),
    ('combination_name_count_test', []),
    ('combination_archive_sha_test', []),
    ('combination_owned_items_main_test', []),
    ('save_json_test', []),
    ('save_worker_shared_record_test', []),
    ('static_index_bake_test', []),
    ('ui_hidden_loop_pause_test', []),
    ('skills_own_class_scan_test', []),
    ('class_scan_memos_test', []),
    ('verified_file_memo_test', []),
    ('memory_pressure_budgets_test', []),
    ('memory_map_report_test', []),
    ('kept_table_sharing_test', []),
    ('script_parse_memory_test', []),
    ('population_park_far_slots_test', []),
    ('map_area_visible_rows_test', []),
    ('gacha_restage_dealt_test', []),
    ('cooked_boss_look_ahead_test', []),
    ('shop_server_set_memo_test', []),
    ('packed_rare_tables_test', []),
    ('card_draw_stacked_taps_test', []),
    ('source_common_chrome_tint_test', []),
    ('skill_material_engraved_main_test', []),
    ('skill_material_bag_share_main_test', []),
    ('skill_area_target_scan_test', []),
    ('skill_area_combat_main_test', []),
    ('skill_impact_work_test', []),
    ('hud_publish_worn_scope_main_test', []),
    ('second_tick_worn_main_test', []),
    ('self_heal_publish_main_test', []),
    ('aimed_cast_publish_main_test', []),
    ('player_hit_worn_hold_main_test', []),
    ('impact_stat_keep_main_test', []),
    ('kill_publish_next_frame_main_test', []),
    ('worn_sums_main_test', []),
    ('rules523_slots_main_test', []),
    ('freed_effect_lists_main_test', []),
    ('monster_quiet_frame_main_test', []),
    ('hit_skill_walks_main_test', []),
    ('combat_skill_pass_main_test', []),
    ('boss_mark_reuse_main_test', []),
    ('frame_hitch_boss_save_marks_main_test', []),
    ('combat_first_hit_after_change_main_test', []),
    ('source523_combat_feedback_main_test', []),
    ('boss_spawn_admission_reuse_main_test', []),
    ('boss_life_reload_main_test', []),
    ('bag_substitute_index_test', []),
    ('normal_hit_roll_scope_test', []),
    ('compiled_record_cache_main_test', []),
    ('skill_usage_sweep_main_test', []),
    ('skill_effect_cooldown_sweep_main_test', []),
    ('skill_target_effect_sweep_main_test', []),
    ('cast_publish_main_test', []),
    ('arrow_shot_publish_main_test', []),
    ('item_use_publish_main_test', []),
    ('skill_effect_handler_coverage_test', []),
    ('skill_window_player_view_test', []),
    ('world_leave_memory_main_test', []),
    ('world_tables_packed_test', []),
    ('original_reads_kept_main_test', []),
    ('requantified_proof_main_test', []),
    ('worn_change_marks_test', []),
    ('card_sums_kept_main_test', []),
    ('items523_equip_spell_test', []),
    ('orim523_test', []),
    ('dungeon_extras523_test', []),
    ('orim523_hero_visual_test', []),
    ('orim523_bodies_test', []),
    ('source_only_host_fx_test', []),
    ('monster_hit_critical_vfx_main_test', []),
    ('minigame523_scope_test', []),
    ('reference_sp2_prepared_bank_test', []),
    ('drop_effect_shared_bank_test', []),
    ('reference_sp2_role_split_test', []),
    ('reference_sp2_member_split_test', []),
    ('sp2_background_load_test', []),
    ('effect_manifest_rejected_prewarm_test', []),
    ('sp2_background_reentry_test', []),
    ('content523_test', []),
    ('content523_approx_test', []),
    ('escaros_teleporter_merge_main_test', []),
    ('escaros_artifact_move_main_test', []),
    ('elf_reward_rows_main_test', []),
    ('elf_entry_cards_main_test', []),
    ('elf_defense_page_main_test', []),
    ('field_activities_hidden_rows_main_test', []),
    ('escaros_landmark_popup_main_test', []),
    ('kept_diamond_rewards_main_test', []),
    ('reference_sp2_node_layout_test', []),
    ('source_effect_validation_once_test', []),
    ('reference_sp2_native_build_test', []),
    ('inventory_maintenance_no_route_test', []),
    ('schedule_return_test', []),
    ('rules523_auto_main_test', []),
    ('schedule_time_limit_test', []),
    ('schedule_option_tab_test', []),
    ('schedule_option_tab_main_test', []),
    # Losses a player would notice: saves, enchanting, fusion, combat and shops
    # (tests/ survey 2026-12-22: they passed but ran in no CI).
    ('general_save_reservation_test', []),
    ('original_skill_warehouse_migration_test', []),
    ('original_skill_restore_guard_test', []),
    ('card_selection_save_test', []),
    ('warehouse_persistence_test', []),
    ('death523_clock_floor_test', []),
    ('protection523_clock_floor_test', []),
    ('boot_guard_test', []),
    ('patch523_enhancement_guard_test', []),
    ('card_draw_fusion_test', []),
    ('combat_resolution_equivalence_test', []),
    ('weapon_size_damage_test', []),
    ('weapon_rules_smoke_test', []),
    ('equipment_collection_stats_test', []),
    ('item_buff_tick_publish_test', []),
    ('source523_shop_catalog_test', []),
    ('source523_cash_market_test', []),
    # Whole check needs the original pack: skipped (counted, never passed) without it.
    ('card_draw_world_atomicity_test', []),
    ('warehouse_native_stack_fold_main_test', []),
    ('warehouse_own_stock_main_test', []),
    ('source523_seal_scroll_bag_test', []),
    ('chaos_trade_main_test', []),
    ('crafted_item_uses_main_test', []),
    ('mastery523_native_payment_main_test', []),
    ('patch523_final_blow_main_test', []),
    ('patch523_local_typed_hits_main_test', []),
    ('system_loot_box_main_test', []),
    ('expedition523_reward_inventory_test', []),
    ('ui_consume_transfer_main_test', []),
    ('clear_drops_ground_map_main_test', []),
]
# transformation_movement_scope.gd consumes only flags, grades and actor IDs
# from these versioned policy records. Their citations/staging ledgers are
# authoring evidence, not ResourceLoader inputs. Copy the policies unchanged.
DATA_ONLY_POLICIES = {
    'data/pr122_transform_motion_scope.json':'pr122-transform-motion-scope-v1',
    'data/pr122_monster_production_scope.json':'pr122-monster-motion-scope-v1',
}
ACTOR_PREFIXES = ('assets/actors/eight_direction/', 'assets/monsters/reviewed_source/',
                  'assets/local_source_transforms/')

def current_actor_scope(read, exists):
    """Import every current-map actor, not every inactive historical appearance.

    Catalog bytes stay unchanged. The complete graph still checks resource
    references; only engine import of inactive actor art is deferred to the
    retained manual animation audits. Never substitute fallback images.
    """
    policy_path = 'data/maps/source_map_runtime.json'
    if not exists(policy_path):
        return None  # small standalone staging fixtures / pre-source-map trees
    policy = json.loads(read(policy_path))
    current_map = policy['maps']['aden_world']
    snapshot = current_map['gameplay_snapshot'].removeprefix('res://')
    if '..' in PurePosixPath(snapshot).parts or not snapshot.startswith('data/'):
        raise ValueError('unsafe current gameplay snapshot')
    gameplay = json.loads(read(snapshot))['gameplay']
    names = {name for region in gameplay['monster_spawn'] for name in region['monster_types']}
    # Main appends these existing populations after loading the snapshot.
    # Include their current-grid resources too; opening a real UI allows the
    # population child to drain its queue even while World._process is paused.
    for path in ['data/monsters/source3_map_spawns.json', 'data/monsters/local_source_habitats.json']:
        if not exists(path):
            continue
        for row in json.loads(read(path)).get('rows', []):
            if (row.get('map_id') == 'aden_world'
                    and row.get('grid_sha256') == current_map.get('grid_sha256')
                    and row.get('layout_revision') == current_map.get('layout_revision')):
                names.update(row.get('monster_types', [row['name']] if 'name' in row else []))
    source_ids = set()
    spawn_path = 'data/monsters/source3_map_spawns.json'
    pinned_identity = bool(current_map.get('grid_sha256')) and current_map.get('layout_revision') is not None
    if exists(spawn_path):
        for row in json.loads(read(spawn_path)).get('rows', []):
            if row.get('map_id') != 'aden_world' or 'game_source_id' not in row:
                continue
            if pinned_identity and (row.get('grid_sha256') != current_map['grid_sha256']
                                    or row.get('layout_revision') != current_map['layout_revision']):
                continue
            source_ids.add(str(row['game_source_id']))
    profiles = json.loads(read('data/combat_animation_profiles.json'))['profiles']
    keys = {key for key in profiles if key.startswith('class:') or key in {'monster:'+n for n in names}}
    records = [profiles[key] for key in sorted(keys)]
    for path in ['data/monsters/reviewed_source_monsters.json', 'data/monsters/reviewed_source_additions.json']:
        if exists(path):
            live_source = [row for row in json.loads(read(path)).get('records', [])
                           if row.get('name') in names or str(row.get('sourceId', '')) in source_ids]
            records += live_source
            names.update(row['name'] for row in live_source if 'name' in row)
    for path, field in [('data/monsters/reviewed_existing_visuals.json','bindings'),
                        ('data/visuals/runtime_manifest.json','monsters')]:
        if exists(path):
            records += [value for key,value in json.loads(read(path))[field].items() if key in names]
    paths = {m.group(1).removeprefix('res://') for m in REFERENCE.finditer(json.dumps(records, ensure_ascii=False))}
    return {'map_id':'aden_world', 'monster_names':sorted(names), 'profile_keys':sorted(keys),
            'paths':paths, 'basis':snapshot, 'source_spawn_ids':sorted(source_ids)}

def git(root: Path, *args: str, **kw):
    return subprocess.check_output(['git', '-C', str(root), *args], **kw)

def ensure_objects(root: Path, objects: list[str]):
    if not objects:
        return
    result = git(root, 'cat-file', '--batch-check', input=('\n'.join(objects)+'\n').encode(),
                 env={**os.environ, 'GIT_NO_LAZY_FETCH':'1'}).decode()
    missing = [line.split()[0] for line in result.splitlines() if line.endswith(' missing')]
    if missing:
        # Like Git's own promisor fetch, do not advertise shallow commits as
        # complete "have" sets: their filtered blobs are precisely missing.
        subprocess.run(['git','-c','fetch.negotiationAlgorithm=noop','-C',str(root),'fetch','origin','--no-tags','--no-write-fetch-head',
                        '--recurse-submodules=no','--filter=blob:none','--stdin'],
                       input='\n'.join(missing)+'\n', text=True, check=True,
                       stdout=subprocess.DEVNULL)

def is_preload_reference(text: str, end: int) -> bool:
    r"""Match the former preload\s*\(\s*$ suffix without scanning its prefix."""
    while end and text[end - 1].isspace():
        end -= 1
    if not end or text[end - 1] != '(':
        return False
    end -= 1
    while end and text[end - 1].isspace():
        end -= 1
    # The previous expression did not require a token boundary before preload.
    return end >= 7 and text[end - 7:end] == 'preload'


def stage(root: Path, destination: Path, extra_tests=()) -> dict:
    if destination.exists() and {p.name for p in destination.iterdir()} != {'.godot'}:
        raise ValueError('stage must be new; refusing to overwrite an existing project')
    tree = {}
    for row in git(root, 'ls-tree', '-rz', 'HEAD').split(b'\0'):
        if row:
            meta, raw = row.split(b'\t', 1)
            tree[raw.decode()] = meta.decode().split()[2]
    # Include in-flight tracked/new gate code for local validation. Remote CI
    # already has the committed version. No asset can be synthesized this way.
    def exists(path: str) -> bool:
        return path in tree or (root / path).is_file()
    def read(path: str) -> bytes:
        p = root / path
        if p.is_file():
            return p.read_bytes()
        return git(root, 'show', 'HEAD:' + path)
    selected = {'project.godot', 'Main.tscn'}
    selected.update(str(p.relative_to(root)) for folder in ['scripts', 'data', 'scenes', 'addons', 'shaders']
                    for p in (root / folder).rglob('*') if p.is_file())
    selected.update('tests/' + name + '.gd' for name, _ in CHECKS)
    selected.update('tests/' + name + '.gd' for name in extra_tests)
    selected.add('tests/qa_class_selection.gd')
    selected.add('tests/source_ui_copy_policy_gl_test.gd')
    selected.add('tests/source_particle_vertex_color_gl_test.gd')
    # The cook tool runs from this same staged project (Twm cook-actors); its
    # NPC filter is checked against the runtime selection rule.
    if exists('tools/cook/cook_actors.gd'):
        selected.add('tools/cook/cook_actors.gd')
    # bag_substitute_index_test checks the seed build's own store step.
    if exists('tools/boot/benchmark_full_startup.gd'):
        selected.add('tools/boot/benchmark_full_startup.gd')
    # equipment523_main_test builds the processing rules from the original
    # tables when the pack does not carry them (CI's does not).
    selected.update(path for path in EQUIPMENT_RULE_BUILDERS if exists(path))
    # Code/scenes are graph roots. Data is copied to retain dynamic catalog
    # access, but only catalogs referenced by code seed additional art.
    queue = [p for p in selected if not p.startswith('data/')]
    scanned = set()
    unresolved = set()
    while queue:
        path = queue.pop()
        if path in scanned or PurePosixPath(path).suffix not in TEXT:
            continue
        scanned.add(path)
        text = read(path).decode('utf-8', errors='strict')
        if path in DATA_ONLY_POLICIES:
            policy = json.loads(text)
            if isinstance(policy, dict) and policy.get('schema') == DATA_ONLY_POLICIES[path]:
                continue
        sprite_frames = PurePosixPath(path).suffix == '.tres' and re.search(r'^\[gd_resource\b[^\n]*type="SpriteFrames"',text)
        for match in REFERENCE.finditer(text):
            # SpriteFrames' external resource declarations are engine inputs.
            # Metadata also records old review/provenance paths; those strings
            # do not load a resource and must not pull in its entire history.
            if sprite_frames and not text[text.rfind('\n',0,match.start())+1:match.start()].lstrip().startswith('[ext_resource '):
                continue
            child = match.group(1).removeprefix('res://')
            if '..' in PurePosixPath(child).parts:
                raise ValueError('unsafe resource reference: ' + child)
            if not PurePosixPath(child).suffix or '%' in child:
                continue  # dynamic directory/template; exercised by Main
            if not exists(child):
                required = PurePosixPath(path).suffix in {'.tscn', '.tres'} or is_preload_reference(text, match.start())
                if required:
                    raise FileNotFoundError('required resource '+child+' referenced by '+path)
                unresolved.add(child)  # optional guarded paths are not art proof
                continue
            selected.add(child)
            queue.append(child)
            if exists(child + '.import'):
                selected.add(child + '.import')
    # A complete catalog includes thousands of historical per-pose PNGs.
    # Importing them exhausted the 30-minute importer budget before Main ran.
    # Preserve full structural path checking above, but import the complete
    # current-map roster, all class banks and all direct code/scene references.
    scope = current_actor_scope(read, exists)
    deferred = []
    if scope is not None:
        actor_queue = list(scope['paths'])
        for path in scanned:
            if PurePosixPath(path).suffix in {'.gd','.tscn'}:
                actor_queue += [m.group(1).removeprefix('res://') for m in REFERENCE.finditer(read(path).decode())]
        live = set()
        # Exact current-grid source IDs above already retain appended actors'
        # portraits/tracks, including replacements not in the frozen name join.
        # Do not re-pin every stale portrait merely because its catalog is read.
        while actor_queue:
            path = actor_queue.pop()
            if path in live or not path.startswith(ACTOR_PREFIXES) or not PurePosixPath(path).suffix or '%' in path:
                continue
            if not exists(path):
                # Pre-November actor art was removed (user decision 2026-11-10):
                # an actor without original art stays empty instead of failing.
                continue
            live.add(path)
            if PurePosixPath(path).suffix in {'.tres','.res'}:
                text = read(path).decode()
                actor_queue += re.findall(r'^\[ext_resource\b[^\n]*path="res://([^"\n]+)"', text, re.M)
        for path in sorted(selected):
            base = path.removesuffix('.import')
            if base.startswith(ACTOR_PREFIXES) and PurePosixPath(base).suffix in {'.png','.webp','.tres','.res'} and base not in live:
                selected.remove(path)
                deferred.append({'path':path, 'git_blob':tree.get(path),
                                 'reason':'inactive actor; full animation audit remains manual'})
        scope['paths'] = sorted(live)
    print('CORE_RESOURCE_GRAPH',len(selected),'files; metadata',len(scanned),
          'inactive actor imports deferred',len(deferred), flush=True)
    ensure_objects(root, sorted({tree[p] for p in selected if p in tree and not (root/p).is_file()}))
    destination.mkdir(parents=True, exist_ok=True)
    receipts = []
    for path in sorted(selected):
        target = destination / path
        target.parent.mkdir(parents=True, exist_ok=True)
        data = read(path)
        if path.startswith('assets/') and PurePosixPath(path).suffix in {'.png','.webp','.ttf','.wav','.ogg'} and (root/path).is_file():
            try:
                os.link(root/path, target, follow_symlinks=True)
            except OSError:
                target.write_bytes(data)
        else:
            target.write_bytes(data)
        receipts.append({'path':path, 'bytes':len(data), 'sha256':hashlib.sha256(data).hexdigest()})
    # Assets are immutable input. Imported textures stay inside this disposable
    # stage. Original packs are read through an explicit external environment.
    # This gate executes Linux/headless, not Android. Avoid producing Android
    # ETC2/ASTC derivatives during import; production settings and image bytes
    # are unchanged. Record this validation-only platform choice explicitly.
    project = destination/'project.godot'
    source_project = project.read_text()
    linux_project = re.sub(r'(?m)^textures/vram_compression/import_etc2_astc=true$',
                           'textures/vram_compression/import_etc2_astc=false', source_project)
    overrides = []
    if linux_project != source_project:
        project.write_text(linux_project)
        overrides.append({'key':'rendering/textures/vram_compression/import_etc2_astc',
                          'value':False,'scope':'disposable Linux/headless stage only'})
        entry = next(r for r in receipts if r['path']=='project.godot')
        entry['source_sha256'] = entry['sha256']
        entry['stage_sha256'] = hashlib.sha256(project.read_bytes()).hexdigest()
    result = {'revision':git(root,'rev-parse','HEAD').decode().strip(), 'files':receipts, 'validation_overrides':overrides, 'current_actor_scope':scope,
              'deferred_actor_imports':deferred, 'guarded_or_dynamic_literals':sorted(unresolved),
              'scope':'production Main core; not full art/gameplay acceptance'}
    (destination / 'core-resource-paths.json').write_text(json.dumps(result, indent=2))
    return result

def skip_reason(lines: list[str], marker: str = '') -> str:
    """Why a check ran only its pack-free part: '' when it ran in full.

    A check whose meaningful part needs the original 523 pack (or a GL display)
    prints `<MARKER> {..."skipped":true, "skip_reason":...}` or a `... SKIPPED: <why>`
    line when that input is absent. That is not a pass of the phone scene: it is
    counted and reported as skipped, never folded into the passes (2026-12-08,
    legacy_item_migration523_test passed here while 27 phone checks failed)."""
    reason = ''
    for line in lines:
        if marker and line.startswith(marker + ' '):
            try:
                data = json.loads(line[len(marker):].strip())
            except ValueError:
                continue
            if isinstance(data, dict) and (data.get('skipped') is True or data.get('result') == 'SKIPPED'):
                reason = str(data.get('skip_reason') or reason or 'skipped')
        elif ' SKIPPED' in line and not line.startswith(('BOOT_PROGRESS', 'FRAME_HITCH')):
            text = line.split(' SKIPPED', 1)[1].lstrip(':').strip()
            reason = text or reason or 'skipped'
    return reason


# --parse-only: one engine process loads every staged script (scripts/,
# addons/, the core tests) with the imported project's class cache, so a
# merged file that no longer parses fails within minutes of reaching main.
PARSE_ALL_SCRIPT = 'ci_parse_all_scripts.gd'
PARSE_ALL_SOURCE = '''extends SceneTree

func _init() -> void:
\tvar failures: Array = []
\tvar count := 0
\tvar stack: Array = ["res://scripts", "res://addons", "res://tests"]
\twhile not stack.is_empty():
\t\tvar folder: String = stack.pop_back()
\t\tvar dir := DirAccess.open(folder)
\t\tif dir == null:
\t\t\tcontinue
\t\tfor sub: String in dir.get_directories():
\t\t\tstack.append(folder.path_join(sub))
\t\tfor file: String in dir.get_files():
\t\t\tif not file.ends_with(".gd"):
\t\t\t\tcontinue
\t\t\tvar path := folder.path_join(file)
\t\t\tcount += 1
\t\t\tvar script := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as Script
\t\t\tif script == null or not script.can_instantiate():
\t\t\t\tfailures.append(path)
\t\t\t\tprinterr("PARSE_ALL_FAIL ", path)
\tprint("PARSE_ALL_RESULT ", JSON.stringify({"checks": count, "failures": failures}))
\tquit(1 if not failures.is_empty() else 0)
'''



# Optional original-pack run only (0 = off, the required gate's behaviour):
# a check whose log shows a SCRIPT ERROR and then stays silent this many
# seconds is stopped and failed at once instead of waiting for its timeout.
STALL_AFTER_ERROR = 0


def run_watched(command, path, log, env, timeout, stall):
    """subprocess.run with a stall watch: fail fast when a SCRIPT ERROR is
    followed by `stall` seconds without output; TimeoutExpired as before."""
    started = time.monotonic()
    with log.open('w') as stream:
        process = subprocess.Popen(command, cwd=path, env=env, stdout=stream, stderr=subprocess.STDOUT)
        size, grown, errored = 0, started, False
        while True:
            try:
                code = process.wait(timeout=1)
                return subprocess.CompletedProcess(command, code)
            except subprocess.TimeoutExpired:
                pass
            now = time.monotonic()
            current = log.stat().st_size
            if current != size:
                if not errored:
                    with log.open('rb') as reader:
                        reader.seek(max(0, size - 16))
                        errored = b'SCRIPT ERROR' in reader.read(current - max(0, size - 16))
                size, grown = current, now
            if now - started > timeout:
                process.kill()
                process.wait()
                raise subprocess.TimeoutExpired(command, timeout)
            if errored and now - grown > stall:
                process.kill()
                process.wait()
                print(f'::error title=Core runtime::{log.name}: no output for {stall}s after SCRIPT ERROR', flush=True)
                raise RuntimeError(f'{log.name}: stalled {stall}s after SCRIPT ERROR')


def run(command: list[str], path: Path, log: Path, env: dict, timeout: int, marker: str = '') -> dict:
    if STALL_AFTER_ERROR > 0:
        result = run_watched(command, path, log, env, timeout, STALL_AFTER_ERROR)
    else:
        with log.open('w') as stream:
            result = subprocess.run(command, cwd=path, env=env, stdout=stream,
                                    stderr=subprocess.STDOUT, timeout=timeout)
    lines = log.read_text(errors='replace').splitlines()
    errors = [x for x in lines if 'SCRIPT ERROR:' in x or 'ERROR:' in x or '_FAIL' in x]
    marker_ok = not marker or any(line.startswith(marker+' ') and json.loads(line[len(marker):].strip()).get('failures') == [] for line in lines)
    if result.returncode or errors or not marker_ok:
        for line in (errors or lines[-12:])[:12]:
            print('::error title=Core runtime::' + line.replace('%','%25').replace('\r','%0D').replace('\n','%0A'), flush=True)
        raise RuntimeError(f'{log.name}: exit={result.returncode}, errors={len(errors)}, completion={marker_ok}')
    # Report timings separately from pass/fail. Hosted runner speed varies.
    for line in lines:
        if line.startswith(('HUD_QUICKSLOT_BENCH ', 'SHOP_LIST_BENCH ', 'DROP_IDLE_BENCH ', 'ACCOUNT_PROJECTION_BENCH ', 'AUTO_ROUTE_BENCH ', 'UI_ROUTE_NODES ')):
            print(line, flush=True)
    if marker in ('FEATURE_MENU_TOUCH_RESULT', 'HUNT_BALANCE_RESULT'):
        for line in lines:
            if line.startswith(marker + ' '):
                print(line, flush=True)
    reason = skip_reason(lines, marker)
    return {'status': 'skipped' if reason else 'passed', 'reason': reason}

# The existing checks with independent profiles may run beside the serial
# group. The remaining checks keep their original order and shared profile.
ISOLATED_CHECKS = frozenset({
    # Enters Main and opens the card windows and the bag: its own profile.
    'card_bag_open_work_main_test',
    # Take quests, save and load again: their own profile.
    'quest_excluded_reward_main_test',
    'quest_source523_main_test',
    # The player's loading route from the title through the lobby: a save
    # left by an earlier check makes the lobby offer MigrateLegacy instead of
    # its roster (pack CI 50938428624), so it needs its own empty profile.
    'boot_loading_path_memory_main_test',
    # Changes its bakes' files and the definitions ZIP's mtime between passes.
    'loading_tables_memo_test',
    # Requires an empty profile.
    'title_result_original_main_test',
    'mastery_window_original_main_test',
    'island_stone_craft_main_test',
    'guardian_stone_wallet_main_test',
    'field_status_board_main_test',
    'riposte_original_main_test',
    'original_item_book_effect_market_main_test',
    'original_item_book_controls_main_test',
    'craft_collection_register_main_test',
    'quest_item_everywhere_main_test',
    'quest_reward_uses_main_test',
    'angling_removed_main_test',
    'angling_quests_main_test',
    'crafted_item_uses_main_test',
    # Requires an empty profile and reloads its own save.
    'domination_dismantle_main_test',
    # The craft test requires an empty profile and reloads its own receipts.
    'world_tree_craft_main_test',
    'production_in_place_main_test',
    'open_windows_follow_bag_main_test',
    'save_refusal_recovers_main_test',
    'card_awakening_hunt_exp_main_test',
    'reconnect_vitals_main_test',
    'field_hotspot_landing_main_test',
    'field_hotspots523_main_test',
    'original_proc_thunder_main_test',
    'missing_original_skills_main_test',
    'field_hotspots523_beside_main_test',
    # Saves and reloads the game to place a drop in the reload gap.
    'reload_drop_map_id_main_test',
    # Makes a character and starts the game again on its save.
    'ground_drop_new_process_main_test',
    'hunt_diamond_main_test',
    # Creates three characters and reloads their saves.
    'growth_package_once_per_character_main_test',
    'market_box_contents_open_main_test',
    'rules523_boxes_main_test',
    'enchant_multi_original_screen_main_test',
    'enchant_multi_round_main_test',
    'double_tap_skip_main_test',
    'original_ui_refine_outcome_main_test',
    'enchant_single_after_multi_main_test',
    'skill_use_rules_original_main_test',
    'boss_life_reload_main_test',
    'patch523_hp_interval_test',
    'native_reusable_teleport_bag_test',
    'patch523_effect_runtime_test',
    'monster_spawn_physics_sync_test',
    'skill_common523_main_test',
    'native_elemental_smith_bag_test',
    'quest_scroll_enchant_original_main_test',
    'source523_restoration_stack_main_test',
    'enchant_window_redraw_main_test',
    'alchemy_redraw_main_test',
    'enhancement_roll_reuse_main_test',
    'craft_enchant_open_work_main_test',
    'production_open_over_frames_main_test',
    'hercules_potential_main_test',
    'enchant_screen_rule_main_test',
    'enchant_scroll_use_main_test',
    'enchant_scroll_spends_chosen_main_test',
    'inventory_registry_automatic_ui_test',
    'toggle_skills_original_main_test',
    # Saves a bag filled with diamonds and every cash offer's contents.
    'source523_cash_market_main_test',
    # Saves attendance claims, one of them dated the next 05:00 KST day.
    'original_ui_attendance_window_main_test',
    # Saves mailbox claims into the bag.
    'original_ui_post_window_main_test',
    # Saves pass tier claims.
    'original_ui_pass_window_main_test',
    # Writes the lobby scope into the bake cache.
    'original_lobby_scope_test',
    # Creates two characters in the real account store and writes the lobby scope.
    'lobby_character_pictures_main_test',
    # Writes the lobby scope.
    'original_lobby_texts_main_test',
    # Enters the actual Main (writes a save) with the release screens previewed.
    'release_dev_tools_gate_main_test',
    'repeat_attack_procs_main_test',
    # Writes and reloads a save with wallet balances.
    'catalog_original_identity_test',
    'legacy_scroll_event_row_retarget_test',
    'original_ui_option_rows_test',
    'original_commerce_subui_main_test',
    'kent_siege_main_test',
    'kent_castle_war_main_test',
    'skill_event_pictures_main_test',
    # Creates an account character and saves inside 켄트 내성.
    'kent_castle_benefits_main_test',
    'dungeon_time_spent_main_test',
    'clan_raid_weekly_main_test',
    'dungeon_boss_rules523_main_test',
    'vanguard_weak_flying_main_test',
    'land_time_every_way_main_test',
    'target_body_main_test',
    'deselect_out_of_view_main_test',
    'hero_buyback523_test',
    'quest_gear_adena_only523_main_test',
    'ai_users_test',
    'clan523_society_test',
    'pvp_only_pve_damage_test',
    'stack_catalog_source_merge_test',
    'trade523_blessed_scrolls_test',
    'trade523_memory_release_main_test',
    'item_book_register_publish_main_test',
    'collection_order_main_test',
    'load_game_stages_main_test',
    'trade_pages_in_place_main_test',
    'travel_item_publish_main_test',
    'left_land_release_main_test',
    'symbol_guardian_ui_budget_test',
    'craft_substitute_autoselect_test',
    'craft_awakening_substitute_pack_test',
    'craft_substitute_touch_main_test',
    'extra_summon_slot_options_main_test',
    'bag_skill_book_stack_main_test',
    'quickslot_long_press_main_test',
    'dungeon_collection_partial_main_test',
    'awakening_collection523_main_test',
    'rare_card_skill_awakening_entry_main_test',
    'skill_awakening_book_list_main_test',
    'enchant_rank_options_main_test',
    'audited_item_disposition_main_test',
    'audited_held_item_uses_main_test',
    'selected_solvent523_main_test',
    'native_secondary_summon_scroll_main_test',
    'native_primary_card_scroll_main_test',
    'audited_remaining_items_main_test',
    'weapon_enchant_scroll523_main_test',
    'counter_magic_scroll523_main_test',
    'joystick_stalled_center_tap_main_test',
    'original_proc_rune_main_test',
    'eva_auto_potion523_main_test',
    'catalog_quickslot_item_main_test',
    'quickslot_all_items_audit_main_test',
    'character_account_main_test',
    'auto_sale_question_characters_main_test',
    'gender_change523_main_test',
    'quickslot_ui_paths523_main_test',
    'quickslot_engraved_box523_main_test',
    'quickslot_engraved_box_auto523_main_test',
    'accessory_enchant_stats_test',
    'accessory_dedicated_scroll_source_test',
    'option_awakening_all_cards_test',
    'collection_partial_and_owned_test',
    'warehouse_wallet_currency_main_test',
    'collection_unusable_reason_test',
    'names_tokens_exchange_main_test',
    'skill_effect_handler_coverage_test',
    'skill_window_player_view_test',
    'map_transition_entry_budget_test',
    'boss_body_visual_test',
    'stationary_boss_combat_test',
    'rules523_monster_main_test',
    'auto_hunt_busy_field_profile_test',
    'android_critical_effect_field_main_test',
    # Real Main walk through freed obstacles; enters a character and travels.
    'small_obstacle_walk_main_test',
    # Selects an account character and reopens Main on a tower floor.
    'tower_walls_main_test',
    'auto_hunt_stall_watch_test',
    'auto_hunt_obstacle_stall_main_test',
    'auto_target_behind_wall_main_test',
    'craft_button_reason_main_test',
    'craft_bag_weight_main_test',
    'coin_pot_touch_main_test',
    'critical_effect_undrawn_notice_test',
    'rules523_auto_main_test',
    'schedule_bought_scroll_main_test',
    'character_equipped_tap_detail_main_test',
    'character_equipment_refresh_main_test',
    # Saves and reloads on the actual Main.
    'alignment_hud_main_test',
    'alignment_buffs_main_test',
    # Wears, blesses, crafts, saves and reloads on the actual Main.
    'bless_glint_screens_main_test',
    'player_body_redraw_main_test',
    'shop_under_draw_screen_main_test',
    # Older saves and a new account: their own profile.
    'counted_waters_main_test',
    'counted_waters_accounts_main_test',
    'bound_waters_store_main_test',
    'shop_items_store_main_test',
    'shop_card_detail_main_test',
    'shop_holy_water_main_test',
    'current523_bank_object_static_attributes_test',
    'current523_ti2_inspector_test',
    'cooked_feedback_start_test',
    'town_npc_idle_due_test',
    'hud_card_state_publish_test',
    'frame_hitch_heartbeat_cost_test',
    'auto_original_action_art_main_test',
    'skill_condition_notices_main_test',
    'ai_user_critical_effect_main_test',
    'original_proc_warrior_main_test',
    'rules523_weight_main_test',
    'rules523_world_main_test',
    'rules523_drop0_main_test',
    'rules523_procs_main_test',
    'rules523_range_main_test',
    'rules523_npcattack_main_test',
    'rules523_debuffview_main_test',
    'gunner_spells523_main_test',
    'rules523_newrules_main_test',
    'rules523_statfx_main_test',
    'schedule_gem_start_main_test',
    'schedule_every_ground_main_test',
    'schedule_adena_spend_main_test',
    'schedule_away_stop_main_test',
    'patch523_native_population_main_test',
    'auto_hunting523_main_ui_test',
    'auto_hunting523_local_main_test',
    'death523_main_test',
    'auto_hunting523_gem_main_test',
    'monsterbook523_local_game_test',
    'skill_original_effects_main_test',
    'rules523_weaponrange_main_test',
    'rules523_consum_main_test',
    'rules523_worn_main_test',
    'pvp_card_collection_main_test',
    # Set the clock, the player's level and the AI users of their own save.
    'pvp_ranking_test',
    'pvp_ranking_main_test',
    'pvp_revenge_main_test',
    'pvp_messages_test',
    'pvp_messages_main_test',
    'exp_ranking_test',
    'exp_ranking_main_test',
    'item_book_pvp_main_test',
    'static_field_original_main_test',
    'box_substitute_retired_main_test',
    'original_proc_elf_main_test',
    'rules523_collect_main_test',
    'unread_item_names_main_test',
    'use_success_text_main_test',
    'skill_material_bag_share_main_test',
    'speed_group_single_main_test',
    'held_passives_original_main_test',
    'original_proc_berserker_main_test',
    'basic_passives_original_main_test',
    'ground_loot_system_test',
    'source523_shop_runtime_test',
    'relic_spell_remaining_main_test',
    'relic_spell_effects_main_test',
    'window_text_details_main_test',
    'power_saving_mode_main_test',
    'original_proc_reaper_main_test',
    'solvent_target_dead_bag_main_test',
    'character_account_field_save_test',
    'character_account_route_main_test',
    # Writes, damages and deletes its own account save.
    'refused_save_list_main_test',
    'current523_aden_play_controller_test',
    'current523_aden_play_options_test',
    'current523_aden_preferences_test',
    'current523_prior_renderer_release_test',
    'doll_explore_routes_main_test',
    'original_ui_change_dispatch_complete_main_test',
    'original_ui_skills_books_complete_main_test',
    'resume_saved_spot_lands_main_test',
    'login_saved_spot_main_test',
    'original_proc_venom_main_test',
    'world_load_split_states_main_test',
    'dungeon_durable_cpu_main_test',
    'escaros_original_card_main_test',
    'ground_pickup_shortlist_test',
    'items523_equipment_buff_test',
    'loading_screen_test',
    'loading_world_readiness_test',
    'native_advanced_powder_cold_bag_test',
    'native_advanced_powder_stock_main_test',
    'order_equipment_main_test',
    'shop_draw_keypad_max_main_test',
    'native_antidote_owner_main_test',
    'native_auto_hp_potion_main_test',
    'native_bag_ticket_target_main_test',
    'native_bonus_stat_eye_main_test',
    'elemental_weapon_auto_hunt_main_test',
    'native_bonus_stat_cap_main_test',
    'rules523_growth_main_test',
    'quickslot_priority_switch_main_test',
    'native_rune_slot_main_test',
    'character_card_page_main_test',
    'native_event_box_rewards_main_test',
    'native_exact_card_choice_main_test',
    'native_complex_card_boxes_main_test',
    'content_reward_items_usable_main_test',
    'selectable_reward_single_name_main_test',
    'box_open_name_main_test',
    'bag_box_quantity_main_test',
    'shop_bag_openings_main_test',
    'native_exact_experience_main_test',
    'native_firework_main_test',
    'native_fusion_points_main_test',
    'rules523_fusion_main_test',
    'rules523_mystery_main_test',
    'native_growth_adena_potions_main_test',
    'native_growth_catalyst_main_test',
    'pass_attendance_progress_main_test',
    'native_inventory_slot_names_main_test',
    'native_manual_scrolls_main_test',
    'native_unique_growth_scroll_main_test',
    'native_smelt_inventory_main_test',
    'area_proc_frames_main_test',
    'native_stack_save_validation_budget_test',
    'native_symbol_reward_bag_test',
    'native_timed_buff_publish_main_test',
    'enhance_results_main_test',
    'flash_sonic_leap_main_test',
    'elf_phoenix_overheat_main_test',
    'native_timed_selection_boxes_main_test',
    'native_trial_coin_main_test',
    'settings_quickpage_main_test',
    'native_witch_mana_potions_main_test',
    'monster_hit_critical_vfx_main_test',
    'normal_card_draw_budget_test',
    'save_sync_paths_background_test',
    'hud_publish_worn_scope_main_test',
    'second_tick_worn_main_test',
    'self_heal_publish_main_test',
    'aimed_cast_publish_main_test',
    'staged_bag_share_main_test',
    'bag_change_publish_main_test',
    'bag_tap_repaint_main_test',
    'chance_craft_owned_result_main_test',
    'player_hit_worn_hold_main_test',
    'impact_stat_keep_main_test',
    'kill_publish_next_frame_main_test',
    'worn_sums_main_test',
    'rules523_slots_main_test',
    'freed_effect_lists_main_test',
    'monster_quiet_frame_main_test',
    # Writes, cuts short and deletes the save.
    'full_disk_save_test',
    # Replaces the stored settings.
    'full_disk_settings_test',
    'save_kept_rows_main_test',
    'stage5_save_compatibility_test',
    # Requires an empty profile: makes its own two-character account.
    'account_save_reuse_main_test',
    'dormant_records_slim_main_test',
    'hit_skill_walks_main_test',
    'combat_skill_pass_main_test',
    'boss_mark_reuse_main_test',
    'frame_hitch_boss_save_marks_main_test',
    'combat_first_hit_after_change_main_test',
    'source523_combat_feedback_main_test',
    'boss_spawn_admission_reuse_main_test',
    'bag_substitute_index_test',
    'normal_hit_roll_scope_test',
    'compiled_record_cache_main_test',
    'promo_code_menu_main_test',
    'quest_only_retirement_main_test',
    'buff_received_reduction_main_test',
    'retired_enhancement_items_main_test',
    'retired_menu_sections_test',
    'content_window_actions_main_test',
    'source523_shop_startup_scope_test',
    'source_bag_detail_entry_main_test',
    'shop_keypad_purchase_limit_main_test',
    'elemental_weapon_original_main_test',
    'repeat_shot_publish_main_test',
    'quickslot_toggle_read_main_test',
    'gacha_craft_window_update_main_test',
    'original_proc_dark_main_test',
    'delete_any_item_main_test',
    'quest_gear_dispose523_main_test',
    'quest_gear_sale523_main_test',
    'knight_berserker_thunder_original_main_test',
    'elf_original_skills_main_test',
    'quantity_review_original_main_test',
    'pride_faith_tower_main_test',
    'belief_tower_portal_main_test',
    'pass_adena_draw_mission_main_test',
    'original_proc_saint_main_test',
    'warehouse_batch_one_save_main_test',
    'warehouse_cart523_main_test',
    'original_storage_transfer_main_test',
    'warehouse_lines523_main_test',
    'bulk_quantity523_main_test',
    'sellable_list523_main_test',
    'store_sale_list523_main_test',
    'shop_points523_main_test',
    'rules523_shoplimit_main_test',
    'auto_native_stacks523_main_test',
    'player_notice_names_test',
    'orim_return_home_main_test',
    'urakan523_main_test',
    'orim_skill_cards_main_test',
    'orim_run_hud_main_test',
    'orim_cut_in_main_test',
    'orim_result_main_test',
    'orim_achievements_main_test',
    'orim_season_shop_main_test',
    'restage_keeps_place_main_test',
    'covering_window_touch_main_test',
    'orim_entry_main_test',
    'orim523_rules_main_test',
    'orim523_skills_main_test',
    'orim523_effects_main_test',
    'urakan_camouflage_main_test',
    'blocked_original_skills_main_test',
    'death_levelup_save_main_test',
    'rules523_exp523_main_test',
    'floor_expiry_save_main_test',
    'offline_reward523_main_test',
    'card_release_message_main_test',
    'inventory_multi_dissolve_test',
    'skill_costs_summon_certificate_main_test',
    'item_appellation_effects_main_test',
    'equipment_sets_test',
    'stat_detail_bookmark_test',
    'source_full_menu_shell_main_test',
    'source_inventory_controls_main_test',
    'source523_card_collection_completion_main_test',
    'tower_clear_recovery_main_test',
    'bag_detail_buttons_phone_test',
    'quickslot_item_auto523_main_test',
    'player_notice_wording_main_test',
    'quickslot_unowned_search_main_test',
    'missed_effect_links_main_test',
    'missing_original_skills_touch_main_test',
    'source_item_action_routes_main_test',
    'source_item_visible_action_main_test',
    'source_option_awakening_main_test',
    'source_card_fusion_review_main_test',
    'patch523_equipment_invokes_main_test',
    'field_ui52_main_test',
    'placed_npc_services_transaction_test',
    'patch523_spawn_main_test',
    'missing12_runtime_test',
    'source_skill_scroll_drag_main_test',
    'skill_navigation_focus_main_test',
    # Each expects a fresh profile or writes its own saves (registered 2026-12-22).
    'general_save_reservation_test',
    'original_skill_warehouse_migration_test',
    'original_skill_restore_guard_test',
    'card_selection_save_test',
    'warehouse_persistence_test',
    'death523_clock_floor_test',
    'protection523_clock_floor_test',
    'boot_guard_test',
    'patch523_enhancement_guard_test',
    'card_draw_fusion_test',
    'combat_resolution_equivalence_test',
    'weapon_size_damage_test',
    'weapon_rules_smoke_test',
    'equipment_collection_stats_test',
    'item_buff_tick_publish_test',
    'source523_shop_catalog_test',
    'source523_cash_market_test',
})

# These cases construct their own inputs without reading or updating the
# preceding checks' save, settings or baked outputs. The resolution suite's
# child processes all use explicit fixture paths in its own profile.
PARALLEL_FIXTURE_CHECKS = frozenset({
    'current523_walk_jitter_test',
    'lineagem_pack_resolution_test',
    'obstacle_detour_test',
})


# Seconds one check may take. The optional original-pack workflow raises it:
# with --source523-pack every fresh profile pays the first-boot install/bake.
CHECK_TIMEOUT = 180
# Per-check overrides, set only from --pack-check-config (optional pack run).
CHECK_TIMEOUTS: dict = {}
CHECK_EXTRA_ARGS: dict = {}
CHECK_ENV: dict = {}
CHECK_DISPLAY: set = set()
# The Compatibility renderer the game ships with, on the runner's X display.
DISPLAY_ARGS = ['--audio-driver', 'Dummy', '--rendering-method', 'gl_compatibility', '--rendering-driver', 'opengl3']


# Checks of the optional original-pack run only: name -> completion marker. They
# mean nothing without the originals, so the required gate neither stages nor
# starts them. Each one boots its own Main, so the list is kept short on purpose.
PACK_ONLY_CHECKS = Path(__file__).with_name('ci_source523_pack_only_checks.json')


def load_pack_only_checks(path: Path = PACK_ONLY_CHECKS) -> dict:
    """Completion marker of each pack-run-only check."""
    known = {name for name, _ in CHECKS}
    markers = {}
    for name, entry in json.loads(path.read_text())['checks'].items():
        if name in known or not str(entry.get('marker', '')).strip() or not str(entry.get('reason', '')).strip():
            raise ValueError(f'pack-only checks: already a core check, or missing marker or reason: {name}')
        markers[name] = entry['marker']
    return markers


def pack_check_names() -> set:
    """Every check the original-pack run knows."""
    return {name for name, _ in CHECKS} | set(load_pack_only_checks())


def pack_run_checks() -> list:
    """The pack run's check list. The plan, the shards and the result job all use this list."""
    return with_empty_profile_entries([*CHECKS, *[(name, []) for name in load_pack_only_checks()]])


def load_pack_check_config(path: Path) -> tuple[dict, dict]:
    """Pack-run-only per-check time limits and extra user args; every name
    must be a real check and every entry must give a reason."""
    data = json.loads(path.read_text())
    names = pack_check_names()
    timeouts, extra = {}, {}
    for name, entry in data.get('checks', {}).items():
        if name not in names or not str(entry.get('reason', '')).strip():
            raise ValueError(f'pack check config: unknown check or missing reason: {name}')
        if 'timeout' in entry:
            timeouts[name] = max(1, int(entry['timeout']))
        if 'args' in entry:
            extra[name] = [str(a) for a in entry['args']]
    return timeouts, extra


def load_pack_check_inputs(path: Path, root: Path | None) -> tuple[dict, set]:
    """Pack-run-only inputs of a check: `env` (the name it reads its pack folder from;
    `{pack}` is the extracted pack) and `display` (it needs drawn frames, so it does not run
    headless). A path the pack does not hold fails here, never as a skipped check."""
    env, display = {}, set()
    for name, entry in json.loads(path.read_text()).get('checks', {}).items():
        if entry.get('display'):
            display.add(name)
        for key, value in entry.get('env', {}).items():
            if not key.startswith('TWILIGHT_'):
                raise ValueError(f'pack check config: not a TWILIGHT_ variable: {name} {key}')
            if root is None:
                continue
            if '{pack}' in value:
                value = value.replace('{pack}', str(root))
                if not Path(value).exists():
                    raise ValueError(f'pack check config: {name} {key}: the pack has no {value}')
            env.setdefault(name, {})[key] = value
    return env, display


def check_command(godot: str, project: Path, name: str, display: bool) -> list:
    return [godot, *(DISPLAY_ARGS if display else ['--headless']), '--path', str(project), '--script', 'res://tests/' + name + '.gd']


def unexpected_skips(skipped, allowed: dict) -> list:
    """Skipped checks that the original-pack run does not accept."""
    return sorted([str(name), str(reason)] for name, reason in skipped if name not in allowed)


def check_log_name(name, user_args):
    # Word characters only, so failure reports still parse the log name.
    suffix = re.sub(r'\W+', '_', ' '.join(user_args)).strip('_')
    return name + '__' + suffix if suffix else name

# Original-pack run only: a profile whose original tables are already built.
# Every pack check used to rebuild the same 0.9 GB of tables on its first boot
# (five checks measured 2026-12-22: 186 s each, 63 s with the tables ready).
# One plain boot of the game per job builds them, from this job's own pack and
# code; nothing is taken from another run, so there is no key that could be
# stale, and no pack bytes leave the runner. The game still verifies each file
# by its own pack and code keys. Saves and settings are never copied.
# The profile's links to the pack's tables stay out: each start of the game makes its own.
PREPARED_FILES = ('current523_bake', 'original_ui_pages', 'verified_stamps.json')
PREPARED_LOG = 'prepared-profile.txt'
COLD_CHECKS = Path(__file__).with_name('ci_source523_cold_checks.json')
PREPARED_PROFILE: dict = {}
# Marks the second, empty-profile entry of a check that runs in both states.
# Read by this runner only, never passed to the game.
EMPTY_PROFILE = '--empty-profile'
# What building the tables adds to one check (129 s to 38 s with them, 27 checks, 2026-12-22).
EMPTY_PROFILE_SECONDS = 91.0


def load_cold_checks(path: Path = COLD_CHECKS) -> set:
    """Checks that only ever start from an empty profile."""
    names = set()
    known = pack_check_names()
    for group, entry in json.loads(path.read_text())['groups'].items():
        if not str(entry.get('reason', '')).strip() or set(entry['checks']) - known:
            raise ValueError(f'cold checks: missing reason or unknown check in {group}: {sorted(set(entry["checks"]) - known)}')
        names |= set(entry['checks'])
    return names


def load_both_checks(path: Path = COLD_CHECKS) -> set:
    """Checks that run twice: with the prepared profile and from an empty one."""
    entry = json.loads(path.read_text())['both']
    names = set(entry['checks'])
    wrong = (names - {name for name, _ in CHECKS}) | (names & load_cold_checks(path))
    if not str(entry.get('reason', '')).strip() or wrong:
        raise ValueError(f'both profiles: missing reason, unknown or already empty-only check: {sorted(wrong)}')
    return names


def with_empty_profile_entries(checks) -> list:
    """`checks` plus one empty-profile entry for each check of the `both` group."""
    both = load_both_checks()
    return [*checks, *[(name, [*args, EMPTY_PROFILE]) for name, args in checks if name in both]]


def starts_empty(name: str, user_args, cold) -> bool:
    return name in cold or EMPTY_PROFILE in user_args


def prepare_profile(command, target, workspace: Path, log: Path, env, guard=None, failures=None,
                    limit=900, quiet=20) -> bool:
    """Boot the game once and keep the tables it built. False (every check then
    starts from an empty profile, as before) unless the boot finished cleanly
    and left the pack as it was: tables built from a changed pack must not spread."""
    started = time.monotonic()
    boot_env = dict(env, XDG_DATA_HOME=str(workspace / 'boot/data'),
                    XDG_CONFIG_HOME=str(workspace / 'boot/config'), XDG_CACHE_HOME=str(workspace / 'boot/cache'))
    ready = False
    if guard is not None:
        guard.begin('prepared profile boot')
    with log.open('w') as stream:
        process = subprocess.Popen(command, cwd=target, env=boot_env, stdout=stream, stderr=subprocess.STDOUT)
        written, changed = -1, started
        while process.poll() is None and time.monotonic() - started < limit:
            time.sleep(1)
            text = log.read_text(errors='replace')
            ready = ready or ' ev=loading_ready ' in text
            count = text.count(' op=commit ') + text.count(' op=write ')
            if count != written:
                written, changed = count, time.monotonic()
            # The last tables are written shortly after the world opens.
            if ready and time.monotonic() - changed > quiet:
                break
        exited = process.poll()
        process.terminate()
        try:
            process.wait(30)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
    broken = 'SCRIPT ERROR' in log.read_text(errors='replace')
    pack_kept = True
    if guard is not None:
        try:
            guard.end('prepared profile boot')
        except RuntimeError as error:
            pack_kept = False
            failures.append(str(error))
    homes = [path for path in (workspace / 'boot/data').glob('godot/app_userdata/*') if (path / 'current523_bake').is_dir()]
    linked = [str(path) for home in homes for name in PREPARED_FILES for path in [home / name, *(home / name).rglob('*')] if path.is_symlink()]
    if not ready or broken or exited is not None or len(homes) != 1 or not pack_kept or linked:
        print(f'::warning title=Prepared profile::not used (ready={ready} script_error={broken} exit={exited} profiles={len(homes)} pack_kept={pack_kept} links={linked[:3]}); every check starts empty', flush=True)
        return False
    kept = workspace / 'prepared'
    kept.mkdir()
    for name in PREPARED_FILES:
        if (homes[0] / name).exists():
            (homes[0] / name).rename(kept / name)
    size = sum(path.stat().st_size for path in kept.rglob('*') if path.is_file())
    PREPARED_PROFILE.update(source=kept, home=homes[0].relative_to(workspace / 'boot/data'), cold=load_cold_checks(), copies=[])
    shutil.rmtree(workspace / 'boot')
    print('CORE_PREPARED_PROFILE', json.dumps({'seconds': round(time.monotonic() - started, 1), 'mb': round(size / 1e6),
                                               'files': sum(1 for path in kept.rglob('*') if path.is_file())}), flush=True)
    return True


def fill_profile(name: str, data: Path, user_args=()) -> None:
    if not PREPARED_PROFILE or starts_empty(name, user_args, PREPARED_PROFILE['cold']):
        return
    started = time.monotonic()
    shutil.copytree(PREPARED_PROFILE['source'], data / PREPARED_PROFILE['home'])
    PREPARED_PROFILE['copies'].append(time.monotonic() - started)


class PackGuard:
    """Original-pack run only: no check may change the pack the others read.

    The game links the pack's tables/source.zip into every profile, so a check
    that writes user://growth96_definitions/source.zip writes the pack. On
    2026-12-22 one replaced the 25 MB original with a 135 byte archive and every
    later check of that runner ran without the original tables, some reported
    as passed. The workflow makes the pack read-only; this finds a change that
    gets through anyway (a root runner, a changed mode), names the checks that
    were running, fails them and puts the original bytes back.

    After every check: size and time of the pack's own top-level files (tables
    and manifests). At the end of the shard: every file of the pack, and the
    SHA-256 of the top-level ones."""
    KEEP_BYTES = 1024 * 1024 * 1024

    def __init__(self, root: Path, keep: Path):
        self.root = root.resolve()
        self.lock = Lock()
        self.running: list = []
        self.changed: list = []
        self.files = self._scan()
        top = [path for path in self.files if path.count('/') <= 1]
        if not top or sum(self.files[path][0] for path in top) > self.KEEP_BYTES:
            raise ValueError(f'original pack: no usable top-level files in {self.root}')
        self.kept = {}
        for number, path in enumerate(sorted(top)):
            copy = keep / str(number)
            shutil.copyfile(self.root / path, copy)
            self.kept[path] = (copy, sha256_file(copy))

    @staticmethod
    def _state(path: Path):
        try:
            info = path.lstat()
            return (info.st_size, info.st_mtime_ns, info.st_ino)
        except FileNotFoundError:
            return None

    def _scan(self) -> dict:
        found = {}
        pending = ['']
        while pending:
            folder = pending.pop()
            with os.scandir(self.root / folder) as entries:
                for entry in entries:
                    path = folder + entry.name
                    if entry.is_dir(follow_symlinks=False):
                        pending.append(path + '/')
                    else:
                        info = entry.stat(follow_symlinks=False)
                        found[path] = (info.st_size, info.st_mtime_ns, info.st_ino)
        return found

    def begin(self, name: str) -> None:
        with self.lock:
            self.running.append(name)

    def end(self, name: str) -> None:
        """Raises when the pack changed; every check then running is named."""
        with self.lock:
            suspects = sorted(set(self.running))
            self.running.remove(name)
            paths = [path for path in self.kept if self._state(self.root / path) != self.files[path]]
            if paths:
                self._report(paths, suspects)

    def finish(self) -> None:
        with self.lock:
            now = self._scan()
            paths = sorted(path for path in set(now) | set(self.files) if now.get(path) != self.files.get(path))
            paths += [path for path, (_, digest) in self.kept.items() if path not in paths and sha256_file(self.root / path) != digest]
            if paths:
                self._report(paths, ['unknown: found at the end of the shard'])

    def _report(self, paths: list, suspects: list) -> None:
        restored = [path for path in paths if self._restore(path)]
        self.changed.append({'files': paths[:20], 'count': len(paths), 'running': suspects, 'restored': restored[:20]})
        print('CORE_PACK_CHANGED', json.dumps(self.changed[-1]), flush=True)
        print(f'::error title=Original pack changed::{paths[:5]} while running {suspects}', flush=True)
        raise RuntimeError(f'original pack changed: {paths[:5]} ({len(paths)}) while running {suspects}')

    def _restore(self, path: str) -> bool:
        """Later checks read the original again; the failure stays."""
        if path not in self.kept:
            return False
        target = self.root / path
        try:
            folder_mode = target.parent.stat().st_mode
            os.chmod(target.parent, folder_mode | 0o200)
            part = target.with_name(target.name + '.restore')
            shutil.copyfile(self.kept[path][0], part)
            os.utime(part, ns=(self.files[path][1],) * 2)
            os.chmod(part, 0o444)
            os.replace(part, target)
            os.chmod(target.parent, folder_mode)
            self.files[path] = self._state(target)
            return sha256_file(target) == self.kept[path][1]
        except OSError as error:
            print(f'::error title=Original pack::cannot restore {path}: {error}', flush=True)
            return False


def sha256_file(path: Path) -> str:
    try:
        with path.open('rb') as stream:
            return hashlib.file_digest(stream, 'sha256').hexdigest()
    except OSError:
        return ''


def pack_root(user_args) -> Path | None:
    roots = [Path(str(a).split('=', 1)[1]) for a in user_args if str(a).startswith('--source523-pack=')]
    return roots[0] if roots else None


def run_check(name, command, target, log, env, marker, *, isolate_profile=False, profile_args=()):
    # These checks require a missing prior save or map preference. Unrelated
    # earlier checks may legitimately create either. Isolate only these
    # fixtures; never delete previous data or weaken a gameplay assertion.
    if isolate_profile or name in ISOLATED_CHECKS:
        with tempfile.TemporaryDirectory(prefix='twilight-core-' + name + '-') as profile:
            fixture = dict(env, XDG_DATA_HOME=profile + '/data',
                           XDG_CONFIG_HOME=profile + '/config', XDG_CACHE_HOME=profile + '/cache')
            fill_profile(name, Path(profile) / 'data', profile_args)
            return run(command, target, log, fixture, CHECK_TIMEOUTS.get(name, CHECK_TIMEOUT), marker)
    return run(command, target, log, env, CHECK_TIMEOUTS.get(name, CHECK_TIMEOUT), marker)

def run_core_checks(checks, target, execute, parallel_isolated=False, shared_lanes=1):
    stop = Event()

    def run_group(cases, project):
        try:
            for name, user_args in cases:
                if stop.is_set():
                    return
                execute(name, user_args, project)
        except Exception:
            stop.set()
            raise

    if not parallel_isolated:
        run_group(checks, target)
        return
    parallel_checks = ISOLATED_CHECKS | PARALLEL_FIXTURE_CHECKS
    isolated = [check for check in checks if check[0] in parallel_checks]
    shared = [check for check in checks if check[0] not in parallel_checks]
    if not isolated or not shared:
        run_group(checks, target)
        return

    # The first shared chunk keeps the shared profile on the stage. Every other
    # lane runs on its own stage copy, where each check gets a fresh profile.
    lanes = max(1, min(int(shared_lanes), len(shared)))
    size = -(-len(shared) // lanes)
    chunks = [shared[i:i + size] for i in range(0, len(shared), size)]

    # Copy the stage only after a successful import. Lanes never write to the
    # same local project, import cache or user profile.
    with tempfile.TemporaryDirectory(prefix='twilight-core-isolated-stage-') as workspace:
        groups = [(chunks[0], target)]
        try:
            for index, cases in enumerate([isolated] + chunks[1:]):
                stage_copy = Path(workspace) / ('project-%d' % index)
                shutil.copytree(target, stage_copy)
                groups.append((cases, stage_copy))
        except (OSError, shutil.Error):
            print('CORE_SERIAL_FALLBACK isolated stage copy failed', flush=True)
            run_group(checks, target)
            return
        print('CORE_PARALLEL_ISOLATED', len(shared), len(isolated), 'LANES', len(groups), flush=True)
        with ThreadPoolExecutor(max_workers=len(groups) - 1) as executor:
            futures = [executor.submit(run_group, cases, project) for cases, project in groups[1:]]
            try:
                run_group(*groups[0])
                for future in futures:
                    future.result()
            finally:
                stop.set()


# Sharded execution (separate GitHub runners). The plan is a pure function of
# CHECKS, the parallel sets above and the committed weight file, so every job
# at one commit computes the same plan. Shard 0 lane 0 keeps the leading shared
# checks in their original order on the shared profile, exactly as the first
# shared lane above. Every other check runs with a fresh profile on its own
# stage copy, exactly as the existing isolated and non-first shared lanes.
SHARD_WEIGHTS = Path(__file__).with_name('ci_core_weights.json')
# Checks that assert a measured wall-clock time (absolute budget or a timing
# ratio). Sharing a 4-vCPU runner with other Godot lanes can exceed a budget
# that the code meets (2026-12-08: hud_publish_stats_cost_test 7.05 > 6.15 ms
# beside two busy lanes). They run in one extra single-lane shard so no other
# check runs beside them. Budgets and assertions are unchanged; each already
# ran with a fresh profile, so its profile conditions are unchanged too.
# sp2_background_load_test also times work, but it is the known race under
# repair (#1361): it stays in the normal lanes so the race is not hidden.
SOLO_TIMING_CHECKS = frozenset({
    'current523_bank_object_inputs_off_main_test',
    'dragon_valley_spawn_budget_test',
    'frame_hitch_heartbeat_cost_test',
    'frame_hot_paths_test',
    'ground_drop_frame_budget_test',
    'hud_card_state_publish_test',
    'hud_publish_stats_cost_test',
    'map_transition_entry_budget_test',
    'sp2_parse_cache_test',
    'symbol_guardian_ui_budget_test',
    'trade_box_hitch_budget_test',
})
SHARD_RESULT = 'shard-result.json'


class ShardWeights(dict):
    """Seconds per check, plus what a check without a measured time counts as."""
    default = 0.0


def load_shard_weights(path: Path = SHARD_WEIGHTS) -> dict:
    data = json.loads(path.read_text())
    weights = ShardWeights({str(name): float(seconds) for name, seconds in data['seconds'].items()})
    weights.default = float(data.get('unmeasured', 0))
    return weights


def unmeasured_seconds(weights: dict) -> float:
    """The file's own `unmeasured` value, else the median. The pack run needs its
    own: most checks there are short ones that never touch the pack, so the
    median (15 s) hid that a new Main check takes two minutes (2026-12-22: 77
    checks were planned as one shard and hit the 120 minute limit)."""
    known = sorted(weights.values())
    return getattr(weights, 'default', 0.0) or (known[len(known) // 2] if known else 1.0)


def check_seconds(weights: dict, check, default: float) -> float:
    """Planned seconds of one entry; its empty-profile entry also builds the tables."""
    return float(weights.get(check[0], default)) + (EMPTY_PROFILE_SECONDS if EMPTY_PROFILE in check[1] else 0.0)


def select_checks(checks, names) -> list:
    """Partial pack run: every variant of the named checks, in CHECKS order.
    An unknown or repeated name fails, so a typo never becomes a green run."""
    names = [str(name) for name in names]
    unknown = sorted(set(names) - {name for name, _ in checks})
    if not names or unknown or len(set(names)) != len(names):
        raise ValueError(f'partial run: empty, repeated or unknown checks: {unknown or names}')
    return [check for check in checks if check[0] in set(names)]


def parse_check_names(text: str) -> list:
    """Names separated by spaces, commas or lines; a tests/ path or .gd suffix is accepted."""
    names = [re.sub(r'^(res://)?tests/|\.gd$', '', part) for part in re.split(r'[\s,]+', text.strip()) if part]
    return list(dict.fromkeys(names))


def partial_shards(checks, shards: int, lanes: int, weights: dict, lane_seconds: float = 1800, reserved: int = 1) -> int:
    """Shards for a partial run: about half an hour a lane, never more than the
    full run. `checks` are the fresh-profile ones: shard 0 lane 0 is reserved for
    the shared profile and never takes them, so it is counted on top
    (`reserved` 0 when every check has a fresh profile)."""
    default = unmeasured_seconds(weights)
    total = sum(check_seconds(weights, check, default) for check in checks)
    return min(int(shards), max(1, math.ceil((math.ceil(total / lane_seconds) + reserved) / int(lanes))))


def shared_prefix(checks, shards: int, lanes: int, weights: dict, solo=SOLO_TIMING_CHECKS) -> list:
    """Indexes of the leading checks that share one profile (shard 0 lane 0)."""
    shards, lanes = int(shards), int(lanes)
    if shards < 1 or lanes < 1 or shards * lanes < 2:
        raise ValueError('sharded core plan needs at least two lanes')
    default = unmeasured_seconds(weights)

    def weight(check):
        return max(0.1, check_seconds(weights, check, default))

    parallel = ISOLATED_CHECKS | PARALLEL_FIXTURE_CHECKS
    indexed = [(i, check) for i, check in enumerate(checks) if check[0] not in solo]
    # Size the shared-profile prefix from every check, as before the solo
    # shard existed, so the same leading checks keep the shared profile.
    target = sum(weight(check) for check in checks) / (shards * lanes)
    prefix, used = [], 0.0
    for index, check in indexed:
        if check[0] in parallel:
            continue
        if prefix and used + weight(check) > target:
            break
        prefix.append(index)
        used += weight(check)
    return prefix


def plan_shards(checks, shards: int, lanes: int, weights: dict, solo=SOLO_TIMING_CHECKS, prefix=None, fresh=False) -> list:
    """Return shards x lanes, plus one single-lane solo shard when any solo check exists.
    `prefix` fixes the shared-profile checks when `weights` only rebalance the others.
    `fresh` gives every check its own profile: no shared lane, all lanes balanced."""
    shards, lanes = int(shards), int(lanes)
    if shards < 1 or lanes < 1 or shards * lanes < 2:
        raise ValueError('sharded core plan needs at least two lanes')
    default = unmeasured_seconds(weights)

    def weight(check):
        return max(0.1, check_seconds(weights, check, default))

    solo_indexes = [i for i, check in enumerate(checks) if check[0] in solo]
    indexed = [(i, check) for i, check in enumerate(checks) if check[0] not in solo]
    if fresh:
        prefix = []
    if prefix is None:
        prefix = shared_prefix(checks, shards, lanes, weights, solo)
    plan = [[{'shared_profile': False, 'checks': []} for _ in range(lanes)] for _ in range(shards)]
    plan[0][0]['shared_profile'] = not fresh
    plan[0][0]['checks'] = list(prefix)
    loads = {(s, l): 0.0 for s in range(shards) for l in range(lanes) if fresh or (s, l) != (0, 0)}
    taken = set(prefix)
    rest = sorted((i for i, _ in indexed if i not in taken), key=lambda i: (-weight(checks[i]), i))
    for index in rest:
        slot = min(loads, key=lambda key: (loads[key], key))
        plan[slot[0]][slot[1]]['checks'].append(index)
        loads[slot] += weight(checks[index])
    if solo_indexes:
        plan.append([{'shared_profile': False, 'solo': True, 'checks': solo_indexes}])
    for shard in plan:
        for lane in shard:
            lane['checks'] = [[i, checks[i][0], list(checks[i][1])] for i in sorted(lane['checks'])]
    return plan


def core_plan(checks, shards: int, lanes: int, weights_path: Path = SHARD_WEIGHTS, only=(), fresh=False):
    """(checks, plan, coverage) of a run. Other weights (the pack run's) only
    rebalance the fresh-profile checks: which checks share the first profile
    still comes from the core weights, so no check changes its conditions.
    `only` selects a partial run; its coverage is the selection, not CHECKS.
    `fresh` (the pack run): no check inherits the save of the one before it.
    Which checks share a profile moves with every registered check, and two
    failed only because of an inherited save (2026-12-22). No check needs an
    earlier check's save: checks that restart do it inside one check."""
    weights = load_shard_weights(weights_path)
    prefix = [] if fresh else shared_prefix(checks, shards, lanes, load_shard_weights())
    solo = SOLO_TIMING_CHECKS
    if only:
        shared = {checks[i][0] for i in prefix}
        checks = select_checks(checks, only)
        solo = solo & {name for name, _ in checks}
        prefix = [i for i, (name, _) in enumerate(checks) if name in shared]
        shards = partial_shards([check for i, check in enumerate(checks) if i not in prefix and check[0] not in solo],
                                shards, lanes, weights, reserved=0 if fresh else 1)
    plan = plan_shards(checks, shards, lanes, weights, solo, prefix, fresh)
    return checks, plan, verify_plan(checks, plan, solo, fresh)


def plan_digest(checks, plan) -> str:
    body = json.dumps({'checks': [[n, list(a)] for n, a in checks], 'plan': plan}, sort_keys=True)
    return hashlib.sha256(body.encode()).hexdigest()


def verify_plan(checks, plan, solo=SOLO_TIMING_CHECKS, fresh=False) -> dict:
    """Fail closed unless the shard union is exactly CHECKS: no loss, no duplicate."""
    seen = []
    shared = []
    names = {name for name, _ in checks}
    if not solo <= names:
        raise ValueError(f'solo timing checks missing from CHECKS: {sorted(solo - names)}')
    for s, shard in enumerate(plan):
        for l, lane in enumerate(shard):
            if lane['shared_profile']:
                shared.append((s, l))
            is_solo = bool(lane.get('solo'))
            if is_solo and (len(shard) != 1 or lane['shared_profile']):
                raise ValueError(f'solo shard {s} must be one fresh-profile lane')
            for index, name, user_args in lane['checks']:
                if (name in solo) != is_solo:
                    raise ValueError(f'timing check placement wrong: {name} in shard {s} lane {l}')
                if not 0 <= index < len(checks) or [name, list(user_args)] != [checks[index][0], list(checks[index][1])]:
                    raise ValueError(f'core shard plan entry does not match CHECKS: {index} {name}')
                seen.append(index)
    missing = sorted(set(range(len(checks))) - set(seen))
    duplicated = sorted(i for i in set(seen) if seen.count(i) > 1)
    if missing or duplicated or len(seen) != len(checks) or shared != ([] if fresh else [(0, 0)]):
        raise ValueError(f'core shard plan coverage: missing={missing} duplicated={duplicated} shared={shared}')
    return {'checks': len(checks), 'planned': len(seen), 'missing': 0, 'duplicated': 0,
            'shards': len(plan), 'lanes': len(plan[0]),
            'solo_checks': sum(len(lane['checks']) for shard in plan for lane in shard if lane.get('solo')),
            'digest': plan_digest(checks, plan)}


def run_shard_lanes(lanes, target, execute):
    """Run one shard's lanes concurrently; any failure stops the rest."""
    stop = Event()

    def run_lane(lane, project):
        try:
            for index, name, user_args in lane['checks']:
                if stop.is_set():
                    return
                execute(index, name, user_args, project, not lane['shared_profile'])
        except Exception:
            stop.set()
            raise

    active = [lane for lane in lanes if lane['checks']]
    if not active:
        return
    with tempfile.TemporaryDirectory(prefix='twilight-core-shard-stage-') as workspace:
        groups = [(active[0], target)]
        for number, lane in enumerate(active[1:]):
            # A failed copy is a gate failure, never a silent serial fallback
            # that would change which profile a check sees.
            stage_copy = Path(workspace) / ('project-%d' % number)
            shutil.copytree(target, stage_copy)
            groups.append((lane, stage_copy))
        print('CORE_SHARD_LANES', len(groups), [len(lane['checks']) for lane, _ in groups], flush=True)
        with ThreadPoolExecutor(max_workers=max(1, len(groups) - 1)) as executor:
            futures = [executor.submit(run_lane, lane, project) for lane, project in groups[1:]]
            try:
                run_lane(*groups[0])
                for future in futures:
                    future.result()
            finally:
                stop.set()


def report_skipped(skipped, total) -> None:
    """Always shows how many checks did not run their meaningful part and why
    (log, ::warning and the job summary). Skips never fail the gate and never
    count as passes."""
    rows = sorted([str(name), str(reason)] for name, reason in skipped)
    print('CORE_SKIPPED_RESULT', json.dumps({'total': total, 'skipped': len(rows), 'checks': rows}, ensure_ascii=False), flush=True)
    if rows:
        print(f'::warning title=Core skipped::{len(rows)} of {total} checks skipped their pack/GL part (not passes)', flush=True)
    summary = os.environ.get('GITHUB_STEP_SUMMARY')
    if summary:
        with open(summary, 'a', encoding='utf-8') as stream:
            stream.write(f'\n### Core checks skipped: {len(rows)} of {total} (not counted as passed)\n\n')
            if rows:
                stream.write('| check | reason |\n|---|---|\n')
                for name, reason in rows:
                    stream.write('| %s | %s |\n' % (name, reason.replace('|', '\\|')[:200]))


def verify_shard_results(checks, plan, directory: Path) -> dict:
    """Aggregate shard receipts. Any missing shard, failure or coverage gap fails."""
    digest = plan_digest(checks, plan)
    failures = []
    receipts = {}
    for path in sorted(directory.rglob(SHARD_RESULT)):
        try:
            data = json.loads(path.read_text())
            shard = int(data['shard'])
        except (OSError, ValueError, KeyError, TypeError) as error:
            failures.append(f'unreadable shard receipt {path}: {error}')
            continue
        if shard in receipts:
            failures.append(f'duplicate receipt for shard {shard}: {path}')
            continue
        receipts[shard] = data
    if sorted(receipts) != list(range(len(plan))):
        failures.append(f'shard receipts present {sorted(receipts)}, expected {list(range(len(plan)))}')
    completed = []
    for shard, data in sorted(receipts.items()):
        if data.get('plan_digest') != digest:
            failures.append(f'shard {shard} ran a different plan {data.get("plan_digest")} != {digest}')
        if data.get('failures') != []:
            failures.append(f'shard {shard} failures: {data.get("failures")}')
        done = [list(entry[:2]) + [list(entry[2])] for entry in data.get('completed', [])]
        expected = [list(entry[:2]) + [list(entry[2])] for lane in plan[shard] for entry in lane['checks']] if 0 <= shard < len(plan) else []
        if sorted(done) != sorted(expected):
            failures.append(f'shard {shard} completed {len(done)} of {len(expected)} planned checks')
        completed += done
    indexes = [entry[0] for entry in completed]
    missing = sorted(set(range(len(checks))) - set(indexes))
    duplicated = sorted(i for i in set(indexes) if indexes.count(i) > 1)
    for index, name, user_args in completed:
        if not 0 <= index < len(checks) or [name, user_args] != [checks[index][0], list(checks[index][1])]:
            failures.append(f'completed entry does not match CHECKS: {index} {name}')
    if missing:
        failures.append(f'checks never completed: {[checks[i][0] for i in missing]}')
    if duplicated:
        failures.append(f'checks completed more than once: {[checks[i][0] for i in duplicated]}')
    skipped = sorted(entry for data in receipts.values() for entry in data.get('skipped', []))
    return {'checks': len(checks), 'completed': len(completed), 'missing': len(missing),
            'duplicated': len(duplicated), 'shards': len(receipts), 'digest': digest,
            'passed': len(completed) - len(skipped), 'skipped': len(skipped), 'skipped_checks': skipped,
            'failures': failures}


def with_ui_pack_arg(user_args):
    """Optional pack run only: the original-UI checks read their UI pack from
    --pack=<ui folder> (the installed pack's ui/ with its receipt.json), not
    --source523-pack=<root>. Given the root, also pass its ui/ so those checks
    run their pack part instead of the no-pack contract. Without
    --source523-pack (the required gate) nothing changes; an explicit --pack=
    is kept as given."""
    user_args = list(user_args)
    if any(str(a).startswith('--pack=') for a in user_args):
        return user_args
    for value in list(user_args):
        value = str(value)
        if value.startswith('--source523-pack='):
            ui = Path(value[len('--source523-pack='):]) / 'ui'
            if (ui / 'receipt.json').is_file():
                user_args.append('--pack=' + str(ui))
                break
    return user_args


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path('.'))
    parser.add_argument('--stage', type=Path)
    parser.add_argument('--godot')
    parser.add_argument('--logs', type=Path)
    parser.add_argument('--prepare-only', action='store_true')
    parser.add_argument('--parse-only', action='store_true',
                        help='Stage and import, then only load every staged script and fail on any parse error')
    parser.add_argument('--parallel-isolated', action='store_true',
                        help='Run the existing isolated-profile checks beside the serial checks')
    parser.add_argument('--shared-lanes', type=int, default=1,
                        help='Split the shared checks into this many ordered lanes (with --parallel-isolated)')
    parser.add_argument('--shards', type=int, default=0,
                        help='Total runner shards of the core gate (sharded mode)')
    parser.add_argument('--shard-lanes', type=int, default=3,
                        help='Concurrent lanes inside each shard (sharded mode)')
    parser.add_argument('--shard', type=int, default=None, help='Run only this shard of the plan')
    parser.add_argument('--plan-only', action='store_true',
                        help='Verify the shard plan covers CHECKS exactly and print it')
    parser.add_argument('--verify-shards', type=Path, default=None,
                        help='Aggregate shard receipts below this directory and fail on any gap')
    parser.add_argument('--user-arg', action='append', default=[],
                        help='Extra Godot user argument for every check (e.g. --source523-pack=DIR)')
    parser.add_argument('--check-timeout', type=int, default=None,
                        help='Seconds one check may take (default 180)')
    parser.add_argument('--keep-going', action='store_true',
                        help='Sharded mode: run every check of the shard and report all failures')
    parser.add_argument('--stall-after-error', type=int, default=0,
                        help='Optional pack run: fail a check silent this many seconds after a SCRIPT ERROR')
    parser.add_argument('--pack-check-config', type=Path, default=None,
                        help='Optional pack run: JSON of per-check time limits and extra user args')
    parser.add_argument('--weights', type=Path, default=SHARD_WEIGHTS,
                        help='Sharded mode: JSON of measured seconds used to balance the shards')
    parser.add_argument('--prepared-profile', action='store_true',
                        help='Sharded mode with --fresh-profiles: copy the original tables one boot of this job built (optional pack run)')
    parser.add_argument('--fresh-profiles', action='store_true',
                        help='Sharded mode: every check starts with its own empty profile (optional pack run)')
    parser.add_argument('--only', default='',
                        help='Sharded mode: partial run of these checks only (never a full pack result)')
    parser.add_argument('--fail-on-skip', type=Path, default=None,
                        help='With --verify-shards: fail on any skipped check not listed in this JSON file')
    args = parser.parse_args()
    args.user_arg = with_ui_pack_arg(args.user_arg)
    if args.check_timeout is not None:
        globals()['CHECK_TIMEOUT'] = max(1, int(args.check_timeout))
    if args.stall_after_error:
        globals()['STALL_AFTER_ERROR'] = max(1, int(args.stall_after_error))
    if args.pack_check_config is not None:
        timeouts, extra = load_pack_check_config(args.pack_check_config)
        CHECK_TIMEOUTS.update(timeouts)
        CHECK_EXTRA_ARGS.update(extra)
        inputs, display = load_pack_check_inputs(args.pack_check_config, pack_root(args.user_arg))
        CHECK_ENV.update(inputs)
        CHECK_DISPLAY.update(display)
    if args.prepared_profile and not (args.shards and args.fresh_profiles):
        raise ValueError('--prepared-profile needs --shards and --fresh-profiles')
    if args.shards:
        only = parse_check_names(args.only)
        if args.only and not only:
            raise ValueError('--only names no check')
        full = pack_run_checks() if args.fresh_profiles else CHECKS
        checks, plan, coverage = core_plan(full, args.shards, args.shard_lanes, args.weights, only, args.fresh_profiles)
        if only:
            print(f'::notice title=Partial run::{len({name for name, _ in checks})} of {len({name for name, _ in full})} checks selected; this is not a full pack run', flush=True)
        if args.plan_only:
            weights = load_shard_weights(args.weights)
            default = unmeasured_seconds(weights)
            for s, shard in enumerate(plan):
                print('CORE_SHARD_PLAN', s, [(len(lane['checks']), round(sum(check_seconds(weights, check[1:], default) for check in lane['checks']) / 60, 1), lane['shared_profile']) for lane in shard], flush=True)
            unmeasured = sorted({name for name, _ in checks} - set(weights))
            print('CORE_SHARD_UNMEASURED', json.dumps({'seconds_each': default, 'checks': unmeasured}), flush=True)
            print('CORE_SHARD_COVERAGE', json.dumps(coverage, sort_keys=True), flush=True)
            if os.environ.get('GITHUB_OUTPUT'):
                with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
                    output.write('shards=%s\n' % json.dumps(list(range(len(plan)))))
            return
        if args.verify_shards is not None:
            result = verify_shard_results(checks, plan, args.verify_shards.resolve())
            print('CORE_SHARDS_RESULT', json.dumps(result, sort_keys=True), flush=True)
            report_skipped(result['skipped_checks'], result['checks'])
            if args.fail_on_skip is not None:
                allowed = json.loads(args.fail_on_skip.read_text())['allowed']
                unexpected = unexpected_skips(result['skipped_checks'], allowed)
                print('CORE_UNEXPECTED_SKIPS', json.dumps(unexpected, ensure_ascii=False), flush=True)
                if unexpected:
                    result['failures'].append(f'{len(unexpected)} checks skipped although the pack was given: {[n for n, _ in unexpected]}')
            if result['failures']:
                raise RuntimeError('core shards incomplete or failed: ' + '; '.join(result['failures'])[:4000])
            return
        if args.shard is None or not 0 <= args.shard < len(plan):
            raise ValueError('--shard must name one shard of the plan')
    elif args.shard is not None or args.plan_only or args.verify_shards is not None:
        raise ValueError('--shard, --plan-only and --verify-shards need --shards')
    if args.stage is None or args.godot is None or args.logs is None:
        parser.error('--stage, --godot and --logs are required to run the gate')
    root, target, logs = args.root.resolve(), args.stage.resolve(), args.logs.resolve()
    logs.mkdir(parents=True, exist_ok=True)
    if args.shards:
        receipt = {'shard': args.shard, 'shards': len(plan), 'plan_digest': coverage['digest'],
                   'planned': sum(len(lane['checks']) for lane in plan[args.shard]),
                   'completed': [], 'failures': ['not finished']}
        (logs / SHARD_RESULT).write_text(json.dumps(receipt, indent=1))
    # Only the fresh-profile (pack) run has pack-only checks.
    pack_only = load_pack_only_checks() if args.shards and args.fresh_profiles else {}
    manifest = stage(root, target, pack_only)
    (logs / 'resource-paths.json').write_text(json.dumps(manifest, indent=2))
    print('CORE_RESOURCE_PATHS', len(manifest['files']), sum(r['bytes'] for r in manifest['files']), flush=True)
    if args.prepare_only:
        return
    env = os.environ.copy()
    if not env.get('TWILIGHT_SOURCE_MAP_PACK'):
        raise ValueError('verified current source-map pack is required, never a skip')
    with tempfile.TemporaryDirectory(prefix='twilight-core-') as profile:
        env.update(XDG_DATA_HOME=profile + '/data', XDG_CONFIG_HOME=profile + '/config', XDG_CACHE_HOME=profile + '/cache')
        run([args.godot, '--headless', '--path', str(target), '--editor', '--import', '--quit'], target, logs/'import.txt', env, 1800)
        if args.parse_only:
            # A disposable helper written into the disposable stage only.
            (target / PARSE_ALL_SCRIPT).write_text(PARSE_ALL_SOURCE)
            run([args.godot, '--headless', '--path', str(target), '--script', 'res://' + PARSE_ALL_SCRIPT],
                target, logs/'parse-all.txt', env, 900, 'PARSE_ALL_RESULT')
            print('CORE_PARSE_ALL_OK', flush=True)
            return

        skipped = []
        skipped_lock = Lock()
        guard = None
        if pack_root(args.user_arg) is not None:
            kept = Path(profile) / 'pack-originals'
            kept.mkdir()
            guard = PackGuard(pack_root(args.user_arg), kept)
            print('CORE_PACK_GUARD', len(guard.files), 'files', len(guard.kept), 'kept', flush=True)

        def execute(name, user_args, project, isolate=None):
            # A check listed twice with different arguments needs its own log:
            # sharded lanes can run both variants at once in one directory.
            log_name = check_log_name(name, user_args)
            profile_args = user_args
            user_args = [arg for arg in user_args if arg != EMPTY_PROFILE]
            if name in CHECK_DISPLAY and not env.get('DISPLAY'):
                raise RuntimeError(f'{log_name}.txt: needs an X display (DISPLAY is not set)')
            command = check_command(args.godot, project, name, name in CHECK_DISPLAY)
            user_args = [*user_args, *args.user_arg, *CHECK_EXTRA_ARGS.get(name, [])]
            if user_args:
                command += ['--', *user_args]
            marker = {**pack_only, 'shop_skill_book_contract_cache_test':'SHOP_BOOK_CACHE_RESULT',
                      'general_store_class_filter_test':'GENERAL_STORE_CLASS_FILTER_RESULT',
                      'equipment_packed_scan_test':'EQUIPMENT_PACKED_SCAN_RESULT',
                      'equipment_catalog_scan_test':'EQUIPMENT_CATALOG_SCAN_RESULT',
            'source_preview_copy_free_test':'SOURCE_PREVIEW_COPY_FREE_RESULT',
                      'actor_frame_composite_cache_test':'ACTOR_FRAME_COMPOSITE_CACHE_RESULT',
                      'cooked_actor_pack_test':'COOKED_ACTOR_PACK_RESULT',
                      'cooked_page_prepare_test':'COOKED_PAGE_PREPARE_RESULT',
                      'awakening_body_effect_domain_test':'AWAKENING_BODY_EFFECT_DOMAIN_RESULT',
                      'skill_source_effect_selection_test':'SKILL_SOURCE_EFFECT_SELECTION_RESULT',
                      'source_girtas_screen_copy_guard_test':'SOURCE_GIRTAS_SCREEN_COPY_GUARD',
                      'lobby_spine_android_blend_test':'LOBBY_SPINE_ANDROID_BLEND',
                      'equipment_binding_fusion_test':'EQUIPMENT_BINDING_FUSION_RESULT',
                      'current523_weight_bulk_expansion_test':'WEIGHT_BULK_EXPANSION_RESULT',
                      'cash_install_lookup_scope_test':'CASH_INSTALL_LOOKUP_SCOPE_RESULT',
                      'source523_shop_startup_scope_test':'SHOP_STARTUP_SCOPE_RESULT',
                      'auto_original_action_art_main_test':'AUTO_ORIGINAL_ACTION_ART_RESULT',
                      'skill_condition_notices_main_test':'SKILL_CONDITION_NOTICES_RESULT',
                      'ai_user_critical_effect_main_test':'AI_USER_CRITICAL_EFFECT_RESULT',
                      'ui_fidelity_regression_test':'UI_FIDELITY_RESULT',
                      'original_proc_warrior_main_test':'ORIGINAL_PROC_WARRIOR_RESULT',
                      'rules523_weight_main_test':'RULES523_WEIGHT_RESULT',
                      'rules523_world_main_test':'RULES523_WORLD_RESULT',
                      'rules523_drop0_main_test':'RULES523_DROP0_RESULT',
                      'rules523_procs_main_test':'RULES523_PROCS_RESULT',
                      'rules523_range_main_test':'RULES523_RANGE_RESULT',
                      'rules523_npcattack_main_test':'RULES523_NPCATTACK_RESULT',
                      'rules523_debuffview_main_test':'RULES523_DEBUFFVIEW_RESULT',
                      'gunner_spells523_main_test':'GUNNER_SPELLS523_RESULT',
                      'rules523_newrules_main_test':'RULES523_NEWRULES_RESULT',
                      'rules523_statfx_main_test':'RULES523_STATFX_RESULT',
                      'schedule_gem_start_main_test':'SCHEDULE_PRESETS_MAIN_RESULT',
                      'schedule_every_ground_main_test':'SCHEDULE_PRESETS_MAIN_RESULT',
                      'schedule_adena_spend_main_test':'SCHEDULE_PRESETS_MAIN_RESULT',
                      'schedule_away_stop_main_test':'SCHEDULE_PRESETS_MAIN_RESULT',
                      'patch523_native_population_main_test':'PATCH523_NATIVE_POPULATION_RESULT',
                      'auto_hunting523_main_ui_test':'AUTO_HUNT523_MAIN_RESULT',
                      'auto_hunting523_local_main_test':'AUTO_HUNT_LOCAL_MAIN_RESULT',
                      'death523_main_test':'DEATH523_MAIN_RESULT',
                      'auto_hunting523_gem_main_test':'AUTO_HUNT_GEM_MAIN_RESULT',
                      'monsterbook523_local_game_test':'MONSTERBOOK523_LOCAL_GAME_RESULT',
                      'skill_original_effects_main_test':'SKILL_ORIGINAL_EFFECTS_RESULT',
                      'skill_card_stages_main_test':'SKILL_CARD_STAGES_RESULT',
                      'skill_level_keep_main_test':'SKILL_LEVEL_KEEP_RESULT',
                      'rules523_weaponrange_main_test':'RULES523_WEAPONRANGE_RESULT',
                      'rules523_consum_main_test':'RULES523_CONSUM_RESULT',
                      'rules523_worn_main_test':'RULES523_WORN_RESULT',
                      'pvp_card_collection_main_test':'PVP_CARD_COLLECTION_RESULT',
                      'item_book_pvp_main_test':'ITEM_BOOK_PVP_RESULT',
                      'static_field_original_main_test':'STATIC_FIELD_RESULT',
                      'box_substitute_retired_main_test':'BOX_SUBSTITUTE_RETIRED_RESULT',
                      'original_proc_elf_main_test':'ORIGINAL_PROC_ELF_RESULT',
                      'reaper_card_skills_main_test':'REAPER_CARD_SKILLS_RESULT',
                      'rules523_collect_main_test':'RULES523_COLLECT_RESULT',
                      'unread_item_names_main_test':'UNREAD_ITEM_NAMES_RESULT',
                      'use_success_text_main_test':'USE_SUCCESS_TEXT_RESULT',
                      'speed_group_single_main_test':'SPEED_GROUP_RESULT',
                      'held_passives_original_main_test':'HELD_PASSIVE_RESULT',
                      'original_proc_berserker_main_test':'ORIGINAL_PROC_BERSERKER_RESULT',
                      'basic_passives_original_main_test':'BASIC_PASSIVE_RESULT',
                      'ground_loot_system_test':'GROUND_LOOT_SYSTEM_RESULT',
                      'source523_shop_runtime_test':'SOURCE523_SHOP_RUNTIME_RESULT',
                      'relic_spell_remaining_main_test':'RELIC_SPELL_REMAINING_MAIN_RESULT',
                      'relic_spell_effects_main_test':'RELIC_SPELL_EFFECT_MAIN_RESULT',
                      'window_text_details_main_test':'WINDOW_TEXT_RESULT',
                      'power_saving_mode_main_test':'POWER_SAVING_RESULT',
                      'original_proc_reaper_main_test':'ORIGINAL_PROC_REAPER_RESULT',
                      'current523_reward_bag_retention_test':'CURRENT523_REWARD_BAG_RETENTION_RESULT',
                      'quest_reward_bag_stacks_test':'QUEST_REWARD_BAG_STACKS_RESULT',
                      'inventory_acquisition_notice_identity_test':'INVENTORY_ACQUISITION_NOTICE_IDENTITY_RESULT',
                      'current523_definition_row_lookup_test':'CURRENT523_DEFINITION_ROW_LOOKUP_RESULT',
                      'original_storable_relic_unlock_gate_test':'ORIGINAL_STORABLE_RELIC_UNLOCK_RESULT',
                      'current523_npc_input_projection_test':'NPC_INPUT_PROJECTION_RESULT',
                      'current523_npc_catalog_publish_test':'NPC_CATALOG_PUBLISH_RESULT',
                      'current523_npc_actor_projection_cache_test':'NPC_ACTOR_PROJECTION_CACHE_RESULT',
                      'current523_npc_relation_index_test':'NPC_RELATION_INDEX_RESULT',
                      'source523_town_npc_bodies_test':'SOURCE523_TOWN_NPC_BODIES_RESULT', 'town_npc_regions_store_test':'TOWN_NPC_REGIONS_STORE_RESULT',
                      'npc_direct_open_test':'NPC_DIRECT_OPEN_RESULT',
                      'town_npc_far_tap_main_test':'TOWN_NPC_FAR_TAP_RESULT',
                      'current523_map_images_test':'CURRENT523_MAP_IMAGES_RESULT',
                      'monster_context_shared_lookup_test':'MONSTER_CONTEXT_SHARED_LOOKUP_RESULT',
                      'merchant_cart_weight_main_test':'MERCHANT_CART_WEIGHT_RESULT',
                      'shop_while_hunting_main_test':'SHOP_WHILE_HUNTING_RESULT',
                      'world_tree_craft_main_test':'WORLD_TREE_CRAFT_RESULT',
                      'save_refusal_recovers_main_test':'SAVE_REFUSAL_RESULT',
                      'reconnect_vitals_main_test':'RECONNECT_VITALS_RESULT',
                      'field_hotspots523_test':'FIELD_HOTSPOTS_RESULT',
                      'past_talking_island_main_test':'PAST_ISLAND_RESULT',
                      'field_hotspot_landing_main_test':'HUNT_LIVE_RESULT',
                      'field_hotspots523_instant_test':'FIELD_HOTSPOT_INSTANT_RESULT',
                      'field_hotspots523_main_test':'FIELD_HOTSPOT_MAIN_RESULT',
                      'original_proc_thunder_main_test':'ORIGINAL_PROC_THUNDER_RESULT',
                      'missing_original_skills_main_test':'MISSING_ORIGINAL_SKILLS_RESULT',
                      'field_hotspots523_beside_main_test':'FIELD_HOTSPOT_BESIDE_RESULT',
                      'kent_siege_main_test':'KENT_SIEGE_RESULT',
                      'kent_castle_war_main_test':'KENT_CASTLE_WAR_RESULT',
                      'skill_event_pictures_main_test':'SKILL_EVENT_PICTURES_RESULT',
                      'kent_castle_benefits_main_test':'KENT_CASTLE_BENEFITS_RESULT',
                      'equipment_rules_packed_test':'EQUIPMENT_RULES_PACKED_RESULT',
                      'dungeon_time_spent_main_test':'DUNGEON_TIME_SPENT_RESULT',
                      'clan_raid_weekly_main_test':'CLAN_RAID_WEEKLY_RESULT',
                      'dungeon_boss_rules523_main_test':'DUNGEON_BOSS_RULES_RESULT',
                      'vanguard_weak_flying_main_test':'VANGUARD_WEAK_FLYING_RESULT',
                      'land_time_every_way_main_test':'LAND_TIME_RESULT',
                      'target_body_main_test':'BODY_TARGET_RESULT',
                      'current523_spawn_frame_budget_test':'CURRENT523_SPAWN_FRAME_BUDGET_RESULT',
                      'current523_compact_records_test':'CURRENT523_COMPACT_RECORDS_RESULT',
                      'reference_sp2_packed_tables_test':'REFERENCE_SP2_PACKED_TABLES_RESULT',
                      'item_icon_bless_variant_test':'ITEM_ICON_BLESS_VARIANT_RESULT',
                      'bag_wallet_icon_test':'BAG_WALLET_ICON_RESULT',
                      'catalog_original_identity_test':'CATALOG_ORIGINAL_IDENTITY_RESULT',
                      'return_scroll_original_identity_test':'RETURN_SCROLL_IDENTITY_RESULT',
                      'joystick_stalled_center_tap_main_test':'JOYSTICK_STALLED_TAP_RESULT',
                      'player_turnback_main_test':'PLAYER_TURNBACK_RESULT',
                      'original_proc_rune_main_test':'ORIGINAL_PROC_RUNE_RESULT',
                      'optional_role_probe_memo_test':'OPTIONAL_ROLE_PROBE_MEMO_RESULT',
                      'source_body_view_recovery_test':'SOURCE_BODY_VIEW_RECOVERY_RESULT',
                      'monster_without_picture_test':'MONSTER_WITHOUT_PICTURE_RESULT',
                      'far_monsters_return_main_test':'FAR_MONSTERS_RETURN_RESULT',
                      'summon_helpers_wait_test':'SUMMON_HELPERS_WAIT_RESULT',
                      'kaspa_elder_ground_main_test':'KASPA_ELDER_GROUND_RESULT',
                      'cook_npc_hit_absent_filter_test':'COOK_NPC_HIT_ABSENT_FILTER_RESULT',
                      'cook_town_npc_job_test':'COOK_TOWN_NPC_JOB_RESULT',
                      'table_effect_sprites523_test':'TABLE_EFFECT_SPRITES523_RESULT',
                      'spawn_kind_share_test':'SPAWN_KIND_SHARE_RESULT',
                      'bodiless_npc_spawn_test':'BODILESS_NPC_SPAWN_RESULT',
                      'bodiless_quest_goals_complete_test':'BODILESS_QUEST_GOALS_RESULT',
                      'definition_store_format_test':'DEFINITION_STORE_FORMAT_RESULT',
                      'original_index_bytes_test':'ORIGINAL_INDEX_BYTES_RESULT',
                      'current523_bake_cache_atomic_test':'BAKE_CACHE_ATOMIC_RESULT',
                      'startup_bake_pack_test':'STARTUP_BAKE_PACK_RESULT',
                      'warehouse_wallet_currency_main_test':'WAREHOUSE_WALLET_RESULT',
                      'startup_bake_carry_test':'STARTUP_BAKE_CARRY_RESULT',
                      'startup_seed_cleanup_test':'STARTUP_SEED_CLEANUP_RESULT',
                      'names_tokens_exchange_main_test':'NAMES_TOKENS_RESULT',
                      'startup_seed_adoption_test':'STARTUP_SEED_ADOPTION_RESULT',
                      'startup_seed_device_missed_tables_test':'STARTUP_SEED_DEVICE_MISSED_RESULT',
                      'world_boot_frames_test':'WORLD_BOOT_FRAMES_RESULT',
                      'selection_trail_polygon_test':'SELECTION_TRAIL_POLYGON_RESULT',
                      'npc_own_destination_main_test':'NPC_OWN_DESTINATION_RESULT',
                      'scattered_landing523_main_test':'SCATTERED_LANDING_RESULT',
                      'npc_effect_budget523_test':'NPC_EFFECT_BUDGET523_RESULT',
                      'portal_cells523_census_test':'PORTAL_CELLS523_RESULT',
                      'competition_dungeon523_test':'COMPETITION_DUNGEON523_RESULT',
                      'tower_village_first_main_test':'TOWER_VILLAGE_FIRST_RESULT',
                      'tower_schedule_scroll_main_test':'TOWER_SCHEDULE_SCROLL_RESULT',
                      'schedule_bought_scroll_main_test':'SCHEDULE_PRESETS_MAIN_RESULT',
                      'original_boss_presence_main_test':'ORIGINAL_BOSS_PRESENCE_RESULT',
                      'girtas_raid523_main_test':'GIRTAS_RAID_RESULT',
                      'domination_stones523_main_test':'DOMINATION_STONES_RESULT',
                      'domination_stone_restart_main_test':'DOMINATION_STONE_RESTART_RESULT',
                      'dungeon_card_list_main_test':'DUNGEON_CARD_LIST_RESULT',
                      'castle_sieges523_main_test':'CASTLE_SIEGES_RESULT',
                      'siege_spell_ban_main_test':'SIEGE_SPELL_BAN_RESULT',
                      'boss_route_main_test':'BOSS_ROUTE_RESULT',
                      'boss_change_target_main_test':'BOSS_CHANGE_TARGET_RESULT',
                      'original_second_form_main_test':'ORIGINAL_SECOND_FORM_RESULT',
                      'current523_source_portal_walk_main_test':'CURRENT523_SOURCE_PORTAL_WALK_MAIN_RESULT',
                      'town_npc_special_dungeon_main_test':'TOWN_NPC_SPECIAL_DUNGEON_RESULT',
                      'world_load_game_frames_test':'WORLD_LOAD_GAME_FRAMES_RESULT',
                      'login_saved_spot_main_test':'LOGIN_SAVED_SPOT_RESULT',
                      'original_proc_venom_main_test':'ORIGINAL_PROC_VENOM_RESULT',
                      'world_load_split_states_main_test':'WORLD_LOAD_SPLIT_STATES_RESULT',
                      'card_gacha_reopen_frames_test':'CARD_GACHA_REOPEN_RESULT',
                      'manual_item_use_pacing_main_test':'MANUAL_ITEM_USE_PACING_RESULT',
                      'craft_bag_weight_main_test':'CRAFT_BAG_WEIGHT_RESULT', 'coin_pot_touch_main_test':'COIN_POT_TOUCH_RESULT',
                      'craft_button_reason_main_test':'CRAFT_BUTTON_REASON_RESULT',
                      'boot_rss_attribution_test':'BOOT_RSS_ATTRIBUTION_RESULT',
                      'boot_rss_detail_tables_check_test':'BOOT_RSS_DETAIL_RESULT',
                      'loading_tables_memo_test':'LOADING_TABLES_MEMO_RESULT',
                      'system_font_memory_main_test':'SYSTEM_FONT_MEMORY_RESULT',
                      'boot_loading_path_memory_main_test':'BOOT_LOADING_MEMORY_RESULT',
                      'startup_seed_pack_adoption_test':'SEED_PACK_ADOPTION_RESULT',
                      'built_in_startup_data_test':'BUILT_IN_STARTUP_DATA_RESULT',
                      'startup_optional_ui_test':'STARTUP_OPTIONAL_UI_RESULT',
                      'window_script_warm_test':'WINDOW_SCRIPT_WARM_RESULT',
                      'definition_used_tables_test':'DEFINITION_USED_TABLES_RESULT',
                      'frame_hitch_draws_test':'FRAME_HITCH_DRAWS_RESULT',
                      'frame_hitch_probe_alive_test':'FRAME_HITCH_PROBE_ALIVE_RESULT', 'inventory_build_memory_probe_test':'INVENTORY_BUILD_MEMORY_RESULT',
                      'icon_slot_contract_reuse_test':'ICON_SLOT_CONTRACT_REUSE_RESULT',
                      'source_layout_facts_test':'SOURCE_LAYOUT_FACTS_RESULT',
                      'ain_hud_report_field_test':'AIN_HUD_FIELD_RESULT',
                      'card_gacha_face_rebind_test':'CARD_GACHA_FACE_REBIND_RESULT',
                      'world_render_scale_test':'WORLD_RENDER_SCALE_RESULT',
                      'solvent_target_dead_bag_main_test':'SOLVENT_TARGET_BAG_RESULT',
                      'field_camera_scale_test':'FIELD_CAMERA_SCALE_RESULT',
                      'spawn_pacing_detail_window_test':'SPAWN_PACING_DETAIL_RESULT',
                      'error_record_test':'ERROR_RECORD_RESULT',
                      'rows_matching_index_test':'ROWS_MATCHING_INDEX_RESULT', 'hot_checks_test':'HOT_CHECKS_RESULT', 'kill_path_test':'KILL_PATH_RESULT', 'hunt_event_index_test':'HUNT_EVENT_INDEX_RESULT', 'ai_users_test':'AI_USERS_RESULT', 'pvp_only_pve_damage_test':'PVP_ONLY_PVE_DAMAGE_RESULT', 'map_usage_cost_test':'MAP_USAGE_COST_RESULT', 'map_usage_async_test':'MAP_USAGE_ASYNC_RESULT', 'previous_save_check_test':'PREVIOUS_SAVE_CHECK_RESULT', 'cooked_effect_index_test':'COOKED_EFFECT_INDEX_RESULT', 'ui_scope_cache_test':'UI_SCOPE_CACHE_RESULT', 'frame_plan_limit_test':'FRAME_PLAN_LIMIT_RESULT',
                      'quest_payload_original_rows_test':'QUEST_PAYLOAD_ROWS_RESULT',
                      'inventory_instance_order_test':'INVENTORY_INSTANCE_ORDER_RESULT',
                      'item_instance_sync_skip_test':'ITEM_INSTANCE_SYNC_SKIP_RESULT',
                      'potion_use_signature_main_test':'POTION_USE_SIGNATURE_RESULT',
                      'definition_archive_resolve_once_test':'DEFINITION_ARCHIVE_RESOLVE_ONCE_RESULT',
                      'possession_lands_per_class_test':'POSSESSION_LANDS_PER_CLASS_RESULT',
                      'save_trim_memo_test':'SAVE_TRIM_MEMO_RESULT',
                      'resume_saved_spot_lands_main_test':'RESUME_SAVED_SPOT_RESULT',
                      'trade_box_hitch_budget_test':'TRADE_BOX_HITCH_BUDGET_RESULT',
                      'preadmit_map_kinds_test':'PREADMIT_MAP_KINDS_RESULT', 'drop_membership_prewarm_test':'DROP_MEMBERSHIP_PREWARM_RESULT',
                      'map_entry_work_test':'MAP_ENTRY_WORK_RESULT',
                      'map_transition_entry_budget_test':'MAP_TRANSITION_ENTRY_BUDGET_RESULT',
                      'field_population_scope_pin_test':'FIELD_POPULATION_SCOPE_PIN_RESULT',
                      'trial_tower_closed_main_test':'TRIAL_TOWER_CLOSED_RESULT',
                      'summit_scroll_drop_main_test':'SUMMIT_SCROLL_RESULT',
                      'map_spawn_original_rules_test':'MAP_SPAWN_ORIGINAL_RULES_RESULT',
                      'dark_training_monsters_main_test':'DARK_TRAINING_RESULT',
                      'original_skill_catalog_runtime_test':'ORIGINAL_SKILL_CATALOG_RUNTIME_RESULT',
                      'map_skill_given_spell_test':'MAP_SKILL_GIVEN_SPELL_RESULT',
                      'boss_body_prewarm_test':'BOSS_BODY_PREWARM_RESULT',
                      'boss_first_picture_test':'BOSS_FIRST_PICTURE_RESULT',
                      'shop_draw_keypad_max_main_test':'SHOP_DRAW_KEYPAD_MAX_RESULT',
                      'boss_body_visual_test':'BOSS_BODY_VISUAL_RESULT',
                      'stationary_boss_combat_test':'STATIONARY_BOSS_RESULT',
                      'auto_hunt_busy_field_profile_test':'AUTO_HUNT_PROFILE_RESULT',
                      'android_critical_effect_field_main_test':'ANDROID_CRITICAL_EFFECT_FIELD_MAIN_RESULT',
                      'small_obstacle_pass_test':'SMALL_OBSTACLE_PASS_RESULT',
                      'small_obstacle_worker_test':'SMALL_OBSTACLE_WORKER_RESULT',
                      'small_obstacle_walk_main_test':'SMALL_OBSTACLE_WALK_RESULT',
                      'tower_walls_main_test':'TOWER_WALLS_RESULT',
                      'auto_hunt_stall_watch_test':'AUTO_HUNT_STALL_WATCH_RESULT',
                      'auto_hunt_obstacle_stall_main_test':'AUTO_HUNT_OBSTACLE_RESULT',
                      'original_actor_cell_origin_test':'ORIGINAL_ACTOR_CELL_ORIGIN_RESULT',
                      'walk_exact_diagonal_leg_test':'WALK_EXACT_DIAGONAL_RESULT',
                      'critical_effect_undrawn_notice_test':'CRITICAL_UNDRAWN_NOTICE_RESULT',
                      'critical_effect_pixels_gl_test':'CRITICAL_EFFECT_PIXELS_RESULT',
                      'content_reward_items_usable_main_test':'CONTENT_REWARD_RESULT',
                      'critical_screen_probe_gl_test':'CRITICAL_SCREEN_PROBE_RESULT',
                      'critical_screen_probe_covered_gl_test':'CRITICAL_SCREEN_PROBE_COVERED_RESULT',
                      'crash_trail_test':'CRASH_TRAIL_RESULT',
                      'town_npc_advance_budget_test':'TOWN_NPC_ADVANCE_RESULT',
                      'town_npc_idle_due_test':'TOWN_NPC_IDLE_DUE_RESULT',
                      'hud_card_state_publish_test':'HUD_CARD_STATE_PUBLISH_RESULT',
                      'frame_hitch_heartbeat_cost_test':'FRAME_HITCH_HEARTBEAT_COST_RESULT',
                      'source_text_same_test':'SOURCE_TEXT_SAME_RESULT',
                      'meta_default_guard_test':'META_DEFAULT_GUARD_RESULT',
                      'pass_attendance_progress_main_test':'PASS_ATTENDANCE_RESULT',
                      'source_combat_targets_test':'SOURCE_COMBAT_TARGETS_RESULT',
                      'combat_cost_registration_test':'COMBAT_COST_REGISTRATION_RESULT',
                      'spell_group_bound_memo_test':'SPELL_GROUP_BOUND_MEMO_RESULT',
                      'skill_source_cooldown523_test':'SKILL_SOURCE_COOLDOWN523_RESULT',
                      'skill_success_explosion_test':'SKILL_SUCCESS_EXPLOSION_RESULT',
                      'effects_cooked_only_on_phone_test':'EFFECTS_COOKED_ONLY_RESULT',
                      'frame_scan_reductions_test':'FRAME_SCAN_REDUCTIONS_RESULT', 'skill_draw_level_map_test':'SKILL_DRAW_LEVEL_MAP_RESULT', 'incremental_checks_test':'INCREMENTAL_CHECKS_RESULT', 'locked_bag_records_test':'LOCKED_BAG_RECORDS_RESULT', 'staged_bag_share_main_test':'STAGED_BAG_SHARE_RESULT', 'bag_change_publish_main_test':'BAG_CHANGE_PUBLISH_RESULT', 'bag_tap_repaint_main_test':'BAG_TAP_REPAINT_RESULT', 'bag_digest_test':'BAG_DIGEST_RESULT', 'combination_name_count_test':'COMBINATION_NAME_COUNT_RESULT', 'combination_archive_sha_test':'COMBINATION_ARCHIVE_SHA_RESULT', 'combination_owned_items_main_test':'COMBINATION_OWNED_ITEMS_RESULT', 'save_json_test':'SAVE_JSON_RESULT', 'save_worker_shared_record_test':'SAVE_WORKER_SHARED_RECORD_RESULT', 'static_index_bake_test':'STATIC_INDEX_BAKE_RESULT',
                      'ui_hidden_loop_pause_test':'UI_HIDDEN_LOOP_PAUSE_RESULT',
                      'enhance_results_main_test':'ENHANCE_RESULTS_RESULT',
                      'flash_sonic_leap_main_test':'FLASH_SONIC_LEAP_RESULT',
                      'elf_phoenix_overheat_main_test':'ELF_PHOENIX_OVERHEAT_RESULT',
                      'skills_own_class_scan_test':'SKILLS_OWN_CLASS_SCAN_RESULT',
                      'class_scan_memos_test':'CLASS_SCAN_MEMOS_RESULT',
                      'settings_quickpage_main_test':'SETTINGS_QUICKPAGE_RESULT',
                      'verified_file_memo_test':'VERIFIED_FILE_MEMO_RESULT',
                      'memory_pressure_budgets_test':'MEMORY_PRESSURE_BUDGETS_RESULT', 'memory_map_report_test':'MEMORY_MAP_REPORT_RESULT', 'kept_table_sharing_test':'KEPT_TABLE_SHARING_RESULT', 'script_parse_memory_test':'SCRIPT_PARSE_MEMORY_RESULT',
                      'population_park_far_slots_test':'POPULATION_PARK_FAR_SLOTS_RESULT',
                      'map_area_visible_rows_test':'MAP_AREA_VISIBLE_ROWS_RESULT',
                      'gacha_restage_dealt_test':'GACHA_RESTAGE_DEALT_RESULT',
                      'cooked_boss_look_ahead_test':'COOKED_BOSS_AHEAD_RESULT',
                      'shop_server_set_memo_test':'SHOP_SERVER_SET_MEMO_RESULT',
                      'packed_rare_tables_test':'PACKED_RARE_TABLES_RESULT',
                      'card_draw_stacked_taps_test':'CARD_DRAW_STACKED_TAPS_RESULT',
                      'chance_craft_owned_result_main_test':'CHANCE_CRAFT_RESULT',
                      'source_common_chrome_tint_test':'SOURCE_COMMON_CHROME_TINT',
                      'skill_material_engraved_main_test':'SKILL_MATERIAL_ENGRAVED_RESULT',
                      'skill_material_bag_share_main_test':'SKILL_MATERIAL_SHARE_RESULT',
                      'use_refusal_text_main_test':'USE_REFUSAL_TEXT_RESULT',
                      'skill_area_target_scan_test':'SKILL_AREA_TARGET_SCAN_RESULT',
                      'skill_area_combat_main_test':'SKILL_AREA_COMBAT_MAIN_RESULT',
                      'skill_impact_work_test':'SKILL_IMPACT_WORK_RESULT',
                      'hud_publish_worn_scope_main_test':'HUD_PUBLISH_WORN_RESULT',
                      'second_tick_worn_main_test':'HUD_PUBLISH_WORN_RESULT',
                      'self_heal_publish_main_test':'SELF_HEAL_PUBLISH_RESULT',
                      'aimed_cast_publish_main_test':'AIMED_CAST_PUBLISH_RESULT',
                      'player_hit_worn_hold_main_test':'PLAYER_HIT_WORN_HOLD_RESULT',
                      'impact_stat_keep_main_test':'PLAYER_HIT_WORN_HOLD_RESULT',
                      'kill_publish_next_frame_main_test':'KILL_PUBLISH_RESULT',
                      'worn_sums_main_test':'PLAYER_HIT_WORN_HOLD_RESULT',
                      'rules523_slots_main_test':'RULES523_SLOTS_RESULT',
                      'freed_effect_lists_main_test':'FREED_EFFECT_LISTS_RESULT',
                      'monster_quiet_frame_main_test':'MONSTER_QUIET_FRAME_RESULT',
                      'hit_skill_walks_main_test':'PLAYER_HIT_WORN_HOLD_RESULT',
                      'combat_skill_pass_main_test':'COMBAT_SKILL_PASS_RESULT', 'source523_combat_feedback_main_test':'COMBAT_FEEDBACK_MAIN_RESULT', 'frame_hitch_boss_save_marks_main_test':'FRAME_HITCH_MARKS_RESULT', 'combat_first_hit_after_change_main_test':'COMBAT_FIRST_HIT_RESULT', 'boss_mark_reuse_main_test':'BOSS_MARK_REUSE_RESULT', 'boss_spawn_admission_reuse_main_test':'BOSS_SPAWN_ADMISSION_RESULT',
                      'bag_substitute_index_test':'BAG_SUBSTITUTE_INDEX_RESULT',
                      'content_window_actions_main_test':'CONTENT_WINDOW_RESULT',
                      'normal_hit_roll_scope_test':'NORMAL_HIT_SCOPE_RESULT',
                      'compiled_record_cache_main_test':'COMPILED_RECORD_CACHE_RESULT',
                      'protection_owner_contract_test':'PROTECTION_OWNER_CONTRACT_RESULT',
                      'release_build_flags_test':'RELEASE_BUILD_FLAGS_RESULT',
                      'current523_native_registration_scope_test':'CURRENT523_NATIVE_REGISTRATION_SCOPE_RESULT',
                      'loading_profile_route_test':'LOADING_PROFILE_ROUTE_RESULT',
                      'loading_progress_test':'LOADING_PROGRESS_RESULT',
                      'skill_costs_summon_certificate_main_test':'SKILL_COSTS_RESULT',
                      'item_appellation_effects_main_test':'ITEM_APPELLATION_EFFECTS_RESULT',
                      'loading_screen_test':'LOADING_SCREEN_RESULT',
                      'source_loading_scope_test':'SOURCE_LOADING_SCOPE_RESULT',
                      'verified_stamps_test':'VERIFIED_STAMPS_RESULT',
                      'skill_source_direct_bake_test':'SKILL_SOURCE_DIRECT_BAKE_RESULT',
                      'native_template_intern_test':'NATIVE_TEMPLATE_INTERN_RESULT',
                      'cash_install_template_base_test':'CASH_TEMPLATE_BASE_RESULT',
                      'loading_world_readiness_test':'LOADING_WORLD_READINESS_RESULT',
                      'player_notice_wording_main_test':'PLAYER_NOTICE_RESULT',
                      'dungeon_loading_test':'DUNGEON_LOADING_RESULT',
                      'source523_prebake_job_test':'SOURCE523_PREBAKE_JOB_RESULT',
                      'source523_prebake_handoff_test':'SOURCE523_PREBAKE_HANDOFF_RESULT',
                      'source_native_attachment_bank_test':'SOURCE_NATIVE_ATTACHMENT_BANK',
                      'source_clothes_prefix_bank_test':'SOURCE_CLOTHES_PREFIX_BANK',
                      'source_attachment_instance_identity_test':'SOURCE_ATTACHMENT_INSTANCE_IDENTITY_RESULT',
                      'source_subslot_attachment_retry_test':'SOURCE_SUBSLOT_ATTACHMENT_RETRY_RESULT',
                      'source_sp2_cell_plan_test':'SOURCE_SP2_CELL_PLAN_RESULT',
                      'source_attachment_attributes_test':'SOURCE_ATTACHMENT_ATTRIBUTES',
                      'source_attachment_attribute_binding_test':'SOURCE_ATTACHMENT_ATTRIBUTE_BINDING',
                      'source_attachment_render_projection_test':'SOURCE_ATTACHMENT_RENDER_PROJECTION',
                      'source_effect_attachment_anchor_test':'SOURCE_EFFECT_ATTACHMENT_ANCHOR',
                      'source_npc_effect_anchor_test':'SOURCE_NPC_EFFECT_ANCHOR_RESULT',
                      'source_presentation_attachment_guard_test':'SOURCE_PRESENTATION_ATTACHMENT_GUARD',
                      'source_sp2_compositor_test':'SOURCE_SP2_COMPOSITOR',
                      'source_multiply_blend_test':'SOURCE_MULTIPLY_BLEND_RESULT',
                      'character_account_store_test':'CHARACTER_ACCOUNT_STORE_RESULT',
                      'account_selected_state_once_test':'ACCOUNT_SELECTED_STATE_ONCE_RESULT',
                      'save_path_cost_test':'SAVE_PATH_COST_RESULT',
                      'automatic_save_schedule_test':'AUTOMATIC_SAVE_SCHEDULE_RESULT',
                      'play_save_window_test':'PLAY_SAVE_WINDOW_RESULT',
                      'transaction_background_save_test':'TRANSACTION_BACKGROUND_SAVE_RESULT',
                      'save_sync_paths_background_test':'SAVE_SYNC_PATHS_BACKGROUND_RESULT',
                      'ownership_revision_check_test':'OWNERSHIP_REVISION_CHECK_RESULT',
                      'staged_ownership_proof_test':'STAGED_OWNERSHIP_PROOF_RESULT',
                      'shop_shared_bag_main_test':'SHOP_SHARED_BAG_RESULT',
                      'shop_under_draw_screen_main_test':'SHOP_UNDER_DRAW_SCREEN_RESULT',
                      'use_precheck_full_scan_test':'USE_PRECHECK_FULL_SCAN_RESULT',
                      'receipt_verdict_memo_test':'RECEIPT_VERDICT_MEMO_RESULT',
                      'pickup_candidate_alias_test':'PICKUP_CANDIDATE_ALIAS_RESULT',
                      'full_disk_save_test':'FULL_DISK_SAVE_RESULT',
                      'full_disk_settings_test':'FULL_DISK_SETTINGS_RESULT',
                      'scripts_before_update_test':'SCRIPTS_BEFORE_UPDATE_RESULT',
                      'save_background_test':'SAVE_BACKGROUND_RESULT',
                      'background_writer_identity_test':'BACKGROUND_WRITER_IDENTITY_RESULT',
                      'warehouse_busy_retry_test':'WAREHOUSE_BUSY_RETRY_RESULT',
                      'warehouse_item_forms_main_test':'WAREHOUSE_ITEM_FORMS_RESULT',
                      'clan_merchant_ticket_main_test':'CLAN_MERCHANT_TICKET_RESULT',
                      'save_owned_snapshot_test':'SAVE_OWNED_SNAPSHOT_RESULT',
                      'save_snapshot_budget_test':'SAVE_SNAPSHOT_BUDGET_RESULT',
                      'save_kept_rows_main_test':'SAVE_KEPT_ROWS_RESULT',
                      'stage5_save_compatibility_test':'STAGE5_SAVE_COMPATIBILITY_RESULT',
                      'account_save_reuse_main_test':'ACCOUNT_SAVE_REUSE_RESULT',
                      'dormant_records_slim_main_test':'DORMANT_RECORDS_SLIM_RESULT',
                      'ground_drop_frame_budget_test':'GROUND_DROP_FRAME_BUDGET_RESULT',
                      'background_save_shop_sha_test':'BACKGROUND_SAVE_SHOP_SHA_RESULT',
                      'character_lobby_test':'CHARACTER_LOBBY_RESULT',
                      'release_boot_screens_developer_text_test':'RELEASE_BOOT_SCREENS_RESULT',
                      'native_touch_line_edit_test':'NATIVE_TOUCH_LINE_EDIT_RESULT',
                      'lobby_pack_installer_test':'LOBBY_PACK_INSTALLER_RESULT',
                      'lobby_pack_install_dialog_test':'LOBBY_PACK_DIALOG_RESULT',
                      'character_save_profile_test':'CHARACTER_SAVE_PROFILE_RESULT',
                      'character_lobby_source_catalog_test':'CHARACTER_LOBBY_SOURCE_CATALOG_RESULT',
                      'character_lobby_source_selection_test':'CHARACTER_LOBBY_SOURCE_SELECTION_RESULT',
                      'character_lobby_presentation_test':'CHARACTER_LOBBY_PRESENTATION_RESULT',
                      'character_spine_mesh_player_test':'CHARACTER_SPINE_MESH_PLAYER_RESULT',
                      'character_spine_mesh_factory_test':'CHARACTER_SPINE_MESH_FACTORY_RESULT',
                      'equipment_collection_native_identity_test':'EQUIPMENT_COLLECTION_NATIVE_IDENTITY_RESULT',
                      'character_account_route_main_test':'CHARACTER_ACCOUNT_ROUTE_MAIN_RESULT',
                      'refused_save_list_main_test':'REFUSED_SAVE_LIST_RESULT',
                      'character_account_field_save_test':'ACCOUNT_FIELD_SAVE_RESULT',
                      'reference_sp2_asset_sharing_test':'REFERENCE_SP2_ASSET_SHARING_RESULT',
                      'reference_sp2_load_memo_test':'REFERENCE_SP2_LOAD_MEMO_RESULT',
                      'reference_sp2_shared_exclusions_test':'REFERENCE_SP2_SHARED_EXCLUSIONS_RESULT',
                      'reference_sp2_hot_recheck_test':'REFERENCE_SP2_HOT_RECHECK_RESULT',
                      'reference_sp2_attribute_memo_test':'REFERENCE_SP2_ATTRIBUTE_MEMO_RESULT',
                      'reference_sp2_parsed_payload_test':'REFERENCE_SP2_PARSED_PAYLOAD_RESULT',
                      'boot_progress_log_test':'BOOT_PROGRESS_LOG_RESULT',
                      'source523_texture_cache_test':'SOURCE523_TEXTURE_CACHE_RESULT',
                      'sp2_parse_cache_test':'SP2_PARSE_CACHE_RESULT',
                      'sp2_block_copy_test':'SP2_BLOCK_COPY_RESULT',
                      'current523_sp2_frame_renderer_test':'CURRENT523_SP2_FRAME_RENDERER_RESULT',
                      'original_ui_bake_key_test':'ORIGINAL_UI_BAKE_KEY_RESULT',
                      'spawn_setup_trace_test':'SPAWN_SETUP_TRACE_RESULT',
                      'boss_catalog_admission_test':'BOSS_CATALOG_ADMISSION_RESULT',
                      'frame_hitch_log_test':'FRAME_HITCH_LOG_RESULT',
                      'frame_hitch_draw_phases_test':'FRAME_HITCH_DRAW_PHASES_RESULT',
                      'window_content_counts_main_test':'WINDOW_CONTENT_COUNTS_RESULT',
                      'performance_report_session_test':'PERFORMANCE_REPORT_RESULT',
                      'performance_report_critical_exit_test':'PERFORMANCE_REPORT_CRITICAL_EXIT_RESULT',
                      'capped_history_compaction_test':'CAPPED_HISTORY_COMPACTION_RESULT',
                      'save_backup_marker_roundtrip_test':'SAVE_BACKUP_MARKER_RESULT',
                      'frame_hot_paths_test':'FRAME_HOT_PATHS_RESULT',
                      'bounded_weak_lru_test':'BOUNDED_WEAK_LRU_RESULT',
                      'static_cache_compaction_test':'STATIC_CACHE_COMPACTION_RESULT',
                      'unread_fields_dropped_test':'UNREAD_FIELDS_DROPPED_RESULT',
                      'source523_image_pack_texture_cache_test':'SOURCE523_IMAGE_PACK_TEXTURE_CACHE_RESULT',
                      'current523_definition_stream_test':'CURRENT523_DEFINITION_STREAM_RESULT',
                      'current523_native_register_bounded_test':'CURRENT523_NATIVE_REGISTER_BOUNDED_RESULT',
                      'original_ui_page_cache_test':'ORIGINAL_UI_PAGE_CACHE_RESULT',
                      'original_ui_page_cook_test':'ORIGINAL_UI_PAGE_COOK_RESULT',
                      'original_ui_frame_cook_test':'ORIGINAL_UI_FRAME_COOK_RESULT',
                      'original_ui_pack_memory_lifecycle_test':'ORIGINAL_UI_PACK_MEMORY_RESULT',
                      'original_ui_pack_particle_cache_test':'ORIGINAL_UI_PARTICLE_RESERVE_RESULT',
                      'source_bitmap_text_updates_test':'SOURCE_BITMAP_TEXT_UPDATES_RESULT',
                      'source_quickslot_row_work_test':'QUICKSLOT_ROW_WORK_RESULT',
                      'source_quickslot_view_identity_test':'QUICKSLOT_VIEW_IDENTITY_RESULT',
                      'source_bitmap_glyph_reuse_test':'BITMAP_GLYPH_REUSE_RESULT',
                      'original_ui_premultiply_exact_test':'ORIGINAL_UI_PREMULTIPLY_EXACT_RESULT',
                      'original_ui_list_row_drag_test':'ORIGINAL_UI_LIST_ROW_DRAG_RESULT',
                      'original_ui_list_drag_distance_main_test':'LIST_DRAG_DISTANCE_RESULT',
                      'source_inventory_touch_scroll_test':'INVENTORY_TOUCH_SCROLL_RESULT',
                      'current523_card_subslot_summon_test':'CURRENT523_CARD_SUBSLOT_SUMMON_RESULT',
                      'companion_placement523_test':'COMPANION_PLACEMENT523_RESULT',
                      'companion_follow_surge523_test':'COMPANION_FOLLOW_SURGE523_RESULT',
                      'original_ui_pma_cache_test':'ORIGINAL_UI_PMA_CACHE_RESULT',
                      'original_ui_hud_field_test':'ORIGINAL_UI_HUD_FIELD_RESULT',
                      'original_ui_character_empty_slot_test':'ORIGINAL_UI_CHARACTER_EMPTY_SLOT_RESULT',
                      'original_ui_change_window_test':'ORIGINAL_UI_CHANGE_WINDOW_RESULT',
                      'change_window_unowned_cards_test':'CHANGE_UNOWNED_RESULT',
                      'catalog_open_budget_test':'CATALOG_OPEN_BUDGET_RESULT',
                      'original_ui_pack_version_test':'ORIGINAL_UI_PACK_VERSION_RESULT',
                      'original_ui_quick_card_window_test':'ORIGINAL_UI_QUICK_CARD_WINDOW_RESULT',
                      'original_ui_half_elixir_default_test':'ORIGINAL_UI_HALF_ELIXIR_DEFAULT_RESULT',
                      'original_ui_symbol_window_test':'ORIGINAL_UI_SYMBOL_WINDOW_RESULT',
                      'title_result_original_main_test':'TITLE_RESULT_ORIGINAL_RESULT',
                      'mastery_window_original_main_test':'MASTERY_WINDOW_ORIGINAL_RESULT',
                      'island_stone_craft_main_test':'ISLAND_STONE_CRAFT_MAIN_RESULT',
                      'guardian_stone_wallet_main_test':'GUARDIAN_STONE_WALLET_MAIN_RESULT',
                      'field_status_board_main_test':'FIELD_STATUS_BOARD_RESULT',
                      'riposte_original_main_test':'RIPOSTE_ORIGINAL_RESULT',
                      'original_item_book_effect_market_main_test':'ORIGINAL_ITEM_BOOK_EFFECT_MARKET_RESULT',
                      'original_item_book_controls_main_test':'ORIGINAL_ITEM_BOOK_CONTROLS_MAIN_RESULT',
                      'craft_collection_register_main_test':'CRAFT_COLLECTION_REGISTER_MAIN_RESULT',
                      'quest_item_everywhere_main_test':'QUEST_ITEM_EVERYWHERE_RESULT',
                      'quest_reward_uses_main_test':'QUEST_REWARD_USES_RESULT',
                      'angling_removed_main_test':'ANGLING_REMOVED_MAIN_RESULT',
                      'angling_quests_main_test':'ANGLING_QUESTS_MAIN_RESULT',
                      'symbol_option_row_order_test':'SYMBOL_OPTION_ROW_ORDER_RESULT',
                      'original_ui_card_collection_search_test':'ORIGINAL_UI_CARD_COLLECTION_SEARCH_RESULT',
                      'original_ui_card_grid_virtual_test':'ORIGINAL_UI_CARD_GRID_VIRTUAL_RESULT',
                      'original_ui_card_awaken_mark_test':'ORIGINAL_UI_CARD_AWAKEN_MARK_RESULT',
                      'original_ui_mastery_window_test':'ORIGINAL_UI_MASTERY_WINDOW_RESULT',
                      'original_ui_router_touch_enabled_test':'ORIGINAL_UI_ROUTER_TOUCH_ENABLED_RESULT',
                      'original_ui_help_box_test':'ORIGINAL_UI_HELP_BOX_RESULT',
                      'original_ui_guardian_window_test':'ORIGINAL_UI_GUARDIAN_WINDOW_RESULT',
                      'original_ui_fusion_result_window_test':'ORIGINAL_UI_FUSION_RESULT_WINDOW_RESULT',
                      'original_ui_card_change_window_test':'ORIGINAL_UI_CARD_CHANGE_WINDOW_RESULT',
                      'original_ui_card_gacha_window_test':'ORIGINAL_UI_CARD_GACHA_WINDOW_RESULT',
                      'card_gacha_pack_flip_test':'CARD_GACHA_FLIP_RESULT',
                      'original_ui_skill_card_window_test':'ORIGINAL_UI_SKILL_CARD_WINDOW_RESULT',
                      'skill_card_original_texts_main_test':'SKILL_CARD_ORIGINAL_TEXTS_RESULT',
                      'skill_merge_probability_main_test':'SKILL_MERGE_PROBABILITY_RESULT',
                      'card_fusion_probability_main_test':'CARD_FUSION_PROBABILITY_RESULT',
                      'feature_window_world_release_main_test':'FEATURE_WINDOW_WORLD_RELEASE_RESULT',
                      'original_ui_memory_window_test':'ORIGINAL_UI_MEMORY_WINDOW_RESULT',
                      'ui_route_nodes523_test':'UI_ROUTE_RESULT',
                      'original_ui_trial_dungeon_window_test':'ORIGINAL_UI_TRIAL_DUNGEON_WINDOW_RESULT',
                      'original_ui_schedule_window_test':'ORIGINAL_UI_SCHEDULE_WINDOW_RESULT',
                      'schedule_ground_names_main_test':'SCHEDULE_GROUND_NAMES_RESULT',
                      'original_ui_attendance_window_main_test':'ATTENDANCE_WINDOW_RESULT',
                      'original_ui_bitmap_font_bom_test':'BITMAP_FONT_BOM_RESULT',
                      'original_ui_post_window_main_test':'POST_WINDOW_RESULT',
                      'original_ui_pass_window_main_test':'PASS_WINDOW_RESULT',
                      'original_ui_pvp_book_window_main_test':'PVP_BOOK_WINDOW_RESULT',
                      'pvp_ranking_test':'PVP_RANKING_RESULT', 'pvp_ranking_main_test':'PVP_RANKING_MAIN_RESULT', 'pvp_revenge_main_test':'PVP_REVENGE_RESULT', 'pvp_messages_test':'PVP_MESSAGES_RESULT', 'pvp_messages_main_test':'PVP_MESSAGES_MAIN_RESULT', 'exp_ranking_test':'EXP_RANKING_RESULT', 'exp_ranking_main_test':'EXP_RANKING_MAIN_RESULT',
                      'original_ui_approx523_test':'ORIGINAL_UI_APPROX523_RESULT',
                      'original_ui_forge_window_test':'ORIGINAL_UI_FORGE_WINDOW_RESULT',
                      'forge_name_scroll_reference_test':'FORGE_NAME_SCROLL_RESULT',
                      'original_ui_text_wrap_trailing_space_test':'ORIGINAL_UI_TEXT_WRAP_TRAILING_SPACE_RESULT',
                      'original_ui_checkbox_tap_test':'ORIGINAL_UI_CHECKBOX_TAP_RESULT',
                      'original_ui_disabled_tap_notice_test':'ORIGINAL_UI_DISABLED_TAP_NOTICE_RESULT',
                      'original_ui_mystery_card_window_test':'ORIGINAL_UI_MYSTERY_CARD_WINDOW_RESULT',
                      'original_ui_guardian_find_window_test':'ORIGINAL_UI_GUARDIAN_FIND_WINDOW_RESULT',
                      'item_book523_test':'ITEM_BOOK523_RESULT',
                      'item_book_register_publish_main_test':'ITEM_BOOK_REGISTER_PUBLISH_RESULT',
                      'collection_order_main_test':'COLLECTION_ORDER_RESULT',
                      'load_game_stages_main_test':'LOAD_GAME_STAGES_RESULT',
                      'hud_potion_slot_auto_use_main_test':'HUD_POTION_AUTO_RESULT',
                      'shop_keypad_purchase_limit_main_test':'SHOP_KEYPAD_LIMIT_RESULT',
                      'elemental_weapon_original_main_test':'ELEMENTAL_WEAPON_RESULT',
                      'repeat_shot_publish_main_test':'REPEAT_SHOT_PUBLISH_RESULT',
                      'quickslot_toggle_read_main_test':'QUICKSLOT_TOGGLE_READ_RESULT',
                      'gacha_craft_window_update_main_test':'GACHA_CRAFT_WINDOW_UPDATE_RESULT',
                      'original_proc_dark_main_test':'ORIGINAL_PROC_DARK_RESULT',
                      'delete_any_item_main_test':'DELETE_ANY_ITEM_RESULT',
                      'quest_gear_dispose523_main_test':'QUEST_GEAR_DISPOSE_RESULT',
                      'quest_gear_sale523_main_test':'QUEST_GEAR_SALE_RESULT',
                      'knight_berserker_thunder_original_main_test':'KNIGHT_BERSERKER_THUNDER_RESULT',
                      'elf_original_skills_main_test':'ELF_ORIGINAL_SKILLS_RESULT',
                      'summon_body523_main_test':'SUMMON_BODY523_RESULT',
                      'pride_faith_tower_main_test':'PRIDE_FAITH_TOWER_RESULT',
                      'belief_tower_portal_main_test':'BELIEF_TOWER_PORTAL_RESULT',
                      'flame_sanctuary_portals_main_test':'FLAME_SANCTUARY_RESULT',
                      'pass_adena_draw_mission_main_test':'PASS_ADENA_DRAW_RESULT',
                      'original_proc_saint_main_test':'ORIGINAL_PROC_SAINT_RESULT',
                      'warehouse_batch_one_save_main_test':'WAREHOUSE_BATCH_RESULT',
                      'warehouse_cart523_main_test':'WAREHOUSE_CART_RESULT',
                      'original_storage_transfer_main_test':'ORIGINAL_STORAGE_TRANSFER_MAIN_RESULT',
                      'warehouse_lines523_main_test':'WAREHOUSE_LINES_RESULT',
                      'bulk_quantity523_main_test':'BULK_QUANTITY_RESULT',
                      'sellable_list523_main_test':'SELLABLE_LIST_RESULT',
                      'store_sale_list523_main_test':'STORE_SALE_LIST_RESULT',
                      'shop_points523_main_test':'SHOP_POINTS_RESULT',
                      'rules523_shoplimit_main_test':'RULES523_SHOPLIMIT_RESULT',
                      'auto_native_stacks523_main_test':'AUTO_NATIVE_STACKS_RESULT',
                      'auto_sale_question_characters_main_test':'AUTO_SALE_CHARACTERS_RESULT',
                      'gender_change523_main_test':'GENDER_CHANGE_RESULT',
                      'player_notice_names_test':'PLAYER_NOTICE_NAMES_RESULT',
                      'orim_return_home_main_test':'ORIM_RETURN_RESULT',
                      'urakan523_main_test':'URAKAN_RESULT',
                      'orim_entry_main_test':'ORIM_ENTRY_MAIN_RESULT',
                      'orim523_rules_main_test':'ORIM523_RULES_RESULT',
                      'orim523_skills_main_test':'ORIM523_SKILLS_RESULT',
                      'orim523_effects_main_test':'ORIM523_EFFECTS_RESULT',
                      'urakan_camouflage_main_test':'URAKAN_CAMOUFLAGE_RESULT',
                      'orim_skill_cards_main_test':'ORIM_SKILL_CARDS_RESULT',
                      'orim_run_hud_main_test':'ORIM_RUN_HUD_RESULT',
                      'orim_cut_in_main_test':'ORIM_CUT_IN_RESULT',
                      'orim_result_main_test':'ORIM_RESULT_MAIN_RESULT',
                      'orim_achievements_main_test':'ORIM_ACHIEVEMENTS_RESULT',
                      'orim_season_shop_main_test':'ORIM_SEASON_SHOP_RESULT',
                      'restage_keeps_place_main_test':'RESTAGE_KEEPS_PLACE_RESULT',
                      'covering_window_touch_main_test':'COVERING_WINDOW_TOUCH_RESULT',
                      'blocked_original_skills_main_test':'BLOCKED_ORIGINAL_SKILLS_RESULT',
                      'death_levelup_save_main_test':'DEATH_LEVELUP_RESULT',
                      'rules523_exp523_main_test':'RULES523_EXP523_RESULT',
                      'floor_expiry_save_main_test':'FLOOR_EXPIRY_RESULT',
                      'offline_reward523_main_test':'OFFLINE_REWARD523_RESULT',
                      'card_release_message_main_test':'CARD_RELEASE_MESSAGE_RESULT',
                      'shop_book_bag_key_main_test':'SHOP_BOOK_BAG_KEY_RESULT',
                      'shop_consumable_wallet_key_main_test':'SHOP_CONSUMABLE_WALLET_KEY_RESULT',
                      'nemesis_general_craft_wallet_main_test':'NEMESIS_GENERAL_CRAFT_RESULT',
                      'craft_result_523_key_main_test':'CRAFT_RESULT_523_KEY_RESULT',
                      'save_copy_export_test':'SAVE_COPY_EXPORT_RESULT',
                      'collection_registrable_notice_test':'COLLECTION_REGISTRABLE_NOTICE_RESULT',
                      'collection_partial_and_owned_test':'COLLECTION_PARTIAL_OWNED_RESULT',
                      'collection_unusable_reason_test':'COLLECTION_UNUSABLE_REASON_RESULT',
                      'legacy_twin_collection_main_test':'LEGACY_TWIN_COLLECTION_RESULT',
                      'user_save_same_item_keys_main_test':'USER_SAVE_SAME_ITEM_RESULT',
                      'craft_awakening_fragment_autofill_main_test':'CRAFT_FRAGMENT_AUTOFILL_RESULT',
                      'original_ui_buff_info_window_test':'ORIGINAL_UI_BUFF_INFO_WINDOW_RESULT',
                      'hud_buff_strip_original_main_test':'HUD_BUFF_STRIP_RESULT',
                      'enchant_multi_test':'ENCHANT_MULTI_RESULT',
                      'enchant_multi_original_screen_main_test':'ENCHANT_MULTI_SCREEN_RESULT',
                      'enchant_multi_round_main_test':'ENCHANT_MULTI_ROUND_RESULT',
                      'double_tap_skip_main_test':'DOUBLE_TAP_SKIP_RESULT',
                      'enchant_single_after_multi_main_test':'ENCHANT_SINGLE_AFTER_MULTI_RESULT',
                      'patch523_extra_target_contract_test':'PATCH523_EXTRA_TARGET_RESULT',
                      'patch523_card_collections_test':'PATCH523_CARD_COLLECTION_RESULT',
                      'skill_use_rules_original_main_test':'SKILL_USE_RULES_RESULT',
                      'boss_life_reload_main_test':'BOSS_LIFE_RELOAD_RESULT',
                      'patch523_npc_combat_test':'PATCH523_NPC_COMBAT_RESULT',
                      'patch523_hp_interval_test':'PATCH523_HP_INTERVAL_RESULT',
                      'native_reusable_teleport_bag_test':'NATIVE_REUSABLE_TELEPORT_BAG_RESULT',
                      'patch523_effect_runtime_test':'PATCH523_EFFECT_RUNTIME_RESULT',
                      'monster_spawn_physics_sync_test':'MONSTER_SPAWN_SYNC_RESULT',
                      'skill_common523_main_test':'SKILL_COMMON523_RESULT',
                      'native_elemental_smith_bag_test':'NATIVE_ELEMENTAL_SMITH_BAG_RESULT',
                      'quest_scroll_enchant_original_main_test':'QUEST_SCROLL_ENCHANT_RESULT',
                      'source523_restoration_stack_main_test':'SOURCE523_RESTORATION_STACK_MAIN_RESULT',
                      'enchant_window_redraw_main_test':'ENCHANT_WINDOW_REDRAW_RESULT',
                      'alchemy_redraw_main_test':'CHAOS_MENU_RESULT',
                      'enhancement_roll_reuse_main_test':'ENHANCEMENT_ROLL_REUSE_RESULT',
                      'craft_enchant_open_work_main_test':'CRAFT_ENCHANT_WORK_RESULT',
                      'production_open_over_frames_main_test':'PRODUCTION_OPEN_FRAMES_RESULT',
                      'hercules_potential_main_test':'HERCULES_POTENTIAL_RESULT',
                      'enchant_screen_rule_main_test':'ENCHANT_SCREEN_RULE_RESULT',
                      'enchant_scroll_use_main_test':'ENCHANT_SCROLL_USE_RESULT',
                      'enchant_scroll_spends_chosen_main_test':'ENCHANT_SCROLL_SPENDS_CHOSEN_RESULT',
                      'inventory_registry_automatic_ui_test':'REGISTRY_AUTO_UI_RESULT',
                      'toggle_skills_original_main_test':'TOGGLE_SKILLS_ORIGINAL_RESULT',
                      'accessory_enchant_stats_test':'ACCESSORY_ENCHANT_STATS_RESULT',
                      'accessory_dedicated_scroll_source_test':'ACCESSORY_DEDICATED_SCROLL_RESULT',
                      'current523_map_retirement_test':'MAP_RETIREMENT_RESULT',
                      'normal_card_draw_budget_test':'NORMAL_CARD_DRAW_BUDGET_RESULT',
                      'fallback_inventory_reopen_test':'FALLBACK_INVENTORY_REOPEN_RESULT',
                      'source_inventory_default_owner_test':'SOURCE_INVENTORY_DEFAULT_OWNER_RESULT',
                      'current523_dream_background_render_test':'CURRENT523_DREAM_BACKGROUND_RENDER_RESULT',
                      'current523_npc_enum_position_test':'CURRENT523_NPC_ENUM_POSITION_RESULT',
                      'current523_npc_first_life_proof_test':'NPC_FIRST_LIFE_PROOF_RESULT',
                      'field_minimap_overlay_title_test':'FIELD_MINIMAP_OVERLAY_TITLE_RESULT',
                      'current523_direct_floor_test':'CURRENT523_DIRECT_FLOOR_RESULT',
                      'source_ui_owned_scope_test':'SOURCE_UI_OWNED_SCOPE_RESULT',
                      'source_window_suffix_index_test':'SOURCE_WINDOW_SUFFIX_INDEX_RESULT',
                      'original_ui_card_effect_extent_test':'ORIGINAL_UI_CARD_EFFECT_EXTENT_RESULT',
                      'quest_einasad_main_test':'QUEST_EINASAD_MAIN_RESULT',
                      'retired_enhancement_items_main_test':'RETIRED_ITEMS_MAIN_RESULT',
                      'item_label_retirement523_test':'ITEM_LABEL_RETIREMENT_RESULT',
                      'retired_item_consumers523_test':'RETIRED_ITEM_CONSUMERS_RESULT',
                      'item_period_consolidation523_test':'ITEM_PERIOD_CONSOLIDATION_RESULT',
                      'audited_item_disposition_main_test':'AUDITED_ITEM_DISPOSITION_RESULT',
                      'audited_held_item_uses_main_test':'AUDITED_HELD_USES_RESULT',
                      'selected_solvent523_main_test':'SELECTED_SOLVENT523_RESULT',
                      'native_secondary_summon_scroll_main_test':'NATIVE_SECONDARY_SUMMON_RESULT',
                      'native_primary_card_scroll_main_test':'NATIVE_PRIMARY_CARD_SCROLL_RESULT',
                      'audited_remaining_items_main_test':'AUDITED_REMAINING_ITEMS_RESULT',
                      'weapon_enchant_scroll523_main_test':'WEAPON_ENCHANT_SCROLL523_RESULT',
                      'counter_magic_scroll523_main_test':'COUNTER_MAGIC_SCROLL523_RESULT',
                      'effect_rows523_main_test':'EFFECT_ROWS523_RESULT',
                      'eva_auto_potion523_main_test':'EVA_AUTO_POTION_RESULT',
                      'catalog_quickslot_item_main_test':'CATALOG_QUICKSLOT_RESULT',
                      'verified_worker_envelope_test':'VERIFIED_WORKER_ENVELOPE_RESULT',
                      'held_reward_catalog_prefix_test':'HELD_REWARD_CATALOG_PREFIX_RESULT',
                      'town_idle_clock_test':'TOWN_IDLE_CLOCK_RESULT',
                      'dungeon_checkpoint_projection_test':'DUNGEON_CHECKPOINT_PROJECTION_RESULT',
                      'dungeon_durable_cpu_test':'DUNGEON_DURABLE_CPU_RESULT',
                      'dungeon_item_check_reads_no_tables_test':'DUNGEON_ITEM_CHECK_RESULT',
                      'dungeon_durable_cpu_main_test':'DUNGEON_DURABLE_MAIN_RESULT',
                      'source523_exact_item_icon_diagnostic_test':'EXACT_ITEM_ICON_DIAGNOSTICS',
                      'enchant_direct_result_test':'ENCHANT_DIRECT_RESULT',
                      'enchant_blessing_stays_open_test':'ENCHANT_BLESSING_STAYS_OPEN_RESULT',
                      'craft_blessed_scroll_input_main_test':'CRAFT_BLESSED_SCROLL_INPUT_RESULT',
                      'set_effect_tooltip_main_test':'SET_EFFECT_TOOLTIP_RESULT',
                      'item_detail_rows_main_test':'ITEM_DETAIL_ROWS_RESULT',
                      'item_drop_info_main_test':'ITEM_DROP_INFO_RESULT',
                      'enchant_bag_order_main_test':'ENCHANT_BAG_ORDER_RESULT',
                      'growth96_achievements_test':'GROWTH96_ACHIEVEMENTS_RESULT', 'definitions_zip_sha_test':'DEFINITIONS_ZIP_SHA_RESULT',
                      'original_ui_skill_window_tabs_test':'ORIGINAL_UI_SKILL_WINDOW_TABS_RESULT',
                      'skill_window_slots_main_test':'SKILL_SLOTS_RESULT',
                      'original_ui_basic_connections_test':'ORIGINAL_UI_BASIC_CONNECTIONS_RESULT',
                      'craft_index_warm_test':'CRAFT_INDEX_WARM_RESULT',
                      'original_ui_world_map_entry_test':'WORLD_MAP_ENTRY_RESULT',
                      'card_collection_incremental_test':'CARD_COLLECTION_INCREMENTAL_RESULT',
                      'craft_tabs523_test':'CRAFT_TABS523_RESULT',
                      'craft_original_categories523_main_test':'CRAFT_ORIGINAL_CATEGORIES523_RESULT',
                      'original_ui_option_window_test':'ORIGINAL_UI_OPTION_WINDOW_RESULT',
                      'original_ui_option_rows_test':'ORIGINAL_UI_OPTION_ROWS_RESULT',
                      'ui_overlaid_text_main_test':'UI_OVERLAID_TEXT_RESULT',
                      'original_ui_death_alarm_test':'ORIGINAL_UI_DEATH_ALARM_RESULT',
                      'original_ui_minimap_change_card_test':'ORIGINAL_UI_MINIMAP_CHANGE_CARD_RESULT',
                      'original_ui_oman_tower_window_test':'ORIGINAL_UI_OMAN_TOWER_WINDOW_RESULT',
                      'original_ui_reward_select_window_test':'ORIGINAL_UI_REWARD_SELECT_WINDOW_RESULT',
                      'original_ui_currency_window_test':'ORIGINAL_UI_CURRENCY_WINDOW_RESULT',
                      'original_ui_level_up_test':'ORIGINAL_UI_LEVEL_UP_RESULT',
                      'original_ui_gacha_entry_test':'ORIGINAL_UI_GACHA_ENTRY_RESULT',
                      'original_ui_chrome_input_block_test':'ORIGINAL_UI_CHROME_INPUT_BLOCK_RESULT',
                      'original_ui_feature_windows_test':'ORIGINAL_UI_FEATURE_WINDOWS_RESULT',
                      'original_ui_doll_explore_test':'ORIGINAL_UI_DOLL_EXPLORE_RESULT',
                      'doll_explore_routes_main_test':'DOLL_EXPLORE_ROUTES_RESULT',
                      'original_ui_change_dispatch_complete_main_test':'ORIGINAL_UI_CHANGE_DISPATCH_COMPLETE_RESULT',
                      'original_ui_skills_books_complete_main_test':'ORIGINAL_UI_SKILLS_BOOKS_COMPLETE_RESULT',
                      'boot_original_row_span_test':'BOOT_ROW_SPAN_RESULT',
                      'original_ui_named_tree_duplicates_test':'ORIGINAL_UI_NAMED_TREE_DUPLICATES_RESULT',
                      'original_ui_stage_scene_reads_test':'ORIGINAL_UI_STAGE_SCENE_READS_RESULT',
                      'original_ui_boss_overhead_test':'ORIGINAL_UI_BOSS_OVERHEAD_RESULT',
                      'original_ui_refine_window_test':'ORIGINAL_UI_REFINE_WINDOW_RESULT',
                      'original_ui_refine_outcome_main_test':'REFINE_OUTCOME_MAIN_RESULT',
                      'order_equipment_main_test':'ORDER_EQUIPMENT_RESULT',
                      'original_ui_clan_window_test':'ORIGINAL_UI_CLAN_WINDOW_RESULT',
                      'original_ui_storage_window_test':'ORIGINAL_UI_STORAGE_WINDOW_RESULT',
                      'original_ui_store_window_test':'ORIGINAL_UI_STORE_WINDOW_RESULT',
                      'store_bag_line_reuse_main_test':'STORE_LINE_REUSE_RESULT',
                      'store_window_lazy_rows_main_test':'STORE_WINDOW_LAZY_ROWS_RESULT',
                      'store_sell523_test':'STORE_SELL523_RESULT',
                      'hero_buyback523_test':'HERO_BUYBACK_RESULT',
                      'quest_gear_adena_only523_main_test':'QUEST_GEAR_ADENA_RESULT',
                      'item_sell_touch_main_test':'ITEM_SELL_TOUCH_RESULT',
                      'original_ui_shop_full_list_test':'ORIGINAL_UI_SHOP_FULL_LIST_RESULT',
                      'shop_purchase523_test':'SHOP_PURCHASE523_RESULT',
                      'shop_draw_bonus_one_reveal_test':'SHOP_DRAW_BONUS_RESULT',
                      'original_ui_box_probability_window_test':'ORIGINAL_UI_BOX_PROBABILITY_WINDOW_RESULT',
                      'original_ui_trade_window_test':'ORIGINAL_UI_TRADE_WINDOW_RESULT',
                      'feature_menu_touch523_test':'FEATURE_MENU_TOUCH_RESULT',
                      'original_commerce_subui_main_test':'ORIGINAL_COMMERCE_SUBUI_RESULT',
                      'korean_amount_format_test':'KOREAN_AMOUNT_FORMAT_RESULT',
                      'hud_wallet_long_amount_main_test':'HUD_WALLET_LONG_AMOUNT_RESULT',
                      'enchant_vaporize_powder_test':'ENCHANT_VAPORIZE_POWDER_RESULT',
                      'trade523_blessed_scrolls_test':'TRADE523_BLESSED_SCROLLS_RESULT',
                      'trade523_memory_release_main_test':'TRADE523_MEMORY_RELEASE_RESULT',
                      'trade_pages_in_place_main_test':'TRADE_PAGES_RESULT',
                      'original_ui_dungeon_window_test':'ORIGINAL_UI_DUNGEON_WINDOW_RESULT',
                      'escaros_original_card_main_test':'ESCAROS_ORIGINAL_CARD_RESULT',
                      'original_ui_dungeon_extras_window_test':'ORIGINAL_UI_DUNGEON_EXTRAS_WINDOW_RESULT',
                      'dungeon_special_entry523_test':'DUNGEON_SPECIAL_ENTRY523_RESULT',
                      'dungeon_tick_save_scope_test':'DUNGEON_TICK_SAVE_SCOPE_RESULT',
                      'original_ui_stat_detail_window_test':'ORIGINAL_UI_STAT_DETAIL_WINDOW_RESULT',
                      'original_ui_teleport_window_test':'ORIGINAL_UI_TELEPORT_WINDOW_RESULT',
                      'original_ui_map_area_tab_test':'ORIGINAL_UI_MAP_AREA_TAB_RESULT',
                      'original_ui_production_window_test':'ORIGINAL_UI_PRODUCTION_WINDOW_RESULT',
                      'production_refresh_reuse_test':'PRODUCTION_REFRESH_REUSE_RESULT',
                      'production_in_place_main_test':'PRODUCTION_IN_PLACE_RESULT',
                      'open_windows_follow_bag_main_test':'OPEN_WINDOWS_FOLLOW_BAG_RESULT',
                      'craft_substitute_autoselect_test':'CRAFT_SUBSTITUTE_AUTOSELECT_RESULT',
                      'craft_awakening_substitute_pack_test':'CRAFT_AWAKENING_SUBSTITUTE_RESULT',
                      'craft_substitute_touch_main_test':'CRAFT_SUBSTITUTE_TOUCH_RESULT',
                      'extra_summon_slot_options_main_test':'EXTRA_SUMMON_SLOT_RESULT',
                      'bag_skill_book_stack_main_test':'BAG_SKILL_BOOK_STACK_RESULT',
                      'quickslot_long_press_main_test':'QUICKSLOT_LONG_PRESS_RESULT',
                      'dungeon_collection_partial_main_test':'DUNGEON_COLLECTION_PARTIAL_RESULT',
                      'awakening_collection523_main_test':'AWAKENING_COLLECTION_RESULT',
                      'rare_card_skill_awakening_entry_main_test':'RARE_SKILL_AWAKENING_ENTRY_RESULT',
                      'shop_all_items523_test':'SHOP_ALL_ITEMS523_RESULT',
                      'shop_original_rules523_main_test':'SHOP_ORIGINAL_RULES523_RESULT',
                      'growth_package_once_per_character_main_test':'GROWTH_PACKAGE_ONCE_RESULT',
                      'source523_cash_market_main_test':'CASH_MARKET_MAIN_RESULT',
                      'shop_currency_icon_main_test':'SHOP_CURRENCY_ICON_RESULT',
                      'cash_box_removed_items_main_test':'CASH_BOX_REMOVED_RESULT',
                      'diamond_accessory_box_scroll_main_test':'DIAMOND_ACCESSORY_SCROLL_RESULT',
                      'original_ui_craft_result_window_test':'ORIGINAL_UI_CRAFT_RESULT_WINDOW_RESULT',
                      'craft_result_stamp_position_main_test':'CRAFT_STAMP_RESULT',
                      'craft_progress_presentation_main_test':'CRAFT_PROGRESS_RESULT',
                      'craft_result_window_layer_main_test':'CRAFT_RESULT_LAYER_RESULT',
                      'craft_result_info_counts_main_test':'CRAFT_RESULT_INFO_RESULT',
                      'ui_blend_root_destination_alpha_main_test':'UI_BLEND_ROOT_ALPHA_RESULT',
                      'quantity_review_original_main_test':'QUANTITY_REVIEW_ORIGINAL_RESULT',
                      'original_ui_menu_tiles_test':'ORIGINAL_UI_MENU_TILES_RESULT',
                      'original_ui_enchant_window_test':'ORIGINAL_UI_ENCHANT_WINDOW_RESULT',
                      'original_ui_skill_window_test':'ORIGINAL_UI_SKILL_WINDOW_RESULT',
                      'skill_navigation_focus_main_test':'SKILL_NAVIGATION_FOCUS_RESULT',
                      'original_ui_inventory_snapshot_test':'ORIGINAL_UI_INVENTORY_SNAPSHOT_RESULT',
                      'original_ui_menu_retirement_test':'ORIGINAL_UI_MENU_RETIREMENT_RESULT',
                      'full_menu_five_columns_test':'FULL_MENU_FIVE_COLUMNS_RESULT',
                      'menu_original_routes_main_test':'MENU_ORIGINAL_ROUTES_RESULT',
                      'source_full_menu_shell_main_test':'SOURCE_FULL_MENU_SHELL_RESULT',
                      'promo_code_menu_main_test':'PROMO_CODE_MENU_MAIN_RESULT',
                      'source_option_awakening_main_test':'SOURCE_OPTION_AWAKENING_RESULT',
                      'source_card_fusion_review_main_test':'SOURCE_CARD_FUSION_REVIEW_RESULT',
                      'patch523_equipment_invokes_main_test':'PATCH523_EQUIPMENT_INVOKE_MAIN_RESULT',
                      'field_ui52_main_test':'FIELD_UI52_RESULT',
                      'placed_npc_services_transaction_test':'PLACED_NPC_SERVICES_RESULT',
                      'patch523_spawn_main_test':'PATCH523_SPAWN_MAIN_RESULT',
                      'missing12_runtime_test':'MISSING12_RUNTIME_RESULT',
                      'option_awakening_all_cards_test':'OPTION_AWAKENING_ALL_CARDS_RESULT',
                      'native_advanced_powder_stock_main_test':'NATIVE_ADVANCED_POWDER_STOCK_RESULT',
                      'native_advanced_powder_cold_bag_test':'NATIVE_ADVANCED_POWDER_COLD_RESULT',
                      'original_ui_sprite_copy_letterbox_test':'ORIGINAL_UI_SPRITE_COPY_LETTERBOX_RESULT',
                      'original_ui_android_blend_test':'ORIGINAL_UI_ANDROID_BLEND_RESULT',
                      'source_ui_copy_policy_test':'SOURCE_UI_COPY_POLICY_RESULT',
                      'phone_drawing_switch_test':'PHONE_DRAWING_SWITCH_RESULT',
                      'source_particle_one_item_test':'SOURCE_PARTICLE_ONE_ITEM_RESULT',
                      'source_ui_draw_refresh_test':'SOURCE_UI_DRAW_REFRESH_RESULT',
                      'source523_buff_evidence_mode_test':'SOURCE523_BUFF_EVIDENCE_MODE_RESULT',
                      'original_ui_quest_preparation_test':'ORIGINAL_UI_QUEST_PREPARATION_RESULT',
                      'original_ui_node_scope_test':'ORIGINAL_UI_NODE_SCOPE_RESULT',
                      'source_scope_track_copies_test':'SOURCE_SCOPE_TRACK_COPIES_RESULT',
                      'source_bitmap_font_lookup_test':'SOURCE_BITMAP_FONT_LOOKUP_RESULT',
                      'quest_text_window_test':'QUEST_TEXT_WINDOW_RESULT',
                      'menu_page_reuse_test':'MENU_PAGE_REUSE_RESULT',
                      'quest_category_entries_test':'QUEST_CATEGORY_ENTRIES_RESULT',
                      'quest_excluded_reward_main_test':'QUEST_EXCLUDED_REWARD_RESULT',
                      'quest_source523_main_test':'QUEST523_MAIN_RESULT',
                      'quest_category_record_reads_test':'QUEST_CATEGORY_RECORD_READS_RESULT',
                      'player_skills523_policy_test':'SKILLS523_POLICY_RESULT',
                      'core_runtime_save_test':'CORE_RUNTIME_SAVE_RESULT',
                      'current523_aden_pack_test':'CURRENT523_ADEN_PACK_RESULT',
                      'current523_aden_review_unit_test':'CURRENT523_ADEN_REVIEW_UNIT_RESULT',
                      'current523_aden_preferences_test':'CURRENT523_ADEN_PREFERENCES_RESULT',
                      'current523_aden_install_test':'CURRENT523_INSTALL_FOCUSED_RESULT',
                      'current523_aden_play_options_test':'CURRENT523_ADEN_PLAY_OPTIONS_RESULT',
                      'current523_aden_play_renderer_test':'CURRENT523_ADEN_PLAY_RENDERER_RESULT',
                      'current523_static_frame_cache_test':'CURRENT523_STATIC_FRAME_CACHE_RESULT',
                      'current523_tile_gpu_test':'CURRENT523_TILE_GPU_RESULT',
                      'current523_aden_play_controller_test':'CURRENT523_ADEN_PLAY_CONTROLLER_RESULT',
                      'current523_long_teleport_test':'CURRENT523_LONG_TELEPORT_RESULT',
                      'current523_start_village_test':'CURRENT523_START_VILLAGE_RESULT',
                      'current523_move_speed_map_travel_test':'MOVE_SPEED_MAP_TRAVEL_RESULT',
                      'current523_walk_jitter_test':'WALK_JITTER_RESULT',
                      'obstacle_detour_test':'OBSTACLE_DETOUR_RESULT',
                      's32_edge_walk_test':'S32_EDGE_WALK_RESULT',
                      'move_stop_log_test':'MOVE_STOP_LOG_RESULT',
                      'heading_8dir_walk_run_test':'HEADING_8DIR_RESULT',
                      'walk_root_motion_test':'WALK_ROOT_MOTION_RESULT',
                      'transform_walk_root_motion_test':'TRANSFORM_WALK_ROOT_MOTION_RESULT',
                      'transform_forbidden_weapon_barehand_test':'TRANSFORM_FORBIDDEN_WEAPON_RESULT',
                      'walk_run_playback_test':'WALK_RUN_PLAYBACK_RESULT',
                      'current523_prior_renderer_release_test':'CURRENT523_PRIOR_RENDERER_RESULT',
                      'current523_aden_source_field_test':'CURRENT523_ADEN_SOURCE_FIELD_RESULT',
                      'current523_aden_source_portals_test':'CURRENT523_ADEN_SOURCE_PORTALS_RESULT',
                      'current523_source_pack_test':'CURRENT523_SOURCE_PACK_RESULT', 'current523_source_bank_shared_tables_test':'CURRENT523_SOURCE_BANK_SHARED_TABLES_RESULT',
                      'current523_source_field_test':'CURRENT523_SOURCE_FIELD_RESULT',
                      'current523_shared_collision_chunks_test':'CURRENT523_SHARED_COLLISION_RESULT',
                      'current523_route_cell_memo_test':'CURRENT523_ROUTE_MEMO_RESULT',
                      'current523_auto_disconnected_target_test':'CURRENT523_AUTO_DISCONNECTED_RESULT',
                      'current523_verified_route_verdict_test':'CURRENT523_ROUTE_VERDICT_RESULT',
                      'current523_source_travel_test':'CURRENT523_SOURCE_TRAVEL_RESULT',
                      'save_identical_payload_test':'SAVE_IDENTICAL_PAYLOAD_RESULT',
                      'deferred_save_gate_test':'DEFERRED_SAVE_GATE_RESULT',
                      'legacy_item_migration523_test':'LEGACY_ITEM_MIGRATION523_RESULT',
                      'legacy_scroll_event_row_retarget_test':'LEGACY_SCROLL_RETARGET_RESULT',
                      'ai_user_freed_actor_test':'AI_USER_FREED_ACTOR_RESULT',
                      'aden_village_safe_zone_main_test':'ADEN_VILLAGE_SAFE_ZONE_RESULT',
                      'hunt_adena523_main_test':'HUNT_ADENA523_RESULT',
                       'hunt_balance_main_test':'HUNT_BALANCE_RESULT',
                      'hunt_diamond_main_test':'HUNT_DIAMOND_RESULT',
                      'no_twilight_only_grants_main_test':'NO_TWILIGHT_ONLY_GRANTS_RESULT',
                      'new_game_legacy_marker_main_test':'NEW_GAME_LEGACY_MARKER_RESULT',
                      'old_map_save_relocation523_test':'OLD_MAP_SAVE_RELOCATION523_RESULT',
                      'original_shop_price_rules_test':'ORIGINAL_SHOP_PRICE_RULES_RESULT',
                      'retired_rules_file_main_test':'RETIRED_RULES_FILE_RESULT',
                      'retired_drop_store_main_test':'RETIRED_DROP_STORE_RESULT',
                      'unlinked_bless_stack_enchant_window_test':'UNLINKED_BLESS_STACK_ENCHANT_RESULT',
                      'damage_reduction_ignore_test':'DAMAGE_REDUCTION_IGNORE_RESULT',
                      'fear_reduction_ignore_test':'FEAR_REDUCTION_IGNORE_RESULT',
                      'original_card_sections_main_test':'ORIGINAL_CARD_SECTIONS_RESULT',
                      'old_map_save_refusal_main_test':'OLD_MAP_SAVE_REFUSAL_RESULT',
                      'original_skill_damage523_test':'ORIGINAL_SKILL_DAMAGE523_RESULT',
                      'npc_teleport_original_only_main_test':'NPC_TELEPORT_ORIGINAL_ONLY_RESULT',
                      'dash_adjacent_refusal_main_test':'DASH_ADJACENT_REFUSAL_RESULT',
                      'original_ui_required_gate_test':'ORIGINAL_UI_REQUIRED_GATE_RESULT',
                      'current523_field_monster_filter_test':'CURRENT523_FIELD_MONSTER_FILTER_RESULT',
                      'current523_kill_experience_test':'CURRENT523_KILL_EXPERIENCE_RESULT',
                      'lineagem_pack_resolution_test':'LINEAGEM_PACK_RESOLUTION_RESULT',
                      'lineagem_pack_settings_main_test':'LINEAGEM_PACK_SETTINGS_RESULT',
                      'presentation_settings_test':'PRESENTATION_SETTINGS_RESULT',
                      'settings_lazy_sections_test':'SETTINGS_LAZY_SECTIONS_RESULT',
                      'original_character_lobby_test':'ORIGINAL_CHARACTER_LOBBY_RESULT',
                      'lobby_class_boxes_over_body_test':'LOBBY_CLASS_BOXES_RESULT',
                      'original_lobby_scope_test':'ORIGINAL_LOBBY_SCOPE_RESULT',
                      'lobby_character_pictures_main_test':'LOBBY_CHARACTER_PICTURES_RESULT',
                      'lobby_character_body_original_test':'LOBBY_CHARACTER_BODY_RESULT',
                      'original_lobby_texts_main_test':'ORIGINAL_LOBBY_TEXTS_RESULT',
                      'release_dev_tools_gate_main_test':'RELEASE_DEV_TOOLS_GATE_RESULT',
                      'repeat_attack_procs_main_test':'REPEAT_ATTACK_PROCS_RESULT',
                      'release_screen_scrub_test':'RELEASE_SCREEN_SCRUB_RESULT',
                      'settings_memo_cache_test':'SETTINGS_MEMO_CACHE_RESULT',
                      'symbol_source523_test':'SYMBOL523_TEST',
                      'symbol_source523_main_ui_test':'SYMBOL523_MAIN_RESULT',
                      'symbol_guardian_ui_budget_test':'SYMBOL_GUARDIAN_UI_BUDGET_RESULT',
                      'symbol_absolute_followup_test':'SYMBOL_ABSOLUTE_RESULT',
                      'symbol_travel_test':'SYMBOL_TRAVEL_RESULT',
                      'symbol_offline_combat_test':'SYMBOL_OFFLINE_RESULT',
                      'percent_reduction_ignore_sources_test':'PERCENT_IGNORE_SOURCES_RESULT',
                      'combat_skill_reduction_rules_test':'COMBAT_SKILL_RULES_RESULT',
                      'ignore_semantics_test':'IGNORE_SEMANTICS_RESULT',
                      'original_class_crit_cap523_test':'ORIGINAL_CLASS_CRIT_CAP_RESULT',
                      'symbol_history_test':'SYMBOL_HISTORY_RESULT',
                      'halphas_star_enchant_test':'HALPHAS_STAR_ENCHANT_RESULT',
                      'halphas_star_enchant_transaction_test':'HALPHAS_STAR_TRANSACTION_RESULT',
                      'halphas_stage_values_test':'HALPHAS_STAGE_VALUES_RESULT',
                      'mastery523_main_test':'MASTERY_MAIN_RESULT',
                      'patch523_world_links_test':'PATCH523_WORLD_LINKS_RESULT',
                      'runtime_single_read_integrity_test':'RUNTIME_SINGLE_READ_INTEGRITY_RESULT',
                      'source523_verified_source_bytes_test':'VERIFIED_SOURCE_BYTES',
                      'rules523_monster_main_test':'RULES523_MONSTER_RESULT',
                      'patch523_spawn_policy_test':'PATCH523_SPAWN_POLICY_RESULT', 'dragon_valley_spawn_budget_test':'DRAGON_VALLEY_SPAWN_BUDGET_RESULT',
                      'auto_selection_order_test':'AUTO_SELECTION_RESULT',
                      'deselect_out_of_view_main_test':'DESELECT_OUT_OF_VIEW_RESULT',
                      'auto_target_refresh_test':'AUTO_TARGET_REFRESH_RESULT',
                      'current523_auto_pursuit_reuse_test':'CURRENT523_AUTO_PURSUIT_REUSE_RESULT',
                      'patch523_monster_drops_test':'PATCH523_MONSTER_DROPS_RESULT',
                      'drop_hotpath_test':'DROP_HOTPATH_RESULT',
                      'rare_material_drop_rate_test':'RARE_MATERIAL_DROP_RATE_RESULT',
                      'expedition523_catalog_test':'EXPEDITION523_CATALOG_RESULT',
                      'expedition523_estimate_model_test':'EXPEDITION523_ESTIMATE_MODEL_RESULT',
                      'expedition523_cold_selection_test':'EXPEDITION523_COLD_SELECTION_RESULT',
                      'monsterbook523_cold_selection_test':'MONSTERBOOK523_COLD_SELECTION_RESULT',
                      'monsterbook523_paused_test':'MONSTERBOOK_PAUSED_RESULT',
                      'patch523_rules_cold_bake_test':'PATCH523_RULES_COLD_BAKE_RESULT',
                      'craft_index_template_prefetch_test':'CRAFT_INDEX_PREFETCH_RESULT',
                      'craft523_server_sets_test':'CRAFT523_SERVER_SETS_RESULT',
                      'craft523_user_decisions_test':'CRAFT523_USER_DECISIONS_RESULT',
                      'craft523_gacha_test':'CRAFT523_GACHA_RESULT',
                      'native_symbol_reward_bag_test':'NATIVE_SYMBOL_REWARD_BAG_RESULT',
                      'grant_path_item_use_matrix_test':'GRANT_PATH_ITEM_USE_RESULT',
                      'item_use523_ui_grant_matrix_test':'ITEM_USE_UI_MATRIX_RESULT',
                      'tutorial523_removal_test':'TUTORIAL523_REMOVAL_RESULT',
                      'craft523_approx_rest_test':'CRAFT523_APPROX_REST_RESULT',
                      'craft523_leftovers_test':'CRAFT523_LEFTOVERS_RESULT',
                      'test_item_allowlist523_test':'TEST_ITEM_ALLOWLIST523_RESULT',
                      'quest_payload523_pin_test':'QUEST_PAYLOAD523_PIN_RESULT',
                      'quest_repeat_reset523_test':'QUEST_REPEAT_RESET523_RESULT',
                      'quest_window_chapters523_main_test':'QUEST_WINDOW_CHAPTERS523_RESULT',
                      'screen_capture_opaque_test':'SCREEN_CAPTURE_OPAQUE_RESULT',
                      'cards_static_records_test':'CARDS_STATIC_RECORDS_RESULT',
                      'current523_bake_producer_key_test':'CURRENT523_BAKE_PRODUCER_KEY_RESULT',
                      'native_item_templates_narrow_key_test':'NATIVE_TEMPLATES_NARROW_KEY_RESULT',
                      'expedition523_main_ui_test':'EXPEDITION523_MAIN_UI_RESULT',
                      'patch523_equipment_test':'PATCH523_EQUIPMENT_RESULT',
                      'skill_craft_loot_exact_reads_test':'SKILL_CRAFT_LOOT_EXACT_READS_RESULT',
                      'patch523_equipment_main_test':'PATCH523_MAIN_RESULT',
                      'equipment523_smith_smelt_test':'EQUIPMENT523_SMITH_SMELT_RESULT',
                      'equipment523_set_invoke_test':'EQUIPMENT523_SET_INVOKE_RESULT',
                      'equipment523_alchemy_test':'EQUIPMENT523_ALCHEMY_RESULT',
                      'equipment523_service_test':'EQUIPMENT523_SERVICE_RESULT',
                      'native_smelt_inventory_main_test':'NATIVE_SMELT_INVENTORY_RESULT',
                      'area_proc_frames_main_test':'AREA_PROC_FRAMES_RESULT',
                      'equipment523_combat_test':'EQUIPMENT523_COMBAT_RESULT',
                      'equipment523_element_loss_test':'EQUIPMENT523_ELEMENT_LOSS_RESULT',
                      'equipment523_effect_store_test':'EQUIPMENT523_EFFECT_STORE_RESULT',
                      'equipment523_invoke_debuff_test':'EQUIPMENT523_INVOKE_DEBUFF_RESULT',
                      'equipment523_set_effects_test':'EQUIPMENT523_SET_EFFECTS_RESULT',
                      'equipment523_set_lifecycle_test':'EQUIPMENT523_SET_LIFECYCLE_RESULT',
                      'equipment523_runtime_bridges_test':'EQUIPMENT523_RUNTIME_BRIDGES_RESULT',
                      'equipment523_spell_visuals_test':'EQUIPMENT523_SPELL_VISUALS_RESULT',
                      'equipment523_native_catalog_test':'EQUIPMENT523_NATIVE_CATALOG_RESULT',
                      'items523_equipment_status_resistance_test':'ITEMS523_EQUIP_STATUS_RESULT',
                      'items523_equipment_carry_invoke_test':'ITEMS523_EQUIP_CARRY_INVOKE_RESULT',
                      'equipment_runtime_bonus523_test':'EQUIPMENT_RUNTIME_BONUS523_RESULT',
                      'itembonus523_defense_types_main_test':'ITEMBONUS523_DEFENSE_RESULT',
                      'source_optimization_zip_rehash_test':'SOURCE_OPTIMIZATION_ZIP_REHASH_RESULT',
                      'item_possession_carry523_test':'ITEM_POSSESSION_CARRY523_RESULT',
                      'totem523_removal_test':'TOTEM523_REMOVAL_RESULT',
                      'items523_removal_test':'ITEMS523_REMOVAL_RESULT',
                      'market_dated_removal523_test':'MARKET_DATED_REMOVAL523_RESULT',
                      'market_box_contents_open_main_test':'MARKET_BOX_CONTENTS_OPEN_RESULT',
                      'rules523_boxes_main_test':'RULES523_BOXES_RESULT',
                      'tj_coupon_items523_test':'TJ_COUPON_ITEMS_RESULT',
                      'enchant_attack_spell523_test':'ENCHANT_ATTACK_SPELL523_RESULT',
                      'enchant_aura523_test':'ENCHANT_AURA523_RESULT',
                      'debuff_time_decrease523_test':'DEBUFF_TIME_DECREASE523_RESULT',
                      'original_combat_misc523_test':'ORIGINAL_COMBAT_MISC523_RESULT',
                      'defence_spell523_test':'DEFENCE_SPELL523_RESULT',
                      'items523_equipment_enchant_spell_test':'ITEMS523_EQUIP_ENCHANT_SPELL_RESULT',
                      'items523_grade_presentation_test':'ITEMS523_GRADE_PRESENTATION_RESULT',
                      'ground523_original_sprites_test':'GROUND523_SPRITES_RESULT',
                      'inventory_drag_drop523_test':'INVENTORY_DRAG_DROP_RESULT',
                      'hud_pickup_nearby_test':'HUD_PICKUP_NEARBY_RESULT',
                      'auto_pickup_overweight_main_test':'AUTO_PICKUP_OVERWEIGHT_RESULT',
                      'full_bag_held_stack_main_test':'FULL_BAG_HELD_STACK_RESULT',
                      'loot_settings_main_test':'LOOT_SETTINGS_RESULT',
                      'auto_hunt_settings_main_test':'AUTO_HUNT_SETTINGS_RESULT',
                      'target_settings_main_test':'TARGET_SETTINGS_RESULT',
                      'output_settings_main_test':'OUTPUT_SETTINGS_RESULT',
                      'auto_search_range_main_test':'AUTO_SEARCH_RANGE_RESULT',
                      'auto_target_behind_wall_main_test':'AUTO_TARGET_BEHIND_WALL_RESULT',
                      'auto_far_ground_test':'AUTO_FAR_GROUND_RESULT',
                      'pickup_range_original_items_main_test':'PICKUP_RANGE_ORIGINAL_RESULT',
                      'ground_pickup_shortlist_test':'GROUND_PICKUP_SHORTLIST_RESULT',
                      'ground_loot_spatial_index_test':'GROUND_LOOT_SPATIAL_INDEX_RESULT',
                      'inventory_floor_drop_kinds523_test':'INVENTORY_FLOOR_DROP_KINDS_RESULT',
                      'items523_ammo_projectile_sprite_test':'ITEMS523_AMMO_SPRITE_RESULT',
                      'source_spell_ammo_main_test':'SOURCE_SPELL_AMMO_MAIN_RESULT',
                      'source_land_bounds523_test':'SOURCE_LAND_BOUNDS_RESULT',
                      'quickslot_picker_reach_main_test':'QUICKSLOT_PICKER_REACH_RESULT',
                      'quickslot_unowned_search_main_test':'QUICKSLOT_UNOWNED_SEARCH_RESULT',
                      'missed_effect_links_main_test':'MISSED_EFFECT_LINKS_RESULT',
                      'missing_original_skills_touch_main_test':'MISSING_ORIGINAL_SKILLS_TOUCH_RESULT',
                      'quickslot_empty_tap_register_main_test':'QUICKSLOT_EMPTY_TAP_RESULT',
                      'quickslot_item_auto523_main_test':'QUICKSLOT_ITEM_AUTO523_MAIN_RESULT',
                      'item_icon_scene_failure_test':'ITEM_ICON_SCENE_STATUS_RESULT',
                      'catalog_item_icon_cells_test':'CATALOG_ITEM_ICON_CELLS_RESULT',
                      'items523_equipment_typed_effects_test':'ITEMS523_EQUIP_TYPED_RESULT',
                      'equipment523_alchemy_pending_migration_test':'EQUIPMENT523_ALCHEMY_PENDING_MIGRATION_RESULT',
                      'source_spawn_admission_cache_test':'SPAWN_ADMISSION_CACHE_RESULT',
                      'quickslot_register523_main_test':'QUICKSLOT_REGISTER_RESULT',
                      'ui_pointer_transfer_test':'UI_POINTER_RESULT',
                      'eight_interactions_test':'EIGHT_INTERACTIONS_RESULT',
                      'bag_stays_open_with_windows_main_test':'BAG_STAYS_OPEN_RESULT',
                      'reward_select_outside_close_main_test':'REWARD_SELECT_POINTER_RESULT',
                      'source_skill_scroll_drag_main_test':'SKILL_SCROLL_DRAG_RESULT',
                      'skill_drag_register_hitch_main_test':'SKILL_DRAG_HITCH_RESULT',
                      'quickslot_slight_pull_test':'QUICKSLOT_SLIGHT_PULL_RESULT',
                      'revive_without_pack_main_test':'REVIVE_WITHOUT_PACK_RESULT',
                      'quickslot_bag_parity523_main_test':'QUICKSLOT_BAG_PARITY_RESULT',
                      'quickslot_every_bag_item_test':'QUICKSLOT_EVERY_BAG_ITEM_RESULT',
                      'quickslot_all_items_audit_main_test':'QUICKSLOT_ALL_ITEMS_RESULT',
                      'character_account_main_test':'CHARACTER_MAIN_RESULT',
                      'quickslot_ui_paths523_main_test':'QUICKSLOT_UI_PATHS_RESULT',
                      'quickslot_engraved_box523_main_test':'QUICKSLOT_ENGRAVED_BOX_RESULT',
                      'quickslot_engraved_box_auto523_main_test':'QUICKSLOT_ENGRAVED_BOX_AUTO_RESULT',
                      'source523_pack_test':'SOURCE523_PACK_RESULT',
                      'cooked_feedback_start_test':'COOKED_FEEDBACK_START_RESULT',
                      'game_pack_install_test':'GAME_PACK_INSTALL_RESULT',
                      'current523_item_use_numeric_test':'CURRENT523_ITEM_USE_NUMERIC_RESULT',
                      'current523_draw_ticket_test':'CURRENT523_DRAW_TICKET_RESULT',
                      'native_bag_ticket_target_main_test':'BAG_TICKET_TARGET_MAIN_RESULT',
                      'source523_ticket_pool_preflight_test':'SOURCE523_TICKET_POOL_PREFLIGHT_RESULT',
                      'source523_ticket_hud_publish_test':'SOURCE523_TICKET_HUD_PUBLISH_RESULT',
                      'current523_item_lifetime_test':'CURRENT523_ITEM_LIFETIME_RESULT',
                      'current523_card_item_test':'CURRENT523_CARD_ITEM_RESULT',
                      'current523_bless_rate_test':'CURRENT523_BLESS_RATE_RESULT',
                      'bless_refine523_test':'BLESS_REFINE523_RESULT',
                      'dissolve_amount_bounds_test':'DISSOLVE_AMOUNT_BOUNDS_RESULT',
                      'stackable_spell523_test':'STACKABLE_SPELL523_RESULT',
                      'honing523_test':'HONING523_RESULT',
                      'card_deck_bonus523_test':'CARD_DECK_BONUS523_RESULT',
                      'card_class_variant523_test':'CARD_CLASS_VARIANT523_RESULT',
                      'cards523_reroll_skillcard_test':'CARDS523_REROLL_SKILLCARD_RESULT',
                      'skill_card_extra_pools_main_test':'SKILL_CARD_EXTRA_POOLS_RESULT',
                      'skill_card_deck_main_test':'SKILL_CARD_DECK_RESULT',
                      'skill_draw_pack_stock_main_test':'SKILL_DRAW_PACK_STOCK_RESULT',
                      'item_use523_card_scrolls_test':'ITEM_USE523_CARD_SCROLLS_RESULT',
                      'quest_reward_cards523_test':'QUEST_REWARD_CARDS523_RESULT',
                      'clan_merchant_purchase_main_test':'CLAN_MERCHANT_PURCHASE_RESULT',
                      'skill_merchant_host_books_main_test':'SKILL_MERCHANT_HOST_BOOKS_RESULT',
                      'skill_detail_original_route_test':'SKILL_DETAIL_ORIGINAL_ROUTE_RESULT',
                      'skill_detail_original_main_test':'SKILL_DETAIL_ORIGINAL_MAIN_RESULT',
                      'guardian_skill_special_tab_main_test':'GUARDIAN_SKILL_SPECIAL_TAB_RESULT',
                      'summon_command_window_main_test':'SUMMON_COMMAND_WINDOW_RESULT',
                      'clan_merchant_goods_main_test':'CLAN_MERCHANT_GOODS_RESULT',
                      'einasad523_test':'EINASAD523_RESULT',
                      'items523_einasad_experience_test':'ITEMS523_EINASAD_EXP_RESULT',
                      'items523_selection_boxes_test':'ITEMS523_SELECTION_BOXES_RESULT',
                      'heart_seeker_original_flight_main_test':'HEART_SEEKER_ORIGINAL_FLIGHT_RESULT',
                      'skill_reference_effect_source_first_test':'SKILL_REFERENCE_EFFECT_SOURCE_FIRST_RESULT',
                      'linked_effect_rows523_main_test':'LINKED_EFFECT_ROWS523_RESULT',
                      'multi_hit_skills523_main_test':'MULTI_HIT_SKILLS523_RESULT',
                      'triple_arrow_device523_main_test':'TRIPLE_ARROW_DEVICE523_RESULT',
                      'spell_flight_ground_track_test':'SPELL_FLIGHT_GROUND_TRACK_RESULT',
                      'triple_arrow_saved_device523_main_test':'TRIPLE_ARROW_SAVED_DEVICE523_RESULT',
                      'items523_bless_points_test':'ITEMS523_BLESS_POINTS_RESULT',
                      'items523_storage_items_test':'ITEMS523_STORAGE_ITEMS_RESULT',
                      'save_journal_trim_test':'SAVE_JOURNAL_TRIM_RESULT',
                      'item_stacking523_test':'ITEM_STACKING523_RESULT',
                      'stack_catalog_source_merge_test':'STACK_CATALOG_SOURCE_MERGE_RESULT',
                      'native_stack_compact_test':'NATIVE_STACK_COMPACT_RESULT',
                      'native_stack_forget_proofs_test':'NATIVE_STACK_FORGET_PROOFS_RESULT',
                      'native_stack_save_validation_budget_test':'NATIVE_STACK_SAVE_VALIDATION_BUDGET_RESULT',
                      'monsterbook523_effect_scan_test':'MONSTERBOOK_EFFECT_SCAN_RESULT',
                      'native_bonus_stat_eye_main_test':'NATIVE_BONUS_EYE_RESULT',
                      'elemental_weapon_auto_hunt_main_test':'ELEMENTAL_AUTO_RESULT',
                      'native_bonus_stat_cap_main_test':'NATIVE_BONUS_CAP_RESULT',
                      'rules523_growth_main_test':'RULES523_GROWTH_RESULT',
                      'quickslot_priority_switch_main_test':'QUICKSLOT_PRIORITY_RESULT',
                      'native_rune_slot_main_test':'NATIVE_RUNE_SLOT_RESULT',
                      'character_card_page_main_test':'CHARACTER_CARD_PAGE_RESULT',
                      'native_exact_experience_main_test':'NATIVE_EXACT_EXPERIENCE_RESULT',
                      'item_use523_stored_experience_test':'ITEM_USE523_STORED_EXPERIENCE_RESULT',
                      'native_firework_main_test':'NATIVE_FIREWORK_MAIN_RESULT',
                      'native_growth_catalyst_main_test':'NATIVE_GROWTH_CATALYST_MAIN_RESULT',
                      'native_manual_scrolls_main_test':'NATIVE_MANUAL_SCROLLS_MAIN_RESULT',
                      'native_unique_growth_scroll_main_test':'NATIVE_UNIQUE_GROWTH_SCROLL_RESULT',
                      'native_fusion_points_main_test':'NATIVE_FUSION_POINTS_MAIN_RESULT',
                      'rules523_fusion_main_test':'RULES523_FUSION_RESULT',
                      'rules523_mystery_main_test':'RULES523_MYSTERY_RESULT',
                      'native_inventory_slot_names_main_test':'NATIVE_INVENTORY_SLOT_NAMES_RESULT',
                      'native_timed_buff_publish_main_test':'NATIVE_TIMED_BUFF_PUBLISH_RESULT',
                      'native_exact_card_choice_main_test':'EXACT_CHOICE_RESULT',
                      'native_complex_card_boxes_main_test':'COMPLEX_CARD_BOXES_RESULT',
                      'selectable_reward_single_name_main_test':'SELECTABLE_REWARD_SINGLE_NAME_RESULT',
                      'box_open_name_main_test':'BOX_OPEN_NAME_RESULT',
                      'bag_box_quantity_main_test':'BAG_BOX_QUANTITY_RESULT',
                      'shop_bag_openings_main_test':'BAG_BOX_QUANTITY_RESULT',
                      'native_witch_mana_potions_main_test':'WITCH_MANA_MAIN_RESULT',
                      'native_auto_hp_potion_main_test':'NATIVE_AUTO_HP_MAIN_RESULT',
                      'native_antidote_owner_main_test':'ANTIDOTE_OWNER_MAIN_RESULT',
                      'native_trial_coin_main_test':'TRIAL_COIN_MAIN_RESULT',
                      'native_timed_selection_boxes_main_test':'TIMED_SELECTION_MAIN_RESULT',
                      'native_growth_adena_potions_main_test':'GROWTH_ADENA_MAIN_RESULT',
                      'native_event_box_rewards_main_test':'NATIVE_EVENT_BOX_RESULT',
                      'quest_only_retirement_main_test':'QUEST_ONLY_RETIREMENT_RESULT',
                      'buff_received_reduction_main_test':'BUFF_RECEIVED_REDUCTION_RESULT',
                      'source_item_visible_action_main_test':'ITEM_VISIBLE_ACTION_RESULT',
                      'save_provenance_trim_test':'SAVE_PROVENANCE_TRIM_RESULT',
                      'save_record_template_trim_test':'SAVE_RECORD_TEMPLATE_TRIM_RESULT',
                      'map_time_lock523_test':'MAP_TIME_LOCK523_RESULT',
                      'map_time_recharge523_test':'MAP_TIME_RECHARGE523_RESULT',
                      'items523_location_teleport_test':'ITEMS523_LOCATION_TELEPORT_RESULT',
                      'item_scroll_arrival_waive523_test':'ITEM_SCROLL_ARRIVAL_RESULT',
                      'travel_item_publish_main_test':'TRAVEL_ITEM_PUBLISH_RESULT',
                      'left_land_release_main_test':'LEFT_LAND_RELEASE_RESULT',
                      'items523_item_life_test':'ITEM_LIFE523_RESULT',
                      'items523_invoke_replacement_test':'INVOKE_REPLACE523_RESULT',
                      'items523_equipment_buff_test':'EQUIPMENT_BUFF523_RESULT',
                      'items523_luckybag_approx_test':'LUCKYBAG_APPROX_RESULT',
                      'items523_luckybag_approx2_test':'LUCKYBAG_APPROX2_RESULT',
                      'auto_hunt_return_main_test':'AUTO_HUNT_RETURN_RESULT',
                      'exit_task_drain_test':'EXIT_TASK_DRAIN_RESULT',
                      'unconfirmed523_item_contracts_bake_test':'UNCONFIRMED523_ITEM_CONTRACTS_BAKE_RESULT',
                      'drop_idle_prewarm_main_test':'DROP_IDLE_PREWARM_RESULT',
                      'einasad_untradable_drop_main_test':'EINASAD_UNTRADABLE_DROP_RESULT',
                      'ground_neglect_lifetime_main_test':'GROUND_NEGLECT_LIFETIME_RESULT',
                      'coin3252_drop_main_test':'COIN3252_DROP_RESULT',
                      'reload_drop_map_id_main_test':'RELOAD_DROP_MAP_ID_RESULT',
                      'ground_drop_after_restart_main_test':'GROUND_DROP_AFTER_RESTART_RESULT',
                      'ground_drop_new_process_main_test':'GROUND_DROP_NEW_PROCESS_RESULT',
                      'gacha_craft_graph_cache_test':'GACHA_CRAFT_GRAPH_CACHE_RESULT',
                      'item_reference_parts_test':'ITEM_REFERENCE_PARTS_RESULT',
                      'buff_forbidden_area_removed_main_test':'BUFF_FORBIDDEN_AREA_REMOVED_RESULT',
                      'trial_tower_area_switch_main_test':'TRIAL_TOWER_AREA_SWITCH_RESULT',
                      'level_up_presentation_reuse_main_test':'LEVEL_UP_PRESENTATION_REUSE_RESULT',
                      'hud_publish_domains_test':'HUD_PUBLISH_DOMAINS_RESULT',
                      'hud_publish_stats_cost_test':'HUD_PUBLISH_STATS_COST_RESULT',
                      'hud_stat_memo_equivalence_test':'HUD_STAT_MEMO_EQUIVALENCE_RESULT',
                      'current523_host_world_test':'CURRENT523_HOST_WORLD_RESULT',
                      'updater_test':'UPDATER_RESULT',
                      'current523_server_profile_test':'CURRENT523_SERVER_PROFILE_RESULT',
                      'current523_bank_objects_test':'CURRENT523_BANK_OBJECTS_RESULT',
                      'current523_bank_object_timing_test':'CURRENT523_BANK_OBJECT_TIMING_RESULT',
                      'current523_bank_object_layers_test':'CURRENT523_BANK_OBJECT_LAYERS_RESULT',
                      'current523_bank_object_static_attributes_test':'CURRENT523_BANK_OBJECT_STATIC_ATTRIBUTES_RESULT',
                      'current523_bank_object_refresh_test':'CURRENT523_BANK_OBJECT_REFRESH_RESULT',
                      'current523_bank_object_load_budget_test':'MAP_OBJECT_LOAD_BUDGET_RESULT',
                      'current523_bank_object_inputs_off_main_test':'MAP_OBJECT_INPUTS_OFF_MAIN_RESULT',
                      'current523_bank_object_cull_test':'CURRENT523_BANK_OBJECT_CULL_RESULT',
                      'current523_map_frame_spread_test':'MAP_FRAME_SPREAD_RESULT',
                      'current523_map_foreground_test':'MAP_FOREGROUND_RESULT',
                      'current523_map_motion_test':'MAP_MOTION_RESULT',
                      'current523_map_streaming_work_test':'MAP_STREAMING_WORK_RESULT',
                      'current523_tile_metadata_test':'TILE_METADATA_WORK_RESULT',
                      'current523_map_upload_budget_test':'MAP_UPLOAD_BUDGET_RESULT',
                      'population_activity_context_test':'POPULATION_ACTIVITY_RESULT',
                      'monster_path_budget_test':'MONSTER_PATH_BUDGET_RESULT',
                      'current523_bank_animation_visits_test':'MAP_ANIMATION_VISITS_RESULT',
                      'source_inventory_selection_ack_test':'SOURCE_INVENTORY_SELECTION_ACK_RESULT',
                      'source_inventory_tap_action_test':'INVENTORY_TAP_ACTION_RESULT',
                      'source_inventory_controls_main_test':'SOURCE_INVENTORY_CONTROLS_RESULT',
                      'source523_card_collection_completion_main_test':'WHOLE_CARD_COLLECTION_NOTICE_MAIN_RESULT',
                      'release_playtest_grants_removed_main_test':'RELEASE_PLAYTEST_GRANTS_RESULT',
                      'tower_clear_recovery_main_test':'TOWER_CLEAR_MAIN_RESULT',
                      'source_bag_detail_entry_main_test':'SOURCE_BAG_DETAIL_ENTRY_RESULT',
                      'original_bag_linked_actions_main_test':'ORIGINAL_BAG_LINKED_ACTIONS_RESULT',
                      'source_item_action_routes_main_test':'SOURCE_ITEM_ACTION_ROUTES_RESULT',
                      'source_inventory_header_refresh_test':'SOURCE_INVENTORY_HEADER_REFRESH_RESULT',
                      'source_inventory_chrome_stage_budget_test':'SOURCE_INVENTORY_CHROME_STAGE_BUDGET_RESULT',
                      'source_inventory_virtual_rows_test':'SOURCE_INVENTORY_VIRTUAL_ROWS_RESULT',
                      'source_inventory_reopen_test':'SOURCE_INVENTORY_REOPEN_RESULT',
                      'inventory_reopen_relayout_main_test':'INVENTORY_RELAYOUT_RESULT',
                      'card_bag_open_work_main_test':'CARD_BAG_OPEN_WORK_RESULT',
                      'source_inventory_class_fit_test':'SOURCE_INVENTORY_CLASS_FIT_RESULT',
                      'source_text_costs_test':'SOURCE_TEXT_COSTS_RESULT',
                      'source_material_display_updates_test':'SOURCE_MATERIAL_DISPLAY_UPDATES_RESULT',
                      'source_ui_timeline_selection_test':'SOURCE_UI_TIMELINE_SELECTION_RESULT',
                      'source_death_popup_main_test':'SOURCE_DEATH_POPUP_RESULT',
                      'death_stat_native_items_main_test':'DEATH_STAT_NATIVE_RESULT',
                      'event_pictures523_main_test':'EVENT_PICTURES523_RESULT',
                      'source_ui_display_sync_test':'SOURCE_UI_DISPLAY_SYNC_RESULT',
                      'source_monsterbook_grade_monsters_main_test':'SOURCE_MONSTERBOOK_GRADE_RESULT',
                      'source_ui_process_lifecycle_test':'SOURCE_UI_PROCESS_LIFECYCLE_RESULT',
                      'current523_ti2_display_alpha_test':'CURRENT523_TI2_DISPLAY_ALPHA_RESULT',
                      'current523_ti2_display_diag_test':'CURRENT523_TI2_DISPLAY_DIAG_RESULT',
                      'current523_ti2_inspector_test':'CURRENT523_TI2_INSPECTOR_RESULT',
                      'current523_buff_effect_test':'CURRENT523_BUFF_EFFECT_RESULT',
                      'status_pictures523_main_test':'STATUS_PICTURES523_RESULT',
                      'item_use523_buffs_test':'ITEM_USE523_BUFFS_RESULT',
                      'item_use523_infinite_buffs_test':'ITEM_USE523_INFINITE_BUFFS_RESULT',
                      'item_icon_identity_test':'ITEM_ICON_IDENTITY_RESULT',
                      'held_item_own_icon_test':'HELD_ITEM_OWN_ICON_RESULT',
                      'acceleration523_potion_test':'ACCELERATION523_POTION_RESULT',
                      'full_menu_touch_test':'FULL_MENU_TOUCH_RESULT',
                      'retired_menu_sections_test':'RETIRED_MENU_SECTIONS_RESULT',
                      'release_screen_text_test':'RELEASE_SCREEN_TEXT_RESULT',
                      'release_screens_developer_text_main_test':'RELEASE_SCREENS_DEV_TEXT_RESULT',
                      'original_ui_reward_item_info_test':'ORIGINAL_UI_REWARD_ITEM_INFO_RESULT',
                      'dialog_touch_test':'DIALOG_TOUCH_RESULT',
                      'ground_item_sharp_test':'GROUND_ITEM_SHARP_RESULT',
                      'current523_main_ui_test':'CURRENT523_MAIN_UI_RESULT',
                      'original_ui_blessing_tooltip_test':'ORIGINAL_UI_BLESSING_TOOLTIP_RESULT',
                      'current523_mastery_points_test':'CURRENT523_MASTERY_POINTS_RESULT',
                      'item_use523_scrolls_test':'ITEM_USE523_SCROLLS_RESULT',
                      'item_use523_legacy_skill_books_test':'LEGACY_SKILL_BOOKS_RESULT',
                      'current523_installed_spawn_definitions_test':'CURRENT523_INSTALLED_SPAWN_DEFINITIONS_RESULT',
                      'boot_index_once_test':'BOOT_INDEX_ONCE_RESULT',
                      'hud_potion_select_test':'HUD_POTION_SELECT_RESULT',
                      'awakening_result_ui_pack_test':'AWAKENING_RESULT_UI_PACK_RESULT',
                      'enchant_awakening_tap_reveal_test':'ENCHANT_AWAKENING_TAP_REVEAL_RESULT',
                      'hud_charinfo_route_test':'HUD_CHARINFO_ROUTE_RESULT',
                      'alignment_hud_main_test':'ALIGNMENT_HUD_RESULT',
                      'alignment_buffs_main_test':'ALIGNMENT_BUFFS_RESULT',
                      'stat_points_original_route_test':'STAT_POINTS_ROUTE_RESULT',
                      'character_stat_page_complete_test':'CHARACTER_STAT_PAGE_RESULT',
                      'character_nickname_tab_test':'CHARACTER_NICKNAME_TAB_RESULT',
                      'combat_log_original_list_main_test':'COMBAT_LOG_LIST_RESULT',
                      'ui_navigation_preservation_test':'UI_NAVIGATION_RESULT',
                      'back_key_main_test':'BACK_KEY_RESULT',
                      'original_ui_probe_character_inventory_test':'ORIGINAL_UI_PROBE_RESULT',
                      'character_equipped_tap_detail_main_test':'CHARACTER_EQUIPPED_TAP_DETAIL_RESULT',
                      'character_equipment_refresh_main_test':'EQUIP_REFRESH_RESULT',
                      'bless_glint_screens_main_test':'BLESS_GLINT_SCREENS_RESULT',
                      'player_body_redraw_main_test':'PLAYER_BODY_REDRAW_RESULT',
                      'shop_card_detail_main_test':'SHOP_CARD_DETAIL_RESULT',
                      'shop_tab_switch_main_test':'SHOP_TAB_SWITCH_RESULT',
                      'shop_listing_kept_main_test':'SHOP_LISTING_RESULT',
                      'shop_holy_water_main_test':'SHOP_HOLY_WATER_RESULT',
                      'source_item_bless_fx_test':'SOURCE_ITEM_BLESS_FX_RESULT',
                      'inventory_multi_dissolve_test':'INVENTORY_MULTI_DISSOLVE_RESULT',
                      'equipment_sets_test':'EQUIPMENT_SETS_RESULT',
                      'elixir_production_tab_test':'ELIXIR_PRODUCTION_TAB_RESULT',
                      'stat_detail_bookmark_test':'STAT_DETAIL_BOOKMARK_RESULT',
                      'source523_cash_box_open_test':'SOURCE523_CASH_BOX_OPEN_RESULT',
                      'item_use523_boxes_test':'ITEM_USE523_BOXES_RESULT',
                      'item_use523_box_remainders_test':'ITEM_USE523_BOX_REMAINDERS_RESULT',
                      'item_use523_plain_balance_owners_test':'PLAIN_BALANCE_OWNERS_RESULT',
                      'item_use523_hp_class_interval_test':'ITEM_USE523_HP_CLASS_INTERVAL_RESULT',
                      'source523_image_pack_bake_test':'SOURCE523_IMAGE_PACK_BAKE_RESULT',
                      'skill_awakening_book_picture_main_test':'SKILL_AWAKENING_BOOK_PICTURE_RESULT',
                      'skill_awakening_book_list_test':'SKILL_AWAKENING_BOOK_LIST_RESULT',
                      'skill_awakening_book_list_main_test':'SKILL_AWAKEN_BOOK_LIST_MAIN_RESULT',
                      'card_awakening_hunt_exp_main_test':'CARD_AWAKENING_HUNT_RESULT',
                      'enchant_rank_options_main_test':'ENCHANT_RANK_OPTIONS_RESULT',
                      'item_identity_phone_parity_test':'ITEM_IDENTITY_PHONE_RESULT',
                      'change_detail_card_front_test':'CHANGE_DETAIL_CARD_FRONT_RESULT',
                      'change_grade_sort_order_test':'CHANGE_GRADE_SORT_RESULT',
                      'original_item_tooltip_test':'ORIGINAL_ITEM_TOOLTIP_RESULT',
                      'original_bag_item_detail_test':'ORIGINAL_BAG_ITEM_DETAIL_RESULT',
                      'card_name_grade_colors_test':'CARD_NAME_GRADE_COLORS_RESULT',
                      'name_card_refont_test':'NAME_CARD_REFONT_RESULT',
                      'bag_detail_buttons_phone_test':'BAG_DETAIL_BUTTONS_PHONE_RESULT',
                      'source_gender_selection_test':'SOURCE_GENDER_SELECTION_RESULT',
                      'current523_sp2_bounds_rule_test':'CURRENT523_SP2_BOUNDS_RULE_RESULT',
                      'zip_table_rows_test':'ZIP_TABLE_ROWS_RESULT',
                      'source523_prebake_test':'SOURCE523_PREBAKE_RESULT',
                      'domination_stone_test':'DOMINATION_STONE_RESULT',
                      'domination_merge_probability_test':'DOMINATION_MERGE_PROBABILITY_RESULT',
                      'vfx_draw_transform_test':'VFX_DRAW_TRANSFORM_RESULT',
                      'combat_vfx_test':'COMBAT_VFX_RESULT',
                      'flight_lifecycle_test':'FLIGHT_LIFECYCLE_RESULT',
                      'original_ui_domination_inventory_test':'ORIGINAL_UI_DOMINATION_INVENTORY_RESULT',
                      'domination_dismantle_main_test':'DOMINATION_DISMANTLE_RESULT',
                      'original_ui_orim_skill_test':'ORIGINAL_UI_ORIM_SKILL_RESULT',
                      'routine523_test':'ROUTINE523_RESULT',
                      'archived_exact_rows523_main_test':'ARCHIVED_EXACT_ROWS523_RESULT',
                      'routine523_approx_test':'ROUTINE523_APPROX_RESULT',
                      'routine_claim_all_partial_main_test':'ROUTINE_CLAIM_ALL_RESULT',
                      'acquisition_emblem523_test':'ACQEMB523_RESULT',
                      'original_ui_death_window_test':'ORIGINAL_UI_DEATH_WINDOW_RESULT',
                      'clan523_test':'CLAN523_RESULT', 'clan523_society_test':'CLAN523_SOCIETY_RESULT',
                      'clan523_approx_test':'CLAN523_APPROX_RESULT',
                      'clan_original_touch_main_test':'CLAN_ORIGINAL_TOUCH_RESULT',
                      'spell_move523_test':'SPELL_MOVE523_RESULT',
                      'polymorph_weapon_limit523_test':'POLYMORPH_WEAPON_LIMIT523_RESULT',
                      'spell_move_polymorph523_main_test':'SPELL_MOVE_POLYMORPH523_MAIN_RESULT',
                      'skill523_source_hold_test':'SKILL523_SOURCE_HOLD_RESULT',
                      'reference_skills523_main_test':'REFERENCE_SKILLS523_RESULT',
                      'clan_merchant_aura_main_test':'CLAN_MERCHANT_AURA_RESULT',
                      'exchange_spirit_crystal_learn_main_test':'EXCHANGE_SPIRIT_CRYSTAL_LEARN_RESULT',
                      'spirit_school_change_main_test':'SPIRIT_SCHOOL_CHANGE_RESULT',
                      'magic_master_choice_main_test':'MAGIC_MASTER_CHOICE_RESULT',
                      'warrior_awakening_choice_main_test':'WARRIOR_AWAKENING_RESULT',
                      'spell_group_conversion_main_test':'SPELL_GROUP_MAIN_RESULT',
                      'skill_material_native_grant_main_test':'SKILL_MATERIAL_NATIVE_GRANT_RESULT',
                      'skill_usage_sweep_main_test':'SKILL_USAGE_SWEEP_RESULT',
                      'skill_effect_cooldown_sweep_main_test':'SKILL_EFFECT_COOLDOWN_SWEEP_RESULT',
                      'skill_target_effect_sweep_main_test':'SKILL_TARGET_EFFECT_SWEEP_RESULT',
                      'cast_publish_main_test':'CAST_PUBLISH_RESULT',
                      'arrow_shot_publish_main_test':'ARROW_SHOT_PUBLISH_RESULT',
                      'item_use_publish_main_test':'ARROW_SHOT_PUBLISH_RESULT',
                      'skill_effect_handler_coverage_test':'SKILL_EFFECT_HANDLER_RESULT',
                      'skill_window_player_view_test':'SKILL_WINDOW_PLAYER_VIEW_RESULT',
                      'world_leave_memory_main_test':'WORLD_LEAVE_MEMORY_RESULT',
                      'world_tables_packed_test':'WORLD_TABLES_PACKED_RESULT',
                      'original_reads_kept_main_test':'ORIGINAL_READS_KEPT_RESULT',
                      'requantified_proof_main_test':'REQUANTIFIED_PROOF_RESULT',
                      'worn_change_marks_test':'WORN_CHANGE_MARKS_RESULT',
                      'card_sums_kept_main_test':'CARD_SUMS_KEPT_RESULT',
                      'skill523_engine_test':'SKILL523_ENGINE_RESULT',
                      'skill523_approx_test':'SKILL523_APPROX_RESULT',
                      'card_requirement523_test':'CARD_REQUIREMENT523_RESULT',
                      'skill523_receivers_test':'SKILL523_RECEIVERS_RESULT',
                      'items523_equip_spell_test':'EQUIP_SPELL523_RESULT',
                      'orim523_test':'ORIM523_RESULT',
                      'dungeon_extras523_test':'DUNGEON_EXTRAS523_RESULT',
                      'orim523_hero_visual_test':'ORIM523_HERO_VISUAL_RESULT',
                      'orim523_bodies_test':'ORIM523_BODIES_RESULT',
                      'source_only_host_fx_test':'SOURCE_ONLY_HOST_FX_RESULT',
                      'monster_hit_critical_vfx_main_test':'MONSTER_HIT_CRITICAL_VFX_RESULT',
                      'reference_sp2_node_layout_test':'REFERENCE_SP2_NODE_LAYOUT_RESULT',
                      'source_effect_validation_once_test':'SOURCE_EFFECT_VALIDATION_ONCE_RESULT',
                      'reference_sp2_native_build_test':'REFERENCE_SP2_NATIVE_BUILD_RESULT',
                      'reference_sp2_prepared_bank_test':'REFERENCE_SP2_PREPARED_BANK_RESULT', 'drop_effect_shared_bank_test':'DROP_EFFECT_SHARED_RESULT',
                      'reference_sp2_role_split_test':'REFERENCE_SP2_ROLE_SPLIT_RESULT',
                      'reference_sp2_member_split_test':'REFERENCE_SP2_MEMBER_SPLIT_RESULT',
                      'sp2_background_load_test':'SP2_BACKGROUND_LOAD_RESULT',
                      'effect_manifest_rejected_prewarm_test':'EFFECT_MANIFEST_REJECTED_PREWARM_RESULT',
                      'sp2_background_reentry_test':'SP2_BACKGROUND_REENTRY_RESULT',
                      'minigame523_scope_test':'MINIGAME523_RESULT',
                      'content523_test':'CONTENT523_RESULT',
                      'content523_approx_test':'CONTENT523_APPROX_RESULT',
                      'escaros_teleporter_merge_main_test':'ESCAROS_TELEPORT_RESULT',
                      'escaros_artifact_move_main_test':'ESCAROS_ARTIFACT_MOVE_RESULT',
                      'elf_reward_rows_main_test':'ELF_REWARD_ROWS_RESULT',
                      'elf_entry_cards_main_test':'ELF_ENTRY_RESULT',
                      'elf_defense_page_main_test':'ELF_DEFENSE_PAGE_RESULT',
                      'field_activities_hidden_rows_main_test':'FIELD_ACTIVITIES_HIDDEN_RESULT',
                      'escaros_landmark_popup_main_test':'ESCAROS_LANDMARK_RESULT',
                      'kept_diamond_rewards_main_test':'KEPT_DIAMOND_REWARDS_RESULT',
                      'kept_diamond_conversion_main_test':'KEPT_DIAMOND_CONVERSION_RESULT',
                      'kept_diamond_conversion_accounts_main_test':'KEPT_DIAMOND_ACCOUNTS_RESULT',
                      'counted_waters_main_test':'COUNTED_WATERS_RESULT',
                      'counted_waters_accounts_main_test':'COUNTED_WATERS_ACCOUNTS_RESULT',
                      'bound_waters_store_main_test':'BOUND_WATERS_RESULT',
                      'shop_items_store_main_test':'SHOP_ITEMS_STORE_RESULT',
                      'inventory_maintenance_no_route_test':'INVENTORY_MAINTENANCE_NO_ROUTE_RESULT',
                      'schedule_return_test':'SCHEDULE_RETURN_RESULT',
                      'rules523_auto_main_test':'RULES523_AUTO_RESULT',
                      'schedule_time_limit_test':'SCHEDULE_TIME_LIMIT_RESULT',
                      'schedule_option_tab_test':'SCHEDULE_OPTION_TAB_RESULT',
                      'schedule_option_tab_main_test':'SCHEDULE_OPTION_TAB_MAIN_RESULT',
                      'general_save_reservation_test':'GENERAL_SAVE_RESERVATION_RESULT',
                      'original_skill_warehouse_migration_test':'ORIGINAL_SKILL_WAREHOUSE_MIGRATION_RESULT',
                      'original_skill_restore_guard_test':'ORIGINAL_SKILL_RESTORE_GUARD_RESULT',
                      'card_selection_save_test':'CARD_SELECTION_SAVE_RESULT',
                      'warehouse_persistence_test':'WAREHOUSE_PERSISTENCE_RESULT',
                      'death523_clock_floor_test':'DEATH523_CLOCK_FLOOR_RESULT',
                      'protection523_clock_floor_test':'PROTECTION523_CLOCK_FLOOR_RESULT',
                      'boot_guard_test':'BOOT_GUARD_RESULT',
                      'patch523_enhancement_guard_test':'PATCH523_ENHANCEMENT_GUARDS',
                      'card_draw_fusion_test':'CARD_DRAW_FUSION_RESULT',
                      'combat_resolution_equivalence_test':'COMBAT_RESOLUTION_RESULT',
                      'weapon_size_damage_test':'WEAPON_SIZE_DAMAGE_RESULT',
                      'weapon_rules_smoke_test':'WEAPON_RULES_RESULT',
                      'equipment_collection_stats_test':'COLLECTION_STATS_RESULT',
                      'item_buff_tick_publish_test':'ITEM_BUFF_TICK_PUBLISH_RESULT',
                      'source523_shop_catalog_test':'SOURCE523_SHOP_CATALOG_RESULT',
                      'card_draw_world_atomicity_test':'CARD_DRAW_WORLD_ATOMICITY_RESULT',
                      'warehouse_native_stack_fold_main_test':'WAREHOUSE_OWN_STOCK_MAIN_RESULT',
                      'warehouse_own_stock_main_test':'WAREHOUSE_OWN_STOCK_MAIN_RESULT',
                      'source523_seal_scroll_bag_test':'SOURCE523_SEAL_SCROLL_BAG_RESULT',
                      'chaos_trade_main_test':'CHAOS_MENU_RESULT',
                      'crafted_item_uses_main_test':'CHAOS_MENU_RESULT',
                      'mastery523_native_payment_main_test':'MASTERY_NATIVE_PAYMENT_RESULT',
                      'patch523_final_blow_main_test':'PATCH523_FINAL_BLOW_MAIN_RESULT',
                      'patch523_local_typed_hits_main_test':'PATCH523_LOCAL_TYPED_HITS_RESULT',
                      'system_loot_box_main_test':'BAG_BOX_QUANTITY_RESULT',
                      'expedition523_reward_inventory_test':'EXPEDITION523_REWARD_INVENTORY_RESULT',
                      'ui_consume_transfer_main_test':'UI_CONSUME_RESULT',
                      'clear_drops_ground_map_main_test':'CLEAR_DROPS_MAP_RESULT',
                      'source523_cash_market_test':'SOURCE523_CASH_MARKET_RESULT'}[name]
            if guard is not None:
                guard.begin(name)
            try:
                outcome = run_check(name, command, project, logs/(log_name+'.txt'), {**env, **CHECK_ENV.get(name, {})}, marker,
                          isolate_profile=project != target if isolate is None else isolate, profile_args=profile_args)
            finally:
                if guard is not None:
                    guard.end(name)
            if outcome.get('status') == 'skipped':
                with skipped_lock:
                    skipped.append([name, outcome['reason']])
                print('CORE_CHECK_SKIPPED', name, outcome['reason'], flush=True)
                print('::warning title=Core skipped::' + (name + ': ' + outcome['reason']).replace('%','%25').replace('\r','%0D').replace('\n','%0A'), flush=True)
            else:
                print('CORE_CHECK_OK', name, *[EMPTY_PROFILE] * (EMPTY_PROFILE in profile_args), flush=True)

        if not args.shards:
            try:
                run_core_checks(CHECKS, target, execute, args.parallel_isolated, args.shared_lanes)
            finally:
                report_skipped(skipped, len(CHECKS))
            return
        done = []
        done_lock = Lock()

        failures = []

        def execute_planned(index, name, user_args, project, isolate):
            if args.keep_going:
                # Report every failing check of the shard, not only the first.
                try:
                    execute(name, user_args, project, isolate)
                except Exception as error:
                    with done_lock:
                        # A timeout names the command only, which both entries share.
                        failures.append(str(error) + (f' (log {check_log_name(name, user_args)}.txt)' if isinstance(error, subprocess.TimeoutExpired) else ''))
                    print('CORE_CHECK_FAILED', name, *[EMPTY_PROFILE] * (EMPTY_PROFILE in user_args), flush=True)
                    return
            else:
                execute(name, user_args, project, isolate)
            with done_lock:
                done.append([index, name, list(user_args)])

        try:
            cold = load_cold_checks()
            if args.prepared_profile and all(starts_empty(name, user_args, cold) for lane in plan[args.shard] for _, name, user_args in lane['checks']):
                print('CORE_PREPARED_PROFILE not needed: every check of this shard starts empty', flush=True)
            elif args.prepared_profile:
                prepare_profile([args.godot, '--headless', '--path', str(target), '--', *args.user_arg], target,
                                Path(profile), logs / PREPARED_LOG, env, guard, failures)
            try:
                run_shard_lanes(plan[args.shard], target, execute_planned)
            finally:
                if guard is not None:
                    try:
                        guard.finish()
                    except RuntimeError as error:
                        failures.append(str(error))
            if failures:
                raise RuntimeError(f'{len(failures)} checks failed in shard {args.shard}')
        except Exception as error:
            if str(error) not in failures and not str(error).endswith(f'checks failed in shard {args.shard}'):
                failures.append(str(error))
            raise
        finally:
            receipt.update(completed=sorted(done), failures=failures, skipped=sorted(skipped))
            (logs / SHARD_RESULT).write_text(json.dumps(receipt, indent=1))
            copies = PREPARED_PROFILE.get('copies', [])
            if copies:
                print('CORE_PREPARED_COPIES', json.dumps({'count': len(copies), 'seconds_total': round(sum(copies), 1),
                                                          'seconds_max': round(max(copies), 1)}), flush=True)
            print('CORE_SHARD_RESULT', json.dumps({'shard': args.shard, 'completed': len(done),
                  'planned': receipt['planned'], 'skipped': len(skipped), 'failures': failures}), flush=True)
            report_skipped(skipped, receipt['planned'])

if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('::error title=Core gate::'+str(error).replace('%','%25').replace('\r','%0D').replace('\n','%0A'), flush=True)
        raise



