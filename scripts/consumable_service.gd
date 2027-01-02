extends Node
class_name TwilightConsumableService

# An isolated runtime extension; world map/rendering/combat animation are not changed.
const EVENT_PICTURES = preload("res://scripts/animation/event_pictures523.gd")
const REGIONAL_RETURN = preload("res://scripts/quickslots/regional_return.gd")
const RULES = preload("res://scripts/consumable_rules.gd")
const AIN_SERVICE = preload("res://scripts/ainhasad_service.gd")
const COORD = preload("res://scripts/maps/world_coordinates.gd")
const ELEMENT_RULES = preload("res://scripts/elemental_rules.gd")
const QUEST_RETURN239 = preload("res://scripts/quests/quest_return239.gd")
const BLESSING = preload("res://scripts/equipment_blessing.gd")
const NATIVE_STACK = preload("res://scripts/loot/current523_native_stack.gd")
const MYSTERY_CARD = preload("res://scripts/cards/mystery_card523.gd")
const BOXES = preload("res://scripts/loot/box_open_quantity.gd")
const ITEM_EFFECTS = preload("res://scripts/loot/source523_item_effects.gd")
const BONUS_STAT_CAP = preload("res://scripts/loot/source_bonus_stat_cap523.gd")
const ELIXIR_EXTENSION = preload("res://scripts/growth/elixir_extension523.gd")
## Original 523 ConstantData: 651 MaxElixirCount (elixir_limit() adds the
## bought extension) and 52661 LimitElixirStatCount. Only the name of 52661
## says that it counts the elixirs of one stat: the help text and the notice
## of 2021-07-07 describe the maximum of a stat by its value (282) alone.
const ELIXIR_LIMIT: int = 35
const ELIXIR_STAT_LIMIT: int = 20
## 282 MaxStatValue; stat_cap() adds the 성장의 심장 and elixir extensions.
const STAT_CAP: int = BONUS_STAT_CAP.BASE_LIMIT
## The retired half elixir and damage counters keep their own TWILIGHT limit.
const LEGACY_HALF_ELIXIR_LIMIT: int = 10

var world: Variant = null
var source_skill_book_receipts: Array = []
var elemental_enchants: Dictionary = {}
## Permanent and waiting state of original_item_uses523.gd ({} = none).
var original_item_uses: Dictionary = {}
var elixirs_used: int = 0
## Elixirs per stat, counted since the per-stat limit exists: an older save has
## only the total, so its earlier uses are not charged to any stat.
var elixir_stats_used: Dictionary = {}
## Successful extensions of the elixir limit (0 to 10, ElixirExtendCost).
var elixir_extension: int = 0
var half_elixirs_used: int = 0
var permanent_damage_bonuses: Dictionary = {
	"melee_damage": 0, "ranged_damage": 0, "magic_damage": 0
}

## Compatible PR247 bc0ce721 result interface. The same movement consumer is
## shared with the exact quest-receipt input, without a transient native grant.
func use_owned_native_return(item_name: String) -> Dictionary:
	return _commit_return239(item_name)

func use_owned_native_return_loading(item_name: String) -> Dictionary:
	return await _commit_return239_impl(item_name,{},true)

func use_owned_quest_return(physical_id: String) -> Dictionary:
	var input: Dictionary=QUEST_RETURN239.prepare(world,physical_id)
	if not input.ok:return {"ok":false,"saved":false,"handled":true,"consumed":0,"reason":str(input.reason),"source_item_id":239}
	return _commit_return239(str(input.inventory_key),input)

func _commit_return239(item_name: String, quest_input: Dictionary={}) -> Dictionary:
	return call("_commit_return239_impl",item_name,quest_input,false)

func _commit_return239_impl(item_name: String, quest_input: Dictionary, loading: bool) -> Dictionary:
	var is_quest: bool=not quest_input.is_empty()
	var record: Dictionary=quest_input.get("record",{}) if is_quest else world._find_catalog_item_record(item_name)
	var stack: Dictionary=REGIONAL_RETURN.stack_identity(str(record.get("name","")) if is_quest else item_name,record)
	var result: Dictionary={"ok":false,"saved":false,"handled":is_quest or REGIONAL_RETURN.claims_identity(item_name,record),"consumed":0,"inventory_key":item_name,"source_item_id":239}
	if world.quest_service.save_blocked:
		result["reason"]="저장 보호 중 · 정상 저장 불러오기 필요";return result
	if stack.is_empty() or stack.get("origin")!="patch523_native_normal" or int(stack.get("item_class_id",0))!=239:
		result["reason"]="정확한 원본239 Normal 소지 키가 필요합니다 · 주문서 보존";return result
	if is_quest and not QUEST_RETURN239.current(world,quest_input):
		result["reason"]="원본 퀘스트 소지 영수증 변경 · 주문서 보존";return result
	if not world._patch523_item_allowed() or world.patch523_npc_spells.blocks("CannotTeleport"):
		result["reason"]="현재 원본 아이템 사용·이동 제한 · 주문서 보존";return result
	var physical_id: String=str(quest_input.get("physical_id",""))
	if int(world.inventory.get(item_name,0))<1 or world._item_locked(item_name,physical_id) or world._item_locked(item_name,"") or int(world.hp)<=0 or _player_busy_for_travel():
		result["reason"]="소지량·잠금·생존·이동 상태 조건 미충족 · 주문서 보존";return result
	var problem: String=preload("res://scripts/loot/patch523_item_use.gd").eligibility(world,record)
	if not problem.is_empty():result["reason"]=problem;return result
	var territory_refusal: String=ITEM_EFFECTS.return_refusal(world,stack.get("contract",{}))
	if not territory_refusal.is_empty():result["reason"]=territory_refusal;return result
	if world.has_method("current523_aden_source_active") and world.current523_aden_source_active():
		# Existing exact ownership/debit preparation above remains the owner.
		# The map adapter supplies only its destination and normal save boundary.
		var source_overrides: Dictionary=quest_input.get("override",{}).duplicate(true)
		if not is_quest:
			var source_inventory: Dictionary=world.inventory.duplicate(true)
			source_inventory[item_name]=int(source_inventory[item_name])-1
			if int(source_inventory[item_name])==0:source_inventory.erase(item_name)
			source_overrides["inventory"]=source_inventory
		var returned: Dictionary
		if loading: returned = await world.return_current523_source_to_aden_loading(source_overrides,[],239)
		else: returned = world.return_current523_source_to_aden(source_overrides,[],239)
		if not returned.get("ok",false):result.merge(returned,true);return result
		world.inventory=source_overrides.inventory
		if source_overrides.has("item_instances"):world.item_instances=source_overrides.item_instances
		if source_overrides.has("quest_state"):world.quest_service.import_state(source_overrides.quest_state)
		world.deferred_save.cancel();world.hud.refresh_inventory(world.inventory);world._update_hud("consumable_service._commit_return239_impl")
		result.merge(returned,true)
		result.merge({"ok":true,"saved":true,"handled":true,"consumed":1,"source_item_id":239,"message":str(returned.reason)},true)
		if is_quest:result["physical_id"]=physical_id;result["ownership_origin"]="quest523_receipt"
		return result
	if str(world.active_map_id)!="aden_world" or world.field_map==null:
		result["reason"]="이 지역의 원자 귀환 목적지 연결이 필요합니다 · 주문서 보존";return result
	var destination: Vector2=_safe_region_position()
	if destination==Vector2.INF:destination=world._spawn_position()
	if not destination.is_finite() or not world.field_map.walkable(destination) or not world.field_map.point_clear(destination):
		result["reason"]="검증된 기존 아덴 귀환 위치 없음 · 주문서 보존";return result
	var overrides: Dictionary=quest_input.get("override",{}).duplicate(true)
	if not is_quest:
		var inventory: Dictionary=world.inventory.duplicate(true)
		inventory[item_name]=int(inventory[item_name])-1
		if int(inventory[item_name])==0:inventory.erase(item_name)
		overrides["inventory"]=inventory
	var old_position: Vector2=world.player.global_position
	var path: String=world.save_path()
	var prior_sha: String=FileAccess.get_sha256(path)
	_teleport_player(destination)
	var save_error: Error=world._save_game(true,overrides)
	if save_error!=OK:
		# Confirm the complete debit/receipt AND movement candidate. An error
		# after the atomic write must not expose stale ownership for a retry.
		var durable: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
		var expected: Dictionary=JSON.parse_string(JSON.stringify(overrides))
		var confirmed: bool=durable is Dictionary
		if confirmed:
			for key: String in expected:
				if durable.get(key)!=expected[key]:confirmed=false;break
		if confirmed:confirmed=durable.get("map_id")=="aden_world" and durable.get("position")==[destination.x,destination.y]
		if confirmed:confirmed=world.equipment_collections.accept_load(durable)
		if not confirmed:
			_teleport_player(old_position)
			if FileAccess.get_sha256(path)!=prior_sha:world.quest_service.save_blocked=true;result["uncertain"]=true
			world._update_hud("consumable_service._commit_return239_impl")
			result["save_error"]=save_error
			result["reason"]="저장 결과 미확정 · 재사용 중지, 정상 저장 불러오기 필요" if result.get("uncertain",false) else "귀환 저장 실패 · 위치와 정확한 원본 주문서 보존"
			return result
	world.inventory=overrides.inventory
	if overrides.has("item_instances"):world.item_instances=overrides.item_instances
	if overrides.has("quest_state"):world.quest_service.import_state(overrides.quest_state)
	world.deferred_save.cancel()
	world.hud.refresh_inventory(world.inventory);world._update_hud("consumable_service._commit_return239_impl")
	result.merge({"ok":true,"saved":true,"handled":true,"consumed":1,"map_id":str(world.active_map_id),"position":[destination.x,destination.y],"message":"아덴 마을로 귀환했습니다 · TWILIGHT 기존 목적지"},true)
	if is_quest:result["physical_id"]=physical_id;result["ownership_origin"]="quest523_receipt"
	return result

