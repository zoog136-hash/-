extends RefCounted
## Pays a spell whose whole cost is receipted original stacks (AUTO 네이쳐스
## 블레싱: 5 정령옥 each cast) with its MP and HP in one checked save, by the
## rules of current523_native_stack.spend_original_skill_materials. Only the
## stacks it spends are copied: every other bag entry stays the live one, so
## the proofs, the seal and the save recognise it without comparing whole
## records. That owner still pays every other cost (quest stacks, plain
## materials, ammunition).
const STACK = preload("res://scripts/loot/current523_native_stack.gd")
const SNAPSHOT = preload("res://scripts/save/owned_snapshot.gd")

static func handles(plan: Dictionary) -> bool:
	var requests: Array = plan.get("physical_materials", [])
	return not requests.is_empty() and plan.get("spent", {}).is_empty() and plan.get("physical_ammo", {}).is_empty() \
		and requests.all(func(request: Variant) -> bool: return request is Dictionary and request.has(STACK.RECEIPT))

static func pay(world: Node, skill: Dictionary, plan: Dictionary) -> Dictionary:
	if world.original_skills == null or world.original_skills.material_plan(skill) != plan: return STACK._failure("현재 실제 스킬 재료 견적·소지 선택 변경")
	if STACK.save_paused(): return STACK._failure(STACK.REFUSED_SAVE)
	if STACK.busy or world.quest_service.save_blocked or not str(world.patch523_owner_state_problem).is_empty() or world.hp <= 0 or not world._patch523_item_allowed(): return STACK._failure("원문 스킬 재료 소비 저장 보호 중")
	var mp_cost: Variant = skill.get("mp", 0)
	var hp_cost: Variant = skill.get("hp", 0)
	if not STACK.integer(mp_cost) or not STACK.integer(hp_cost) or world.mp < int(mp_cost) or world.hp <= int(hp_cost): return STACK._failure("기존 스킬 MP·HP 비용 미충족")
	var paid: Dictionary = STACK.stage_debit(world, plan.physical_materials, true)
	if not paid.get("ok", false): return paid
	var payload: Dictionary = paid.overrides
	# No per-cast journal row: the debited physical quantities are the result.
	var state: Dictionary = payload.consumable_state
	state.erase(STACK.SKILL_MATERIAL_USES)
	payload["mp"] = int(world.mp) - int(mp_cost)
	payload["hp"] = int(world.hp) - int(hp_cost)
	STACK.busy = true
	STACK._candidate_kind = "skill_material_use"
	STACK._candidate = SNAPSHOT.copy_sharing_locked(payload)
	var saved: Error = world._save_game(true, payload)
	STACK._candidate = {}
	STACK._candidate_kind = ""
	STACK.busy = false
	if saved != OK: return STACK._failure(STACK.refused_save(world, "원문 스킬 재료 저장 결과 미확정 · 정상 불러오기 전 재시전 중지"))
	world.inventory = payload.inventory
	world.item_instances = payload.item_instances
	world.mp = int(payload.mp)
	world.hp = int(payload.hp)
	world.consumable_service.import_state(state)
	world.deferred_save.cancel()
	return {"handled":true, "ok":true, "saved":true}
