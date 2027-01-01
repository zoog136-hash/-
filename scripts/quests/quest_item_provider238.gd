extends RefCounted
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")
const RETIRED_ITEMS = preload("res://scripts/loot/retired_enhancement_items523.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
## Reuses exact PR238 modules; quest eligibility and receipts remain quest-owned.
const D = preload("res://scripts/loot/patch523_monster_drops.gd")
const USE = preload("res://scripts/loot/patch523_item_use.gd")
const AMMO = preload("res://scripts/shop/source523_ammo.gd")
const GRANTS = preload("res://scripts/loot/patch523_item_inventory.gd")
const OWN = preload("res://scripts/quests/quest_reward_ownership.gd")
const HELD_USE = preload("res://scripts/quests/quest_held_use238.gd")
const QUEST_SOURCE = preload("res://scripts/quests/source_quest523.gd")
const BAKE := preload("res://scripts/resources/current523_bake_cache.gd")
const REWARD_BAKE := "quest_startup_rewards523"
const HP233 = preload("res://scripts/loot/quest_hp233_use.gd")
const CHOICE = preload("res://scripts/quests/quest_choice523.gd")
const ORIGINAL=preload("res://scripts/resources/current523_definition_rows.gd")
## Most pieces of gear one reward puts in the bag (the original ones pay 1).
const MAX_GEAR: int = 64
const PIN = "9cff91f07850257accd3886b5696fd341c4f8e0cd73a2d632a076749c2d5c299"
const SKILL_BOOKS=preload("res://scripts/quests/quest_skillbooks523.gd")
const REGEN=preload("res://scripts/quests/quest_regen523.gd")
const CURE=preload("res://scripts/quests/quest_cure310.gd")
const REUSABLE=preload("res://scripts/quests/quest_reusable523.gd")
const FIXED=preload("res://scripts/quests/quest_fixed_cards523.gd")
const REVIEWED_IDS: Array[int] = [310,1186,282793,295524,203422,295504,295544,302461,376,385,177292,177322,177342,177432,139781,289172,289182,289202,306611,306621,306631,306641,859,1281,239,233,368202,369002,177192,177202,177212,177222,177232,177252,177332,177452]
var skill_books=SKILL_BOOKS.new()
var equipment_owner=preload("res://scripts/quests/quest_equipment523.gd").new()
## Lineage M style: only the bound item IDs stay resident (in binding
## order). A definition is the same pure function of the verified original
## the binding read (D.definition_id), built on demand and kept in D's LRU
## plus a small one here; the former resident copies held ~14 MB.
var _definition_ids: Dictionary = {}
var _definition_lru: Dictionary = {}
const DEFINITION_CACHE_LIMIT: int = 8
var owner: WeakRef
var ready: bool = false
var _held_save_candidate: Dictionary = {}

## Former definitions.has(id).
func has_definition(id: int) -> bool:
	return _definition_ids.has(id)

## Former definitions.get(id,{}) (the same value; shared, read-only).
func bound_definition(id: int) -> Dictionary:
	if not _definition_ids.has(id): return {}
	if _definition_lru.has(id):
		var hit: Dictionary = _definition_lru[id]
		_definition_lru.erase(id)
		_definition_lru[id] = hit
		return hit
	var built: Dictionary = D.definition_id(str(id))
	if built.is_empty(): return built
	_definition_lru[id] = built
	while _definition_lru.size() > DEFINITION_CACHE_LIMIT: _definition_lru.erase(_definition_lru.keys()[0])
	return built

## Former definitions.keys() (binding order) and .size().
func definition_ids() -> Array:
	return _definition_ids.keys()

func definition_count() -> int:
	return _definition_ids.size()

func _bind_definition(id: int, value: Dictionary) -> void:
	_definition_ids[id] = true
	_definition_lru.erase(id)
	_definition_lru[id] = value
	while _definition_lru.size() > DEFINITION_CACHE_LIMIT: _definition_lru.erase(_definition_lru.keys()[0])

func authorizes_held_save(payload: Dictionary) -> bool:
	return not _held_save_candidate.is_empty() and preload("res://scripts/equipment523/native_catalog.gd").same(_held_save_candidate,payload)

func commit_held_save(world: Node,payload: Dictionary) -> Error:
	if not _held_save_candidate.is_empty():return ERR_BUSY
	_held_save_candidate=payload.duplicate(true)
	var result: Error=world._save_game(true,payload)
	_held_save_candidate.clear()
	return result

func _scalar_bag(spec: Dictionary) -> bool:
	if spec.get("kind") not in ["guaranteed_bag","source_weighted_bag","mixed_rewards_bag"] or spec.get("rewards",[]).is_empty():return false
	for reward: Dictionary in spec.rewards:
		var kind: int=int(reward.get("entity_type_id",-1))
		if kind not in [0,1]:return false
		if kind==0:
			var weight: Variant=reward.get("probability_raw")
			if not (weight is int or weight is float) or not is_finite(float(weight)) or float(weight)!=floorf(float(weight)) or weight<0:return false
			if weight==0:continue # Keep the source row; it has no selectable mass.
		var id: int=int(reward.get("item_class_id",0))
		var definition: Dictionary=D.definition_id(str(id))
		var record: Dictionary=definition.get("native_record",{})
		if not preload("res://scripts/quests/source_dummy523.gd").item_evidence(definition.get("original_item",{})).is_empty():return false
		if OWN.positive(reward.get("amount"))==0 or int(reward.get("bless_raw",0)) not in [1,2,3] or record.is_empty() or definition.get("original_item",{}).get("TestItem",true) or D.equipment(record):return false
		# These outputs require their physical supply owner. Do not publish a
		# name-only wallet count and claim the next material consumer is bound.
		if id in preload("res://scripts/cards/native_awakening_supply.gd").IDS:return false
		if reward.get("enchant")!=null and reward.get("enchant")!=0:return false
	return true

class Candidate extends Node:
	var inventory: Dictionary = {}
	var item_instances: Dictionary = {}
	var gold: int = 0
	var lookup: Callable
	func _catalog_item_from_source_id(id: String) -> Dictionary: return lookup.call(id)

func current_input_available() -> bool:
	var marker: Dictionary=D.pack_identity()
	return marker.get("schema")==4 and marker.get("kind")=="current523_original_definition_projection" and marker.get("source_definition_archive")==ORIGINAL.identity() and marker.get("sha256")==ORIGINAL.SOURCE_SHA

func configure(world: Node) -> void:
	owner=weakref(world)
	_definition_ids.clear();_definition_lru.clear();ready=false
	skill_books.configure_arguments()
	equipment_owner.configure(world)
	if world.quest_service.source.quests.is_empty() or not current_input_available(): return
	for id: int in REVIEWED_IDS:
		var definition: Dictionary = D.definition_id(str(id))
		var spec: Dictionary = NATIVE_FIELDS.full(definition.get("native_record",{})).get("source_use_spec",{})
		if id==239:
			if not world.consumable_service.has_method("use_owned_native_return"):continue
		elif id==233:
			if not HP233.metadata(D.variant_item(definition.get("native_record",{}),1)).get("ok",false):continue
		elif id in FIXED.QUEST_IDS:
			if FIXED.target(world,D.variant_item(definition.get("native_record",{}),1)).is_empty():continue
		elif id in SKILL_BOOKS.IDS:
			var identity: Dictionary=skill_books.identity(D.variant_item(definition.get("native_record",{}),1),world)
			if identity.is_empty():continue
			var skill: Dictionary=world.original_skills.catalog.record_for(str(identity.local_skill_id))
			if skill.get("id")!=identity.local_skill_id:continue
			if bool(skill.get("runtime_blocked",false)) and not SKILL_BOOKS.REFERENCE.matches(id,int(spec.get("spell_class_id",0)),str(identity.local_skill_id),str(spec.get("source_spell_row_sha256",""))):continue
		elif id in REUSABLE.IDS:
			if REUSABLE.profile(D.variant_item(definition.get("native_record",{}),1)).is_empty():continue
		elif id==310:
			if CURE.profile(D.variant_item(definition.get("native_record",{}),1)).is_empty():continue
		elif id==1186:
			if NATIVE_FIELDS.full(USE.action_record(world,D.variant_item(definition.get("native_record",{}),1))).get("source_use_spec",{}).get("activation_status")!="unrestricted":continue
		elif id in REGEN.IDS:
			if NATIVE_FIELDS.full(REGEN.action(world,D.variant_item(definition.get("native_record",{}),1))).get("source_use_spec",{}).get("activation_status")!="unrestricted":continue
		elif spec.get("activation_status")!="unrestricted" or spec.get("kind") not in ["source_timed_buff","guaranteed_bag","source_selectable_reward"]: continue
		_bind_definition(id,definition)
		_register(world,definition.native_record,1)
		for reward: Dictionary in spec.get("rewards",[]):
			var summary: Dictionary = D.cached_definition(str(int(reward.item_class_id)))
			if not summary.get("native_record",{}).is_empty(): _register(world,summary.native_record,int(reward.bless_raw))
	var source: Variant = world.quest_service.source
	var exact_source: bool = source is RefCounted and source.get_script() == QUEST_SOURCE
	var bake_key := _startup_reward_key(world, source) if exact_source else ""
	var restored: Variant = BAKE.read(REWARD_BAKE, bake_key) if not bake_key.is_empty() else null
	if not _apply_startup_rewards(world, restored):
		var start_ids := _definition_ids.size()
		var items: Array = world.catalog_db["아이템"]
		var start_items := items.size()
		_scan_startup_rewards(world, exact_source)
		if not bake_key.is_empty():
			BAKE.write(REWARD_BAKE, bake_key, {
				"ids":_definition_ids.keys().slice(start_ids),
				"definitions":_definition_lru,
				"rows":items.slice(start_items),
			})
	world._index_catalog_item_sources()
	world._index_item_weights()
	ready = not _definition_ids.is_empty()

## Only the normal pre-save Main path has a complete, pinned startup input.
## Source proof, code, host action policy, existing suppliers and earlier
## reviewed item admissions all participate. Nothing here uses player state.
func _startup_reward_key(world: Node, source: RefCounted) -> String:
	if world.scene_file_path != "res://Main.tscn" or world.get_script().resource_path != "res://scripts/world.gd": return ""
	if not NATIVE_FIELDS._weight_store_exact or source.document.get("source_sha256") != ORIGINAL.SOURCE_SHA: return ""
	var template := D.CURRENT_DTO.template_content_key()
	if not template.begins_with("content:"): return ""
	var inputs := HashingContext.new()
	inputs.start(HashingContext.HASH_SHA256)
	inputs.update(var_to_bytes([
		world.catalog_item_by_source_id.keys(), _definition_ids.keys(), world.ui_preferences,
		ORIGINAL.approximate_test_items,
	]))
	return BAKE.key([REWARD_BAKE, ORIGINAL.verified_key(), QUEST_SOURCE.PAYLOAD_SHA,
		template, inputs.finish().hex_encode(), _reward_code_key(), BAKE.engine_key()])

## Bytes of the scripts/data this result is computed from (narrow producer
## key, current523_bake_producers.gd); the whole-tree key only when those
## inputs cannot be established.
static func _reward_code_key() -> String:
	var code: String = BAKE.producer_code_key(REWARD_BAKE)
	return code if not code.is_empty() else BAKE.global_code_key()

## Check the complete candidate before publishing any catalog definition.
## Ownership, grant/debit checks and actual item effect checks stay live.
func _apply_startup_rewards(world: Node, value: Variant) -> bool:
	if not value is Dictionary or not value.get("ids") is Array or not value.get("definitions") is Dictionary or not value.get("rows") is Array:
		return false
	var ids := _definition_ids.duplicate()
	for id: Variant in value.ids:
		if not id is int or id <= 0 or ids.has(id): return false
		ids[id] = true
	if value.definitions.size() > DEFINITION_CACHE_LIMIT: return false
	for id: Variant in value.definitions:
		if not ids.has(id) or not value.definitions[id] is Dictionary: return false
	var present: Dictionary = {}
	for row: Variant in value.rows:
		if not row is Dictionary or row.get("quest238_definition_only") != true or not row.get("sourceId") is String or row.sourceId.is_empty(): return false
		if present.has(row.sourceId) or not world._catalog_item_from_source_id(row.sourceId).is_empty(): return false
		present[row.sourceId] = true
	_definition_ids = ids
	_definition_lru = value.definitions
	for row: Dictionary in value.rows:
		world.catalog_db["아이템"].append(row)
		world.catalog_item_by_source_id[row.sourceId] = row
	return true

func _scan_startup_rewards(world: Node, exact_source: bool) -> void:
	# Bind only actual original quest rewards whose installed item owner already
	# provides an unrestricted typed effect or scalar bag. This does not grant
	# items, enable Test/expired effects or infer a positive bonus from a name.
	# A same-ID/same-source negative result can be reused within this call.
	# Action eligibility here reads original tables and the stable host policy.
	var declined_rows: Dictionary = {}
	for quest: Dictionary in world.quest_service.index.values():
		if not quest.get("blockers",[]).is_empty() or not quest.get("excluded_reasons",[]).is_empty():continue
		if exact_source and not QUEST_SOURCE.may_bind_startup_reward(quest, _definition_ids): continue
		var complete: Dictionary = world.quest_service.full(quest,false) if world.quest_service.has_method("full") else quest
		for reward: Dictionary in complete.get("source_rewards",[]):
			var id: int = int(reward.get("RewardClassID",0))
			if _definition_ids.has(id) or RETIRED_ITEMS.DISPLAY_IDS.item(id) or not QUEST_SOURCE.startup_reward_item(reward): continue
			var raw: Variant = reward.get("source_item")
			if declined_rows.has(id) and declined_rows[id] == raw: continue
			var definition: Dictionary = D.definition_id(str(id))
			if definition.get("original_item",{}).is_empty() or definition.original_item != raw or definition.original_item.get("TestItem",true): continue
			var record: Dictionary = USE.action_record(world,D.variant_item(definition.get("native_record",{}),1))
			var spec: Dictionary = NATIVE_FIELDS.full(record).get("source_use_spec",{})
			if spec.get("activation_status") != "unrestricted" or (spec.get("kind") not in ["source_timed_buff","source_mp_dice"] and not _scalar_bag(spec)):
				declined_rows[id] = raw
				continue
			_bind_definition(id,definition)
			_register(world,definition.native_record,1)
			if spec.get("kind") in ["guaranteed_bag","source_weighted_bag","mixed_rewards_bag"]:
				for output: Dictionary in spec.rewards:
					if int(output.get("entity_type_id",-1))==0 and int(output.get("probability_raw",0))==0:continue
					var child: Dictionary=D.definition_id(str(int(output.item_class_id)))
					if not child.get("native_record",{}).is_empty():_register(world,child.native_record,int(output.bless_raw))

func _register(world: Node, original: Dictionary, bless: int) -> void:
	if RETIRED_ITEMS.record(original):return
	if not preload("res://scripts/quests/source_dummy523.gd").record_evidence(original).is_empty():return
	var record: Dictionary = D.variant_item(original,bless)
	if not world._catalog_item_from_source_id(str(record.sourceId)).is_empty(): return
	# Definitions only. Unbound child effects retain the existing use guard;
	# never replace another supplier's metadata or widen the monster loot pool.
	record["source_automation_catalog_only"]=true
	record["quest238_definition_only"]=true
	if int(record.get("source_item_class_id",0))==233 and HP233.metadata(record).get("auto_use_registrable",false):record["source_automation_catalog_only"]=false
	world.catalog_db["아이템"].append(record)
	world.catalog_item_by_source_id[str(record.sourceId)]=record

func resolve(reward: Dictionary) -> Dictionary:
	if not ready or owner.get_ref()==null: return {}
	# An original "즉시 사용" piece of gear (the starting weapons) is put on by the
	# original client; here it is given like any other gear and worn by hand.
	if bool(reward.get("UseImmediately",false)): return _resolve_bag_stack(owner.get_ref(),reward,true)
	var world: Node = owner.get_ref()
	var id: int = int(reward.get("RewardClassID",0))
	if not GRANTS.coin_wallet(id).is_empty(): return _resolve_bag_stack(world,reward)
	# Newly connected source rows retain actual quest-owned stacks until the
	# player selects use. Do not mass-convert grants or expand old save schemas.
	var shared_material: bool = id in GRANTS.SHARED_SHOP_MATERIAL_IDS
	if id not in REVIEWED_IDS and not shared_material:return _resolve_bag_stack(world,reward)
	var definition: Dictionary = D.definition_id(str(id)) if shared_material else bound_definition(id)
	if definition.is_empty() or definition.original_item!=reward.get("source_item",{}): return {}
	var bless: int = int(reward.ItemBlessCodeID)
	if bless not in [1,2,3] or definition.original_item.get("TestItem",true): return {}
	if (id==239 or shared_material) and bless!=1:return {}
	var record: Dictionary = D.variant_item(definition.native_record,bless)
	if not D.deadline_problem(record,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))).is_empty(): return {}
	if shared_material:
		# The slot already has a registered physical supplier. An ordinary new
		# quest grant should use its existing receipt and crafting material key.
		if record.get("slot") != "material" or not GRANTS.quote_grant(world, {"item_class_id":id,"amount":reward.get("Amount"),"bless_raw":bless,"enchant":0}).get("ok", false): return {}
	else:
		_register(world,definition.native_record,bless)
	if not D.matches(world._catalog_item_from_source_id(str(record.sourceId)),record): return {}
	return {"record":record,"pack_sha256":str(D.pack_identity().get("sha256","")),"source_input_marker":D.pack_identity()}