func setup(world_node: Node) -> void:
	world = world_node

var source_native_bag_uses_present: bool=false
var source_native_bag_uses: Variant={}

var source_native_stack_partitions_present: bool=false
var source_native_stack_partitions: Variant={}
## Bag stacking journal (scripts/loot/native_stack_merge.gd).
var source_native_stack_merges_present: bool=false
var source_native_stack_merges: Variant={}

var source_native_stack_uses_present: bool=false
var source_native_stack_uses: Variant={}

var instant_cure_present: bool=false
var instant_cure_state: Variant={}

var reusable_state_present: bool=false
var reusable_state: Variant={}

var source_alchemy_item_uses_present: bool=false
var source_alchemy_item_uses: Variant={}
var source_ground_acquisitions_present: bool=false
var source_ground_acquisitions: Variant={}
var source_quest_craft_receipts_present: bool=false
var source_quest_craft_receipts: Variant={}
var source_monsterbook_grants_present: bool=false
var source_monsterbook_grants: Variant={}

var quest_equipment_receipts_present: bool=false
var quest_equipment_receipts: Variant=[]

func export_state() -> Dictionary:
	return _export_state(true)

## Synchronous validation and native-use staging. Never mutate or send the
## borrowed journals to a worker; the durable writer still exports copies.
func native_stack_validation_state() -> Dictionary:
	return _export_state(false)

## The native use owner calls this only after its checked or saved override
## proved the selected receipt and the single committed ledger row.
func publish_native_stack_use(physical_id: String, row: Dictionary) -> void:
	source_native_stack_uses_present = true
	source_native_stack_uses[physical_id] = row

static func _export_value(value: Variant, owned: bool) -> Variant:
	return value.duplicate(true) if owned and (value is Dictionary or value is Array) else value

func _export_state(owned: bool) -> Dictionary:
	var state: Dictionary={
		"elemental_enchants": _export_value(elemental_enchants,owned),
		"elixirs_used": elixirs_used,
		"half_elixirs_used": half_elixirs_used,
		"permanent_damage_bonuses": _export_value(permanent_damage_bonuses,owned),
		"source_skill_book_receipts": _export_value(source_skill_book_receipts,owned)
	}

	if not original_item_uses.is_empty():state["source_original_item_uses"]=_export_value(original_item_uses,owned)
	if not elixir_stats_used.is_empty():state["elixir_stats_used"]=_export_value(elixir_stats_used,owned)
	if elixir_extension > 0:state["elixir_extension"]=elixir_extension
	if source_native_bag_uses_present:state["source_native_bag_uses"]=_export_value(source_native_bag_uses,owned)
	if source_native_stack_merges_present:state["source_native_stack_merges"]=_export_value(source_native_stack_merges,owned)
	if source_native_stack_partitions_present:state["source_native_stack_partitions"]=_export_value(source_native_stack_partitions,owned)
	if source_native_stack_uses_present:state["source_native_stack_uses"]=_export_value(source_native_stack_uses,owned)
	if source_alchemy_item_uses_present:state["source_alchemy_item_uses"]=_export_value(source_alchemy_item_uses,owned)
	if source_ground_acquisitions_present:state["source_ground_acquisitions"]=_export_value(source_ground_acquisitions,owned)
	if source_quest_craft_receipts_present:state["source_quest_craft_receipts"]=_export_value(source_quest_craft_receipts,owned)
	if source_monsterbook_grants_present:state["source_monsterbook_grants"]=_export_value(source_monsterbook_grants,owned)
	if instant_cure_present:state["source_instant_cure_uses"]=_export_value(instant_cure_state,owned)
	if reusable_state_present:state["source_reusable_item_uses"]=_export_value(reusable_state,owned)
	if quest_equipment_receipts_present:state["source_quest_equipment_receipts"]=_export_value(quest_equipment_receipts,owned)
	return state

func import_state(input: Variant) -> void:
	# Retired box-result journal (history no rule reads): dropped on load and
	# never exported again. Kept vars stay empty for older callers.
	source_native_bag_uses_present=false
	original_item_uses=preload("res://scripts/loot/original_item_uses523.gd").valid_state(input.get("source_original_item_uses") if input is Dictionary else null)
	source_native_bag_uses={}
	source_native_stack_merges_present=input is Dictionary and input.has("source_native_stack_merges")
	var merges: Variant=input.get("source_native_stack_merges",{}) if input is Dictionary else {}
	source_native_stack_merges=merges.duplicate(true) if merges is Dictionary or merges is Array else merges
	source_native_stack_partitions_present=input is Dictionary and input.has("source_native_stack_partitions")
	var partitions: Variant=input.get("source_native_stack_partitions",{}) if input is Dictionary else {}
	source_native_stack_partitions=partitions.duplicate(true) if partitions is Dictionary or partitions is Array else partitions
	source_native_stack_uses_present=input is Dictionary and input.has("source_native_stack_uses")
	var stack_uses: Variant=input.get("source_native_stack_uses",{}) if input is Dictionary else {}
	source_native_stack_uses=stack_uses.duplicate(true) if stack_uses is Dictionary or stack_uses is Array else stack_uses
	source_monsterbook_grants_present=input is Dictionary and input.has("source_monsterbook_grants")
	var book_grants: Variant=input.get("source_monsterbook_grants",{}) if input is Dictionary else {}
	source_monsterbook_grants=book_grants.duplicate(true) if book_grants is Dictionary or book_grants is Array else book_grants
	source_quest_craft_receipts_present=input is Dictionary and input.has("source_quest_craft_receipts")
	var craft_receipts: Variant=input.get("source_quest_craft_receipts",{}) if input is Dictionary else {}
	source_quest_craft_receipts=craft_receipts.duplicate(true) if craft_receipts is Dictionary or craft_receipts is Array else craft_receipts
	source_ground_acquisitions_present=input is Dictionary and input.has("source_ground_acquisitions")
	var ground_receipts: Variant=input.get("source_ground_acquisitions",{}) if input is Dictionary else {}
	source_ground_acquisitions=ground_receipts.duplicate(true) if ground_receipts is Dictionary or ground_receipts is Array else ground_receipts
	source_alchemy_item_uses_present=input is Dictionary and input.has("source_alchemy_item_uses")
	var alchemy_uses: Variant=input.get("source_alchemy_item_uses",{}) if input is Dictionary else {}
	source_alchemy_item_uses=alchemy_uses.duplicate(true) if alchemy_uses is Dictionary or alchemy_uses is Array else alchemy_uses
	instant_cure_present=input is Dictionary and input.has("source_instant_cure_uses")
	var cure: Variant=input.get("source_instant_cure_uses",{}) if input is Dictionary else {}
	instant_cure_state=cure.duplicate(true) if cure is Dictionary or cure is Array else cure
	reusable_state_present=input is Dictionary and input.has("source_reusable_item_uses")
	var reusable: Variant=input.get("source_reusable_item_uses",{}) if input is Dictionary else {}
	reusable_state=reusable.duplicate(true) if reusable is Dictionary or reusable is Array else reusable
	quest_equipment_receipts_present=input is Dictionary and input.has("source_quest_equipment_receipts")
	var gear: Variant=input.get("source_quest_equipment_receipts",[]) if input is Dictionary else []
	quest_equipment_receipts=gear.duplicate(true) if gear is Array or gear is Dictionary else gear
	source_skill_book_receipts.clear()
	elemental_enchants.clear()
	elixirs_used = 0
	elixir_stats_used = {}
	elixir_extension = 0
	half_elixirs_used = 0
	source_skill_book_receipts = []
	permanent_damage_bonuses = {"melee_damage":0, "ranged_damage":0, "magic_damage":0}
	if not (input is Dictionary):
		return
	var data: Dictionary = input as Dictionary
	if data.get("source_skill_book_receipts") is Array:source_skill_book_receipts=data.source_skill_book_receipts.duplicate(true)
	# A saved count above the limit stays; it only refuses the next use.
	elixirs_used = maxi(0, int(data.get("elixirs_used", 0)))
	elixir_extension = clampi(int(data.get("elixir_extension", 0)), 0, ELIXIR_EXTENSION.MAX_STEPS)
	var stat_uses: Variant = data.get("elixir_stats_used", {})
	if stat_uses is Dictionary:
		for stat_name: String in RULES.STAT_KEYS:
			var uses: int = maxi(0, int((stat_uses as Dictionary).get(stat_name, 0)))
			if uses > 0: elixir_stats_used[stat_name] = uses
	half_elixirs_used = clampi(int(data.get("half_elixirs_used", 0)), 0, LEGACY_HALF_ELIXIR_LIMIT)
	var raw_bonuses: Variant = data.get("permanent_damage_bonuses", {})
	if raw_bonuses is Dictionary:
		for key: String in permanent_damage_bonuses.keys():
			permanent_damage_bonuses[key] = clampi(int((raw_bonuses as Dictionary).get(key, 0)), 0, LEGACY_HALF_ELIXIR_LIMIT)
	var raw_enchants: Variant = data.get("elemental_enchants", {})
	if raw_enchants is Dictionary:
		for item_key: Variant in (raw_enchants as Dictionary).keys():
			var info: Variant = (raw_enchants as Dictionary)[item_key]
			if not (info is Dictionary):
				continue
			var enchant: Dictionary = info as Dictionary
			var channel: String = str(enchant.get("element", ""))
			var strength: int = clampi(int(enchant.get("level", 0)), 0, 5)
			if RULES.ELEMENT_NAMES.has(channel) and strength > 0:
				elemental_enchants[str(item_key)] = {"element":channel, "level":strength}

