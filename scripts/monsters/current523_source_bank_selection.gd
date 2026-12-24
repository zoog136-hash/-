extends RefCounted
## Exact current source visuals for an encounter already admitted by map policy.
## Source stats, placement, counts and respawn remain with the existing monster path.
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const BANK = preload("res://scripts/resources/reference_sp2_bank.gd")
# tools/monsters/build_base508_monster_pack_v2.py uses these same core roles.
# Current ListSprAction supplies their typed MotionType/weapon family below.
const CORE_ACTIONS = {"idle":3, "walk":0, "attack":1, "hit":2, "death":8}
const CORE_MOTIONS = {"idle":4, "walk":1, "attack":2, "hit":3, "death":5}
const LOOPS = {"idle":true, "walk":true, "attack":false, "hit":false, "death":false}
const ADMITTED_NPC_FIELDS = ["ID", "Sprite", "HP", "MP", "AC", "MR", "Exp", "Category", "IsOccupyLandTile", "TestNPC"]
const SOURCE_ONLY_REQUEST = "current523_source_only"
const CURRENT_ADMISSION_IDENTITY = "current523_npc_source_identity"

## Some original sprites (large field bosses such as Sprite 16248, 질풍의 거대
## 드레이크) have no damaged action (ListSprAction 2) in the bank. Requiring it
## failed the whole view and the boss was spawned with no picture (Twm diag
## 2026-11-29: 5 of 48 boss kinds). Such a sprite keeps the other core roles
## and shows its movement pose while hit, as the original client draws no
## damaged motion it does not have. Sprites that declare it are unchanged
## (their cooked inputs stay the same).
##
## The same holds for the other roles a body can be drawn without (2026-12-06
## "안보이는 보스가 또있어"): a sprite whose bank declares no attack (1) or
## death (8) keeps its movement pose while attacking and leaves no body when
## it dies; a sprite with no breathing/idle action (3), as older field-boss
## bodies may be, stands in the first frame of its walk (0), the pose the
## original client shows for such a body. A body without walk stands in its
## idle (WALK_FROM_IDLE_STATUS below).
## Only actions the bank manifest declares absent (0) are dropped; an unknown
## manifest or sprite (-1) keeps the full set and the bank still decides.
const IDLE_FROM_WALK_STATUS = "source_idle_action_absent_walk_first_frame_used"
## A body that declares no walk (0) but its idle (3) stands in its idle pose
## while it moves (2026-12-06 "보스도 여전히 안보이고": 71684 [신념의 탑]
## 교만의 왕자 데우스, Sprite 21326, declares attack 1 / damaged 2 / idle 3 /
## death 8 / casts 18 19 30 95 and no walk; requiring the walk failed the
## whole view and the boss fought with a name plate, HP bar and spell effects
## but no body). Coordinator decision 2026-12-06 ("every monster visible"):
## this holds for every spawned NPC body (딥 플라워, 폭탄 꽃, 텐타클, torches,
## chests ...), not only bosses. The cook filter admits them the same way
## (cook_core_actions, 2026-12-09: the phone game pack has no original
## fallback, measured 109 such sprites / 267 spawned NpcClass rows).
const WALK_FROM_IDLE_STATUS = "source_walk_action_absent_idle_pose_used"
static func core_roles_for(sprite_id: int, manifest_path: String, manifest_sha: String) -> Array:
	var actions: Dictionary = CORE_ACTIONS.duplicate()
	var loops: Dictionary = LOOPS.duplicate()
	var status: String = "core_actions_declared"
	var declared: Variant = _declared_actions(sprite_id, manifest_path, manifest_sha)
	if not declared is Dictionary: return [actions, loops, status]
	var walk_from_idle: bool = false
	if not (declared as Dictionary).get(str(int(CORE_ACTIONS.walk))) is Dictionary:
		var family: Array = _weapon_family_roles(declared)
		if not family.is_empty(): return family
		walk_from_idle = (declared as Dictionary).get(str(int(CORE_ACTIONS.idle))) is Dictionary
	var absent: Array[String] = []
	for role: String in ["hit", "attack", "death", "idle"]:
		if not (declared as Dictionary).get(str(int(CORE_ACTIONS[role]))) is Dictionary: absent.append(role)
	if absent == ["hit"] and not walk_from_idle:
		actions.erase("hit")
		loops.erase("hit")
		return [actions, loops, "source_hit_action_absent_movement_pose_used"]
	if absent.is_empty() and not walk_from_idle: return [actions, loops, status]
	var statuses: Array[String] = []
	if walk_from_idle:
		actions["walk"] = int(CORE_ACTIONS.idle)
		statuses.append(WALK_FROM_IDLE_STATUS)
	for role: String in absent:
		if role == "idle":
			# Only when the walk is declared; otherwise the bank still decides.
			if not (declared as Dictionary).get(str(int(CORE_ACTIONS.walk))) is Dictionary: continue
			actions["idle"] = int(CORE_ACTIONS.walk)
			statuses.append(IDLE_FROM_WALK_STATUS)
			continue
		actions.erase(role)
		loops.erase(role)
		statuses.append("source_%s_action_absent" % role)
	return [actions, loops, ",".join(statuses) if not statuses.is_empty() else status]

