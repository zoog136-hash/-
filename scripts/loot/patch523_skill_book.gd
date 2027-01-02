extends RefCounted
## Consumer contract only. PR245 owns the loaded source spell adapter and engine.
const ROWS = preload("res://scripts/resources/current523_definition_rows.gd")
const TEXT = preload("res://scripts/ui/use_refusal_text.gd")
static func resolve(adapter: Object, spec: Dictionary) -> Dictionary:
	if adapter == null: return {}
	var profiles: Variant = adapter.get("profiles")
	var bindings: Variant = adapter.get("bindings")
	if not profiles is Dictionary or not bindings is Dictionary: return {}
	var matches: Array[Dictionary] = []
	var held: bool = adapter.has_method("profile_of")
	var keys: Array = profiles.keys()
	if held: keys.append_array(adapter._folded.keys().filter(func(id: String) -> bool: return not profiles.has(id)))
	for key: String in keys:
		var binding: Dictionary = bindings.get("skills",{}).get(key,{})
		if int(binding.get("spell_id",-1)) != int(spec.get("spell_class_id",-2)): continue
		if binding.get("row_sha256") != spec.get("source_spell_row_sha256"): continue
		var profile: Dictionary = adapter.glance(key) if held else profiles[key]
		if profile.get("row_json","") != spec.get("source_spell_row_json",null): continue
		if str(profile.row_json).sha256_text() != spec.get("source_spell_row_sha256"): continue
		if profile.get("row",{}) != spec.get("source_spell_class",{}): continue
		matches.append({"local_skill_id":key,"profile":profile})
	if matches.is_empty() and adapter.has_method("elven_gravity_book"):
		var gravity: Dictionary = adapter.elven_gravity_book(spec)
		if not gravity.is_empty(): return gravity
	if matches.is_empty() and adapter.has_method("source_built_book"):
		# 혈맹 상인 글로잉 오라 1·2·3단계 / 셋팅 업 (SpellClass 377, 378, 30941,
		# 17694): no compiled binding; the skill is the original spell built
		# from its own rows (clan_book_spells523, decision 2026-12-10). The
		# former route to same-named TWILIGHT skills (#1115) is removed.
		return adapter.source_built_book(spec)
	return matches[0] if matches.size() == 1 else {}

static func _adapter(catalog: Object) -> Object:
	for property: Dictionary in catalog.get_property_list():
		if property.name == "source523": return catalog.get("source523")
	return null

static func source_limit_problem(world: Node, spec: Dictionary) -> String:
	var class_id: int = world.BASE508.source_class_id(world.job_class)
	var ordinary: Array[Dictionary] = []
	for row: Dictionary in spec.get("source_learn_limits",[]):
		if int(row.get("ClassID",-1)) == class_id and not row.get("IsTutorialSpell",true): ordinary.append(row)
	if ordinary.is_empty(): return "원본 스킬서 학습 직업 조건 불일치"
	if spec.get("source_spell_group_mastery_required",false):
		# The original IsRequireSpellGroupMastery spell (e.g. an elf's fire
		# spirit book) is learned in its own spell group, as the skill window
		# already requires (spell_group_conversion.allows).
		var groups: Variant = world.get("spell_group_conversion")
		if groups == null or not str(groups.problem).is_empty() or not groups.members.has(int(spec.get("spell_class_id",0))): return "원본 스펠 그룹 마스터리 조건 · 학습 엔진 지원 확인 필요"
		if not groups.current_groups().has(int(groups.members[int(spec.spell_class_id)].get("SpellGroupID",-1))): return "원본 스펠 그룹(계열) 조건 불일치 · 계열을 바꾼 뒤 학습하세요 (직업 조건)"
	for row: Dictionary in ordinary:
		# TWILIGHT 근사: a LimitBuffCardID row holds while that card is owned (card_requirement523).
		if int(row.get("CharacterPolymorphGradeID",0)) != 0 or not preload("res://scripts/cards/card_requirement523.gd").satisfied(world,int(row.get("LimitBuffCardID",0))): continue
		if world.level >= int(row.get("CharacterMinLevel",0)): return ""
	return "원본 스킬서 레벨·변신·선행 카드 학습 조건 미충족 또는 미지원"

## Original 523 learn refusals (ErrorMessage, ProtocolID 210: ErrorCode 21 ->
## UIErrorTextID 521, 26 -> 571, 27 -> 581), with the sentence kept for a
## missing definition archive.
const LEARN_CLASS := ["UIErrorTextData_Korean", 521, "배울 수 없는 스펠입니다. 이미 배웠거나 레벨 및 클래스 조건이 맞는지 확인해주세요."]
const LEARN_LEVEL := ["UIErrorTextData_Korean", 571, "레벨이 부족하여 사용할 수 없습니다."]
const LEARN_ATTRIBUTE := ["UIErrorTextData_Korean", 581, "현재 속성 상태에서는 배울 수 없습니다."]