## 사용자 결정 2026-12-05 ("또 안겹쳐지는게 있다 특히 퀘스트쪽", "어디서 얻었는지
## 영수증에 쓰지 말라", "재료가 있는데 제작이 안되는게 많음"): a quest reward of an
## ordinary (non-equipment) item goes into the bag exactly as the same item from
## a shop or the floor: the registered catalog key, one physical receipt with
## generic provenance, merged with the stack already owned. Only items the bag's
## own supplier accepts (registered row, physical stack owner) take this path;
## the quest/reward identity stays in the quest claim ledger, not on the item.
## Anything else (symbol materials, awakening supply, rows without a stack
## owner) keeps its former held form.
## 사용자 보고 2027-01-01 ("퀘스트 아이템들도 제작처럼 id가 다른듯"): gear and the
## craft coins too. The original 컬렉션 names the 각인 classes the quests give, but
## a held piece was refused there, at 강화, 축복 부여, 용해 and 연마. A piece of gear
## keeps its quest in source_m_reward_proof (quest_held_trade523.from_quest): the
## NPC buys it for adena only, as before. The warehouse takes what its original
## row allows (IsStorable).
func _resolve_bag_stack(world: Node, reward: Dictionary, gear_only: bool = false) -> Dictionary:
	var id: int = int(reward.get("RewardClassID",0))
	var bless: int = int(reward.get("ItemBlessCodeID",0))
	if id <= 0 or bless not in [1,2,3]: return {}
	var coin: String = GRANTS.coin_wallet(id)
	if not coin.is_empty():
		if gear_only or not GRANTS.quote_grant(world, {"item_class_id":id,"amount":reward.get("Amount"),"bless_raw":bless,"enchant":0}).get("ok", false): return {}
		return {"record":{"name":coin,"source_item_class_id":id},"pack_sha256":str(D.pack_identity().get("sha256","")),"source_input_marker":D.pack_identity()}
	if id in preload("res://scripts/cards/native_awakening_supply.gd").IDS: return {}
	var definition: Dictionary = D.definition_id(str(id))
	if definition.is_empty() or definition.get("original_item",{})!=reward.get("source_item",{}) or definition.original_item.get("TestItem",true): return {}
	if AMMO.FAMILIES.has(id):
		# Arrows and bullets are a count under their name, as the shop sells them.
		var arrow: Dictionary = world._find_catalog_item_record(str(AMMO._items().get(str(id),{}).get("name","")))
		if bless != 1 or AMMO.definition(arrow).is_empty() or int(arrow.source_item_class_id) != id or OWN.positive(reward.get("Amount")) == 0: return {}
		return {"record":{"name":str(arrow.name),"source_item_class_id":id},"pack_sha256":str(D.pack_identity().get("sha256","")),"source_input_marker":D.pack_identity()}
	var record: Dictionary = D.variant_item(definition.get("native_record",{}),bless)
	if record.is_empty() or not D.currency_identity_name(record).is_empty() or gear_only and not D.equipment(record): return {}
	if D.equipment(record) and int(reward.get("Amount",0)) > MAX_GEAR: return {}
	if not D.deadline_problem(record,int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))).is_empty(): return {}
	if world._catalog_item_from_source_id(str(definition.native_record.get("sourceId",""))).get("type") == "문양 재료": return {}
	if not GRANTS.quote_grant(world, {"item_class_id":id,"amount":reward.get("Amount"),"bless_raw":bless,"enchant":0}).get("ok", false): return {}
	return {"record":record,"pack_sha256":str(D.pack_identity().get("sha256","")),"source_input_marker":D.pack_identity()}