## True when a non-test NpcClass row of the loaded original tables uses
## `sprite_id` as a boss: HighPrioritySelectable (the original boss target
## priority; 데우스, 제브 레퀴, 기르타스), a bracketed name label carrying
## 보스 ([필드보스 ...], [보스], [잊섬보스] ...) or a UIBossNpcClass row (the
## original boss name card, when that table is installed). False when the tables are not
## loaded. Memoised per sprite while the same tables stay loaded.
static var _boss_body_memo: Dictionary = {}
static func boss_body_sprite(sprite_id: int) -> bool:
	var rows: Array[Dictionary] = SOURCE.table_where("NpcClass", "Sprite", sprite_id)
	if rows.is_empty(): return false
	var key: String = var_to_str([sprite_id, rows.size(), int(rows[0].get("ID", -1))])
	if _boss_body_memo.has(key): return bool(_boss_body_memo[key])
	var found: bool = false
	var ui_boss: bool = not SOURCE.DEF.table_metadata("UIBossNpcClass").is_empty()
	for row: Dictionary in rows:
		if row.get("TestNPC") != false: continue
		if row.get("HighPrioritySelectable") == true or BOSS_LABEL.search(str(row.get("Name", ""))) != null \
				or (ui_boss and not SOURCE.DEF.related("UIBossNpcClass", "NpcClassID", int(row.get("ID", -1))).is_empty()):
			found = true
			break
	if _boss_body_memo.size() >= 256: _boss_body_memo.clear()
	_boss_body_memo[key] = found
	return found
static var BOSS_LABEL: RegEx = RegEx.create_from_string("\\[[^\\]]*보스[^\\]]*\\]")

