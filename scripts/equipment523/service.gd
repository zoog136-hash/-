extends RefCounted
const OPTION_PREFS = preload("res://scripts/ui/original_ui/source_option_prefs.gd")
const NATIVE_FIELDS = preload("res://scripts/loot/current523_native_fields.gd")
const NATIVE_SMELT = preload("res://scripts/equipment523/native_smelt_input.gd")
const NATIVE_SMITH = preload("res://scripts/equipment523/native_elemental_smith.gd")
const SMELT_RULES = preload("res://scripts/equipment523/native_smelt_rules.gd")
const RETIRED = preload("res://scripts/loot/retired_enhancement_items523.gd")
const NATIVE_STACK = preload("res://scripts/loot/current523_native_stack.gd")
## World bridge. Quotes are read-only; transactions persist staged copies first.
const Common = preload("res://scripts/equipment523/rule_rows.gd")
const SmithSmelt = preload("res://scripts/equipment523/smith_smelt.gd")
const Alchemy = preload("res://scripts/equipment523/alchemy.gd")
const SetInvoke = preload("res://scripts/equipment523/set_invoke.gd")
const PackStore = preload("res://scripts/equipment523/pack_store.gd")
const SetEffects = preload("res://scripts/equipment523/set_effects.gd")
const NativeCatalog = preload("res://scripts/equipment523/native_catalog.gd")
const PendingMigration = preload("res://scripts/equipment523/alchemy_pending_migration.gd")
const POLICY_PATH: String = "res://data/equipment523/policy.json"
const QUEST_CONSUMPTION_PATH: String = "res://scripts/quests/quest_reward_consumption.gd"
var store = PackStore.new()
var compact_smelt_rules:Dictionary={}
var compact_smelt_prepare_usec:int=0
var compact_smelt_schedule_usec:int=0
var _compact_smelt_job:Thread
var policy: Dictionary = {}
var pending: Dictionary = {}
var save_blocked: bool = false
var problem: String = ""
var _busy: bool = false
var next_expiry_unix: int = 0
var set_effects = SetEffects.new()
var _saved_set_state: Dictionary = {}
var set_visual_results: Array[Dictionary] = []
var _pending_alchemy_adoption: bool = false
var alchemy_adoption_status: Dictionary = {}

func _host_property(object: Object, name: String) -> Variant:
	if not is_instance_valid(object): return null
	# Null for an undeclared property, as the former property-list scan.
	return object.get(name)

func _render_source_visual(world: Node, spell: Dictionary, field: String, point: Variant) -> Dictionary:
	var player: Variant = _host_property(world,"player")
	var renderer: Variant = _host_property(world,"patch523_npc_spells")
	var played: bool = false
	var renderer_status: Dictionary = {}
	if player is Node2D and is_instance_valid(player) and renderer is Object and is_instance_valid(renderer) and renderer.has_method("emit_effect") and point is Vector2:
		# The exact 523 spell packet goes to its existing source renderer. Never
		# look up a same-numbered 508 spell or invent an action for another field.
		var result: Variant = renderer.call("emit_effect",player,spell,field,point)
		played = result is bool and result
		var statuses: Variant = _host_property(renderer,"effect_status")
		var key: String = "%d:%s" % [int(spell.get("ID",0)),field]
		if statuses is Dictionary and statuses.get(key) is Dictionary: renderer_status = statuses[key].duplicate(true)
	var report: Dictionary = {"field":field,"sprite_id":int(spell.get(field,0)),"action":spell.get("EffectSpriteActionNo") if field == "EffectSpriteID" else null,"state":"played_by_existing_source_renderer" if played else "unavailable_exact_source_binding_or_renderer"}
	if not renderer_status.is_empty(): report["renderer_status"] = renderer_status
	return report

func _record_set_visual(report: Dictionary) -> void:
	set_visual_results.append(report.duplicate(true))
	if set_visual_results.size() > 32: set_visual_results.pop_front()

func emit_spell_visuals(world: Node, spell: Dictionary, target: Node) -> Array[Dictionary]:
	var reports: Array[Dictionary] = []
	if not OPTION_PREFS.invoke_effects(): return reports
	var player: Variant = _host_property(world,"player")
	for field: String in ["CasterEffectSpriteID","EffectSpriteID","EffectExplosionSpriteID","SuccessEffectSpriteID"]:
		if int(spell.get(field,0)) <= 0: continue
		var owner: Variant = player if field == "CasterEffectSpriteID" else target
		var point: Variant = owner.global_position if owner is Node2D and is_instance_valid(owner) else null
		var report: Dictionary = _render_source_visual(world,spell,field,point)
		report.merge({"kind":"spell","spell_id":int(spell.get("ID",0))})
		_record_set_visual(report)
		reports.append(report)
	return reports

func _emit_set_visuals(world: Node) -> void:
	for event: Dictionary in set_effects.drain_visual_events():
		if not OPTION_PREFS.invoke_effects(): continue
		var player: Variant = _host_property(world,"player")
		var point: Variant = player.global_position if player is Node2D and is_instance_valid(player) else null
		var report: Dictionary = _render_source_visual(world,event.spell,str(event.field),point)
		report.merge({"kind":event.kind,"buff_id":int(event.buff_id)})
		_record_set_visual(report)

func _quest_consumer(world: Node) -> Variant:
	# Optional owner module: older checkouts keep the receipt refusal. This
	# feature never supplies its own quest ledger or treats a receipt as use.
	var owner: Variant = _host_property(world,"quest_service")
	if owner == null or not owner.has_method("validate_saved_state") or not owner.has_method("import_state"): return null
	if not preload("res://scripts/resources/retired_assets.gd").usable(QUEST_CONSUMPTION_PATH): return null
	var consumer: Variant = load(QUEST_CONSUMPTION_PATH)
	if consumer == null: return null
	for method: String in ["available","stage","current","matches_payload"]:
		if not consumer.has_method(method): return null
	return consumer if consumer.available(world) else null

func _quest_stage(world: Node, materials: Array, spent: Dictionary) -> Dictionary:
	var requests: Array = []
	for info: Dictionary in materials:
		if not bool(info.get("quest_reward_receipt",false)): continue
		var id: String = str(info.instance_id)
		var amount: int = int(spent.get(id,0))
		if amount <= 0: continue
		var physical: Dictionary = world.item_instances.get(id,{})
		if not physical.get("quest_reward_receipt") is Dictionary: return Common.fail("원본 사용 영수증을 확인할 수 없습니다.")
		requests.append({"physical_id":id,"quantity":amount,"expected_quantity":int(info.quantity),"expected_remaining":int(info.quantity)-amount,"quest_reward_receipt":physical.quest_reward_receipt.duplicate(true)})
	if requests.is_empty(): return {"ok":true,"requests":[]}
	var consumer: Variant = _quest_consumer(world)
	if consumer == null: return Common.fail("원본 퀘스트 보상은 사용 영수증 연결 전 재료로 소비할 수 없습니다. 지급 기록과 잔여 수량을 보존합니다.")
	# Only the active, byte-verified processing definitions authorize this
	# consumer's effects. The shared ABI only authorizes an exact ledger debit.
	if store.sha256.length() != 64 or not store.sha256.is_valid_hex_number(false) or store.pack.get("source_sha256") != Common.SOURCE_SHA: return Common.fail("가공 소비 자료 SHA를 확인할 수 없습니다.")
	var step: Dictionary = consumer.stage(world,requests,store.sha256)
	if not bool(step.get("ok",false)): return Common.fail(str(step.get("reason","원본 사용 영수증을 확인할 수 없습니다.")))
	return step

func startup(_world: Node) -> Dictionary:
	pending.clear()
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POLICY_PATH)) if FileAccess.file_exists(POLICY_PATH) else {}
	policy = parsed if parsed is Dictionary else {}
	var full:Dictionary=store.startup()
	compact_smelt_rules={}
	compact_smelt_prepare_usec=0
	compact_smelt_schedule_usec=0
	if not full.get("ok",false) and not FileAccess.file_exists(PackStore.POINTER):
		for arg:String in OS.get_cmdline_user_args():
			if arg.begins_with("--equipment523-rules="):return full
		var path:String=OS.get_environment(SMELT_RULES.ENV)
		if not path.is_empty():
			var start:int=Time.get_ticks_usec()
			_compact_smelt_job=Thread.new()
			if _compact_smelt_job.start(SMELT_RULES.prepare.bind(path),Thread.PRIORITY_LOW)!=OK:_compact_smelt_job=null
			compact_smelt_schedule_usec=Time.get_ticks_usec()-start
	return full

func _finish_compact_smelt()->bool:
	if _compact_smelt_job==null or _compact_smelt_job.is_alive():return false
	var result:Variant=_compact_smelt_job.wait_to_finish()
	_compact_smelt_job=null
	if not result is Dictionary:return false
	compact_smelt_rules=result.rules
	compact_smelt_prepare_usec=result.usec
	return not compact_smelt_rules.is_empty()

func _notification(what:int)->void:
	if what==NOTIFICATION_PREDELETE and _compact_smelt_job!=null:
		_compact_smelt_job.wait_to_finish()

func _smelt_pack()->Dictionary:
	return store.pack if not store.pack.is_empty() else compact_smelt_rules

func after_load(world: Node, saved: Variant = {}) -> void:
	# The caller invokes this only after a successful save reload.
	pending.clear()
	save_blocked = false
	problem = ""
	next_expiry_unix = 0
	_pending_alchemy_adoption = true
	alchemy_adoption_status.clear()
	set_effects.clear(world)
	_emit_set_visuals(world)
	_saved_set_state = saved.duplicate(true) if saved is Dictionary else {}
	if not check_load(saved).is_empty():
		save_blocked = true
		problem = check_load(saved)
		return
	_hydrate_set_state()
	if world.has_method("_invalidate_equipment_static"): world.call("_invalidate_equipment_static")