func permanent_damage_bonus(bonus_name: String) -> int:
	return int(permanent_damage_bonuses.get(bonus_name, 0))

## `renamed`: old name -> the original item a load has just given for it
## (legacy_item_migration523), which is then the name of the copies.
func migrate_legacy_elemental(renamed: Dictionary = {}) -> void:
	# Old consumables used item *names* as elemental keys. Migrate that one
	# shared enchant to ONE stable physical instance instead of all duplicates.
	var instances: Dictionary = world.get("item_instances") as Dictionary
	for key: Variant in elemental_enchants.keys():
		var old_key: String = str(key)
		var value: Variant = elemental_enchants[key]
		if not (value is Dictionary):
			continue
		var element: String = str((value as Dictionary).get("element", ""))
		var strength: int = clampi(int((value as Dictionary).get("level", 0)), 0, 5)
		if not RULES.ELEMENT_NAMES.has(element) or strength <= 0:
			continue
		var instance_id: String = old_key if instances.has(old_key) else ""
		if instance_id.is_empty():
			instance_id = str(world.call("_chosen_instance", str(renamed.get(old_key, old_key))))
		if not instances.has(instance_id):
			continue
		var item: Dictionary = instances[instance_id] as Dictionary
		if int(item.get("element_level", 0)) == 0:
			item["element"] = element
			item["element_level"] = strength
			instances[instance_id] = item
	elemental_enchants.clear()

func _enchant_for_weapon(weapon_record: Dictionary) -> Dictionary:
	var item_id: String = str(weapon_record.get("instance_id", ""))
	if item_id.is_empty():
		return {}
	var instances: Dictionary = world.get("item_instances") as Dictionary
	var record_value: Variant = instances.get(item_id, {})
	if not (record_value is Dictionary):
		return {}
	var entry: Dictionary = record_value as Dictionary
	if str(entry.get("name", "")) != str(weapon_record.get("name", "")):
		return {}
	return entry

func weapon_element(weapon_record: Dictionary) -> String:
	var entry: Dictionary = _enchant_for_weapon(weapon_record)
	if int(entry.get("element_level", 0)) <= 0:
		return ""
	return str(entry.get("element", ""))

## The damage the weapon's element enchant adds to a hit (original "속성 대미지
## +1", its own line of the combat log beside the weapon damage): only this
## amount meets the target's resistance and the bonuses of its element.
func weapon_element_bonus(weapon_record: Dictionary, target: Node) -> int:
	if target == null or not is_instance_valid(target):
		return 0
	var entry: Dictionary = _enchant_for_weapon(weapon_record)
	var strength: int = int(entry.get("element_level", 0))
	var channel: String = str(entry.get("element", ""))
	if strength <= 0 or not RULES.ELEMENT_NAMES.has(channel):
		return 0
	if world.has_method("_elemental_damage_to_monster"):
		return int(world.call("_elemental_damage_to_monster", strength, channel, target))
	if target.has_method("elemental_resistance_percent"):
		return ELEMENT_RULES.damage_after_resistance(strength, float(target.call("elemental_resistance_percent", channel)))
	return strength

func prune_removed() -> void:
	if world == null:
		return
	var inv: Dictionary = world.get("inventory") as Dictionary
	for item_key: Variant in inv.keys():
		if RULES.is_removed_item(str(item_key)):
			inv.erase(item_key)
	var shortcuts: Array = world.get("quickslots") as Array
	for index: int in range(shortcuts.size()):
		var value: Variant = shortcuts[index]
		if value is Dictionary and str((value as Dictionary).get("kind", "")) == "item" and RULES.is_removed_item(str((value as Dictionary).get("id", ""))):
			shortcuts[index] = {}
	var buffs: Dictionary = world.get("active_item_buffs") as Dictionary
	for item_key: Variant in buffs.keys():
		if RULES.is_removed_item(str(item_key)):
			buffs.erase(item_key)

func try_use(item_name: String,selected_instance: String="") -> bool:
	return call("_try_use_impl",item_name,selected_instance,false)

func try_use_loading(item_name: String,selected_instance: String) -> bool:
	return await _try_use_impl(item_name,selected_instance,true)

