extends RefCounted
## New source identities use class + exact view/territory, never a legacy ID/name.
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const FULL = preload("res://scripts/monsters/base508_authoritative_catalog.gd")
const PATH = "res://data/lineagem_base508/monster_batch02/runtime_registry.json"
const CONTEXT = preload("res://scripts/monsters/base508_monster_context.gd")
const BINDINGS = preload("res://scripts/monsters/base508_monster_bindings.gd")
const PACK = preload("res://scripts/monsters/base508_monster_pack_cache.gd")
const BOSS_COMBAT = preload("res://scripts/monsters/base508_boss_combat.gd")
const HOST_ACTIONS = preload("res://scripts/monsters/base508_boss_host_adoptions.gd")
const FORMS = preload("res://scripts/monsters/npc_second_form523.gd")
const SERVER_PROFILE = preload("res://scripts/loot/current523_server_profile.gd")
static var _data: Dictionary = {}
static var _by_npc: Dictionary = {}
static func data() -> Dictionary:
	if _data.is_empty():
		var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if value is Dictionary and value.get("source_snapshot", "") == "base508":
			_data = value
			for row: Dictionary in value.get("source_id_records", []): _by_npc[int(row.npc_id)] = row
	return _data
## The ServerLimitSetIDs this spawn view may carry: 0 (every server) and its
## own set when that names the offline Korean world 1 profile. The field's
## regions (current523_source_spawns.local_server_set) and the admission
## (patch523_spawn_policy) already read a set this way. This lookup accepted
## only 0, so every region of such a view was built and then dropped without a
## slot: the ten 오만의 탑 floor bosses, the 에스카로스 bosses, 데스나이트 and
## 베리스 of 아덴 and 화염의 데스나이트 never appeared (2026-12-23 user report
## "오만 층별 보스는 없나?").
static func _allowed_sets(view_id: int) -> Array:
	var set_id: Variant=SOURCE.row("NpcSpawnPackNpcClassView",view_id).get("ServerLimitSetID",0)
	if not SERVER_PROFILE._integer(set_id) or int(set_id)==0:return [0]
	if int(set_id) in preload("res://scripts/monsters/spawn_server_sets523.gd").OPENED:return [0,int(set_id)]
	var local: Dictionary=SERVER_PROFILE.MAP_CONTEXT.OFFLINE_PROFILE
	var rows: Array=SOURCE.related("ServerLimit","ServerLimitSetID",int(set_id))
	return [0,int(set_id)] if SERVER_PROFILE.rows_allow(rows,str(local.ServiceRegionCode),int(local.WorldNo)) else [0]

## The record of a later form (npc_second_form523) of the spawned class: the
## same spawn, place and level, with the original rows of its own NpcClass.
static func _later_form_record(npc_id: int,view_id: int,link_id: int,host: Dictionary,sets: Array) -> Dictionary:
	var first: int=int(SOURCE.row("NpcSpawnPackNpcClassView",view_id).get("NpcClassID",0))
	if first==npc_id or not FORMS.follows(first,npc_id):return {}
	var result: Dictionary=CONTEXT.record(first,view_id,link_id,host,sets)
	var joined: Dictionary=later_form_context(first,npc_id,view_id,link_id,sets)
	if result.is_empty() or not joined.get("ok",false):return {}
	result=CONTEXT.BASE.npc_record(npc_id,result)
	result.erase("source_m_previous_application")
	result["source_m_original"]=joined.npc
	result["sourceId"]="lineagem_base508:npc:%d:spawn:%d:territory:%d"%[npc_id,view_id,link_id]
	result["source_m_sprite_id"]=int(joined.npc.Sprite)
	result["source_m_context"]=joined
	result["source_m_first_form"]=first
	# The 보스 소환석 spawn at level 1; what they bring does not.
	if result.has("source_m_spawn_npc_level"):
		result["source_m_spawn_npc_level"]=FORMS.spawn_level(npc_id,int(result.source_m_spawn_npc_level))
		result["lv"]=int(result.source_m_spawn_npc_level)
	return result

## CONTEXT.context() of the spawned class with the later form's own rows.
static func later_form_context(first: int,npc_id: int,view_id: int,link_id: int,sets: Array) -> Dictionary:
	if not FORMS.follows(first,npc_id):return {}
	var joined: Dictionary=CONTEXT.context(first,view_id,link_id,sets)
	var npc: Dictionary=CONTEXT.BASE.npc(npc_id)
	if not joined.get("ok",false) or npc.is_empty():return {}
	joined["npc"]=CONTEXT.shared_copy("npc:%d"%npc_id,npc)
	joined["category"]=SOURCE.row("NpcCategory",int(npc.Category)).duplicate(true)
	joined["native_attacks"]=SOURCE.related("NpcAttack","NpcClassID",npc_id).duplicate(true)
	joined["native_attributes"]=SOURCE.related("NpcAttribute","NpcClassID",npc_id).duplicate(true)
	joined["sprite"]={}
	return joined

static func _current_record(source_key: String,host: Dictionary) -> Dictionary:
	return _current_lookup(source_key,host).record