func tick(world: Node, delta: float) -> void:
	if _compact_smelt_job!=null and not _compact_smelt_job.is_alive():
		# The rules arrived: a change only for gear that was smelted.
		var before: Array[Dictionary]=records(world)
		if _finish_compact_smelt() and records(world)!=before and world.has_method("_invalidate_equipment_static"):world.call("_invalidate_equipment_static")
	if next_expiry_unix > 0 and _now() >= next_expiry_unix:
		next_expiry_unix = 0
		if world.has_method("_invalidate_equipment_static"): world.call("_invalidate_equipment_static")
	if store.pack.is_empty() or save_blocked: return
	# after_load runs before Main restores its map/position. Reconcile only at
	# the next normal tick, using the same atomic writer as explicit processing.
	if _pending_alchemy_adoption and not _busy and pending.is_empty(): adopt_pending_alchemy(world)
	if save_blocked: return
	if _hydrate_set_state():
		set_effects.advance(delta)
	_sync_sets(world)

func install(world: Node, path: String, sha: String) -> Dictionary:
	if _busy or save_blocked: return Common.fail("저장 상태 확인 후 규칙 팩을 변경하세요.")
	var saved: Dictionary = export_state(world)
	var previous_sha: String = store.sha256
	var previous_effects_sha: String = store.effects_sha256
	var result: Dictionary = store.install(path,sha)
	if result.get("ok",false):
		_pending_alchemy_adoption = true
		pending.clear()
		# Reinstalling identical verified definitions is not a death or a reload.
		# Keep live counters and actor-scoped effects through the install boundary.
		if store.sha256 != previous_sha or store.effects_sha256 != previous_effects_sha:
			_saved_set_state = saved
			set_effects.clear(world)
			_emit_set_visuals(world)
		_sync_sets(world)
		if world.has_method("_invalidate_equipment_static"): world.call("_invalidate_equipment_static")
	return result

func adopt_pending_alchemy(world: Node) -> Dictionary:
	if _busy or save_blocked or not pending.is_empty(): return Common.fail("현재 가공 또는 저장 상태를 먼저 확인하세요.")
	var blocker: String = _host_blocker(world)
	if not blocker.is_empty(): return Common.fail(blocker)
	_pending_alchemy_adoption = false
	var candidate: Dictionary = PendingMigration.stage(world,store.pack,store.sha256)
	alchemy_adoption_status = candidate.duplicate(true)
	# Keep a bounded diagnostic, not a second inventory/ledger in the runtime.
	alchemy_adoption_status.erase("before")
	alchemy_adoption_status.erase("overrides")
	if not bool(candidate.get("ok",false)) or not bool(candidate.get("changed",false)): return alchemy_adoption_status.duplicate(true)
	if not PendingMigration.current(world,candidate):
		alchemy_adoption_status["ok"] = false
		alchemy_adoption_status["error"] = "원본 연금 결과나 소유 참조가 변경되었습니다. 원형을 보존합니다."
		return alchemy_adoption_status.duplicate(true)
	var staged: Dictionary = candidate.overrides
	_busy = true
	var disk_before: String = _disk_stamp(world)
	var saved: Error = world.call("_save_game",true,staged)
	if saved != OK:
		var disk_after: String = _disk_stamp(world)
		if _saved_candidate(world,staged) or disk_after != disk_before or disk_after == "unreadable":
			save_blocked = true
			problem = "원본 연금 결과의 등록 후보가 기록되었지만 활성화가 확정되지 않았습니다. 저장을 다시 불러오세요."
		alchemy_adoption_status["ok"] = false
		alchemy_adoption_status["error"] = problem if save_blocked else "원본 연금 결과의 등록을 저장하지 못했습니다. 기존 개체와 수량을 보존합니다."
		_busy = false
		return alchemy_adoption_status.duplicate(true)
	world.inventory = staged.inventory
	world.item_instances = staged.item_instances
	pending.clear()
	if world.has_method("_invalidate_equipment_static"): world.call("_invalidate_equipment_static")
	if world.has_method("_refresh_speed_modifiers"): world.call("_refresh_speed_modifiers")
	var hud: Variant = _host_property(world,"hud")
	if hud is Object and is_instance_valid(hud) and hud.has_method("refresh_inventory"): hud.call("refresh_inventory",world.inventory)
	alchemy_adoption_status["state"] = "saved_and_adopted"
	_busy = false
	return alchemy_adoption_status.duplicate(true)

func check_load(value: Variant) -> String:
	return SetEffects.validate_state(value)

func check_quest_load(world: Node, value: Variant) -> String:
	if not value is Dictionary: return "퀘스트 저장 형식을 확인할 수 없습니다. 원본을 보존합니다."
	var owner: Variant = _host_property(world,"quest_service")
	if owner != null and owner.has_method("validate_saved_state"): return str(owner.call("validate_saved_state",value))
	if int(value.get("schema_version",1)) != 1 or value.has("item_grants"): return "원본 사용 장부 소유자가 없어 저장을 불러올 수 없습니다. 원본을 보존합니다."
	return ""

func export_state(_world: Node) -> Dictionary:
	# Missing private definitions never turn a preserved cooldown into a reset.
	_hydrate_set_state()
	if not _saved_set_state.is_empty(): return _saved_set_state.duplicate(true)
	return set_effects.export_state()

func _effects_ready() -> bool:
	return not store.pack.get("equipment523_effect_audit",{}).is_empty()

func _hydrate_set_state() -> bool:
	# Pending state is the sole owner while definitions are unavailable. Once
	# imported, only the live runtime owns it; a later tick must never replay it.
	if store.pack.is_empty() or save_blocked or not _effects_ready(): return false
	if not _saved_set_state.is_empty():
		set_effects.import_state(_saved_set_state)
		_saved_set_state.clear()
		set_effects.bind_guard_visual(store.pack)
	return true

func _sync_sets(world: Node, incoming_context: Dictionary = {}) -> Dictionary:
	if not _hydrate_set_state():
		_emit_set_visuals(world)
		return {}
	# The guard can test the HP percentage only on an incoming event. The
	# ordinary tick and target-lock checks still sync membership and clocks,
	# but do not need to recalculate every equipment and buff contribution.
	var maximum: int = 0
	if bool(incoming_context.get("incoming_event",false)) and world.has_method("_effective_max_hp"):
		maximum = int(world.call("_effective_max_hp"))
	var hp_value: Variant = world.get("hp")
	var health: int = int(hp_value) if hp_value != null else 0
	var zone_allowed: bool = bool(world.call("_equipment523_set_zone_allowed")) if world.has_method("_equipment523_set_zone_allowed") else false
	var context: Dictionary = {"hp":health,"max_hp":maximum,"zone_allowed":zone_allowed,"alive":health > 0}
	context.merge(incoming_context,true)
	var resolved: Dictionary = set_effects.sync(store.pack,_equipped(world,{},true),policy,context)
	_emit_set_visuals(world)
	return resolved

func incoming(world: Node, attack_kind: String, by_spell: bool = false, attacker_is_pc: bool = false, landed: bool = true) -> bool:
	_sync_sets(world,{"incoming_event":true,"landed":landed,"attack_kind":attack_kind,"by_spell":by_spell,"attacker_is_pc":attacker_is_pc})
	if store.pack.is_empty() or save_blocked or not _effects_ready(): return false
	var prevented: bool = set_effects.incoming(attack_kind,by_spell,attacker_is_pc,policy,landed)
	_emit_set_visuals(world)
	return prevented

func locked_target(world: Node) -> Node:
	# Only on_hit can create a lock. A poll in the common empty state
	# need not repeat the tick's ownership walk. Revalidate a live lock
	# even within the same frame (equipment or victim life may change).
	if set_effects.locks.is_empty() and set_effects.guard.is_empty() and set_effects.markers.is_empty() and _saved_set_state.is_empty():
		return null
	_sync_sets(world)
	return set_effects.locked_target() if not store.pack.is_empty() and not save_blocked else null

func capability(world: Node, flag: String) -> bool:
	if store.pack.is_empty() or save_blocked: return false
	return bool(SetEffects.resolve(store.pack,_equipped(world,{},true),policy).get("capabilities",{}).get(flag,false))

func capabilities(world: Node) -> Dictionary:
	if store.pack.is_empty() or save_blocked: return {}
	return SetEffects.resolve(store.pack,_equipped(world,{},true),policy).get("capabilities",{}).duplicate(true)

func on_death(world: Node) -> void:
	set_effects.on_death()
	_emit_set_visuals(world)
	if not _saved_set_state.is_empty(): _saved_set_state["guard"] = {}

func shutdown(world: Node) -> void:
	set_effects.clear(world)
	# World._exit_tree owns teardown; never spawn new visual nodes there.
	set_effects.drain_visual_events()

func cancel(world: Node, groups: Array = []) -> int:
	if store.pack.is_empty() or save_blocked: return 0
	_sync_sets(world)
	var removed: int = set_effects.cancel(store.pack,groups)
	_emit_set_visuals(world)
	if removed > 0 and not _saved_set_state.is_empty(): _saved_set_state["guard"] = {}
	return removed