## The player sentence for a book source_limit_problem() refuses (phone report
## 2026-12-11: a 정령의 수정 bought at the 거래소 "doesn't get learned"; the
## screen showed only the generic "해당 아이템을 사용할 수 없습니다."). It is the
## original refusal sentence with what the original rows ask for: the spell's
## spirit school (SpellGroup DescID) against the character's current one, or
## the SpellLearnLimit CharacterMinLevel against the current level. Empty when
## the book is not refused, or for a refusal with no such reading (the
## caller's own wording stays). The book itself is never spent here.
static func player_refusal(world: Node, spec: Dictionary) -> String:
	var problem: String = source_limit_problem(world,spec)
	if problem.is_empty(): return ""
	var spell: Dictionary = spec.get("source_spell_class",{}) if spec.get("source_spell_class") is Dictionary else {}
	var spell_name: String = str(ROWS.row("DescData_Korean",int(spell.get("DescID",0))).get("Description","")).strip_edges()
	var label: String = spell_name+": " if not spell_name.is_empty() else ""
	var class_id: int = world.BASE508.source_class_id(world.job_class)
	var ordinary: Array[Dictionary] = []
	for row: Dictionary in spec.get("source_learn_limits",[]):
		if int(row.get("ClassID",-1)) == class_id and not row.get("IsTutorialSpell",true): ordinary.append(row)
	if ordinary.is_empty(): return TEXT.original(LEARN_CLASS)
	if problem.begins_with("원본 스펠 그룹(계열) 조건 불일치"):
		var groups: Object = world.get("spell_group_conversion")
		var wanted: String = _group_name(int(groups.members[int(spec.spell_class_id)].get("SpellGroupID",-1)))
		var current: String = _group_name(int(groups.current_group()))
		if wanted.is_empty(): return TEXT.original(LEARN_ATTRIBUTE)
		# Every dragon's group reads "용언": told apart by its dragon.
		var dragon: String = str(groups.DRAGONS.get(int(groups.members[int(spec.spell_class_id)].SpellGroupID),""))
		if not dragon.is_empty():
			var held: Array = groups.current_groups().filter(func(id: int) -> bool: return groups.DRAGONS.has(id)).map(func(id: int) -> String: return groups.DRAGONS[id])
			return "%s (%s%s의 용언%s · 스킬 창의 각성에서 바꿀 수 있습니다)" % [TEXT.original(LEARN_ATTRIBUTE),label,dragon," · 현재 "+", ".join(held) if not held.is_empty() else ""]
		return "%s (%s%s 계열 정령 마법%s)" % [TEXT.original(LEARN_ATTRIBUTE),label,wanted," · 현재 "+current+" 계열" if not current.is_empty() else ""]
	var needed: int = -1
	for row: Dictionary in ordinary:
		if int(row.get("CharacterPolymorphGradeID",0)) != 0 or not preload("res://scripts/cards/card_requirement523.gd").satisfied(world,int(row.get("LimitBuffCardID",0))): continue
		if needed < 0 or int(row.get("CharacterMinLevel",0)) < needed: needed = int(row.get("CharacterMinLevel",0))
	if needed > int(world.level): return "%s (%s습득 가능 레벨 %d · 현재 %d)" % [TEXT.original(LEARN_LEVEL),label,needed,int(world.level)]
	return ""

static func _group_name(group_id: int) -> String:
	var group: Dictionary = ROWS.row("SpellGroup",group_id) if group_id > 0 else {}
	return str(ROWS.row("DescData_Korean",int(group.get("DescID",0))).get("Description","")).strip_edges() if not group.is_empty() else ""

static func use(world: Node, record: Dictionary, spec: Dictionary) -> bool:
	var problem: String = source_limit_problem(world,spec)
	if not problem.is_empty():
		var shown: String = player_refusal(world,spec)
		world.hud.show_message(shown if not shown.is_empty() else problem+" · 스킬서 보존")
		return false
	if world.original_skills == null: return false
	var catalog: Object = world.original_skills.catalog
	var identity: Dictionary = resolve(_adapter(catalog),spec)
	if identity.is_empty():
		world.hud.show_message("PR245 원본 주문 ID·정의 SHA 일치 연결 필요 · 스킬서 보존")
		return false
	var skill_id: String = str(identity.local_skill_id)
	var skill: Dictionary = catalog.record_for(skill_id)
	if skill.get("id") != skill_id: return false
	problem = catalog.reason(skill,true)
	if not problem.is_empty():
		world.hud.show_message(problem+" · 스킬서 보존")
		return false
	var inventory: Dictionary = world.inventory.duplicate(true)
	var item_name: String = str(record.name)
	if int(inventory.get(item_name,0)) < 1: return false
	inventory[item_name] = int(inventory[item_name])-1
	if int(inventory[item_name]) == 0: inventory.erase(item_name)
	var staged: Dictionary = catalog.export_state()
	staged.learned[skill_id] = 1
	var consumables: Dictionary = world.consumable_service.export_state()
	if not consumables.has("source_skill_book_receipts"): consumables["source_skill_book_receipts"] = []
	consumables.source_skill_book_receipts.append({"source_snapshot":"patch523","item_class_id":int(record.source_item_class_id),"card_id":int(spec.card_id),"spell_class_id":int(spec.spell_class_id),"spell_row_sha256":str(spec.source_spell_row_sha256),"local_skill_id":skill_id,"cannot_swap":bool(spec.get("buff_card_cannot_swap",false)),"cannot_stack_card":bool(spec.get("cannot_stack_card",false))})
	if world._save_game(true,{"inventory":inventory,"original_skill_state":staged,"consumable_state":consumables}) != OK:
		world.hud.show_message("스킬서 학습 저장 실패 · 아이템과 학습 상태 보존")
		return false
	world.inventory = inventory
	world.consumable_service.import_state(consumables)
	catalog.import_state({"original_skill_state":staged})
	world.original_skills.refresh_buffs_after_learning(skill_id)
	world._refresh_speed_modifiers()
	world.hud.refresh_inventory(world.inventory)
	world._update_hud("patch523_skill_book.use")
	world.hud.show_message(str(skill.name)+" 습득 · 원본 주문 #"+str(int(spec.spell_class_id)))
	return true