## A body drawn only in one weapon family (2026-12-06 pack audit: 60323
## [필드보스 리뉴얼]흑기사, Sprite 2337, NpcClass WeaponTypeID 4, declares the
## spear walk 24 / attack 25 / damaged 26 / idle 27 and death 8, none of the
## unarmed 0-3): when the unarmed walk is absent and exactly one primary
## weapon family (current523_source_bank.PRIMARY_ACTIONS, the class-body
## table) has its idle and walk declared and typed in ListSprAction, the NPC
## roles use that family; its attack and damaged actions are used when
## declared, and death (8) when declared. [] when no single family applies
## (the walk stays required; source tables not loaded count as no family).
const WEAPON_FAMILY_STATUS = "source_weapon_family_%d_core_actions_used"
static func _weapon_family_roles(declared: Dictionary) -> Array:
	var families: Array = []
	for weapon: int in SOURCE.PRIMARY_ACTIONS:
		if weapon == 0: continue
		var primary: Dictionary = SOURCE.PRIMARY_ACTIONS[weapon]
		if not declared.get(str(int(primary.idle))) is Dictionary or not declared.get(str(int(primary.walk))) is Dictionary: continue
		var typed: bool = true
		for role: String in ["idle", "walk"]:
			var row: Dictionary = SOURCE.table_row("ListSprAction", int(primary[role]))
			if row.is_empty() or row.get("WeaponType") != weapon or row.get("MotionType") != CORE_MOTIONS[role] or row.get("WeaponAlterType") != 0: typed = false
		if typed: families.append(weapon)
	if families.size() != 1: return []
	var weapon: int = int(families[0])
	var primary: Dictionary = SOURCE.PRIMARY_ACTIONS[weapon]
	var actions: Dictionary = {"idle":int(primary.idle), "walk":int(primary.walk)}
	var attack: Dictionary = SOURCE.table_row("ListSprAction", int(primary.attack))
	if declared.get(str(int(primary.attack))) is Dictionary and attack.get("WeaponType") == weapon and attack.get("MotionType") == CORE_MOTIONS.attack:
		actions["attack"] = int(primary.attack)
	var hit: Dictionary = SOURCE.source_hit_binding(weapon)
	if hit.get("ok", false) and declared.get(str(int(hit.action.ID))) is Dictionary: actions["hit"] = int(hit.action.ID)
	if declared.get(str(int(CORE_ACTIONS.death))) is Dictionary: actions["death"] = int(CORE_ACTIONS.death)
	var loops: Dictionary = {}
	for role: String in actions: loops[role] = LOOPS[role]
	return [actions, loops, WEAPON_FAMILY_STATUS % weapon, weapon]

## Reviewed same-creature bodies for NpcClass sprites the pinned bank has no
## actor for. 19339 (Summon_Barlog, 이계의 발록(변신전), field bosses 64071 /
## 70352): the pack's bank build rejected its family ("invalid layer target
## count 19339", source-family-scan-failures) and its SP2 members were not
## emitted. 20936 (DesireCave_Boss_Balrog_Before, 발록 before its change)
## declares the same list.spr scripts for attack 1, damaged 2, idle 3, cast
## 18 and 30 token for token, so the boss is drawn with that original body
## instead of none. Used only while the bank lacks the original sprite and
## declares the alternate; nothing else (identity, stats, spawn) changes.
## 17561 ([잊혀진 섬][잊섬최종보스] fg fake ancient guardian, 53571): the bank
## build left its own body layer out ("decoded SP2 exceeds 32MiB",
## Sprite134.dat 17561-0.sp2 46 MB) while 13424 (the real 에이션트 가디언,
## 53064 / 96094) declares the same fifteen actions 1 3 5 6 8 12 18 19 25 41
## 47 74 95 148 150 over the same shared layers 13425 / 13612 / 13613; the
## guardian is drawn with that original body (2026-12-08 user decision "없는
## 보스 3종은 원본 리소스를 찾아봐": same creature, original pixels).
## 13073 (오만 정상 머미 로드, 63032 / 63132 / 63332): the build rejected its
## actions over one absent clothes layer (docs/BANK_REJECTED_BODIES_20261223.md);
## 19651 (지배의 탑 정상 머미 로드, 65093 / 66044), the same-named boss, declares
## every action 13073 has (0 1 2 3 8 18 30). TWILIGHT approximation: its look
## and size are 19651's own.
const BODY_ALTERNATES = {19339: 20936, 17561: 13424, 13073: 19651}
static func body_sprite(sprite_id: int, manifest_path: String, manifest_sha: String) -> int:
	if not BODY_ALTERNATES.has(sprite_id) or _declared_actions(sprite_id, manifest_path, manifest_sha) != null: return sprite_id
	var alternate: int = int(BODY_ALTERNATES[sprite_id])
	return alternate if _declared_actions(alternate, manifest_path, manifest_sha) != null else sprite_id