func snapshot(world: Node) -> Dictionary:
	var entries: Array = _entries(world)
	var active: Array = _equipped(world)
	var sets: Dictionary = SetInvoke.equipped(store.pack,active,policy,_now()) if not store.pack.is_empty() else {"details":[]}
	var state_exists: bool = false
	var receipt_count: int = 0
	for value: Variant in world.item_instances.values():
		if value is Dictionary and value.has("equipment523"): state_exists = true
		if value is Dictionary and value.has("quest_reward_receipt"): receipt_count += 1
	var status: String = problem if not problem.is_empty() else store.status
	if store.pack.is_empty() and state_exists: status += " · 저장된 가공 기록은 보존하며 팩이 없으면 효과를 적용하지 않습니다."
	if receipt_count > 0 and _quest_consumer(world) == null: status += " · 원본 퀘스트 보상 %d개는 사용 영수증 연결 전 재료로 소비할 수 없습니다." % receipt_count
	var unproven: int = 0
	for info: Dictionary in entries:
		for kind: String in ["elemental_smith","bless_reinforcement","smelt","spirit_smelt"]:
			var effect: Variant = info.get("state",{}).get(kind,{})
			if effect is Dictionary and not effect.is_empty() and (not effect.has("material_source_id") or str(effect.get("target_id","")) != str(info.instance_id)): unproven += 1
		var invoke: Variant = info.get("state",{}).get("invoke_replacement",{})
		if invoke is Dictionary and not invoke.is_empty() and (not SetInvoke.valid_state(invoke) or str(invoke.get("target_id","")) != str(info.instance_id)): unproven += 1
	if unproven > 0: status += " · 추적 근거가 불완전한 이전 가공 기록 %d건은 보존하며 효과를 보류합니다." % unproven
	var runtime_lines: Array[String] = []
	if _effects_ready() and not save_blocked:
		if not set_effects.guard.is_empty():
			runtime_lines.append("확인 시점 물리 가드 · 남은 %d회 · %.1f초" % [int(set_effects.guard.get("hits",0)),float(set_effects.guard.get("remaining",0))])
		if set_effects.locked_target() != null: runtime_lines.append("확인 시점 야히 효과 · 공격 대상 고정 중")
		if not set_effects.markers.is_empty(): runtime_lines.append("영예 효과 · 적용 가능한 공성 지역")
	if not store.pack.is_empty() and not _effects_ready(): runtime_lines.append("효과 보완팩을 설치하면 추가 디버프와 특수 세트 참조를 읽을 수 있습니다.")
	return {"pack_ready":not store.pack.is_empty() and not save_blocked,"pack_sha256":store.sha256,"status":status,
		"targets":entries,"policy_notes":str(policy.get("notes","")),"set_details":sets.get("details",[]),"set_runtime_lines":runtime_lines,"invoke_slots":[]}

## Bound to an actual material selected in the bag. It lists only physical
## equipment introduced by the original relationship; quotes apply all level,
## blessing, ownership and probability checks again at preview and commit.
func native_smelt_offer(world: Node,uid:String) -> Dictionary:
	var rules:Dictionary=_smelt_pack()
	if rules.is_empty() and _compact_smelt_job!=null:return Common.fail("원본 제련 규칙을 준비 중입니다. 잠시 후 사용하세요. 재료를 보존합니다.")
	if rules.is_empty():return Common.fail("원본 제련 추가 리소스를 먼저 설치하세요. 재료를 보존합니다.")
	if uid.is_empty():return Common.fail("제련 재료의 실제 가방 개체를 선택하세요.")
	var owned:Dictionary=NATIVE_STACK.proof(world,uid)
	if owned.is_empty():return Common.fail("선택한 원본 제련 재료를 확인할 수 없습니다.")
	if RETIRED.record(owned.record):return Common.fail(RETIRED.REASON)
	var material:Dictionary=_info(world,uid,world.item_instances.get(uid,{}),{},rules)
	var kind:String=NATIVE_SMELT.kind(owned.record)
	if kind.is_empty() or material.is_empty() or material.get("locked",false) or material.get("equipped",false):return Common.fail("선택한 제련 재료가 잠겼거나 원본 제련 조건에 맞지 않습니다.")
	if not NATIVE_SMELT.period_allows(int(material.source_id),_now(),int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))):
		return Common.fail("원본 제련 재료의 사용 기한이 끝났습니다. 재료를 보존합니다.")
	var sources:Dictionary={}
	var pool:int=int(NATIVE_SMELT.POOLS.get(int(material.source_id),0))
	for row:Dictionary in Common.rows(rules,"ItemSmeltEntity" if kind=="smelt" else "ItemSpiritSmeltEntity"):
		if kind=="smelt" or int(row.get("ItemSmeltID",0))==pool:sources[int(row.get("ItemClassID",0))]=true
	var targets:Array[Dictionary]=[]
	for id:String in world.item_instances:
		if id==uid:continue
		var item:Dictionary=world.item_instances[id]
		var record:Dictionary=item.get("record",{})
		if RETIRED.record(record) or not sources.has(_source_hint(record)):continue
		var info:Dictionary=_info(world,id,item,{},rules)
		if info.is_empty() or RETIRED.item(info.source_id) or not sources.has(int(info.source_id)):continue
		targets.append({"target_id":id,"name":info.name,"level":info.level,"record":record,"source_id":info.source_id})
	return {"ok":true,"kind":kind,"name":material.name,"uid":uid,"quantity":material.quantity,"record":owned.record,"targets":targets}

func native_smith_offer(world: Node, uid: String) -> Dictionary:
	var owned: Dictionary=NATIVE_STACK.proof(world,uid)
	var problem_text: String=_native_smith_material_error(world,uid,owned)
	if not problem_text.is_empty():return Common.fail(problem_text)
	var material: Dictionary=owned.record
	var contract: Dictionary=NATIVE_SMITH.input(material)
	var targets: Array[Dictionary]=[]
	for id: String in world.item_instances:
		var item: Variant=world.item_instances[id]
		if not item is Dictionary:continue
		var record: Dictionary=item.get("record",{})
		if RETIRED.record(record) or record.get("slot")!="weapon" or item.get("element")!=contract.element or int(item.get("element_level",0))<3:continue
		if item.has("quest_reward_receipt"):continue
		var rules: Dictionary=NATIVE_SMITH.scope(_source_hint(record),contract.item_id)
		if rules.is_empty():continue
		var target: Dictionary=_info(world,id,item,{},rules)
		if target.is_empty() or target.locked or bool(world.call("_item_locked",target.name)):continue
		var input: Dictionary=_info(world,uid,world.item_instances[uid],{},rules)
		if input.is_empty():break
		var quote: Dictionary=SmithSmelt.quote(rules,{"kind":"elemental_smith","target_id":id},{"target":target,"materials":[input],"policy":policy})
		if quote.get("ok",false):
			targets.append({"target_id":id,"name":target.name,"level":target.level,"record":record,
				"element_level":target.element_level,"element_type":target.element_type})
	return {"ok":true,"kind":"elemental_smith","name":material.name,"uid":uid,"quantity":owned.remaining,"record":material,"targets":targets}

func _native_smith_material_error(world: Node, uid: String, owned: Dictionary) -> String:
	if _busy or save_blocked or NATIVE_STACK.busy:return "다른 거래 또는 저장을 먼저 완료하세요"
	var host_error: String=_host_blocker(world)
	if not host_error.is_empty():return host_error
	var health: Variant=_host_property(world,"hp")
	var recovery: Variant=_host_property(world,"death_recovery")
	if (health!=null and int(health)<=0) or (recovery!=null and recovery.blocked()):return "현재 상태에서는 속성 세공을 할 수 없습니다"
	if world.has_method("_option_awakening_busy") and world.call("_option_awakening_busy"):return "각성 처리가 끝난 뒤 사용할 수 있습니다"
	var record: Dictionary=owned.get("record",{})
	if RETIRED.record(record):return RETIRED.REASON
	var contract: Dictionary=NATIVE_SMITH.input(record)
	if contract.is_empty() or not int(record.get("source_bless_raw",0)) in [1,2]:return "가방에서 원본 속성 세공 주문서를 선택하세요"
	var name: String=str(record.name)
	if bool(world.call("_item_locked",name,uid)) or bool(world.call("_item_locked",name)):
		return "주문서의 잠금을 먼저 해제하세요"
	return NATIVE_SMITH.period_error(contract,_now(),int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540)))

func _smith_rules_for_action(world: Node, action: Dictionary) -> Dictionary:
	var selected: Array=action.material_ids
	var target: Dictionary=world.item_instances.get(str(action.get("target_id","")),{}).get("record",{})
	var material: Dictionary=world.item_instances.get(str(selected[0]),{}).get("record",{})
	return NATIVE_SMITH.scope(_source_hint(target),_source_hint(material))

func quote(world: Node, action: Dictionary) -> Dictionary:
	var value: Dictionary = _quote(world,action)
	if value.get("ok",false):
		pending = {"action":action.duplicate(true),"fingerprint":_fingerprint(world,action,value.get("_native_smith",false)),"quote":value.duplicate(true)}
	else: pending.clear()
	return value.duplicate(true)