func _try_use_impl(item_name: String,selected_instance: String,loading: bool) -> bool:
	var buffs_before: int=world.player_npc_buff_signature() if world.has_method("player_npc_buff_signature") else 0
	var stack: Dictionary = MYSTERY_CARD.try_use(world,item_name,selected_instance)
	if not stack.is_empty(): pass
	elif loading: stack = await NATIVE_STACK.try_use_loading(world,item_name,selected_instance)
	else:
		var held: Variant = world.item_instances.get(selected_instance) if not selected_instance.is_empty() else null
		stack = BOXES.open_one(world,item_name,selected_instance,held.get("record",{}) if held is Dictionary else world._find_catalog_item_record(item_name))
		if stack.is_empty(): stack = NATIVE_STACK.try_use(world,item_name,selected_instance)
	if stack.get("handled",false):
		if stack.get("silent",false):return true # The owner shows its own chooser or message.
		if stack.get("requires_original_selection",false) and open_owned_original_selection(item_name,stack):return true
		_message(str(stack.get("message",stack.get("reason","원본 물리 수량 확인 필요"))))
		if stack.get("ok",false):
			if world.has_method("publish_native_quick_use_hud"):
				world.publish_native_quick_use_hud(stack,buffs_before)
			else:
				world.hud.refresh_inventory(world.inventory)
				world._update_hud("consumable_service._try_use_impl")
		return true
	var native: Dictionary=world.option_awakening.use_source_awakening_item(item_name,selected_instance)
	if native.get("handled",false):
		if native.get("ok",false):world._update_hud("consumable_service._try_use_impl");world.hud.refresh_inventory(world.inventory)
		_message(str(native.get("message",native.get("error","원본 각성 물품 확인 필요"))))
		return true
	if not item_name.is_empty() and item_name==str(preload("res://scripts/cards/native_card_acquisition.gd").record().get("name","")):
		var received: Dictionary=world.option_awakening.use_nemesis_ticket(item_name,selected_instance)
		if bool(received.get("ok",false)):
			world._update_hud("consumable_service._try_use_impl");world.hud.refresh_inventory(world.inventory)
			_message("네메시스 마법인형 획득" if bool(received.get("new",false)) else "네메시스 중복 카드 1장 획득")
		else:_message(str(received.get("error","카드권 사용 실패")))
		return true
	if not item_name.is_empty() and item_name==str(preload("res://scripts/cards/native_relic_reward_box.gd").record().get("name","")):
		var opened: Dictionary=world.option_awakening.use_relic_reward_box(item_name,selected_instance)
		if bool(opened.get("ok",false)):
			world._update_hud("consumable_service._try_use_impl");world.hud.refresh_inventory(world.inventory)
			_message("상자 개봉 · 에바의 계시와 특별한 성물 소환 주문서 각 1개 획득")
		else:_message(str(opened.get("error","상자 개봉 실패")))
		return true
	if not item_name.is_empty() and item_name==str(preload("res://scripts/cards/native_relic_reward_box.gd").record(365758).get("name","")):
		_message("추가 성물 소환 주문서의 적용·기간 규칙 확인 필요 · 아이템 보존")
		return true
	if not item_name.is_empty() and item_name==str(preload("res://scripts/cards/native_relic_unlock_item.gd").record().get("name","")):
		var result: Dictionary=world.option_awakening.use_relic_unlock_item(item_name,selected_instance)
		if bool(result.get("handled",false)):
			if bool(result.get("ok",false)):
				world._update_hud("consumable_service._try_use_impl");world.hud.refresh_inventory(world.inventory)
				_message("에바의 계시 습득 · 추가 성물 소환 해금")
			else:_message(str(result.get("error","성물 해금 아이템 사용 실패")))
			return true
	# Original return scrolls have their own owner (their generic 523 use spec
	# is "effect pending", so the generic path would only refuse them).
	if loading:
		if await try_use_regional_return_loading(item_name): return true
	elif try_use_regional_return(item_name): return true
	var source_record: Dictionary = world.call("_find_catalog_item_record", item_name)
	if preload("res://scripts/loot/patch523_item_use.gd").try_use(world, source_record): return true
	if preload("res://scripts/shop/source523_wisdom.gd").try_use(world,item_name):return true
	if preload("res://scripts/shop/source523_restoration.gd").try_use(world,item_name):return true
	var unlock: Script=preload("res://scripts/cards/native_doll_unlock_item.gd")
	if unlock.matches_catalog_name(item_name,unlock.source_row()):
		if world.has_method("_patch523_item_allowed") and not bool(world.call("_patch523_item_allowed")): return true
		var source_result: Dictionary=world.option_awakening.use_native_unlock_item(item_name,selected_instance)
		if bool(source_result.get("handled",false)):
			if bool(source_result.get("ok",false)):
				world._update_hud("consumable_service._try_use_impl");world.hud.refresh_inventory(world.inventory)
				_message("에바의 부름 습득 · 추가 인형 소환 해금")
			else:_message(str(source_result.get("error","해금 아이템 사용 실패")))
			return true
	var spec: Dictionary = RULES.definition(item_name)
	if spec.is_empty() and REGIONAL_RETURN.supported(item_name): spec = {"kind":"return"}
	if spec.is_empty():
		return false
	if world.has_method("_patch523_item_allowed") and not bool(world.call("_patch523_item_allowed")): return true
	var inv: Dictionary = world.get("inventory") as Dictionary
	if int(inv.get(item_name, 0)) <= 0:
		_message("아이템이 없습니다: %s" % item_name)
		return true
	var kind: String = str(spec.get("kind", ""))
	match kind:
		"regen", "food", "buff":
			var record: Dictionary = world.call("_find_catalog_item_record", item_name)
			world.call("_use_timed_item_buff", record)
		"instant_mp":
			_use_instant_mp(item_name, spec)
		"return":
			if loading: await _use_return_impl(item_name,true)
			else: _use_return(item_name)
		"teleport":
			if loading: await _use_random_teleport_impl(item_name,true)
			else: _use_random_teleport(item_name)
		"element":
			_use_elemental_scroll(item_name, spec)
		"equipment_bless":
			_use_bless_scroll(item_name)
	return true

func _message(value: String) -> void:
	world.hud.show_message(value)

func _consume(item_name: String) -> void:
	var inv: Dictionary = world.get("inventory") as Dictionary
	var infinite: bool = bool(world.regional_return_stack(item_name).get("infinite", false))
	inv[item_name] = maxi(0, int(inv.get(item_name, 0)) - (0 if infinite else 1))
	if int(inv.get(item_name, 0)) == 0:
		inv.erase(item_name)
	world.hud.refresh_inventory(inv)
	world.call("_update_hud", "consumable_service._consume")
	world.call("_save_game", true)

func _use_instant_mp(item_name: String, spec: Dictionary) -> void:
	var cooldowns: Dictionary = world.get("item_use_cooldowns") as Dictionary
	var cooldown: float = float(cooldowns.get(item_name, 0.0))
	if cooldown > 0.0:
		_message("재사용 대기 %s" % str(world.call("_format_seconds_short", cooldown)))
		return
	var maximum: int = int(world.call("_effective_max_mp"))
	if int(world.get("mp")) >= maximum:
		_message("MP가 가득 찼습니다")
		return
	world.set("mp", mini(maximum, int(world.get("mp")) + maxi(1, int(spec.get("amount", 0)))))
	cooldowns[item_name] = maxf(0.0, float(spec.get("cooldown", 0.0)))
	_consume(item_name)
	_message("%s 사용 · MP 회복" % item_name)

func _player_busy_for_travel() -> bool:
	return bool(world.player.is_stunned() or world.player.is_feared())

## Why the player cannot make a random teleport now, "" when they can: one rule
## for the scrolls and the 텔레포트 skills. The place is not asked: ordinary
## teleports have no area limit (user decision 2026-12-03, #1184), and a landing
## stays on the open map (_random_destination, landing_allowed).
func teleport_refusal() -> String:
	if world.patch523_npc_spells.blocks("CannotTeleport") or world.player.is_stunned() or world.player.is_feared() or world.player.is_held():
		return "현재 상태에서는 순간이동할 수 없습니다"
	return ""

func _teleport_player(destination: Vector2) -> void:
	if is_instance_valid(world.world_interactions): world.world_interactions.clear_selection()
	world.player.clear_click_path()
	world.player.set_touch_vector(Vector2.ZERO)
	world.player.velocity = Vector2.ZERO
	EVENT_PICTURES.leave(world, world.player.global_position)
	world.player.global_position = destination
	EVENT_PICTURES.arrive(world)
	world.player.camera.reset_smoothing()
	if world.has_method("refresh_map_after_jump"): world.refresh_map_after_jump()
	world.set("selected_monster", null)
	world.set("auto_target", null)
	world.hud.clear_target()

func _safe_region_position() -> Vector2:
	var field: Variant = world.get("field_map")
	if field == null:
		return Vector2.INF
	var best: float = INF
	var result: Vector2 = Vector2.INF
	for value: Variant in field.data.get("regions", []):
		if not (value is Dictionary):
			continue
		var region: Dictionary = value as Dictionary
		if str(region.get("type", "")) != "safe":
			continue
		var center: Vector2 = COORD.array_vector(region.get("center", [0, 0]))
		if not field.walkable(center) or not field.point_clear(center):
			continue
		var distance: float = world.player.global_position.distance_squared_to(center)
		if distance < best:
			best = distance
			result = center
	return result

func _use_return(item_name: String) -> void:
	call("_use_return_impl",item_name,false)

func _use_return_impl(item_name: String, loading: bool) -> void:
	if world.has_method("current523_aden_source_active") and world.call("current523_aden_source_active"):
		if loading: await _use_source_aden_return_impl(item_name,true)
		else: _use_source_aden_return(item_name)
		return
	# Original 523 only (user rule 2026-12-08): a return scroll goes to a 523
	# village through the 523 Aden play mode above. There is no old-map
	# fallback (old aden_world village, region safe spots, spawn point or the
	# estimated host-map regional binding); the scroll is kept.
	_message("원본 523 지도에서만 귀환할 수 있습니다 · 주문서 보존")

func _use_source_aden_return(item_name: String) -> void:
	call("_use_source_aden_return_impl",item_name,false)