## True only when the installed original bank is known and declares no actor
## for this NpcClass sprite (nor its reviewed BODY_ALTERNATES body): such an
## NPC has no original body to draw, so it is not spawned (coordinator
## 2026-12-08: "보이지 않는 적이 배치되는 건 버그"). False when the bank is not
## installed or its manifest cannot be opened: the bank still decides then.
## The quests that name such an NPC as their goal (208 for 286, 400 for
## 44921, 28731 for 73084) are unaffected: quests complete on acquisition
## (사용자 결정 2026-12-08: "퀘스트는 얻자마자 완료 조건이야, 이건 건드리지 마";
## bodiless_quest_goals_complete_test).
static func bodiless_spawn_held(sprite_id: int, context: Dictionary = {}) -> bool:
	return sprite_id in UNREAD_BODIES or body_absent_in_bank(sprite_id, context)

## Bodies the SP2 decoder still refuses: the werewolf 33 (two death frames of
## 33-24 store a right edge that wrapped past 127). It would stand unseen.
const UNREAD_BODIES: Array[int] = [33]

static func body_absent_in_bank(sprite_id: int, context: Dictionary = {}) -> bool:
	var supplied: Dictionary = SOURCE.options(context)
	if not supplied.get("ok", false): return false
	var path: String = str(supplied.options.get("manifest_path", ""))
	var sha: String = str(supplied.options.get("manifest_sha256", ""))
	if not BANK.valid_sha(sha): return false
	var opened: Dictionary = BANK.BANK_INDEX.open(path, sha, BANK.MAX_MANIFEST_JSON, true)
	if not opened.ok: return false
	return _declared_actions(body_sprite(sprite_id, path, sha), path, sha) == null

## The sprite's declared bank actions (one manifest index lookup, the same
## one BANK.declared_action reads), or null when the manifest or sprite is
## unknown.
static func _declared_actions(sprite_id: int, manifest_path: String, manifest_sha: String) -> Variant:
	if not BANK.valid_sha(manifest_sha): return null
	var opened: Dictionary = BANK.BANK_INDEX.open(manifest_path, manifest_sha, BANK.MAX_MANIFEST_JSON, true)
	if not opened.ok: return null
	var entries: Variant = opened.index.lookup("actors", "sprite:" + str(sprite_id))
	return entries if entries is Dictionary else null

## True when this selection's idle role is the walk's first frame.
static func idle_from_walk(selected: Dictionary) -> bool:
	return str(selected.get("core_role_status", "")).contains(IDLE_FROM_WALK_STATUS)

## Bank actions a cook job requires for an NPC body: exactly the core roles
## select()/cook_selection() use (core_roles_for), so the cook tool never
## filters out a sprite the game can draw. A walkless body (boss or not) is
## cooked standing in its idle like the runtime draws it: the phone game pack
## refuses the original-bank fallback (cooked_actor_store phone_required), so
## a body the cook skipped would not be drawn at all (2026-12-09 phone gate:
## 17821 [에르자베VS샌드웜] 샌드웜 사막 갈퀴).
static func cook_core_actions(sprite_id: int, manifest_path: String, manifest_sha: String) -> Array:
	return core_roles_for(sprite_id, manifest_path, manifest_sha)[0].values()

static func source_only_request(record: Dictionary) -> bool:
	# This explicit Sprite request flag is a caller contract, not a saved ABI or
	# an invented field in the source tables. Current definition provenance also
	# keeps a new m508-identified record from reopening the historical media path.
	if record.get(SOURCE_ONLY_REQUEST) == true or record.get("source_m_current523_final") == true or record.get("source_m_definition_snapshot") == "patch523": return true
	for field: String in ["content_snapshot", "source_content_snapshot"]:
		if record.get(field) == "patch523": return true
	var original: Variant = record.get("source_m_original")
	if not original is Dictionary: return false
	if original.get("source_snapshot") == "patch523" or original.get("content_snapshot") == "patch523": return true
	var archive: Variant = original.get("source_definition_archive")
	return archive is Dictionary and archive.get("source_snapshot") == "patch523"