func _quote(world: Node, action: Dictionary) -> Dictionary:
	if _busy or save_blocked: return Common.fail(problem if not problem.is_empty() else "가공 거래가 진행 중입니다.")
	var blocked: String = _host_blocker(world)
	if not blocked.is_empty(): return Common.fail(blocked)
	var kind: String = str(action.get("kind",""))
	if kind not in ["elemental_smith","bless_reinforcement","smelt","spirit_smelt","alchemy","invoke_replacement"]: return Common.fail("지원하지 않는 가공 작업입니다.")
	var material_ids: Variant=action.get("material_ids",[])
	var native_smith: bool=false
	if kind=="elemental_smith" and material_ids is Array and material_ids.size()==1:
		var selected: Variant=world.item_instances.get(str(material_ids[0]),{})
		native_smith=selected is Dictionary and selected.has(NATIVE_STACK.RECEIPT)
	var use_compact:bool=store.pack.is_empty() and kind in ["smelt","spirit_smelt"]
	var rules:Dictionary=compact_smelt_rules if use_compact else store.pack
	if native_smith:
		var uid: String=str(material_ids[0])
		var smith_error: String=_native_smith_material_error(world,uid,NATIVE_STACK.proof(world,uid))
		if not smith_error.is_empty():return Common.fail(smith_error)
		rules=_smith_rules_for_action(world,action)
	if rules.is_empty():return Common.fail("검증된 523 규칙 팩을 먼저 설치하세요.")
	var by_id: Dictionary = {}
	var target_id: String = str(action.get("target_id",""))
	if use_compact or native_smith:
		# This add-on is only for exact selected native custody, never the
		# original virtual/name fallback or unrelated processing panels.
		var ids:Variant=action.get("material_ids",[])
		if not ids is Array or ids.size()!=1:return Common.fail("실제 원본 제련 재료 한 개를 선택하세요.")
		for uid:String in [target_id,str(ids[0])]:
			var physical:Variant=world.item_instances.get(uid,{})
			if not physical is Dictionary:continue
			if RETIRED.record(physical.get("record",{})):return Common.fail(RETIRED.REASON)
			var info:Dictionary=_info(world,uid,physical,{},rules)
			if not info.is_empty() and not RETIRED.item(info.source_id):by_id[uid]=info
	else:
		for info: Dictionary in _entries(world):by_id[str(info.instance_id)]=info
	var target: Dictionary = by_id.get(target_id,{})
	if kind != "alchemy" and (target.is_empty() or bool(target.get("virtual_stack",false))): return Common.fail("원본 ID가 확인된 실제 장비를 선택하세요.")
	if kind != "alchemy" and bool(target.get("quest_reward_receipt",false)): return Common.fail("원본 보상 장비의 가공 대상 계약을 확인할 때까지 장비를 보존합니다.")
	if kind != "alchemy" and not bool(target.get("record",{}).get("source_m_native_item",false)) and bool(NATIVE_FIELDS.full(target.get("record",{})).get("source_original_item",false)):
		return Common.fail("이 원본 장비는 아직 카탈로그에 등록되지 않았습니다. 실제 장착 경로가 준비될 때까지 재료를 보존합니다.")
	if not target.is_empty() and bool(target.get("locked",false)): return Common.fail("대상 장비의 잠금을 해제하세요.")
	if native_smith and (target.record.get("slot")!="weapon" or bool(world.call("_item_locked",target.name))):
		return Common.fail("잠기지 않은 원본 무기를 선택하세요.")
	if kind in ["smelt","spirit_smelt"] and not target_id.is_empty():
		var legacy: Variant = world.item_instances.get(target_id,{}).get("source_smelt",{})
		if not legacy is Dictionary or not legacy.is_empty() and legacy.get("origin") != "equipment523": return Common.fail("기존 미확인 제련 기록을 보호합니다. 원본 기록을 확인하세요.")
	var materials: Array = []
	var chosen: Dictionary = {}
	for raw_id: Variant in action.get("material_ids",[]):
		var id: String = str(raw_id)
		if id == target_id or chosen.has(id) or not by_id.has(id): return Common.fail("대상과 재료가 같거나 선택한 개체가 중복·누락되었습니다.")
		var info: Dictionary = by_id[id]
		if (use_compact or native_smith) and not info.get("native_stack",false):return Common.fail("실제 원본 재료의 소지 기록을 먼저 확인하세요.")
		if bool(info.get("locked",false)) or bool(info.get("equipped",false)): return Common.fail("재료의 장착과 잠금을 해제하세요.")
		if kind == "alchemy" and bool(info.get("virtual_stack",false)): return Common.fail("연금 재료는 원본 ID가 확인된 실제 개체를 선택하세요.")
		if kind in ["smelt","spirit_smelt"] and bool(info.get("native_stack",false)):
			if NATIVE_SMELT.kind(info.record)!=kind:return Common.fail("원본 제련 재료 효과가 현재 작업과 다릅니다. 재료를 보존합니다.")
			if not NATIVE_SMELT.period_allows(int(info.source_id),_now(),int(world.ui_preferences.get("patch523_source_clock_offset_minutes",540))):
				return Common.fail("원본 제련 재료의 사용 기한이 끝났습니다. 재료를 보존합니다.")
		var expiry: String = _expiry_error(info, not native_smith)
		if not expiry.is_empty(): return Common.fail(expiry)
		chosen[id] = true
		materials.append(info)
	var context: Dictionary = {"target":target,"materials":materials,"policy":policy,"now_unix":_now(),"player_level":int(world.level),"invoke_slot":int(action.get("slot",0))}
	var q: Dictionary
	if kind == "alchemy": q = Alchemy.quote(store.pack,action,context)
	elif kind == "invoke_replacement": q = SetInvoke.quote(store.pack,kind,context)
	else: q = SmithSmelt.quote(rules,action,context)
	if not q.get("ok",false): return q
	var gold_cost: int = int(q.get("gold_cost",0))
	if gold_cost < 0 or int(world.gold) < gold_cost: return Common.fail("아데나가 부족합니다.")
	var spent: Dictionary = {}
	for cost: Dictionary in q.get("costs",[]):
		var source_id: int = int(cost.get("source_id",0))
		var amount: int = int(cost.get("amount",0))
		if source_id <= 0 or amount <= 0: return Common.fail("재료 소모 계약이 잘못되었습니다.")
		var candidates: Array = []
		for info: Dictionary in materials:
			if int(info.source_id) == source_id: candidates.append(info)
		if candidates.size() != 1 or int(candidates[0].quantity) < amount: return Common.fail("명시적으로 선택한 재료의 수량이 부족합니다.")
		var physical: String = str(candidates[0].instance_id)
		spent[physical] = int(spent.get(physical,0)) + amount
		if int(spent[physical]) > int(candidates[0].quantity): return Common.fail("같은 재료 수량을 중복 소모할 수 없습니다.")
	for raw_id: Variant in q.get("consume_instance_ids",[]):
		var id: String = str(raw_id)
		if not chosen.has(id) or spent.has(id): return Common.fail("연금 재료 소모 대상이 일치하지 않습니다.")
		spent[id] = 1
	if kind != "alchemy" and materials.size() != spent.size(): return Common.fail("소모 계약과 선택한 재료가 일치하지 않습니다.")
	var quest_step: Dictionary = _quest_stage(world,materials,spent)
	if not bool(quest_step.get("ok",false)): return quest_step
	var output_records: Dictionary = {}
	if kind == "alchemy":
		var result_sources: Dictionary = {}
		for result_id: Variant in q.get("alchemy",{}).get("result_ids",[]):
			result_sources[int(Common.find(store.pack,"AlchemyResult",int(result_id)).get("ItemClassID",0))] = true
		var registered_outputs: Dictionary = _output_catalog(world,result_sources)
		for result_id: Variant in q.get("alchemy",{}).get("result_ids",[]):
			var result: Dictionary = Common.find(store.pack,"AlchemyResult",int(result_id))
			var source: int = int(result.get("ItemClassID",0))
			var bless: int = int(result.get("BlessCode",0))
			var output_key: String = _variant_key(source,bless)
			if RETIRED.item(source):return Common.fail(RETIRED.REASON)
			if output_records.has(output_key): continue
			var registered: Dictionary = _output_record(world,source,registered_outputs,bless)
			if registered.is_empty(): return Common.fail("연금 결과의 원본 식별 정보가 없습니다. 재료를 보존합니다.")
			output_records[output_key] = registered
		var unregistered: int = 0
		for registered: Dictionary in output_records.values():
			if not bool(registered.get("source_m_native_item",false)) and NATIVE_FIELDS.full(registered).get("source_original_item",false): unregistered += 1
		if unregistered > 0: q["detail"] = str(q.get("detail","")) + " · 미등록 원본 결과 %d종은 정확한 원본 보상 기록으로 보관하며 실제 장비 효과는 카탈로그 등록 후 적용합니다." % unregistered
	q["_materials"] = materials.duplicate(true)
	q["_spend"] = spent
	q["_target_info"] = target.duplicate(true)
	q["_output_records"] = output_records
	q["_quest_step"] = quest_step
	q["_compact_smelt"] = use_compact
	q["_native_smith"] = native_smith
	q["_native_smelt_requests"]=[]
	if (native_smith or kind in ["smelt","spirit_smelt"]) and materials.size()==1:
		var material:Dictionary=materials[0]
		if material.get("native_stack",false):
			var uid:String=str(material.instance_id)
			var owned:Dictionary=NATIVE_STACK.proof(world,uid)
			var amount:int=int(spent.get(uid,0))
			if owned.is_empty() or int(owned.remaining)!=int(material.quantity) or amount!=1:
				return Common.fail("선택한 원본 제련 재료의 실물 잔량이나 한 개 소비 계약을 확인할 수 없습니다.")
			q["_native_smelt_requests"]=[{"physical_id":uid,"quantity":amount,"expected_quantity":owned.remaining,"expected_remaining":int(owned.remaining)-amount,"source_native_stack_receipt":owned.receipt}]
	return q