## Former name (6241 only); every held reward the bag supplier accepts moves.
func reconcile_held_arc_material(world: Node) -> bool:
	var worn: bool = reconcile_worn_gear(world)
	return reconcile_held_bag_stacks(world) or worn

## The old quest provider stored ordinary items under a pending-reward key
## ("[원본 보상] …"): their own row, never merged, never a crafting material.
## Transfer proved, untouched rewards to the bag owner as a new claim, keeping
## the quest and reward identity in the claim ledger. A partly used, locked or
## unsupported held reward stays as it is. Gear and the craft coins also move
## when partly used (the rest leaves through the held-use receipt the earlier
## uses wrote), and a locked piece of gear moves with its lock.
func reconcile_held_bag_stacks(world: Node) -> bool:
	if not ready or world.quest_service.save_blocked or world.quest_auto.busy: return false
	var inventory: Dictionary = {}
	var instances: Dictionary = {}
	var quest_state: Dictionary = {}
	var grants: Array = []
	var receipts: Array = []
	var held: Array = [] # [held uid, held name, grant index or -1, bag name]
	var added: Dictionary = {} # bag name -> what these rewards add to it
	for uid: String in world.item_instances:
		var entry: Dictionary = world.item_instances[uid]
		if not entry.has("quest_reward_receipt") or entry.get("record", {}).get("source_pending_use") != true: continue
		if entry.size() != 5 or not entry.has_all(["name","level","record","source_reward_quantity","quest_reward_receipt"]): continue
		var owned: Dictionary = OWN.proof(world, uid)
		if not owned.get("ok", false): continue
		var binding: Dictionary = resolve({"RewardClassID":owned.item_class_id,"ItemBlessCodeID":owned.bless_code_id,
			"Amount":owned.quantity,"source_item":owned.source_item,"UseImmediately":owned.source_use_immediately})
		if binding.is_empty() or world._item_locked(binding.record.name): continue
		var gear: bool = D.equipment(binding.record)
		if world._item_locked(owned.inventory_key): continue
		if world._item_locked(owned.inventory_key, uid) and (not gear or int(owned.quantity) != 1): continue
		var partly: bool = owned.quantity != owned.original_quantity
		var plain: bool = AMMO.FAMILIES.has(int(owned.item_class_id))
		if partly and not gear and not plain and GRANTS.coin_wallet(int(owned.item_class_id)).is_empty(): continue
		var existing: Array = quest_state.get("item_grants", world.quest_service.item_grants).get(owned.quest_id, [])
		if not partly and existing.any(func(row: Dictionary) -> bool: return row.reward_id == owned.reward_id): continue
		# A count the save cannot hold keeps this one reward held.
		var bag_name: String = str(binding.record.name)
		if int(owned.quantity) > GRANTS.MAX_EXACT_JSON_INTEGER - int(world.inventory.get(bag_name, 0)) - int(added.get(bag_name, 0)): continue
		if quest_state.is_empty():
			inventory = world.inventory.duplicate()
			instances = world.item_instances.duplicate()
			quest_state = world.quest_service.export_state()
			if not quest_state.has("item_grants"): quest_state["item_grants"] = {}
		if partly and not _book_rest(quest_state, owned): continue
		var name: String = str(owned.inventory_key)
		inventory[name] = int(inventory[name]) - int(owned.quantity)
		if inventory[name] == 0: inventory.erase(name)
		instances.erase(uid)
		added[bag_name] = int(added.get(bag_name, 0)) + int(owned.quantity)
		var receipt: Dictionary = {"schema":1,"reward_id":owned.reward_id,"item_class_id":owned.item_class_id,
			"quantity":owned.original_quantity,"bless_raw":owned.bless_code_id,"inventory_key":bag_name,"pack_sha256":binding.pack_sha256}
		if not partly:
			if not quest_state.item_grants.has(owned.quest_id): quest_state.item_grants[owned.quest_id] = []
			quest_state.item_grants[owned.quest_id].append(receipt)
		held.append([uid, name, -1 if plain else grants.size(), bag_name])
		if plain: inventory[bag_name] = int(inventory.get(bag_name, 0)) + int(owned.quantity)
		else:
			receipts.append(receipt.merged({"quest_id":owned.quest_id}))
			grants.append({"item_class_id":owned.item_class_id,"amount":owned.quantity,"bless_raw":owned.bless_code_id,"enchant":0})
	if held.is_empty(): return false
	var base: Dictionary = {"inventory":inventory,"item_instances":instances,"gold":world.gold}
	var supplied: Dictionary = stage(world, base, grants, receipts) if not grants.is_empty() else {"ok":true,"overrides":base}
	if not supplied.get("ok", false): return false
	var staged: Dictionary = supplied.overrides
	staged["quest_state"] = quest_state
	var preferences: Dictionary = world.ui_preferences.duplicate(true)
	var moved: Dictionary = {} # held uid -> the piece or count that replaces it
	for row: Array in held:
		var made: Array = supplied.created[row[2]] if row[2] >= 0 else []
		moved[row[0]] = {"name":row[3],"id":str(made[0]) if not made.is_empty() else ""}
		if world.ui_preferences.get("item_locks", {}).erase(str(row[1]) + "@@@" + str(row[0])) and not made.is_empty():
			world.ui_preferences.item_locks[str(row[3]) + "@@@" + str(made[0])] = true
	var weight_before: int = world._inventory_weight_units()
	# Adopt the entire candidate only after the save boundary has accepted it.
	# The ordinary load-time stack fold and deferred save persist it together.
	if world._save_game(true, staged, {}, true) != OK:
		world.ui_preferences.clear()
		world.ui_preferences.merge(preferences)
		return false
	world.inventory = staged.inventory
	world.item_instances = staged.item_instances
	world.quest_service.item_grants = quest_state.item_grants
	# A quick slot bound to a held piece now names what replaced it.
	world.quickslots = world.PERIOD_STOCK._slot_refs(world.quickslots, moved, world.item_instances)
	if world.ui_preferences.has("quickslot_pages"): world.ui_preferences["quickslot_pages"] = world.PERIOD_STOCK._slot_refs(world.ui_preferences.quickslot_pages, moved, world.item_instances)
	if world._inventory_weight_units() > weight_before: weight_added = true
	world._request_deferred_save()
	return true