## Context failures that read the loaded definitions and find that the tuple
## has no roster (the data says so). Every other empty result - definitions
## not open yet, a row or table that cannot be read - may still change and is
## never treated as final by a caller.
const CONFIRMED_CONTEXT_EMPTY: Array[String]=["spawn_view_npc_mismatch","source_spawn_inactive","source_spawn_flag_unsupported",
	"server_limit_set_context_required","source_spawn_level_not_positive","source_test_or_dummy_npc","territory_link_pack_mismatch"]

## {"record": the roster record or {}, "reason": why it is empty ("" when not),
##  "confirmed": true only when the loaded definitions themselves give no
##  roster for this exact tuple}.
static func _current_lookup(source_key: String,host: Dictionary) -> Dictionary:
	var ids: Dictionary=FULL.parse_key(source_key)
	if ids.is_empty():return _empty("source_key_unparsed",true)
	if SOURCE.identity().is_empty():return _empty("definitions_unavailable",false)
	var raw: Dictionary=SOURCE.row("NpcClass",int(ids.npc_id))
	if raw.is_empty():return _empty("npc_row_missing",false)
	if raw.get("TestNPC")!=false:return _empty("source_test_npc",true) if raw.get("TestNPC")==true else _empty("npc_test_flag_unreadable",false)
	if not SOURCE.declared_exclusion("NpcClass",raw).is_empty():return _empty("declared_exclusion",true)
	var category: Dictionary=SOURCE.row("NpcCategory",int(raw.get("Category",-1)))
	if category.is_empty():return _empty("npc_category_missing",false)
	if category.get("IsAttackable")!=true or category.get("Name")=="Citizen":return _empty("not_attackable",true)
	var sets: Array=_allowed_sets(int(ids.view_id))
	var result: Dictionary=CONTEXT.record(int(ids.npc_id),int(ids.view_id),int(ids.link_id),host,sets)
	if result.is_empty():result=_later_form_record(int(ids.npc_id),int(ids.view_id),int(ids.link_id),host,sets)
	if result.is_empty():
		# The context's own reason for the empty record (read only on this
		# path; base508_monster_context stays unchanged, a sealed producer input).
		var reason: String=str(CONTEXT.context(int(ids.npc_id),int(ids.view_id),int(ids.link_id),sets).get("reason","context_record_empty"))
		return _empty(reason,CONFIRMED_CONTEXT_EMPTY.has(reason))
	result["sourceId"]=source_key;result["source_m_catalog_key"]=source_key
	# Empty old visual path is deliberate: it cannot select the old actor pack.
	result["source_m_asset_manifest_path"]=""
	result["source_m_host_placement"]="Existing explicit host region; current original source tuple"
	result["source_m_current523_final"]=true
	# A boss is one by its original rows (boss list, [필드보스 label), never by
	# its shown name: loot_drop.gd NAMED_BOSSES made the ordinary 흑장로 (358)
	# of 용의 계곡 a boss.
	if not load("res://scripts/maps/current523_source_spawns.gd").spawn_boss(raw,{}):result["is_boss"]=false
	return {"record":result,"reason":"","confirmed":false}

static func _empty(reason: String,confirmed: bool) -> Dictionary:
	return {"record":{},"reason":reason,"confirmed":confirmed}

static func record(source_key: String, _manifest_path: String="",compatibility: Dictionary={}) -> Dictionary:
	var host: Dictionary={"atk":8,"speed":70.0,"attack_interval":1.25,"attack_range":58.0,"collision_radius":19.0,"grade":"일반"}
	host.merge(compatibility,true)
	host["source_m_default_basic_attack"]=not compatibility.has("atk")
	return _current_record(source_key,host)

static func for_spawn(source_key: String,host_map_id: String,_manifest_path: String="",allow_contextual: bool=false) -> Dictionary:
	return for_spawn_lookup(source_key,host_map_id,allow_contextual).record

## for_spawn() with _current_lookup's reason and "confirmed" (a confirmed
## empty roster may be remembered by a caller; any other empty must be asked
## again).
static func for_spawn_lookup(source_key: String,host_map_id: String,allow_contextual: bool=false) -> Dictionary:
	if host_map_id.is_empty():return _empty("host_map_missing",false)
	# A host region requests this exact key; this never chooses a location,
	# population, respawn period, source attack or a different visual identity.
	var host: Dictionary={"atk":8,"speed":70.0,"attack_interval":1.25,"attack_range":58.0,"collision_radius":19.0,"grade":"일반"}
	host.merge({"source_m_allow_contextual":allow_contextual},true)
	host["source_m_default_basic_attack"]=true
	var looked: Dictionary=_current_lookup(source_key,host)
	if looked.record.is_empty():return looked
	looked.record["catalog_only"]=false;looked.record["source_m_runtime_host_map"]=host_map_id
	return looked
static func primary_keys() -> Array:
	var result: Array = []
	for row: Dictionary in data().get("source_id_records", []): result.append(str(row.key))
	return result