func _use_source_aden_return_impl(item_name: String, loading: bool) -> void:
	var stack: Dictionary=world.regional_return_stack(item_name)
	var count: int=int(world.inventory.get(item_name,0))
	if stack.is_empty() or count<1 or _player_busy_for_travel() or world._item_locked(item_name,"") or not world._patch523_item_allowed() or world.patch523_npc_spells.blocks("CannotTeleport"):
		_message("현재 귀환 주문서의 소지·잠금·이동 조건이 맞지 않아 보존합니다.");return
	# Save the new cursor for unlimited scrolls too, with their count unchanged.
	var inventory: Dictionary=world.inventory.duplicate(true)
	if not bool(stack.get("infinite",false)):
		inventory[item_name]=count-1
		if int(inventory[item_name])==0:inventory.erase(item_name)
	var changes: Dictionary={"inventory":inventory}
	var item_id: int = int(stack.item_class_id)
	var result: Dictionary
	if loading: result = await world.return_current523_source_to_aden_loading(changes,[],item_id)
	else: result = world.return_current523_source_to_aden(changes,[],item_id)
	if result.get("ok",false):
		world.inventory=inventory
		world.deferred_save.cancel();world.hud.refresh_inventory(world.inventory);world._update_hud("consumable_service._use_source_aden_return_impl")
	_message(str(result.get("reason","아덴 귀환 결과 확인 필요")))

## 에바 III 순간이동 조종 (symbol_travel): while finite, the one original
## scroll use growth.travel runs lands on this remembered point instead of a
## random one. Set and cleared around that single use.
var travel_destination: Vector2 = Vector2.INF

func _random_destination(candidate_rng: RandomNumberGenerator = null) -> Vector2:
	if travel_destination.is_finite(): return travel_destination
	var field: Variant = world.get("field_map")
	var start: Vector2 = world.player.global_position
	var rng: RandomNumberGenerator = candidate_rng if candidate_rng != null else world.rng
	if field is OriginalPlayableField:
		for _attempt: int in range(24):
			var landing: Vector2 = field.random_landing(rng,start)
			if landing == Vector2.INF or landing_allowed(landing): return landing
		return Vector2.INF
	if field != null:
		for attempt: int in range(1500):
			var x: int = rng.randi_range(0, field.width - 1)
			var y: int = rng.randi_range(0, field.height - 1)
			var cell: Vector2i = Vector2i(x, y)
			if field.reachable[y * field.width + x] == 0 or field.astar.is_point_solid(cell):
				continue
			var position: Vector2 = field.cell_to_world(cell)
			if position.distance_to(start) < 160.0 or not field.point_clear(position):
				continue
			return position
		return Vector2.INF
	if candidate_rng != null: return Vector2.INF
	var spawn: Vector2 = world.call("_spawn_position")
	var candidate: Vector2 = world.call("_random_walkable_position", spawn, 180.0, INF)
	if candidate != Vector2.INF and bool(world.call("_is_walkable_world", candidate)):
		return candidate
	return Vector2.INF

func _use_random_teleport(item_name: String) -> void:
	call("_use_random_teleport_impl",item_name,false)

func _use_random_teleport_impl(item_name: String, loading: bool) -> void:
	var refusal: String = teleport_refusal()
	if not refusal.is_empty():
		_message(refusal)
		return
	if world.growth.travel.enabled():
		world.growth.travel.open({"kind":"scroll","name":item_name})
		return
	var destination: Vector2 = _random_destination()
	if destination == Vector2.INF:
		_message("이동 가능한 위치가 없습니다")
		return
	if loading and not await world.prepare_map_point(destination): return
	_teleport_player(destination)
	_consume(item_name)
	_message("현재 맵 내 무작위 순간이동")

## A random landing on a 523 field never ends in a NoTeleportCome territory
## (LandAttribute 13; 46 rows, e.g. Aden territories).
func landing_allowed(destination: Vector2) -> bool:
	var controller: Variant = _area_controller()
	return controller == null or not "NoTeleportCome" in controller.area_declarations(destination)

func _area_controller() -> Variant:
	if not bool(world.get("current523_aden_play_active")): return null
	var controller: Variant = world.get("_current523_aden_play_controller")
	if controller == null or not controller.has_method("area_declarations") or not bool(controller.get("source_owned")): return null
	return controller

func _stat_value(stat_name: String) -> int:
	match stat_name:
		"STR": return int(world.get("str_stat"))
		"DEX": return int(world.get("dex_stat"))
		"CON": return int(world.get("con_stat"))
		"INT": return int(world.get("int_stat"))
		"WIS": return int(world.get("wis_stat"))
		"CHA": return int(world.get("cha_stat"))
	return STAT_CAP

func _increase_stat(stat_name: String) -> void:
	match stat_name:
		"STR": world.set("str_stat", int(world.get("str_stat")) + 1)
		"DEX": world.set("dex_stat", int(world.get("dex_stat")) + 1)
		"CON": world.set("con_stat", int(world.get("con_stat")) + 1)
		"INT": world.set("int_stat", int(world.get("int_stat")) + 1)
		"WIS": world.set("wis_stat", int(world.get("wis_stat")) + 1)
		"CHA": world.set("cha_stat", int(world.get("cha_stat")) + 1)

## The base-stat maximum of `stat_name`, for elixirs and stat points alike.
func stat_cap(stat_name: String) -> int:
	return STAT_CAP + int(world.bonus_stat_cap_extension) + ELIXIR_EXTENSION.stat_raise(elixir_extension, stat_name)

## A reset that returns every invested stat calls this on the consumable_state
## part of its own save: the per-stat counts go, the total and the extension stay.
static func clear_elixir_stats(staged_state: Dictionary) -> void:
	staged_state.erase("elixir_stats_used")

func elixir_limit() -> int:
	return ELIXIR_LIMIT + elixir_extension

## Why an elixir cannot raise `stat_name` now (UIErrorTextData 541 / 5641).
func elixir_refusal(stat_name: String) -> String:
	if elixirs_used >= elixir_limit(): return "엘릭서를 더 이상 사용할 수 없습니다 · 최대 %d개" % elixir_limit()
	if not RULES.STAT_KEYS.has(stat_name) or _stat_value(stat_name) >= stat_cap(stat_name) or int(elixir_stats_used.get(stat_name, 0)) >= ELIXIR_STAT_LIMIT: return "적용 가능한 스탯을 초과하였습니다"
	return ""

func open_owned_elixir(uid: String, owned: Dictionary) -> void:
	var choices: Array[String] = []
	for stat_name: String in RULES.STAT_KEYS:
		if elixir_refusal(stat_name).is_empty(): choices.append(stat_name)
	if choices.is_empty():
		_message(elixir_refusal(RULES.STAT_KEYS[0]) + " · 엘릭서 보존")
		return
	# The original spends an elixir on the 스 탯 page of its 엘릭서 window.
	var hud: Variant = world.get("hud")
	var controller: Variant = hud.get("original_main_ui_controller") if hud is Object else null
	if is_instance_valid(controller) and controller.has_method("feature_window_available") and controller.feature_window_available("stat_points"):
		hud.open_stat_distribution({"uid":uid, "receipt":owned.receipt.duplicate(true), "remaining":int(owned.remaining)})
		if controller.feature_window_is_open("stat_points"): return
	_select_option("엘릭서", choices, "elixir", false, apply_owned_elixir.bind(uid, owned.receipt.duplicate(true), int(owned.remaining)))

func apply_owned_elixir(stat_name: String, uid: String, receipt: Dictionary, expected_remaining: int) -> bool:
	var refusal: String = elixir_refusal(stat_name)
	if not refusal.is_empty():
		_message(refusal + " · 아이템 보존")
		return false
	if NATIVE_STACK.busy or world.hp <= 0 or world.death_recovery.blocked() or not world._patch523_item_allowed() or world._option_awakening_busy():
		_message("현재 엘릭서를 사용할 수 없습니다 · 아이템 보존")
		return false
	var owned: Dictionary = NATIVE_STACK.proof(world,uid)
	if owned.is_empty() or NATIVE_STACK.profile(owned.record).get("kind") != "elixir":
		_message("선택한 원본 엘릭서를 확인할 수 없습니다")
		return false
	var eligibility: String = preload("res://scripts/loot/patch523_item_use.gd").eligibility(world,owned.record)
	if not eligibility.is_empty():
		_message(eligibility)
		return false
	var paid: Dictionary = NATIVE_STACK.stage_debit(world,[{
		"physical_id":uid,"quantity":1,"expected_quantity":expected_remaining,
		"expected_remaining":expected_remaining-1,"source_native_stack_receipt":receipt}])
	if not paid.get("ok",false):
		_message(str(paid.get("reason","선택한 엘릭서 수량이 바뀌었습니다 · 아이템 보존")))
		return false
	var payload: Dictionary = paid.overrides
	payload.consumable_state["elixirs_used"] = elixirs_used + 1
	var stat_uses: Dictionary = elixir_stats_used.duplicate()
	stat_uses[stat_name] = int(stat_uses.get(stat_name, 0)) + 1
	payload.consumable_state["elixir_stats_used"] = stat_uses
	# The existing save schema serializes the selected base stat from World.
	# Install it temporarily so the physical debit, shared use counter and
	# stat adjustment are written in the same validated transaction.
	var stat_field: String = stat_name.to_lower() + "_stat"
	var before: int = _stat_value(stat_name)
	_increase_stat(stat_name)
	var saved: Error = NATIVE_STACK.sealed_save(world,payload)
	if saved != OK:
		world.set(stat_field,before)
		_message("엘릭서 저장 실패 · 스탯과 아이템 보존")
		return false
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	import_state(payload.consumable_state)
	NATIVE_STACK.clear_proof_cache()
	world.deferred_save.cancel()
	world.hud.refresh_inventory(world.inventory)
	world._update_hud("consumable_service.apply_owned_elixir")
	_message("엘릭서 사용 · %s 영구 +1 (%d/%d)" % [stat_name, elixirs_used, elixir_limit()])
	return true