## Held rewards weighed nothing. Told once, by the load that moved them.
var weight_added: bool = false

func tell_added_weight(world: Node) -> void:
	if not weight_added: return
	weight_added = false
	var capacity: int = world._carrying_capacity()
	if capacity <= 0: return
	var percent: int = ceili(float(world._inventory_weight_units()) / world.carried_weight.scale * 100.0 / capacity - 0.000001)
	var text: String = "보관 보상이 가방으로 옮겨져 무게가 늘었습니다 (현재 %d%%). %d%%를 넘으면 공격할 수 없습니다. 창고에 맡기면 무게가 줄어듭니다." % [percent, world.WEIGHT_PENALTY.LIMIT_PERCENT]
	world.hud.append_log(text)
	world.hud.show_message(text)
	world.hud.message_time = 8.0 # longer than one line's time

## The rest of a partly used reward leaves its held form: the ledger row its
## earlier uses wrote, in the staged state, then names the whole grant as used.
func _book_rest(state: Dictionary, owned: Dictionary) -> bool:
	var rows: Array = state.item_grants.get(owned.quest_id, []).filter(func(row: Dictionary) -> bool: return int(row.reward_id) == int(owned.reward_id))
	if rows.size() != 1 or rows[0].get("origin") != "held_use" or rows[0].get("source_sha256") != owned.source_sha256 or rows[0].get("inventory_key") != owned.inventory_key \
			or int(rows[0].item_class_id) != int(owned.item_class_id) or int(rows[0].quantity) != int(owned.original_quantity) or int(rows[0].get("used_quantity", 0)) != int(owned.original_quantity) - int(owned.quantity): return false
	rows[0].used_quantity = int(owned.original_quantity)
	return true