func commit(world: Node, action: Dictionary) -> Dictionary:
	if pending.is_empty() or pending.get("action") != action: return Common.fail("현재 선택에 대한 비용을 다시 확인하세요.")
	var quoted_step: Dictionary = pending.get("quote",{}).get("_quest_step",{})
	if not quoted_step.get("requests",[]).is_empty():
		var consumer: Variant = _quest_consumer(world)
		if consumer == null or not consumer.current(world,quoted_step):
			pending.clear()
			return Common.fail("원본 사용 장부나 선택한 잔량이 변경되었습니다. 비용을 다시 확인하세요.")
	if pending.get("fingerprint") != _fingerprint(world,action,pending.get("quote",{}).get("_native_smith",false)):
		pending.clear()
		return Common.fail("보유 상태나 설정이 변경되었습니다. 비용을 다시 확인하세요.")
	var q: Dictionary = _quote(world,action)
	if not q.get("ok",false):
		pending.clear()
		return q
	if _agreed(q) != _agreed(pending.quote):
		pending.clear()
		return Common.fail("선택한 장비나 비용이 변경되었습니다. 비용을 다시 확인하세요.")
	_busy = true
	pending.clear()
	var candidate_rng := RandomNumberGenerator.new()
	candidate_rng.state = world.rng.state
	var compact:bool=q.get("_compact_smelt",false)
	var rules:Dictionary=compact_smelt_rules if compact else store.pack
	var native_smith: bool=q.get("_native_smith",false)
	if native_smith:rules=_smith_rules_for_action(world,action)
	var outcome: Dictionary
	if q.get("kind") == "alchemy": outcome = Alchemy.roll(store.pack,q,candidate_rng)
	elif q.get("kind") == "invoke_replacement": outcome = SetInvoke.roll(store.pack,q,candidate_rng)
	else: outcome = SmithSmelt.roll(rules,q,candidate_rng)
	if not outcome.get("ok",false):
		_busy = false
		return outcome
	if native_smith:outcome.state.elemental_smith["rules_lane"]=NATIVE_SMITH.SCHEMA
	var quest_step: Dictionary = q.get("_quest_step",{})
	var source_debit: bool = not quest_step.get("requests",[]).is_empty()
	# Result provenance belongs to this effect owner. The quest owner's first
	# consumer proof and used counts remain exclusively in its shared journal.
	var consumer_sha: String=SMELT_RULES.SHA if compact else store.sha256
	if native_smith:consumer_sha=str(rules.get("source_sha256",""))
	var processing_proof: Dictionary = {"kind":str(q.kind),"source_sha256":str(rules.get("source_sha256","")),"consumer_data_sha256":consumer_sha}
	if outcome.has("result_id"): processing_proof["result_id"] = int(outcome.result_id)
	var staged: Dictionary = quest_step.get("overrides",{}).duplicate(true) if source_debit else {}
	var native_requests:Array=q.get("_native_smelt_requests",[])
	var native_uid:String=""
	if not native_requests.is_empty():
		if source_debit:
			_busy=false
			return Common.fail("원본 제련 재료의 중복 소모 요청을 거절했습니다.")
		var debit:Dictionary=NATIVE_STACK.stage_debit(world,native_requests)
		if not debit.get("ok",false):
			_busy=false
			return Common.fail(str(debit.get("reason","선택한 원본 재료 잔량 확인 실패")))
		staged=debit.overrides
		native_uid=str(native_requests[0].physical_id)
	var inventory: Dictionary = staged.get("inventory",world.inventory).duplicate(true)
	var physical: Dictionary = staged.get("item_instances",world.item_instances).duplicate(true)
	var next_id: int = maxi(1,int(world.next_item_instance_id))
	for info: Dictionary in q.get("_materials",[]):
		var amount: int = int(q.get("_spend",{}).get(str(info.instance_id),0))
		if amount <= 0: continue
		if bool(info.get("quest_reward_receipt",false)) or str(info.instance_id)==native_uid: continue # Already debited by the exact existing owner.
		var error: String = _consume(inventory,physical,info,amount)
		if not error.is_empty():
			_busy = false
			return Common.fail(error)
	# A selected alchemy output can be partly used by its item owner and then
	# used as a source-whitelisted processing ingredient. Keep that same
	# immutable original quantity and receipt in this transaction as well.
	var alchemy_uses: Dictionary=preload("res://scripts/equipment523/alchemy_held_use.gd").stage_processing_uses(world,q.get("_spend",{}),inventory,physical)
	if not alchemy_uses.get("ok",false):
		_busy=false
		return Common.fail(str(alchemy_uses.get("reason","연금 재료 사용 영수증 확인 필요")))
	if alchemy_uses.get("changed",false): staged["consumable_state"]=alchemy_uses.state
	var target_id: String = str(q.get("target_id",""))
	if not target_id.is_empty():
		if not physical.has(target_id) or not physical[target_id].get("equipment523",{}) is Dictionary:
			_busy = false
			return Common.fail("대상 장비 상태가 변경되었습니다.")
		var previous: Dictionary = physical[target_id].get("equipment523",{}).duplicate(true)
		previous.merge(outcome.get("state",{}).duplicate(true),true)
		physical[target_id]["equipment523"] = previous
		physical[target_id]["equipment523_last_processing"] = processing_proof.duplicate(true)
		# Main's legacy crafting service protects pinned records from being used
		# as pristine +0 ingredients. Preserve that guard for previously name-only
		# equipment as soon as it acquires a per-instance processing state.
		if physical[target_id].get("record",{}).is_empty(): physical[target_id]["record"] = q.get("_target_info",{}).get("record",{}).duplicate(true)
		if q.get("kind") in ["smelt","spirit_smelt"]:
			var legacy: Variant = physical[target_id].get("source_smelt",{})
			if not legacy is Dictionary or (not legacy.is_empty() and legacy.get("origin") != "equipment523"):
				_busy = false
				return Common.fail("기존 미확인 제련 기록을 보호합니다. 해당 장비의 원본 기록을 확인하세요.")
			physical[target_id]["source_smelt"] = {"origin":"equipment523","kind":str(q.kind),"source_sha256":str(rules.get("source_sha256",""))}
	if outcome.has("output"):
		var output: Dictionary = outcome.output
		var record: Dictionary = q.get("_output_records",{}).get(_variant_key(int(output.get("source_id",0)),int(output.get("bless_code",0))),{}).duplicate(true)
		if record.is_empty():
			_busy = false
			return Common.fail("결과 아이템의 등록 정체를 확인할 수 없습니다.")
		var amount: int = int(output.get("amount",0))
		if amount < 1 or amount > 10000:
			_busy = false
			return Common.fail("결과 아이템 수량이 저장 범위를 벗어납니다.")
		var item_name: String = str(record.get("name",""))
		var native_output: bool = bool(record.get("source_m_native_item",false))
		if not native_output and NATIVE_FIELDS.full(record).get("source_original_item",false):
			record["source_bless_code_id"] = int(output.get("bless_code",1))
			record["source_reward_id"] = int(outcome.get("result_id",0))
			record["source_reward_quantity"] = amount
			outcome["detail"] = str(outcome.get("detail","")) + " · 미등록 원본 아이템: 실제 장비 효과는 카탈로그 등록 후 적용합니다."
		inventory[item_name] = int(inventory.get(item_name,0)) + amount
		var separate: bool = _is_equipment(world,record)
		for _index: int in range(amount if separate else 1):
			while physical.has(str(next_id)): next_id += 1
			var instance: Dictionary = {"name":item_name,"level":int(output.get("level",0)),"element":"","element_level":0,
				"source_bless_code":int(output.get("bless_code",1)),"bless_state":"blessed" if int(output.get("bless_code",1)) == 2 else "normal",
				"record":record.duplicate(true)}
			instance["equipment523_last_processing"] = processing_proof.duplicate(true)
			if not native_output:
				instance.record["bless_state"] = instance.bless_state
				instance.record["blessed"] = int(output.get("bless_code",1)) == 2
				if instance.record.has("source_bless_raw"): instance.record["source_bless_raw"] = int(output.get("bless_code",1))
			if not separate and (amount > 1 or NATIVE_FIELDS.full(record).get("source_original_item",false)): instance["source_reward_quantity"] = amount
			physical[str(next_id)] = instance
			next_id += 1
	if preload("res://scripts/loot/carried_weight523.gd").over(world,inventory):
		_busy = false
		return Common.fail("결과 아이템을 받을 무게 여유가 부족합니다. 재료는 보존됩니다.")
	staged.merge({"inventory":inventory,"item_instances":physical,"gold":int(world.gold)-int(q.gold_cost),"next_item_instance_id":next_id},true)
	if source_debit:
		var consumer: Variant = _quest_consumer(world)
		if consumer == null or not consumer.matches_payload(world,quest_step,staged):
			_busy = false
			return Common.fail("원본 사용 영수증과 최종 가공 저장 후보가 일치하지 않습니다. 재료를 보존합니다.")
	if not native_uid.is_empty():
		# The native debit, option roll and post-roll RNG share one checkpoint.
		staged["patch523_transaction_rng"]={"schema":1,"seed":str(world.rng.seed),"state":str(candidate_rng.state)}
	var disk_before: String = _disk_stamp(world)
	var saved: Error = NATIVE_STACK.sealed_save(world,staged) if not native_uid.is_empty() else world.call("_save_game",true,staged)
	if saved != OK:
		var disk_after: String = _disk_stamp(world)
		if _saved_candidate(world,staged) or disk_after != disk_before or disk_after == "unreadable" or source_debit and disk_after == "no-save-path":
			save_blocked = true
			problem = "가공 저장 후보는 기록되었지만 활성화가 확정되지 않았습니다. 저장을 다시 불러오세요."
		_busy = false
		return Common.fail(problem if save_blocked else "가공 결과를 저장하지 못했습니다. 보유 상태와 난수는 변경하지 않았습니다.")
	if source_debit:
		var owner: Variant = _host_property(world,"quest_service")
		if owner == null or owner.call("import_state",staged.quest_state) != true:
			save_blocked = true
			problem = "가공 후보는 저장되었지만 사용 장부 활성화가 확정되지 않았습니다. 저장을 다시 불러오세요."
			_busy = false
			return Common.fail(problem)
	world.inventory = inventory
	world.item_instances = physical
	world.gold = int(staged.gold)
	world.next_item_instance_id = next_id
	world.rng.state = candidate_rng.state
	if staged.has("consumable_state"): world.consumable_service.import_state(staged.consumable_state)
	if world.has_method("_invalidate_equipment_static"): world.call("_invalidate_equipment_static")
	if world.has_method("_refresh_speed_modifiers"): world.call("_refresh_speed_modifiers")
	_busy = false
	return outcome