## Why the elixir limit cannot be extended now, or "" (UITextData 49424, 49584).
func elixir_extension_refusal() -> String:
	if ELIXIR_EXTENSION.step(elixir_extension).is_empty(): return "확장 완료" if elixir_extension >= ELIXIR_EXTENSION.MAX_STEPS else "확장할 수 없습니다"
	if elixirs_used < ELIXIR_LIMIT: return "엘릭서 %d개 복용 이후부터 확장 가능합니다" % ELIXIR_LIMIT
	return ""

## The next step with what the bag holds for it: {step, price, held}.
func elixir_extension_quote() -> Dictionary:
	var step: Dictionary = ELIXIR_EXTENSION.step(elixir_extension)
	if step.is_empty(): return {}
	var material: int = ELIXIR_EXTENSION.material_id(step.currency)
	if material == 0: return {"step":step, "price":"아데나", "held":int(world.gold), "material":0}
	var owned: Dictionary = ELIXIR_EXTENSION.held(world, material)
	return {"step":step, "price":"퓨어 엘릭서", "held":int(owned.total), "material":material}

## One attempt at the step the player confirmed. The cost, and on a success
## the step, are written in one save; a refused save changes nothing.
func extend_elixir_limit(confirmed_extension: int) -> Dictionary:
	var refusal: String = elixir_extension_refusal()
	if refusal.is_empty() and confirmed_extension != elixir_extension: refusal = "확장 단계가 바뀌었습니다. 다시 확인해 주세요"
	if refusal.is_empty() and (NATIVE_STACK.busy or NATIVE_STACK.save_paused() or world.hp <= 0 or world.death_recovery.blocked() or world._option_awakening_busy() or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty()): refusal = "지금은 확장할 수 없습니다"
	if not refusal.is_empty(): return _extension_refused(refusal)
	var quote: Dictionary = elixir_extension_quote()
	var cost: int = int(quote.step.cost)
	if int(quote.held) < cost: return _extension_refused("재화가 부족합니다 · %s %s/%s" % [quote.price, _amount(quote.held), _amount(cost)])
	var payload: Dictionary = {}
	if int(quote.material) == 0:
		payload = {"gold":int(world.gold) - cost, "consumable_state":export_state()}
	else:
		var paid: Dictionary = ELIXIR_EXTENSION.pay(world, int(quote.material), cost)
		if not paid.get("ok", false): return _extension_refused(str(paid.get("reason", "재화 수량을 확인할 수 없습니다")))
		payload = paid.overrides
	var roll_state: int = world.rng.state
	var won: bool = world.rng.randi_range(0, ELIXIR_EXTENSION.CHANCE_SCALE - 1) < int(quote.step.chance)
	var before: int = elixir_extension
	if won: payload.consumable_state["elixir_extension"] = int(quote.step.after)
	if NATIVE_STACK.sealed_save(world, payload) != OK:
		world.rng.state = roll_state
		return _extension_refused(NATIVE_STACK.refused_save(world, "저장 결과를 확인할 수 없습니다. 저장을 다시 불러와 주세요"))
	if payload.has("quest_state") and not world.quest_service.import_state(payload.quest_state):
		world.patch523_owner_state_problem = "저장 결과를 확인할 수 없습니다. 저장을 다시 불러와 주세요"
		return _extension_refused(world.patch523_owner_state_problem)
	if payload.has("gold"): world.gold = int(payload.gold)
	if payload.has("inventory"):
		world.inventory = payload.inventory
		world.item_instances = payload.item_instances
		NATIVE_STACK.clear_proof_cache()
	import_state(payload.consumable_state)
	world.deferred_save.cancel()
	if payload.has("inventory"): world.hud.refresh_inventory(world.inventory)
	world._update_hud("consumable_service.extend_elixir_limit")
	var text: String = "엘릭서 추가 복용 가능 수량 %d → %d (+%d)" % [before, elixir_extension, elixir_extension - before] if won else "확장에 실패했습니다 · %s %s 소모" % [quote.price, _amount(cost)]
	_message(text)
	return {"ok":true, "won":won, "cost":cost, "message":text}

func _extension_refused(reason: String) -> Dictionary:
	_message(reason)
	return {"ok":false, "message":reason}

static func _amount(value: int) -> String:
	return preload("res://scripts/ui/korean_amount.gd").full(value)

func _use_bless_scroll(scroll_name: String, selected_uid: String = "") -> void:
	var listed: Dictionary = bless_scroll_targets(scroll_name, selected_uid)
	if listed.has("error"):
		_message(str(listed.error))
		return
	if (listed.views as Array).is_empty():
		_message("축복 부여가 가능한 미축복 장비가 없습니다")
		return
	world.hud.call("open_blessing_targets", scroll_name, listed.views)

## The unblessed equipment a held 축복 부여 scroll can target: {views}
## ({error} when the scroll is not held). The original enchant window reads
## it again after each 축복 부여 so it stays open on the remaining targets.
func bless_scroll_targets(scroll_name: String, selected_uid: String = "") -> Dictionary:
	world.call("_sync_item_instances")
	var owned: Dictionary = NATIVE_STACK.bless_scroll_owned(world,scroll_name,selected_uid)
	if owned.has("error"):
		return {"error": str(owned.error)}
	var scroll_reference: String = scroll_name
	if owned.has("uid"):scroll_reference += "@@@" + str(owned.uid)
	var instances: Dictionary = world.get("item_instances") as Dictionary
	var inv: Dictionary = world.get("inventory") as Dictionary
	var views: Array = []
	var guaranteed: bool = bool(owned.get("spec", {}).get("guaranteed", false))
	for id: String in instances:
		var physical: Dictionary = instances[id]
		var item_name: String = str(physical.get("name",""))
		if int(inv.get(item_name,0))<=0 or world._item_locked(item_name,id):continue
		var record: Dictionary = physical.get("record",{})
		if record.is_empty():record=world._find_catalog_item_record(item_name)
		record=world.PATCH523_ENHANCE.prepare(world.patch523_equipment,record,1)
		var kind: String = world._enhancement_kind_for_record(record)
		if kind not in ["weapon","armor","accessory"]:continue
		var grade: String = str(record.get("grade",""))
		if BLESSING.bonus_for(grade,kind,record).is_empty() or BLESSING.is_blessed(physical,record):continue
		var chance: float=BLESSING.success_chance(grade,record,guaranteed)
		if chance<=0.0:continue
		views.append({"name":item_name, "target_id":item_name+"@@@"+id, "instance_id":id, "scroll_reference":scroll_reference,
			"level":int(physical.get("level",0)), "success_chance":chance, "success_basis":BLESSING.success_basis(grade,record,guaranteed),
			"bonus_text":BLESSING.effect_text(grade,kind,record), "equipped":world._is_instance_equipped(id)})
	views.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:return str(a.target_id)<str(b.target_id))
	return {"views": views}