## Quest gear worn before 2027-01-01 (and the piece chosen from the quest's own
## box 369002) carries the quest's receipt beside the item, and every owner that
## takes plain gear refused it for that. The same receipt now stands in the
## item's reward proof, where the shop, craft and drop suppliers write theirs.
func reconcile_worn_gear(world: Node) -> bool:
	var changed: bool = _plain_worn(world.item_instances)
	if changed: world.mark_ownership_changed()
	if _plain_worn(world.warehouse.instances): changed = true
	if changed: world._request_deferred_save()
	return changed

func _plain_worn(instances: Dictionary) -> bool:
	var changed: bool = false
	for uid: String in instances:
		var entry: Variant = instances[uid]
		if not entry is Dictionary or not entry.get("quest_source_input_receipt") is Dictionary or not entry.get("source_m_reward_proof") is Dictionary: continue
		var next: Dictionary = entry.duplicate(false)
		var proof: Dictionary = entry.source_m_reward_proof.duplicate(true)
		var supplier: Dictionary = proof.get("supplier", {}) if proof.get("supplier") is Dictionary else {}
		if supplier.is_empty(): supplier["kind"] = "quest_equipment_current523"
		for field: String in WORN_FIELDS:
			if next.has(field): supplier[WORN_FIELDS[field]] = next[field]
			next.erase(field)
		proof["supplier"] = supplier
		next["source_m_reward_proof"] = proof
		instances[uid] = next
		changed = true
	return changed

