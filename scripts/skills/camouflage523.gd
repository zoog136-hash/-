extends RefCounted
## 카므플라주 (SpellClass 96682 -> BuffClass 79032): what the shared self buff
## does not cover. The rows: SpellChangeCasterShape with SpecialSpriteID and
## SpecialNameDesc (the look and the name of the target), CastRange 8,
## StopActionByTargetting (who is after the player stops), ResetTarget (the
## player's own choice is cleared, as in 세인트 스턴 "선택 대상 초기화"), FinalSpell
## 97432 -> 80562 (no pickup for 10 s after the end). Its text: "스킬 사용
## 불가(버프 제외)". The flags of 79032 (MP, end by attack or hit, CannotLoot, speed)
## belong to the buff itself.
## An aggressive monster may notice the player again: the row that forbids it
## (NpcTendencyToPassive) is on 쉐도우 하이딩, not here.
const VIEW = preload("res://scripts/skills/camouflage_view523.gd")
const MARK: String = "disguise523"
const NO_RULE: Dictionary = {}
const SPELL_BUFF: int = 2
const STRIKES: Array[String] = ["attack", "status", "turn_undead"]
var _service: WeakRef
var _view: VIEW = null
var _rules: Dictionary[String, Dictionary] = {}

func _init(service: Object) -> void:
	_service = weakref(service)

## The rows of a disguise spell, {} for any other. Read once per skill.
func rule(skill: Dictionary) -> Dictionary:
	var id: String = str(skill.get("id", ""))
	if not _rules.has(id): _read(id)
	return _rules.get(id, NO_RULE)

func _read(id: String) -> void:
	var source523: Variant = _service.get_ref().catalog.source523
	if source523 == null or source523.SOURCE_ROWS.not_installed(): return
	_rules[id] = {}
	var spell: int = int(source523.bindings.get("skills", {}).get(id, {}).get("spell_id", 0))
	if spell <= 0 or source523._spell_value(spell, "SpellChangeCasterShape") != 1: return
	var result: Dictionary = {"cells":int(source523.SOURCE_ROWS.row("SpellClass", spell).get("CastRange", 0)), "release":false, "reset":false, "after":{}}
	for entry: Dictionary in source523.buff_data(source523._spell_value(spell, "BuffClassID")).get("bonuses", []):
		match str(entry.type.get("Name", "")):
			"StopActionByTargetting": result.release = int(entry.bonus.Value) == 1
			"ResetTarget": result.reset = int(entry.bonus.Value) == 1
			"FinalSpell":
				var after: Dictionary = source523.follow_chain(int(entry.bonus.Value), 0, {})
				if str(after.get("effect", "")) == "self_buff": result.after = after
	_rules[id] = result

func active() -> bool:
	return is_instance_valid(_view) and _view.running()

func refuses(skill: Dictionary) -> bool:
	if not active(): return false
	if str(skill.get("mode", "")) in STRIKES: return true
	var row: Dictionary = _service.get_ref().catalog.source523.profiles.get(str(skill.id), {}).get("row", {})
	return int(row.SpellCategoryID) != SPELL_BUFF if row.has("SpellCategoryID") else str(skill.get("mode", "")) not in ["buff", "counter", "stealth"]

## The monster to look like is settled before anything is paid.
func cast(skill: Dictionary, manual: bool, commit: Callable) -> bool:
	if not manual: return false # never by AUTO
	var service: Object = _service.get_ref()
	var world: Node = service.world
	var plan: Dictionary = rule(skill)
	var target: TwilightMonster = world._skill_target(0.0, int(plan.cells))
	if not is_instance_valid(target) or target.dead:
		world.hud.show_message(service._target_refusal(skill))
		return false
	if bool(target.get_meta("is_player_combatant", false)):
		world.hud.show_message("몬스터만 지정할 수 있습니다")
		return false
	if not commit.call(): return false
	var buff: Variant = world.active_skill_buffs.get(str(skill.name))
	if not buff is Dictionary: return true
	drop()
	_view = VIEW.new()
	buff[MARK] = _view.get_instance_id()
	_view.begin(service, skill, plan.after, target)
	world.player.add_child(_view)
	if plan.release: release_pursuers(world)
	if plan.reset:
		if is_instance_valid(world.world_interactions): world.world_interactions.clear_selection()
		world.selected_monster = null
		world.auto_target = null
	return true

## Everyone who is after the player lets go once. `stops`: a strike already
## begun is broken off too (카므플라주 only: no row or text of the other spells
## says so, and a boss would lose the reuse time it has paid).
static func release_pursuers(world: Node, stops: bool = true) -> void:
	for monster: Node in world.monsters_root.get_children():
		if not monster is TwilightMonster or monster.dead: continue
		if bool(monster.get_meta("is_player_combatant", false)):
			if monster.get("foe_kind") == "player": monster.foe = null; monster.foe_kind = ""
			continue
		monster.aggro_remaining = 0.0
		monster.taunt_remaining = 0.0
		if monster._boss_foes != null: monster._boss_foes.hits.erase(monster._boss_foes.PLAYER)
		if monster.ai_user_foe != null: continue
		if stops: monster.motion.cancel_attack()
		monster._stop_chasing_concealed_player()

## The player's own look back at once, without what follows the end (a load).
func drop() -> void:
	if is_instance_valid(_view): _view.drop()
	_view = null