func records(world: Node) -> Array[Dictionary]:
	next_expiry_unix = 0
	if save_blocked:return []
	var out: Array[Dictionary]=_native_smith_records(world)
	var rules:Dictionary=_smelt_pack()
	if rules.is_empty():return out
	var compact:bool=store.pack.is_empty()
	var targets: Array = _equipped(world,rules)
	var kinds:Array=["smelt","spirit_smelt"] if compact else ["elemental_smith","bless_reinforcement","smelt","spirit_smelt"]
	for info: Dictionary in targets:
		var state: Dictionary = info.get("state",{})
		for kind: String in kinds:
			var effect: Variant = state.get(kind,{})
			if not effect is Dictionary or effect.get("source_sha256") != rules.get("source_sha256"): continue
			if kind=="elemental_smith" and effect.get("rules_lane")==NATIVE_SMITH.SCHEMA:continue
			if compact and not NATIVE_SMELT.known(int(effect.get("material_source_id",0))):continue
			var active: Array[Dictionary] = SmithSmelt.active_effects(rules,info,kind,state,_now(),policy)
			if active.is_empty(): continue
			var expires: int = int(effect.get("expires_unix",0))
			if expires > 0:
				if expires <= _now(): continue
				if next_expiry_unix == 0 or expires < next_expiry_unix: next_expiry_unix = expires
			out.append_array(active)
	if compact:return out
	out.append_array(SetInvoke.equipped(store.pack,targets,policy,_now()).get("records",[]))
	for raw: Dictionary in SetEffects.resolve(store.pack,targets,policy).get("records",[]):
		var record: Dictionary = raw.duplicate(true)
		record["equipment523_synthetic"] = true
		out.append(record)
	return out

func _native_smith_records(world: Node) -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	var visited: Dictionary={}
	for worn: Variant in world.equipped_items.values():
		if not worn is Dictionary:continue
		var id: String=str(worn.get("instance_id",""))
		if id.is_empty() or visited.has(id):continue
		visited[id]=true
		var physical: Variant=world.item_instances.get(id,{})
		if not physical is Dictionary:continue
		var state: Variant=physical.get("equipment523",{})
		if not state is Dictionary:continue
		var effect: Variant=state.get("elemental_smith",{})
		if not effect is Dictionary or effect.get("rules_lane")!=NATIVE_SMITH.SCHEMA:continue
		var source_id: int=_source_hint(physical.get("record",{}))
		var rules: Dictionary=NATIVE_SMITH.scope(source_id,int(effect.get("material_source_id",0)))
		if rules.is_empty():continue
		var target: Dictionary=_info(world,id,physical,{},rules)
		if not target.is_empty():out.append_array(SmithSmelt.active_effects(rules,target,"elemental_smith",state,_now(),policy))
	return out

func on_hit(world: Node, target: Node, attack_kind: String = "melee", main_target: bool = true, by_spell: bool = false, available_hp: int = -1, available_mp: int = -1) -> Array:
	if store.pack.is_empty() or save_blocked: return []
	_sync_sets(world)
	# Snapshot both owners before an invoke can land another hit. The set
	# resolver sees the same membership as sync, so a nonmember never evicts
	# the active set signature. Replacement invokes need no menu options.
	var members := _equipped(world,{},true)
	var invokes := _equipped(world,{},false,true)
	var result: Array = SetInvoke.on_hit(store.pack,world,invokes,policy,target,attack_kind,main_target,by_spell)
	result.append_array(set_effects.on_hit(world,store.pack,members,policy,target,attack_kind,main_target,by_spell,available_hp,available_mp))
	return result

func _source(record: Dictionary) -> int:
	# A native marker never falls through to a weaker name/legacy binding.
	if bool(record.get("source_m_native_item",false)): return int(_native_identity(record).get("source_id",0))
	var host_id: String = str(record.get("sourceId",""))
	var name: String = str(record.get("name",""))
	var original: Variant = NATIVE_FIELDS.full(record).get("source_original_item",false)
	# PR262's older held rewards use a complete ItemClass row and a distinct
	# exact prefix. Compare every source field retained by the rules compiler.
	if original is Dictionary:
		var original_id: int = int(record.get("source_item_class_id",0))
		var source_item: Dictionary = Common.item(store.pack,original_id)
		var raw: Dictionary = source_item.get("raw",{})
		if original_id <= 0 or raw.is_empty() or int(original.get("ID",0)) != original_id: return 0
		if record.get("source") != "lineagem_patch523" or record.get("source_snapshot") != "patch523" or host_id != "m523:item:" + str(original_id): return 0
		if str(original.get("Name","")) == "" or name != "[원본 보상] " + str(original.Name): return 0
		for key: Variant in raw:
			if not original.has(key) or original[key] != raw[key]: return 0
		return original_id
	var binding: Variant = Common.binding(store.pack,host_id)
	if binding is Dictionary and not binding.is_empty() and binding.get("name") == name: return int(binding.get("source_id",0))
	var id: int = int(record.get("source_item_class_id",0))
	var item: Dictionary = Common.item(store.pack,id)
	if id <= 0 or item.is_empty() or host_id != "m523:item:" + str(id): return 0
	var expected: String = name
	if NATIVE_FIELDS.full(record).get("source_original_item",false) == true and expected.begins_with("[원본보상]"): expected = expected.trim_prefix("[원본보상]").strip_edges()
	if expected not in item.get("names",[]): return 0
	if not bool(NATIVE_FIELDS.full(record).get("source_original_item",false)) and not host_id.begins_with("m523:item:"): return 0
	return id

func _native_identity(record: Dictionary) -> Dictionary:
	return NativeCatalog.resolve(Common.item_view(store.pack,NativeCatalog.whole(record.get("source_item_class_id"))),record)

static func _variant_key(source: int, bless: int) -> String:
	return str(source)+":"+str(bless)

func _source_hint(record: Dictionary) -> int:
	# A cheap prefilter only. Every selected record still calls _source and its
	# exact owner validation; this must follow the same namespace precedence.
	if bool(record.get("source_m_native_item",false)) or NATIVE_FIELDS.full(record).get("source_original_item") is Dictionary:
		return _positive_integer(record.get("source_item_class_id",0))
	var binding: Dictionary = Common.binding(store.pack,str(record.get("sourceId","")))
	if binding.get("name") == record.get("name"): return int(binding.get("source_id",0))
	return _positive_integer(record.get("source_item_class_id",0))

func _bless_code(record: Dictionary, physical: Dictionary = {}) -> int:
	if bool(record.get("source_m_native_item",false)):
		var native: Dictionary = _native_identity(record)
		return NativeCatalog.processing_bless(record,physical,native) if not native.is_empty() else 0
	# Keep ordinary legacy blessing behavior, including host flag overrides.
	var name: String = str(physical.get("name",record.get("name","")))
	var blessed: bool = bool(physical.get("blessed",false)) or bool(record.get("blessed",false))
	blessed = blessed or str(physical.get("bless_state","")).to_lower() in ["blessed","축복"] or str(record.get("bless_state","")).to_lower() in ["blessed","축복"] or name.begins_with("축복받은 ")
	var bless: int = int(physical.get("source_bless_code",record.get("source_bless_code_id",1)))
	if physical.has("blessed") or physical.has("bless_state") or record.has("blessed") or record.has("bless_state") or name.begins_with("축복받은 "): bless = 2 if blessed else 1
	return bless