const WORN_FIELDS: Dictionary = {"quest_source_input_receipt":"input_receipt","quest_source_input_physical_id":"input_physical_id","quest_equipment_lineage":"lineage"}

func handles(record: Dictionary) -> bool:
	return ready and record.get("source_m_native_item",false) and _definition_ids.has(int(record.get("source_item_class_id",0)))

func retains_issued_reference(world: Node, item_key: String) -> bool:
	# Preserve an unavailable saved reference; this never permits use, new
	# registration, fallback identity or a reward grant when a pack is absent.
	for quest_id: String in world.quest_service.item_grants:
		if world.quest_service.claimed.get(quest_id)!=true:continue
		for receipt: Dictionary in world.quest_service.item_grants[quest_id]:
			var id: int = int(receipt.item_class_id)
			if not receipt.has("origin") and receipt.inventory_key==item_key and receipt.get("pack_sha256") in [PIN,ORIGINAL.SOURCE_SHA] and (id in REVIEWED_IDS or id in GRANTS.SHARED_SHOP_MATERIAL_IDS):return true
	return false

func try_use_inventory(world: Node, item_key: String) -> bool:
	return call("_try_use_inventory_impl",world,item_key,false)

## try_use_inventory() under the map loading screen: a 귀환 주문서 (239) then
## prepares its arrival like every other travel item, instead of configuring
## the arrival map on the frame of the tap.
func try_use_inventory_loading(world: Node, item_key: String) -> bool:
	return await _try_use_inventory_impl(world,item_key,true)

func _try_use_inventory_impl(world: Node, item_key: String, loading: bool) -> bool:
	if await _try_use_impl(world,world._find_catalog_item_record(item_key),loading):return true
	for rows: Array in world.quest_service.item_grants.values():
		for receipt: Dictionary in rows:
			if not receipt.has("origin") and receipt.inventory_key==item_key and REVIEWED_IDS.has(int(receipt.item_class_id)):
				world.hud.show_message("검증된 원본 소비 팩·정체 확인 필요 · 지급 보상 보존")
				return true
	return false

func try_use(world: Node, record: Dictionary) -> bool:
	return call("_try_use_impl",world,record,false)

func _try_use_impl(world: Node, record: Dictionary, loading: bool) -> bool:
	if not handles(record): return false
	if world.quest_service.save_blocked:
		world.hud.show_message("저장 보호 중 · 정상 저장 불러오기 필요");return true
	if not world._patch523_item_allowed():return true
	if world._item_locked(str(record.name),""):
		world.hud.show_message("잠긴 원본 아이템은 소비하지 않습니다")
		return true
	var check_started: int=FRAME_HITCH.now()
	var before: String=_save_hash(world)
	FRAME_HITCH.detail("item.quest_save_hash",check_started)
	var handled: bool=true
	# The 귀환 move transaction (current523_map_travel_payment) verifies its own
	# checkpoint write and reports a write whose result is unknown as uncertain.
	var verified_write: bool=false
	if int(record.get("source_item_class_id",0))==239:
		var result: Dictionary
		if loading: result=await world.consumable_service.use_owned_native_return_loading(str(record.name))
		else: result=world.consumable_service.use_owned_native_return(str(record.name))
		verified_write=result.get("ok",false)==true and result.get("saved",false)==true and result.get("uncertain",true)==false and int(result.get("save_error",FAILED))==OK
		world.hud.show_message(str(result.get("message",result.get("reason","귀환 결과 확인 필요"))))
	elif int(record.get("source_item_class_id",0))==310:CURE.perform(world,record)
	elif int(record.get("source_item_class_id",0)) in REUSABLE.IDS:REUSABLE.perform(world,record)
	elif int(record.get("source_item_class_id",0)) in FIXED.QUEST_IDS:FIXED.use(world,record)
	elif int(record.get("source_item_class_id",0)) in SKILL_BOOKS.IDS:skill_books.use(world,record)
	elif int(record.get("source_item_class_id",0))==369002:handled=CHOICE.open(world,record)
	elif int(record.get("source_item_class_id",0))==233:handled=HP233.use(world,record)
	else:handled=USE.try_use(world,record)
	check_started=FRAME_HITCH.now()
	# A move that committed its verified write needs no re-read of the whole
	# file (~140 ms per 귀환 on PC); every other outcome is compared as before.
	var changed: bool=not verified_write and _save_hash(world)!=before
	FRAME_HITCH.detail("item.quest_save_hash",check_started)
	if changed:
		check_started=FRAME_HITCH.now()
		var durable: Variant=JSON.parse_string(FileAccess.get_file_as_string(world.save_path()))
		var aligned: bool=durable is Dictionary
		if aligned:
			# Compared in the form the save writer stores (save_provenance_trim.gd).
			var live: Dictionary={}
			for key: String in ["inventory","item_instances","gold","active_item_buffs","item_use_cooldowns","hp","mp"]:live[key]=world.get(key)
			var written: Dictionary=preload("res://scripts/loot/save_provenance_trim.gd").durable(live)
			for key: String in live:
				if durable.get(key)!=written.get(key):aligned=false;break
		FRAME_HITCH.detail("item.quest_save_compare",check_started)
		if not aligned:
			# The unchanged shared consumer may report an error after the atomic
			# writer has committed. Preserve that save and require reload before
			# another transaction, rather than retrying against stale ownership.
			world.quest_service.save_blocked=true
			world.hud.show_message("아이템 사용 저장 결과 확인 필요 · 다시 불러오기 전까지 저장 보호")
	return handled