static func _legacy_full_record_for_reference(source_key: String, manifest_path: String, compatibility: Dictionary) -> Dictionary:
	var ids: Dictionary = FULL.parse_key(source_key)
	if ids.is_empty() or not FULL.enemy_eligible(int(ids.npc_id), bool(compatibility.get("source_m_allow_contextual", false))): return {}
	var path: String = manifest_path if not manifest_path.is_empty() else BINDINGS.pack_manifest()
	var actor: Dictionary = PACK.actor(path, int(ids.npc_id))
	if actor.is_empty(): return {}
	var profile: Dictionary=actor.get("source_actor_profile",{})
	var action_contract: Dictionary={}
	if not profile.is_empty():
		if not bool(profile.get("host_combat_ready",false)):
			if not bool(compatibility.get("source_m_allow_contextual",false)): return {}
			# These actors retain their authored action18, never a fabricated
			# basic-attack clip. A pinned combat table and explicit adoption must
			# agree before the ordinary combat factory can expose the record.
			action_contract=HOST_ACTIONS.actor_contract(int(ids.npc_id),int(actor.get("sprite_id",-1)),profile,actor.get("tracks",{}),BOSS_COMBAT.data(path.get_base_dir()))
			if action_contract.is_empty(): return {}
		var required: Array=action_contract.get("required_roles",["idle","walk","attack"])
		for role: String in required:
			if not actor.get("tracks",{}).has(role): return {}
		if not bool(profile.get("source_category",{}).get("IsAttackable",false)) or profile.get("source_category",{}).get("Name","")=="Citizen": return {}
	var host: Dictionary = {"atk":8,"speed":70.0,"attack_interval":1.25,"attack_range":58.0,"collision_radius":19.0,"grade":"일반"}
	host["is_boss"] = bool(FULL.npc(int(ids.npc_id)).get("source_ui_boss", false))
	host.merge(compatibility, true)
	if bool(action_contract.get("host_stationary",false)):
		host["speed"]=0.0
		host["source_m_host_stationary"]=true
	var result: Dictionary = FULL.source_record(source_key, host)
	if result.is_empty() or int(result.get("source_m_sprite_id", -1)) != int(actor.get("sprite_id", -2)): return {}
	result["source_m_asset_manifest_path"] = path
	result["source_m_actor_profile"]=profile.duplicate(true)
	if not action_contract.is_empty():
		result["source_m_host_action_contract"]=action_contract.duplicate(true)
		result["source_m_host_combat_ready"]=true
		if HOST_ACTIONS.for_record(result,"",BOSS_COMBAT.data(path.get_base_dir())).is_empty(): return {}
	result["source_m_host_placement"] = "Explicit host region source-key port; native geography unverified"
	return result

static func _legacy_visual_record_for_reference(source_key: String, manifest_path: String, allow_contextual: bool=false) -> Dictionary:
	var ids: Dictionary=FULL.parse_key(source_key)
	if ids.is_empty(): return {}
	var row: Dictionary=FULL.npc(int(ids.npc_id))
	if row.is_empty() or bool(row.get("source_TestNPC",false)): return {}
	if not allow_contextual and not row.get("literal_context_evidence",[]).is_empty(): return {}
	var actor: Dictionary=PACK.actor(manifest_path,int(ids.npc_id))
	if actor.is_empty(): return {}
	var result: Dictionary=FULL.source_record(source_key,{"atk":0,"speed":0.0,"source_m_visual_only":true,"source_m_host_combat_ready":false})
	if result.is_empty() or int(result.get("source_m_sprite_id",-1))!=int(actor.get("sprite_id",-2)): return {}
	result["source_m_asset_manifest_path"]=manifest_path
	result["source_m_actor_profile"]=actor.get("source_actor_profile",{}).duplicate(true)
	# A literal single-slot source object may be displayed in its one authored
	# direction. No mirrored/copied facing or ordinary combat actor is created.
	if int(actor.get("source_partial_direction_contract",0))==1:
		var slots: Array=actor.get("source_actor_profile",{}).get("source_common_direction_slots",[])
		if slots.size()==1:
			result["source_m_fixed_source_slot"]=int(slots[0])
	return result

static func visual_record(source_key: String,_manifest_path: String,allow_contextual: bool=false) -> Dictionary:
	var ids: Dictionary=FULL.parse_key(source_key)
	if ids.is_empty() or SOURCE.identity().is_empty():return {}
	var raw: Dictionary=SOURCE.row("NpcClass",int(ids.npc_id))
	if raw.get("TestNPC")!=false or not SOURCE.declared_exclusion("NpcClass",raw).is_empty():return {}
	var result: Dictionary=CONTEXT.record(int(ids.npc_id),int(ids.view_id),int(ids.link_id),{"atk":0,"speed":0.0,"source_m_visual_only":true,"source_m_host_combat_ready":false,"source_m_allow_contextual":allow_contextual},_allowed_sets(int(ids.view_id)))
	if result.is_empty():return {}
	result["source_m_asset_manifest_path"]=""
	result["source_m_current523_final"]=true
	return result