func _info(world: Node, id: String, physical: Dictionary, fallback: Dictionary = {}, scoped_rules:Dictionary={}, set_member_only: bool=false, invoke_only: bool=false) -> Dictionary:
	if invoke_only:
		var saved: Variant = physical.get("equipment523")
		if not saved is Dictionary: return {}
		var selected: Variant = saved.get("invoke_replacement")
		if not selected is Dictionary or selected.is_empty(): return {}
	var name: String = str(physical.get("name",""))
	var record: Variant = physical.get("record",{})
	if not record is Dictionary: return {}
	if record.is_empty(): record = fallback
	if record.is_empty() and world.has_method("_find_catalog_item_record"): record = world.call("_find_catalog_item_record",name)
	if not record is Dictionary or record.is_empty() or record.get("name") != name: return {}
	if physical.has("sourceId") and str(physical.sourceId) != str(record.get("sourceId","")): return {}
	var smith_scope: bool=scoped_rules.get("schema")==NATIVE_SMITH.SCHEMA
	var compact:bool=not scoped_rules.is_empty() and (store.pack.is_empty() or smith_scope)
	var rules:Dictionary=scoped_rules if compact else store.pack
	var original: Dictionary=NATIVE_SMITH.original_record(record) if smith_scope else record
	var is_native: bool = bool(record.get("source_m_native_item",false))
	if set_member_only and not compact and is_native and not _set_sources().has(NativeCatalog.whole(record.get("source_item_class_id"))):
		return {}
	# Keep the verified identity local to this call. Source and blessing used
	# to independently validate the same native record against the same owner.
	var native: Dictionary = {}
	if compact: native = NativeCatalog.resolve(rules,original)
	elif is_native: native = _native_identity(record)
	var source: int = int(native.get("source_id",0)) if compact or is_native else _source(record)
	if not preload("res://scripts/quests/source_dummy523.gd").item_id_evidence(source).is_empty():return {}
	if source <= 0 or bool(Common.item(rules,source).get("raw",{}).get("TestItem",false)): return {}
	var quantity: int = _quantity(physical)
	if quantity <= 0 or int(world.inventory.get(name,0)) < quantity: return {}
	var state: Variant = physical.get("equipment523",{})
	if not state is Dictionary: return {}
	# Main's ordinary blessing action updates host flags. A historical raw source
	# code must not hide that action or keep a removed host blessing active.
	var bless: int = NativeCatalog.processing_bless(record,physical,native) if compact or is_native else _bless_code(record,physical)
	if bless not in [1,2]: return {}
	if physical.has("quest_reward_receipt") and int(physical.quest_reward_receipt.bless_code_id) != bless: return {}
	var native_stack: bool = physical.has(NATIVE_STACK.RECEIPT) and (NATIVE_SMELT.known(source) or not NATIVE_SMITH.input(record).is_empty())
	if native_stack:
		var owned: Dictionary = NATIVE_STACK.proof(world,id)
		if owned.is_empty() or int(owned.remaining) != quantity: return {}
		if NATIVE_SMELT.known(source) and NATIVE_SMELT.kind(record).is_empty():return {}
	# The set resolver consumes only these fields. _equipped has already
	# checked the worn ID. Keep the ownership checks above for both views.
	if set_member_only or invoke_only:
		var combat := {"source_id":source,"instance_id":id,"level":int(physical.get("level",0)),"bless_code":bless,"equipped":true}
		if invoke_only: combat["state"] = {"invoke_replacement":state.invoke_replacement.duplicate(true)}
		return combat
	var worn: bool = false
	for equipped: Variant in world.equipped_items.values():
		if equipped is Dictionary and str(equipped.get("instance_id","")) == id: worn = true
	var locked: bool = bool(world.call("_item_locked",name,id)) if world.has_method("_item_locked") else false
	var info: Dictionary = {"source_id":source,"instance_id":id,"name":name,"level":int(physical.get("level",0)),"bless_code":bless,
		"element_type":int({"fire":1,"water":2,"wind":3,"earth":4}.get(str(physical.get("element","")),0)),"element_level":int(physical.get("element_level",0)),
		"state":state.duplicate(true),"record":record.duplicate(true),"equipped":worn,"locked":locked,"quantity":quantity,"amount":quantity,
		"quest_reward_receipt":physical.has("quest_reward_receipt")}
	if native_stack: info["native_stack"] = true
	for key: String in ["expires_unix","expiry_unix"]:
		if physical.has(key): info[key] = physical[key]
		elif record.has(key): info[key] = record[key]
	info["invoke_slots"] = [] if compact else SetInvoke.slot_options(store.pack,info)
	return info

func _quantity(physical: Dictionary) -> int:
	var record: Variant = physical.get("record",{})
	if physical.has(NATIVE_STACK.RECEIPT) and record is Dictionary and (NATIVE_SMELT.known(int(record.get("source_item_class_id",0))) or not NATIVE_SMITH.input(record).is_empty()):
		return _positive_integer(physical.get(NATIVE_STACK.QUANTITY,0))
	var a: int = _positive_integer(physical.get("source_reward_quantity",1))
	var b: int = _positive_integer(record.get("source_reward_quantity",a)) if record is Dictionary else a
	if a <= 0 or b <= 0: return -1
	if not physical.has("quest_reward_receipt") and physical.has("source_reward_quantity") and record is Dictionary and record.has("source_reward_quantity") and a != b: return -1
	if physical.has("quest_reward_receipt"):
		# Receipt quantity is the immutable original grant, not the remainder.
		# The shared owner updates only the top-level physical remainder. A
		# nested historical grant quantity and the receipt remain immutable.
		var receipt: Variant = physical.get("quest_reward_receipt")
		if not receipt is Dictionary or not record is Dictionary or receipt.get("schema") != 1: return -1
		if receipt.get("source_sha256") != store.pack.get("source_sha256"): return -1
		var item_id: int = _positive_integer(receipt.get("item_class_id"))
		var reward_id: int = _positive_integer(receipt.get("reward_id"))
		var granted: int = _positive_integer(receipt.get("quantity"))
		var quest_id: String = str(receipt.get("quest_id",""))
		var quest_number: String = quest_id.trim_prefix("m523:quest:")
		if item_id <= 0 or reward_id <= 0 or granted < a or a <= 0 or _source(record) != item_id: return -1
		if not quest_number.is_valid_int() or int(quest_number) <= 0 or quest_id != "m523:quest:" + str(int(quest_number)): return -1
		var receipt_bless: int = _positive_integer(receipt.get("bless_code_id"))
		if receipt_bless not in [1,2]: return -1
		if record.has("source_reward_id") and record.source_reward_id != reward_id: return -1
		if record.has("source_bless_code_id") and record.source_bless_code_id != receipt.bless_code_id: return -1
		return a
	return b

func _positive_integer(value: Variant) -> int:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value) != floorf(float(value)) or value < 1 or value > 9007199254740991: return 0
	return int(value)

# The immutable rules pack owns this negative filter. Replacing or merging
# the pack drops its indexes. A native identity can only resolve to its own
# ItemClassID. Even a matching ID must still pass the full _info checks.
func _set_sources() -> Dictionary:
	var pack: Dictionary = store.pack
	if not pack.has("_indexes"): pack["_indexes"] = {}
	var indexes: Dictionary = pack["_indexes"]
	const KEY := "ItemForItemSet.by_source"
	if not indexes.has(KEY):
		var sources: Dictionary = {}
		for member: Dictionary in Common.rows(pack,"ItemForItemSet"):
			sources[int(member.get("ItemClassID",0))] = true
		indexes[KEY] = sources
	return indexes[KEY]

func _equipped(world: Node, scoped_rules:Dictionary={}, set_members_only: bool=false, invokes_only: bool=false) -> Array:
	var out: Array = []
	var visited: Dictionary = {}
	for worn: Variant in world.equipped_items.values():
		if not worn is Dictionary: continue
		var id: String = str(worn.get("instance_id",""))
		if id.is_empty() or visited.has(id) or not world.item_instances.get(id) is Dictionary: continue
		visited[id] = true
		var info: Dictionary = _info(world,id,world.item_instances[id],worn,scoped_rules,set_members_only,invokes_only)
		if not info.is_empty(): out.append(info)
	return out

func _entries(world: Node) -> Array:
	var out: Array = []
	if store.pack.is_empty(): return out
	var reserved: Dictionary = {}
	var invalid_quantities: Dictionary = {}
	for key: Variant in world.item_instances:
		var physical: Variant = world.item_instances[key]
		if not physical is Dictionary: continue
		var name: String = str(physical.get("name",""))
		var quantity: int = _quantity(physical)
		if quantity <= 0: invalid_quantities[name] = true
		reserved[name] = int(reserved.get(name,0)) + maxi(1,quantity)
	for key: Variant in world.item_instances:
		var physical: Variant = world.item_instances[key]
		if not physical is Dictionary or invalid_quantities.has(str(physical.get("name",""))) or int(reserved.get(str(physical.get("name","")),0)) > int(world.inventory.get(str(physical.get("name","")),0)): continue
		if RETIRED.record(physical.get("record",{})):continue
		var info: Dictionary = _info(world,str(key),physical)
		if not info.is_empty() and not RETIRED.item(info.source_id): out.append(info)
	var candidates: Dictionary = {}
	var source_names: Dictionary = {}
	var owned_sources: Dictionary = {}
	for record: Dictionary in _catalog(world):
		var name: String = str(record.get("name",""))
		# Only owned inventory keys can expose a stack. Avoid opening thousands
		# of unrelated private detail shards for every quote/panel refresh; all
		# records for an owned name still participate in ambiguity checks below.
		if int(world.inventory.get(name,0)) <= 0: continue
		var source: int = _source(record)
		if source <= 0 or RETIRED.item(source) or _is_equipment(world,record): continue
		var bless: int = _bless_code(record)
		if bless not in [1,2]: continue
		var variant: String = _variant_key(source,bless)
		owned_sources[source] = true
		if not candidates.has(name): candidates[name] = {}
		if not candidates[name].has(variant): candidates[name][variant] = record
		elif not _same_catalog_identity(candidates[name][variant],record): candidates[name][variant] = {}
		if not source_names.has(variant): source_names[variant] = {}
		source_names[variant][name] = true
	# Preserve the existing global alias ambiguity guard, including registered
	# aliases with zero inventory. Only source IDs selected above need their
	# other variants checked against the owner; the hint grants no authority.
	for record: Dictionary in _catalog(world):
		var name: String = str(record.get("name",""))
		if int(world.inventory.get(name,0)) > 0: continue
		var hint: int = _source_hint(record)
		if not owned_sources.has(hint): continue
		var source: int = _source(record)
		if source <= 0 or RETIRED.item(source) or _is_equipment(world,record): continue
		var bless: int = _bless_code(record)
		if bless not in [1,2]: continue
		var variant: String = _variant_key(source,bless)
		if not source_names.has(variant): source_names[variant] = {}
		source_names[variant][name] = true
	for name: Variant in candidates:
		var definitions: Dictionary = candidates[name]
		if definitions.size() != 1: continue
		var variant: String = str(definitions.keys()[0])
		if invalid_quantities.has(str(name)) or source_names.get(variant,{}).size() != 1: continue
		var quantity: int = int(world.inventory.get(name,0)) - int(reserved.get(name,0))
		if quantity <= 0: continue
		var record: Dictionary = definitions[variant]
		if record.is_empty(): continue
		var source: int = _source(record)
		var bless: int = _bless_code(record)
		var stack_id: String = "stack:"+str(source)+("" if bless == 1 else ":bless:"+str(bless))
		var locked: bool = bool(world.call("_item_locked",str(name),"")) if world.has_method("_item_locked") else false
		out.append({"source_id":source,"instance_id":stack_id,"name":str(name),"level":0,"bless_code":bless,
			"element_type":0,"element_level":0,"state":{},"record":record.duplicate(true),"equipped":false,"locked":locked,"quantity":quantity,"amount":quantity,"virtual_stack":true,"invoke_slots":[]})
	return out