## The save file's SHA-256: the hash this process recorded with its last write
## while the file still has that write's stamp (disk_stamp.gd), otherwise the
## file is hashed. Hashing the whole save twice per use was ~120 ms on PC.
static func _save_hash(world: Node) -> String:
	# A background write still in flight is waited for and published first
	# (the use's own save waits for it anyway): its stamp then proves the file.
	if world.has_method("_finish_background_save") and world.has_method("background_save_pending") and world.background_save_pending():world._finish_background_save(true)
	var collections: Variant=world.get("equipment_collections")
	if collections is Object and (collections as Object).has_method("current_disk_hash"):return str(collections.current_disk_hash(world.save_path()))
	return FileAccess.get_sha256(world.save_path())

func held_binding(world: Node, id: String) -> Dictionary:
	if not ready: return {}
	var owned: Dictionary=OWN.proof(world,id)
	if not owned.ok or owned.source_use_immediately or not _definition_ids.has(int(owned.item_class_id)): return {}
	if not preload("res://scripts/quests/source_dummy523.gd").item_evidence(owned.source_item).is_empty():return {}
	if int(owned.item_class_id) not in REVIEWED_IDS and int(owned.bless_code_id)!=1:return {}
	var definition: Dictionary=bound_definition(int(owned.item_class_id))
	if owned.source_item!=definition.original_item or int(owned.bless_code_id) not in [1,2,3]: return {}
	if int(owned.item_class_id)==239 and int(owned.bless_code_id)!=1:return {}
	return owned

func supported_held(world: Node) -> Dictionary:
	var result: Dictionary={}
	if not ready:return result
	for id: String in world.item_instances:
		var record: Dictionary=world.item_instances[id].get("record",{})
		if not _definition_ids.has(int(record.get("source_item_class_id",0))):continue
		var owned: Dictionary=held_binding(world,id)
		if owned.is_empty():continue
		if not result.has(owned.quest_id):result[owned.quest_id]={}
		result[owned.quest_id][str(int(owned.reward_id))]=true
	return result

func _native_held_spec_supported(definition: Dictionary, item_id: int) -> bool:
	var kind: Variant=NATIVE_FIELDS.full(definition.get("native_record",{})).get("source_use_spec",{}).get("kind")
	return kind in ["guaranteed_bag","source_weighted_bag","mixed_rewards_bag","source_selectable_reward","source_selectable_bag","source_skill_book","source_bless_points"] or (kind=="fixed_card" and item_id not in FIXED.QUEST_IDS)

func quickslot_held_supported(world: Node, id: String) -> bool:
	if equipment_owner.recognizes(world,id):return true
	if not held_binding(world,id).is_empty():return true
	var owner: Dictionary=OWN.proof(world,id)
	if not owner.get("ok",false):return false
	if not OWN.held_test_card_spec(owner).is_empty():return true
	if owner.get("source_use_immediately",true):return false
	var item_id: int=int(owner.item_class_id)
	var definition: Dictionary=D.definition_id(str(item_id))
	var record: Dictionary=D.variant_item(definition.get("native_record",{}),int(owner.bless_code_id))
	return _native_held_spec_supported(definition,item_id) or preload("res://scripts/crafting/patch523_enhance_source_book.gd").declares_scroll(record) or load("res://scripts/loot/current523_native_stack.gd").call("native_ammo",record)