# The physical instance ID is mandatory: two copies of the same weapon can
# have different blessings, enchants, pinned catalog variants and equip state.
func apply_bless_scroll(scroll_reference: String, target_reference: String, forced_roll: float = -1.0) -> bool:
	if scroll_reference.is_empty() or target_reference.is_empty():return false
	if world.has_method("_patch523_item_allowed") and not bool(world.call("_patch523_item_allowed")): return false
	# An original 523 bless scroll is a physical stack debited through its
	# grant receipt; other scrolls keep the existing rule and name count.
	var scroll: Dictionary = world._parse_enhancement_target(scroll_reference)
	var scroll_name: String = scroll.name
	var native: Dictionary = NATIVE_STACK.bless_scroll_owned(world, scroll_name, str(scroll.get("id","")))
	if native.has("error"):
		_message(str(native.error) + " · 주문서 보존")
		return false
	if native.is_empty() and str(RULES.definition(scroll_name).get("kind", "")) != "equipment_bless":
		return false
	var guaranteed: bool = bool(native.get("spec", {}).get("guaranteed", false))
	var selected: Dictionary = world.call("_parse_enhancement_target", target_reference)
	var item_name: String = str(selected.get("name", ""))
	var item_id: String = str(selected.get("id", ""))
	if item_id.is_empty():
		_message("축복을 부여할 장비를 선택하세요")
		return false
	world.call("_sync_item_instances")
	var instances: Dictionary = world.get("item_instances") as Dictionary
	var inv: Dictionary = world.get("inventory") as Dictionary
	if int(inv.get(scroll_name, 0)) <= 0 or int(inv.get(item_name, 0)) <= 0:
		_message("축복 부여 주문서 또는 대상 장비가 부족합니다")
		return false
	if not instances.has(item_id):
		_message("장비 개체를 찾지 못했습니다")
		return false
	var physical: Dictionary = instances[item_id] as Dictionary
	if str(physical.get("name", "")) != item_name:
		return false
	var record: Dictionary = world.call("_find_catalog_item_record", item_name)
	if physical.get("record", {}) is Dictionary and not (physical.get("record", {}) as Dictionary).is_empty():
		record = physical["record"] as Dictionary
	record=world.PATCH523_ENHANCE.prepare(world.patch523_equipment,record,1)
	var kind: String = str(world.call("_enhancement_kind_for_record", record))
	var grade: String = str(record.get("grade", ""))
	var effect: Dictionary = BLESSING.bonus_for(grade, kind, record)
	if effect.is_empty():
		_message("이 장비에는 확인된 축복 옵션이 없습니다")
		return false
	if BLESSING.success_chance(grade, record, guaranteed)<=0.0:
		_message("이 장비에는 확인된 축복 성공률이 없습니다")
		return false
	if BLESSING.is_blessed(physical, record):
		_message("이미 축복받은 장비입니다")
		return false
	if bool(world.call("_item_locked",item_name,item_id)):
		_message("축복하려면 장비 잠금을 해제하세요")
		return false
	var rng: RandomNumberGenerator = world.get("rng") as RandomNumberGenerator
	var before: Dictionary={"inventory":inv.duplicate(true),"instances":instances.duplicate(true),"rng":rng.state,
		"equipped":world.equipped_items.duplicate(true),"hp":world.hp,"mp":world.mp}
	var roll: float = forced_roll if forced_roll >= 0.0 else rng.randf_range(0.0, 100.0)
	var success: bool = BLESSING.roll_succeeds(grade, roll, record, guaranteed)
	if success:
		# Preparation may return the catalog row or a record shared by two copies.
		# Blessing changes only the selected instance's top-level state.
		physical=physical.duplicate()
		record=record.duplicate()
		physical["bless_state"] = "blessed"
		physical["blessed"] = true
		physical["source_bless_code"]=2
		record["bless_state"]="blessed"
		record["blessed"]=true
		if record.get("source_m_native_item",false): record["source_bless_raw"]=2
		physical["record"]=world.PATCH523_ENHANCE.prepare(world.patch523_equipment,record,2)
		instances[item_id] = physical
	var state_before: Dictionary = export_state()
	if native.is_empty():
		inv[scroll_name]=int(inv[scroll_name])-1
		if int(inv[scroll_name])<=0: inv.erase(scroll_name)
	else:
		# Staged from the live state, which already holds the blessed target.
		var paid: Dictionary = NATIVE_STACK.stage_debit(world, [native.request])
		if not paid.get("ok", false):
			instances.clear();instances.merge(before.instances)
			rng.state=int(before.rng)
			_message(str(paid.get("reason", paid.get("error", "원본 축복 주문서 차감 확인 필요"))) + " · 주문서·장비 보존")
			return false
		world.inventory = paid.overrides.inventory
		world.item_instances = paid.overrides.item_instances
		import_state(paid.overrides.consumable_state)
	# A bag item's blessing moves no stat of the player.
	var worn: bool = bool(world.call("_is_instance_equipped",item_id))
	if worn: world.call("_invalidate_equipment_static")
	world.hp=mini(world.hp,int(world.call("_effective_max_hp")))
	world.mp=mini(world.mp,int(world.call("_effective_max_mp")))
	if int(world.call("_save_game",true))!=OK:
		inv.clear();inv.merge(before.inventory)
		instances.clear();instances.merge(before.instances)
		if not native.is_empty():
			world.inventory=inv;world.item_instances=instances;import_state(state_before)
		world.equipped_items=before.equipped
		rng.state=int(before.rng)
		world.hp=int(before.hp);world.mp=int(before.mp)
		world.call("_invalidate_equipment_static")
		world.call("_update_hud", "consumable_service.apply_bless_scroll")
		_message("축복 저장 실패 · 주문서·장비·난수 상태를 보존했습니다")
		return false
	var gained: String = BLESSING.effect_text(grade, kind, record)
	if not world.hud.has_method("show_blessing_result") or not world.hud.show_blessing_result(success, gained):
		_message("축복 부여 %s · %s · %s" % [
			"성공!" if success else "실패(장비 유지)",
			item_name, gained if success else "주문서만 소모"
		])
	var line: String = "축복 부여 %s · %s" % ["성공" if success else "실패", item_name]
	if success and not gained.is_empty(): line += " · " + gained
	if world.hud.has_method("after_enhancement_reveal"): world.hud.after_enhancement_reveal(world.hud.append_log.bind(line))
	else: world.hud.append_log(line)
	world.hud.refresh_inventory(world.inventory)
	if worn: world.call("_update_hud", "consumable_service.apply_bless_scroll")
	else: world.call("publish_bag_change_hud", "consumable_service.apply_bless_scroll")
	return success

func _use_elemental_scroll(item_name: String, spec: Dictionary) -> void:
	var candidates: Array[String] = []
	world.call("_sync_item_instances")
	var instances: Dictionary = world.get("item_instances") as Dictionary
	for id_key: Variant in instances.keys():
		var id: String = str(id_key)
		var entry: Dictionary = instances[id] as Dictionary
		var weapon_name: String = str(entry.get("name", ""))
		if int((world.get("inventory") as Dictionary).get(weapon_name, 0)) <= 0:
			continue
		var record: Dictionary = world.call("_find_catalog_item_record", weapon_name)
		if str(world.call("_enhancement_kind_for_record", record)) == "weapon":
			candidates.append(weapon_name + "@@@" + id)
	candidates.sort()
	if candidates.is_empty():
		_message("속성을 강화할 무기를 보유하고 있지 않습니다")
		return
	_select_option(item_name, candidates, "element", str(spec.get("element", "")) == "")

func _select_option(item_name: String, candidates: Array[String], purpose: String, choose_element: bool, apply_choice: Callable = Callable()) -> void:
	if candidates.is_empty():
		return
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	dialog.title = "%s 선택" % item_name
	dialog.ok_button_text = "확인"
	dialog.cancel_button_text = "취소"
	var guide: String = "대상을 고른 다음 확인하세요. 확인 전에는 아이템이 소모되지 않습니다."
	var column: VBoxContainer = preload("res://scripts/ui/dialog_korean_texts.gd").content(dialog, guide)
	var selector: OptionButton = OptionButton.new()
	selector.custom_minimum_size = Vector2(330, 42)
	for candidate: String in candidates:
		var display_name: String = candidate
		if candidate.contains("@@@"):
			var parts: PackedStringArray = candidate.split("@@@", false, 1)
			var instance_id: String = parts[1]
			var instances: Dictionary = world.get("item_instances") as Dictionary
			var entry: Dictionary = instances.get(instance_id, {}) as Dictionary
			var grade_text: String = "+%d" % int(entry.get("level", 0))
			if purpose == "blessing":
				var record: Dictionary = world.call("_find_catalog_item_record", parts[0])
				if entry.get("record", {}) is Dictionary and not (entry.get("record", {}) as Dictionary).is_empty():
					record = entry["record"] as Dictionary
				var grade: String = str(record.get("grade", "일반"))
				record=world.PATCH523_ENHANCE.prepare(world.patch523_equipment,record,1)
				var kind: String = str(world.call("_enhancement_kind_for_record", record))
				var guaranteed: bool = bool(NATIVE_STACK.bless_scroll_owned(world, item_name).get("spec", {}).get("guaranteed", false))
				display_name = "%s %s [ID %s] · %s · 축복 %0.1f%% (%s)" % [
					grade_text, parts[0], instance_id,
					BLESSING.effect_text(grade, kind, record), BLESSING.success_chance(grade, record, guaranteed), BLESSING.success_basis(grade, record, guaranteed)
				]
			var element_level: int = int(entry.get("element_level", 0))
			var element_name: String = str(RULES.ELEMENT_NAMES.get(str(entry.get("element", "")), ""))
			if purpose != "blessing":
				display_name = "%s %s [%s] %s" % [grade_text, parts[0], instance_id, ("%s %d단계" % [element_name, element_level]) if element_level > 0 else ""]
		selector.add_item(display_name)
	column.add_child(selector)
	var element_selector: OptionButton = null
	if choose_element:
		element_selector = OptionButton.new()
		element_selector.custom_minimum_size = Vector2(330, 42)
		for element_code: String in ["fire", "water", "earth", "wind"]:
			element_selector.add_item(str(RULES.ELEMENT_NAMES[element_code]))
		column.add_child(element_selector)
	world.add_child(dialog)
	dialog.confirmed.connect(func() -> void:
		if selector.selected >= 0 and selector.selected < candidates.size():
			var candidate: String = candidates[selector.selected]
			if apply_choice.is_valid():
				apply_choice.call(candidate)
			elif purpose == "blessing":
				apply_bless_scroll(item_name, candidate)
			elif purpose == "element":
				var spec: Dictionary = RULES.definition(item_name)
				var element_code: String = str(spec.get("element", ""))
				if choose_element and element_selector != null:
					element_code = ["fire", "water", "earth", "wind"][element_selector.selected]
				apply_element_scroll(item_name, candidate, element_code)
		dialog.queue_free()
	)
	dialog.canceled.connect(func() -> void: dialog.queue_free())
	dialog.popup_centered(Vector2i(440, 270 if choose_element else 215))