static func fail(reason: String, source_only: bool = false) -> Dictionary:
	return {"ok":false,"status":"source_only_pending" if source_only else "selection_pending","reason":reason,"consumer":"npc","source_snapshot":"patch523",SOURCE_ONLY_REQUEST:source_only,"source_only":source_only,"legacy_media_fallback_allowed":not source_only}

## The server sets the spawn policy admits: 0 (every server) or one that names
## the offline Korean world 1 profile. Only 0 passed here, so a boss of such a
## set (오만의 탑 floors, 에스카로스, 아덴 데스나이트) had no body to appear with.
const SERVER_PROFILE = preload("res://scripts/loot/current523_server_profile.gd")
static func _admitted_server_set(value: Variant) -> bool:
	if not BANK.integer(value,0): return false
	if int(value) == 0 or int(value) in preload("res://scripts/monsters/spawn_server_sets523.gd").OPENED: return true
	var local: Dictionary = SERVER_PROFILE.MAP_CONTEXT.OFFLINE_PROFILE
	return SERVER_PROFILE.rows_allow(SOURCE.DEF.related("ServerLimit","ServerLimitSetID",int(value)),str(local.ServiceRegionCode),int(local.WorldNo))

## The spawned class itself, or a later form of it (npc_second_form523).
static func _places(placed: Variant, npc_id: int) -> bool:
	return placed == npc_id or (BANK.integer(placed,1) and preload("res://scripts/monsters/npc_second_form523.gd").follows(int(placed),npc_id))