func _catalog(world: Node) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for source: Variant in [world.catalog_db.get("아이템",[]),world.item_db]:
		if not source is Array: continue
		for record: Variant in source:
			if record is Dictionary: records.append(record)
	return records

func _same_catalog_identity(a: Dictionary, b: Dictionary) -> bool:
	if a.is_empty() or b.is_empty() or bool(a.get("source_m_native_item",false)) != bool(b.get("source_m_native_item",false)): return false
	if bool(a.get("source_m_native_item",false)):
		for field: String in NativeCatalog.IDENTITY_FIELDS:
			if a.has(field) != b.has(field) or not NativeCatalog.same(a.get(field),b.get(field)): return false
		return true
	# Preserve legacy duplicates that differ only in display metadata, as before.
	return a.get("name") == b.get("name") and a.get("sourceId") == b.get("sourceId")

func _output_catalog(world: Node, source_ids: Dictionary = {}) -> Dictionary:
	var result: Dictionary = {"_built":true}
	for record: Dictionary in _catalog(world):
		if not source_ids.is_empty() and not source_ids.has(_source_hint(record)): continue
		var id: int = _source(record)
		var native: bool = bool(record.get("source_m_native_item",false))
		if id <= 0 or not native and bool(NATIVE_FIELDS.full(record).get("source_original_item",false)): continue
		var bless: int = _bless_code(record)
		if bless not in [1,2]: continue
		var key: String = _variant_key(id,bless) if native else "legacy:"+str(id)
		if result.has(key) and not _same_catalog_identity(result[key],record):
			result[key] = {}
		elif not result.has(key): result[key] = record
	return result

func _output_record(world: Node, id: int, indexed: Dictionary = {}, bless: int = 1) -> Dictionary:
	if not preload("res://scripts/quests/source_dummy523.gd").item_id_evidence(id).is_empty():return {}
	var candidates: Dictionary = indexed if not indexed.is_empty() else _output_catalog(world)
	var selected: Dictionary = candidates.get(_variant_key(id,bless),candidates.get("legacy:"+str(id),{}))
	if not selected.is_empty(): return selected.duplicate(true)
	var source: Dictionary = Common.item(store.pack,id)
	if source.is_empty() or str(source.get("name","")).is_empty() or bool(source.get("raw",{}).get("TestItem",false)): return {}
	return {"name":"[원본보상]"+str(source.name),"source":"lineagem_current523","source_snapshot":"current523","sourceId":"m523:item:"+str(id),
		"source_item_class_id":id,"source_original_item":true,"source_bless_code_id":bless,"source_reward_quantity":1,"source_reward_id":0,
		"desc":"미등록 원본 아이템: 실제 장비 효과는 카탈로그 등록 후 적용합니다."}

func _is_equipment(world: Node, record: Dictionary) -> bool:
	return not str(world.call("_enhancement_kind_for_record",record)).is_empty() if world.has_method("_enhancement_kind_for_record") else str(record.get("slot","")) in ["weapon","body","helmet","gloves","boots","cloak","ring","ring1","ring2","earring","offhand","necklace","belt"]

func _expiry_error(info: Dictionary, check_pack_schedule: bool=true) -> String:
	for key: String in ["expires_unix","expiry_unix"]:
		if info.has(key) and int(info[key]) > 0 and int(info[key]) <= _now(): return "이미 만료된 재료입니다."
	if not check_pack_schedule:return ""
	for row: Dictionary in Common.matching(store.pack,"ItemBonus",{"ItemClassID":int(info.source_id)}):
		if int(row.get("ItemClassID",0)) != int(info.source_id): continue
		var value: Dictionary = Common.bonus(store.pack,int(row.get("BonusID",0)))
		if value.get("name") != "DeleteTime": continue
		var raw: Dictionary = value.get("raw",{})
		# Unit162 Time values are not Unix seconds. Resolve each original value
		# independently; application target zero must never merge all schedules.
		var key: String = ""
		if int(raw.get("BonusApplicationTypeID",-1)) == 0 and int(raw.get("BonusApplicationTargetID",-1)) == 0 and int(raw.get("Value",0)) > 0: key = str(int(raw.Value))
		elif int(raw.get("BonusApplicationTypeID",-1)) == 298 and int(raw.get("Value",-1)) == 0 and int(raw.get("BonusApplicationTargetID",0)) > 0: key = str(int(raw.BonusApplicationTargetID))
		else: return "기간제 재료의 만료 표현을 확인할 수 없습니다. 원본 재료를 보존합니다."
		var schedules: Dictionary = policy.get("material_expiry_unix",{})
		if not schedules.has(key): return "기간제 재료의 만료 일정이 확인되지 않았습니다. 원본 재료를 보존합니다."
		if int(schedules[key]) <= _now(): return "이미 만료된 기간제 재료입니다."
	return ""

func _consume(inventory: Dictionary, physical: Dictionary, info: Dictionary, amount: int) -> String:
	var name: String = str(info.name)
	var id: String = str(info.instance_id)
	if amount < 1 or int(inventory.get(name,0)) < amount or int(info.quantity) < amount: return "보유 재료 수량이 변경되었습니다."
	if not bool(info.get("virtual_stack",false)):
		if not physical.get(id) is Dictionary: return "보유 재료 개체가 변경되었습니다."
		if physical[id].has("quest_reward_receipt"): return "원본 퀘스트 보상은 사용 영수증 연결 전 재료로 소비할 수 없습니다. 지급 기록과 잔여 수량을 보존합니다."
		if _quantity(physical[id]) != int(info.quantity): return "보유 재료 개체가 변경되었습니다."
		var remaining: int = int(info.quantity) - amount
		if remaining == 0: physical.erase(id)
		else:
			var entry: Dictionary = physical[id]
			var record: Dictionary = entry.get("record",{})
			if entry.has("source_reward_quantity"): entry["source_reward_quantity"] = remaining
			if record.has("source_reward_quantity"): record["source_reward_quantity"] = remaining
			if not entry.has("source_reward_quantity") and not record.has("source_reward_quantity"): return "물리 재료 묶음의 수량 계약이 없습니다."
	inventory[name] = int(inventory[name]) - amount
	if int(inventory[name]) == 0: inventory.erase(name)
	return ""

## What a quote asks for: target, materials, costs, chances and results. The
## size of a material's stack, the wallet and the rest of the bag change while
## hunting and are no term; _quote checks that they still pay.
static func _agreed(q: Dictionary) -> Dictionary:
	var terms: Dictionary = q.duplicate()
	for key: String in ["_quest_step","_native_smelt_requests","_output_records"]: terms.erase(key)
	terms["_materials"] = (q.get("_materials",[]) as Array).map(func(info: Dictionary) -> Dictionary:
		var item: Dictionary = info.duplicate()
		item.erase("quantity"); item.erase("amount")
		return item)
	return terms

## Quote -> commit change check of what _agreed does not hold: worn gear, locks,
## the policy and the catalogs, which only grow by appending.
func _fingerprint(world: Node, action: Dictionary={}, native_smith: bool=false) -> int:
	if native_smith:
		# Re-quote validates both exact inputs again (_agreed).
		var ids: Array=[str(action.target_id),str(action.material_ids[0])]
		var inputs: Array=[]
		for id: String in ids:
			var name: String=str(world.item_instances.get(id,{}).get("name",""))
			inputs.append([name,world.call("_item_locked",name,id),world.call("_item_locked",name)])
		return hash([inputs,world.equipped_items,world.ui_preferences.get("patch523_source_clock_offset_minutes",540),policy])
	return hash([world.equipped_items,world.ui_preferences.get("item_locks",{}),(world.catalog_db.get("아이템",[]) as Array).size(),world.item_db.size(),policy,store.sha256])

func _saved_candidate(world: Node, staged: Dictionary) -> bool:
	if not world.has_method("save_path"): return false
	var path: String = str(world.call("save_path"))
	if not FileAccess.file_exists(path): return false
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not saved is Dictionary: return false
	for key: String in staged:
		if saved.get(key) != JSON.parse_string(JSON.stringify(staged[key])): return false
	return true

func _disk_stamp(world: Node) -> String:
	if not world.has_method("save_path"): return "no-save-path"
	var path: String = str(world.call("save_path"))
	if not FileAccess.file_exists(path): return "missing"
	var file: FileAccess = FileAccess.open(path,FileAccess.READ)
	if file == null: return "unreadable"
	file.close()
	return FileAccess.get_sha256(path)

static func _now() -> int:
	return int(Time.get_unix_time_from_system())

func _host_blocker(world: Node) -> String:
	for property: Dictionary in world.get_property_list():
		var name: String = str(property.get("name",""))
		if name == "source_save_blocked" and bool(world.get(name)): return "원본 맵 저장 보호 중에는 가공할 수 없습니다."
		if name == "migration_pointer_error" and not str(world.get(name)).is_empty(): return "이전 저장 선택 기록을 먼저 확인하세요."
		if name == "patch523_npc_spells":
			var status: Variant = world.get(name)
			if status != null and status.has_method("blocks") and bool(status.call("blocks","CannotUseItem")): return "현재 상태에서는 아이템을 사용할 수 없습니다."
	return ""