func element_stage_cap(weapon_name: String, instance_id: String = "") -> int:
	# Common weapons permit 3; +10/+11 reach 4/5. Legacy special weapons
	# (마족/집행) may reach 5 even without +11, based on community references.
	var levels: Dictionary = world.get("enhancement_levels") as Dictionary
	var enchant: int = maxi(0, int(levels.get(weapon_name, 0)))
	var instances: Dictionary = world.get("item_instances") as Dictionary
	if instance_id != "" and instances.has(instance_id):
		enchant = maxi(0, int((instances[instance_id] as Dictionary).get("level", 0)))
	if weapon_name.contains("마족") or weapon_name.contains("집행"):
		return 5
	if enchant >= 11:
		return 5
	if enchant >= 10:
		return 4
	return 3

func apply_element_scroll(scroll_name: String, weapon_reference: String, element_name: String) -> void:
	var selection: Dictionary = world.call("_parse_enhancement_target", weapon_reference)
	var weapon_name: String = str(selection.get("name", weapon_reference))
	var instance_id: String = str(selection.get("id", ""))
	world.call("_sync_item_instances")
	if instance_id == "":
		instance_id = str(world.call("_chosen_instance", weapon_name))
	var instances: Dictionary = world.get("item_instances") as Dictionary
	var inv: Dictionary = world.get("inventory") as Dictionary
	if int(inv.get(scroll_name, 0)) <= 0 or int(inv.get(weapon_name, 0)) <= 0:
		return
	if not instances.has(instance_id) or str((instances[instance_id] as Dictionary).get("name", "")) != weapon_name:
		_message("해당 무기 개체를 찾을 수 없습니다")
		return
	var spec: Dictionary = RULES.definition(scroll_name)
	if str(spec.get("kind", "")) != "element" or not RULES.ELEMENT_NAMES.has(element_name):
		return
	if str(spec.get("element", "")) != "" and str(spec["element"]) != element_name:
		return
	var weapon: Dictionary = world.call("_find_catalog_item_record", weapon_name)
	if str(world.call("_enhancement_kind_for_record", weapon)) != "weapon":
		return
	var entry: Dictionary = instances[instance_id] as Dictionary
	var previous_type: String = str(entry.get("element", ""))
	var previous_level: int = int(entry.get("element_level", 0))
	if previous_type != "" and previous_type != element_name:
		_message("다른 속성을 강화한 무기입니다. 속성 변경은 별도 기능입니다")
		return
	var cap: int = element_stage_cap(weapon_name, instance_id)
	if previous_level >= cap:
		_message("%s [%s] 속성 강화 한도 %d단계입니다" % [weapon_name, instance_id, cap])
		return
	var chance: float = RULES.element_success_chance(previous_level)
	var rng: RandomNumberGenerator = world.get("rng") as RandomNumberGenerator
	var success: bool = rng.randf_range(0.0, 100.0) < chance
	if success:
		entry["element"] = element_name
		entry["element_level"] = previous_level + 1
		instances[instance_id] = entry
	_consume(scroll_name)
	_message("%s [%s] · %s %s · 현재 %d단계 (확률 %.1f%%)" % [
		weapon_name, instance_id, str(RULES.ELEMENT_NAMES[element_name]),
		"성공" if success else "실패/무기 유지",
		previous_level + (1 if success else 0), chance
	])

func try_use_regional_return(item_name: String) -> bool:
	return call("_try_use_regional_return_impl",item_name,false)

func try_use_regional_return_loading(item_name: String) -> bool:
	return await _try_use_regional_return_impl(item_name,true)

func _try_use_regional_return_impl(item_name: String, loading: bool) -> bool:
	var record: Dictionary = world._find_catalog_item_record(item_name)
	if not REGIONAL_RETURN.claims_identity(item_name, record): return false
	var stack: Dictionary = REGIONAL_RETURN.stack_identity(item_name, record)
	if stack.is_empty():
		_message("귀환 주문서의 원본 ID·이름·Normal 스택 확인 실패 · 아이템 보존")
		return true
	var territory_refusal: String = ITEM_EFFECTS.return_refusal(world, stack.get("contract", {}))
	if not territory_refusal.is_empty():
		_message(territory_refusal)
		return true
	if stack.origin == "patch523_native_normal" and int(stack.item_class_id) == 239:
		var outcome: Dictionary
		if loading: outcome = await _commit_return239_impl(item_name,{},true)
		else: outcome = use_owned_native_return(item_name)
		_message(str(outcome.get("message",outcome.get("reason","귀환 결과 확인 필요"))))
		return true
	if int(world.inventory.get(item_name, 0)) <= 0:
		_message("아이템이 없습니다: "+item_name)
		return true
	if loading: await _use_return_impl(item_name,true)
	else: _use_return(item_name)
	return true

## Result contract for external reward producers. Issuance/receipt is their transaction.
## Cross-map native travel needs its owner's atomic destination contract; preserve stock.

# Original UI supplies its own source nodes and exact source entity choice.
# Backend proposals are read-only; no replacement window is constructed here.
func quote_owned_original_selection(original_item: Dictionary,ownership: Dictionary) -> Dictionary:
	return preload("res://scripts/loot/current523_native_stack.gd").quote_original_selection(world,original_item,ownership)

## Shows the read-only selection proposal of an owned original selection box
## (SelectReward or a LuckyBag of Selectable rows). Opening or cancelling never
## debits; the confirmation goes through claim_owned_original_selection, which
## re-proves the physical stack and the chosen original row.
func open_owned_original_selection(item_name: String,pending: Dictionary) -> bool:
	if not is_instance_valid(world) or not is_instance_valid(world.hud) or not pending.get("choices") is Array or (pending.choices as Array).is_empty():return false
	var existing: Variant=world.hud.get_meta("patch523_reward_choice") if world.hud.has_meta("patch523_reward_choice") else null
	if is_instance_valid(existing):
		_message("열려 있는 원본 선택 보상을 먼저 확인하세요")
		return true
	var dialog: Control=preload("res://scripts/ui/patch523_reward_choice.gd").new()
	dialog.configure_owned(world,item_name,pending)
	world.hud.set_meta("patch523_reward_choice",dialog)
	world.hud.add_child(dialog)
	return true

func claim_owned_original_selection(original_item: Dictionary,ownership: Dictionary,selection: Variant,prior: Array=[]) -> Dictionary:
	var uses: Script=preload("res://scripts/loot/original_item_uses523.gd")
	var result: Dictionary=uses.claim_box(world,ownership,selection) if int(original_item.get("ID",0))==uses.AMULET_BOX else preload("res://scripts/loot/box_open_quantity.gd").claim(world,original_item,ownership,selection,prior)
	if result.get("ok",false) and result.get("saved",false) and result.get("consumed")==prior.size()+1:
		world.quest_auto.refresh_context(world);world.hud.refresh_inventory(world.inventory)
		if (result.get("cards",[]) as Array).is_empty():world.publish_bag_change_hud("consumable_service.claim_owned_original_selection")
		else:world._update_hud("consumable_service.claim_owned_original_selection")
	return result