static func select(record: Dictionary, admission: Dictionary) -> Dictionary:
	var source_only: bool = source_only_request(record)
	if admission.get("ok") != true or admission.get("applied") != true or admission.get("record") != record:
		return fail("current523_existing_spawn_policy_admission_required",source_only)
	var admitted: Variant = record.get("source_m_patch523_admission")
	var context: Variant = record.get("source_m_context")
	if record.get("source") != "lineagem_base508" or not admitted is Dictionary or not context is Dictionary:
		return fail("current523_explicit_npc_source_context_required",source_only)
	if admitted.get("snapshot") != "patch523" or not BANK.valid_sha(admitted.get("manifest_sha256")):
		return fail("current523_current_map_admission_required",source_only)
	for field: String in ["source_m_npc_id", "source_m_sprite_id", "source_m_spawn_view_id", "source_m_territory_link_id"]:
		if not BANK.integer(record.get(field),0 if field == "source_m_sprite_id" else 1):
			return fail("current523_explicit_npc_identity_required",source_only)
	var npc_id: int = int(record.source_m_npc_id)
	var sprite_id: int = int(record.source_m_sprite_id)
	var view_id: int = int(record.source_m_spawn_view_id)
	var territory_link_id: int = int(record.source_m_territory_link_id)
	var request_key: String = "lineagem_base508:npc:%d:spawn:%d:territory:%d" % [npc_id,view_id,territory_link_id]
	if record.get("sourceId") != request_key or admitted.get("npc_id") != npc_id or admitted.get("spawn_view_id") != view_id or admitted.get("territory_link_id") != territory_link_id:
		return fail("current523_admitted_npc_identity_differs",source_only)
	if admitted.get("is_spawn") != 1 or not _admitted_server_set(admitted.get("server_limit_set_id")) or str(admitted.get("host_map_id","")).is_empty() or admitted.get("placement_policy") != "EXISTING_HOST_POSITION_COUNT_RESPAWN_RETAINED":
		return fail("current523_existing_host_placement_admission_required",source_only)
	if bool(record.get("catalog_only",false)) or str(record.get("source_m_host_placement","")).is_empty():
		return fail("current523_catalog_record_is_not_a_host_encounter",source_only)
	for field: String in ["land", "territory", "territory_link", "spawn_view", "npc"]:
		if not context.get(field) is Dictionary: return fail("current523_complete_admitted_npc_context_required",source_only)
	if context.npc.get("ID") != npc_id or context.npc.get("Sprite") != sprite_id or context.spawn_view.get("ID") != view_id or not _places(context.spawn_view.get("NpcClassID"),npc_id) or context.territory_link.get("ID") != territory_link_id:
		return fail("current523_npc_context_identity_differs",source_only)
	var supplied: Dictionary = SOURCE.source_tables(record)
	if not supplied.ok: return fail(str(supplied.get("reason","current523_original_visual_input_unavailable")),source_only)
	var native: Dictionary = SOURCE.table_row("NpcClass",npc_id)
	if native.is_empty() or native.get("Sprite") != sprite_id:
		return fail("current523_exact_npcclass_sprite_missing",source_only)
	var definition_admission: Dictionary = {}
	var definition_archive: Dictionary = {}
	var definition_selection_only: bool = false
	if source_only:
		# Pre-spawn selection cannot require an actor registry that is created
		# only later by Monster.setup. Its explicit final-input marker, archive
		# pin and complete original row establish definition selection only.
		var current_final: bool = record.get("source_m_current523_final") == true
		var original: Variant = record.get("source_m_original")
		if not original is Dictionary or (not current_final and record.get("source_m_definition_snapshot") != "patch523") or record.get("source_m_definition_archive_sha256") != supplied.source_tables_sha256:
			return fail("current523_original_npc_definition_origin_required",true)
		for field: String in native:
			if not original.has(field) or original[field] != native[field]:
				return fail("current523_complete_original_npc_definition_differs:" + field,true)
		for field: String in ["ID", "Sprite", "DescId"]:
			if not BANK.integer(native.get(field)) or original.get(field) != native[field] or context.npc.get(field) != native[field]:
				return fail("current523_explicit_npc_definition_identity_differs:" + field,true)
		if admission.has(CURRENT_ADMISSION_IDENTITY):
			# A supplied bad/empty identity is a failure, never an invitation to
			# downgrade to the pre-spawn metadata-only path.
			var identity: Variant = admission[CURRENT_ADMISSION_IDENTITY]
			if not identity is Dictionary or identity.get("source_snapshot") != "patch523" or identity.get("source_archive_sha256") != supplied.source_tables_sha256 or identity.get("npc_class_id") != npc_id or identity.get("sprite") != sprite_id or identity.get("desc_id") != native.get("DescId"):
				return fail("current523_admitted_original_npc_identity_differs",true)
			definition_admission = identity.duplicate(true)
		elif current_final:
			definition_selection_only = true
		else:
			return fail("current523_admitted_original_npc_definition_required",true)
		definition_archive = {"source_snapshot":"patch523","source_sha256":record.source_m_definition_archive_sha256,"origin":"current523_final_definition_selection" if definition_selection_only else "admitted_current523_npc_source_identity"}
	else:
		# Historical compatibility retains its old admission contract. The final
		# source-only request takes the data owner's new definition values above.
		for field: String in ADMITTED_NPC_FIELDS:
			if not native.has(field) or native[field] != context.npc.get(field):
				return fail("current523_admitted_npc_contract_changed:" + field)
	if native.get("TestNPC") != false: return fail("current523_test_npc_not_admitted",source_only)
	var action_rows: Dictionary = {}
	for role: String in CORE_ACTIONS:
		var action: Dictionary = SOURCE.table_row("ListSprAction",int(CORE_ACTIONS[role]))
		if action.is_empty() or action.get("MotionType") != CORE_MOTIONS[role] or action.get("WeaponType") != 0 or action.get("WeaponAlterType") != 0:
			return fail("current523_existing_npc_core_action_family_differs:" + role,source_only)
		action_rows[role] = action.duplicate(true)
	var body: int = body_sprite(sprite_id,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var roles: Array = core_roles_for(body,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var run_binding: Dictionary = SOURCE.source_run_binding(body,int(roles[0].get("walk",CORE_ACTIONS.walk)),int(roles[3]) if roles.size() > 3 else 0)
	return {"ok":true,"enabled":true,"status":"selected","consumer":"npc","request_key":request_key,"core_role_status":roles[2],
		"source_snapshot":"patch523","content_snapshot":"patch523","source_content_snapshot":"patch523","npc_id":npc_id,"sprite_id":body,"npc_sprite_id":sprite_id,
		SOURCE_ONLY_REQUEST:source_only,"source_only":source_only,"legacy_media_fallback_allowed":not source_only,
		"definition_selection_only":definition_selection_only,"runtime_actor_registry_required":source_only,
		"runtime_actor_registry_present":not definition_admission.is_empty(),
		"selection_phase":"definition_metadata_only" if definition_selection_only else "existing_actor_visual_input",
		"source_definition_archive":definition_archive,"current523_npc_source_identity":definition_admission,
		"spawn_view_id":view_id,"territory_link_id":territory_link_id,
		"npc_source_row":native.duplicate(true),"spawn_admission":admitted.duplicate(true),
		"source_tables_sha256":supplied.source_tables_sha256,"source_action_rows":action_rows,
		"manifest_path":supplied.options.manifest_path,"manifest_sha256":supplied.options.manifest_sha256,
		"source_bank_context":{"current523_source_bank":supplied.options.duplicate(true)},
		"role_actions":roles[0],"loop_policy":roles[1],
		"optional_role_actions":run_binding.optional_role_actions,"optional_role_actor_ids":run_binding.optional_role_actor_ids,"run_status":run_binding.run_status,
		"overlay_whitelist_path":supplied.options.get("overlay_whitelist_path",""),
		"overlay_whitelist_sha256":supplied.options.get("overlay_whitelist_sha256",""),
		"stats_contract":("current523_final_definition_selection_only; actor_registry_still_required" if definition_selection_only else "current523_admitted_original_registry; saved_encounter_identity_ABI_only") if source_only else "existing_base508_fields_unchanged_by_patch523_spawn_policy",
		"host_policy":"existing_npc_core_actions_and_facing_plus3; native_dispatch_unverified"}

## The visual part of select() for one NpcClass sprite, without an encounter
## admission: tools/cook/cook_actors.gd cooks exactly what select() would ask
## the preview for (same core actions, loops, typed SpriteRun binding and bank
## pins). The runtime only uses a cooked actor whose recorded inputs equal its
## own select() result (cooked_actor_store.gd inputs()).
static func cook_selection(sprite_id: int, context: Dictionary) -> Dictionary:
	var supplied: Dictionary = SOURCE.source_tables(context)
	if not supplied.ok: return fail(str(supplied.get("reason","current523_original_visual_input_unavailable")),true)
	for role: String in CORE_ACTIONS:
		var action: Dictionary = SOURCE.table_row("ListSprAction",int(CORE_ACTIONS[role]))
		if action.is_empty() or action.get("MotionType") != CORE_MOTIONS[role] or action.get("WeaponType") != 0 or action.get("WeaponAlterType") != 0:
			return fail("current523_existing_npc_core_action_family_differs:" + role,true)
	var body: int = body_sprite(sprite_id,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var roles: Array = core_roles_for(body,str(supplied.options.manifest_path),str(supplied.options.manifest_sha256))
	var run_binding: Dictionary = SOURCE.source_run_binding(body,int(roles[0].get("walk",CORE_ACTIONS.walk)),int(roles[3]) if roles.size() > 3 else 0)
	return {"ok":true,"consumer":"npc","sprite_id":body,"npc_sprite_id":sprite_id,"source_snapshot":"patch523","core_role_status":roles[2],
		"manifest_path":supplied.options.manifest_path,"manifest_sha256":supplied.options.manifest_sha256,
		"source_tables_sha256":supplied.source_tables_sha256,
		"role_actions":roles[0],"loop_policy":roles[1],
		"optional_role_actions":run_binding.optional_role_actions,"optional_role_actor_ids":run_binding.optional_role_actor_ids,"run_status":run_binding.run_status,
		"host_policy":"existing_npc_core_actions_and_facing_plus3; native_dispatch_unverified"}