func try_use_held(world: Node, id: String) -> bool:
	if equipment_owner.activate(world,id):return true
	# Ordinary original bags use the same real output supplier as new native
	# ownership, while the exact raw quest debit remains with the common ABI.
	var original_owned: Dictionary=OWN.proof(world,id)
	var held_card: bool=not OWN.held_test_card_spec(original_owned).is_empty()
	if original_owned.get("ok",false) and (held_card or not original_owned.get("source_use_immediately",true)):
		var original_definition: Dictionary=D.definition_id(str(int(original_owned.item_class_id)))
		var native_record: Dictionary=D.variant_item(original_definition.get("native_record",{}),int(original_owned.bless_code_id))
		if preload("res://scripts/crafting/patch523_enhance_source_book.gd").declares_scroll(native_record):
			return world._open_owned_native_enhancement(str(original_owned.inventory_key),id,native_record)
		var native_ammo: Script=load("res://scripts/loot/current523_native_stack.gd")
		if native_ammo.call("native_ammo",native_record):
			var equipped: Dictionary=native_ammo.call("equip_ammo",world,str(original_owned.inventory_key),id)
			world.hud.show_message(str(equipped.get("message",equipped.get("reason","퀘스트 탄약의 실제 소지 개체 착용 연결 대기"))))
			if equipped.get("ok",false) and equipped.get("saved",false):world.hud.refresh_inventory(world.inventory);world._update_hud("quest_item_provider238.try_use_held")
			return true
		# A held card (변신·인형·성물 카드) or event holy water (축복 포인트) uses
		# the same native owner as a bag-issued one; the reviewed fixed quest
		# cards keep their own owner.
		if held_card or _native_held_spec_supported(original_definition,int(original_owned.item_class_id)):
			var stock: Script=load("res://scripts/loot/current523_native_stack.gd")
			var used: Dictionary=stock.call("use_owned_original",world,original_owned.source_item,{"physical_id":id,"quantity":1,"expected_quantity":original_owned.quantity,"expected_remaining":int(original_owned.quantity)-1,"quest_reward_receipt":world.item_instances[id].quest_reward_receipt.duplicate(true)})
			if used.get("requires_original_selection",false) and world.consumable_service.open_owned_original_selection(str(original_owned.get("inventory_key","")),used):return true
			world.hud.show_message(str(used.get("message",used.get("reason","원본 상자 수령·사용 소유자 연결 대기"))))
			if used.get("ok",false) and used.get("saved",false) and used.get("consumed")==1:
				world.quest_auto.refresh_context(world)
				world.hud.refresh_inventory(world.inventory)
				# The original bag resolves actions from the physical item snapshot.
				# Publish it now so a nested reward can be used on the next tap.
				world._update_hud("quest_item_provider238.try_use_held")
			return used.get("handled",false)
	var owned: Dictionary=held_binding(world,id)
	if owned.is_empty():return false
	if not world._patch523_item_allowed():return true
	if int(owned.item_class_id)==310:
		var canonical: Dictionary=D.variant_item(bound_definition(310).native_record,int(owned.bless_code_id))
		CURE.perform(world,canonical,id);return true
	if int(owned.item_class_id) in REUSABLE.IDS:
		var canonical: Dictionary=D.variant_item(bound_definition(int(owned.item_class_id)).native_record,int(owned.bless_code_id))
		REUSABLE.perform(world,canonical,id);return true
	if int(owned.item_class_id) in FIXED.QUEST_IDS:
		var canonical: Dictionary=D.variant_item(bound_definition(int(owned.item_class_id)).native_record,int(owned.bless_code_id))
		FIXED.use(world,canonical,id);return true
	if int(owned.item_class_id) in SKILL_BOOKS.IDS:
		var canonical: Dictionary=D.variant_item(bound_definition(int(owned.item_class_id)).native_record,int(owned.bless_code_id))
		skill_books.use(world,canonical,id);return true
	if int(owned.item_class_id)==369002:
		var record: Dictionary=D.variant_item(bound_definition(369002).native_record,int(owned.bless_code_id))
		return CHOICE.open(world,record,id)
	if int(owned.item_class_id)==239:
		var outcome: Dictionary=world.consumable_service.use_owned_quest_return(id)
		world.hud.show_message(str(outcome.get("message",outcome.get("reason","귀환 결과 확인 필요"))))
		if outcome.get("ok",false) and outcome.get("saved",false) and int(outcome.get("consumed",0))==1:world.quest_auto.refresh_context(world)
		return bool(outcome.get("handled",false))
	var prepared: Dictionary=OWN.prepare_debit(world,id,1)
	if not prepared.ok:
		world.hud.show_message(str(prepared.reason));return true
	var record: Dictionary=D.variant_item(bound_definition(int(owned.item_class_id)).native_record,int(owned.bless_code_id))
	var result: Dictionary=HELD_USE.perform(world,prepared,record)
	if result.uncertain:world.hud.show_message("저장 결과 확인 필요 · 원본 보상 재사용 중지")
	if result.committed:
		world.quest_auto.refresh_context(world)
		world.hud.refresh_inventory(world.inventory)
	return bool(result.handled)

## `receipts`: one per grant. Each new piece keeps the receipt of its own reward
## only; with the whole batch on every piece a save grew by pieces x rewards.
## "created": the new physical IDs of each grant.
func stage(world: Node, base: Dictionary, grants: Array, receipts: Array) -> Dictionary:
	if not ready or not current_input_available(): return {"ok":false,"error":"검증된 아이템 소비 팩 미설치"}
	if grants.is_empty() or receipts.size() != grants.size(): return {"ok":false,"error":"원본 지급 출처·명세 필요"}
	var candidate := Candidate.new()
	candidate.inventory=base.inventory;candidate.item_instances=base.item_instances;candidate.gold=int(base.gold)
	candidate.lookup=Callable(world,"_catalog_item_from_source_id")
	var result: Dictionary = {}
	var acquired: Dictionary = {}
	var created: Array = []
	for index: int in grants.size():
		var before: Dictionary = candidate.item_instances
		# The first stage copied every entry; the later ones add to that copy.
		result = GRANTS.stage(candidate,[grants[index]],{"kind":"quest_current523","source_sha256":world.quest_service.source.SOURCE_SHA,"quest_receipts":[(receipts[index] as Dictionary).duplicate(true)]},index > 0)
		if not result.get("ok",false): break
		candidate.inventory=result.overrides.inventory;candidate.item_instances=result.overrides.item_instances;candidate.gold=int(result.overrides.gold)
		created.append(candidate.item_instances.keys().filter(func(uid: String) -> bool: return not before.has(uid)))
		for name: String in result.get("acquired_classes",{}): (acquired.get_or_add(name,{}) as Dictionary).merge(result.acquired_classes[name])
	candidate.free()
	if result.get("ok",false):
		result["acquired_classes"] = acquired
		result["created"] = created
	return result
