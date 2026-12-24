extends RefCounted
## The debuffs on the player as the player sees them: one list for the HUD's
## ListView_DBuff and for 버프 정보's 디버프 tab, and the one publish after that
## list changed. Main asks frame() once per frame; it compares two change
## counters and reads nothing else until a debuff lands or ends, so several
## changes in one frame are one publish.
const Rows = preload("res://scripts/resources/current523_definition_rows.gd")
## player.gd status timer -> [its state's name, the BuffClass whose ON icon the
## HUD shows]. 스턴, 사일런스, 홀드 and 중독 are the rows every ordinary monster
## stun, silence, hold and poison shares one icon with. A bare fear or bleed has
## none: the 공포 rows carry different icons, and so do the two rows that say 출혈
## 상태 (a gunner's skill and 플링), neither of them a monster's bleed.
const STATUS: Dictionary = {"stun":["스턴", 86], "silence":["사일런스", 9], "hold":["홀드", 87], "fear":["공포", 0], "poison":["중독", 88], "bleed":["출혈", 0]}
## BuffBonus flags that stop moving, attacking, casting or using items.
const LOCKS: Array[String] = ["CannotMove", "CannotAttack", "CannotCastSpell", "CannotCastSkill", "CannotUseItem", "Stunned"]
## BuffBonus number -> the shown stats it is part of (_character_stats_snapshot).
const SHOWN: Dictionary = {"MeleeHit":["melee_accuracy"], "RangeHit":["ranged_accuracy"], "MagicHit":["magic_accuracy"],
	"MeleeDamage":["melee_damage"], "RangeDamage":["ranged_damage"], "ArmorClassBonus":["ac"], "ArmorClass":["ac"], "MagicResist":["mr"],
	"RangeEvasion":["er"], "DamageReduction":["damage_reduction"], "MoveSpeedDecrease":["move_speed_bonus"], "AttackSpeedBonus":["attack_speed_bonus", "attack_interval"]}

var _seen_buffs: int = 0
var _seen_status: int = 0
var _rows: Array = []
var _modifiers: Dictionary = {}
var _clock: float = 0.0
## Diagnostics: list, stat and seconds publishes.
var counts: Dictionary = {"lists":0, "stats":0, "seconds":0}

func frame(world: TwilightWorld, delta: float) -> void:
	if world.patch523_npc_spells.player_changes != _seen_buffs or world.player.status_changes != _seen_status: _publish(world)
	elif not _rows.is_empty():
		_clock -= delta
		if _clock <= 0.0: _publish_seconds(world)

func _publish(world: TwilightWorld) -> void:
	var service: RefCounted = world.patch523_npc_spells
	_seen_buffs = service.player_changes
	_seen_status = world.player.status_changes
	var had: bool = not _rows.is_empty()
	_rows = rows(world)
	if had or not _rows.is_empty():
		counts.lists += 1
		world.hud.publish_debuffs(_rows)
	_schedule()
	var keys: Array[String] = []
	for number: String in SHOWN:
		var value: float = service.modifier(number)
		if value == float(_modifiers.get(number, 0.0)): continue
		_modifiers[number] = value
		for key: String in SHOWN[number]:
			if not keys.has(key): keys.append(key)
	if not keys.is_empty() and world.publish_debuff_stats(keys): counts.stats += 1

func _publish_seconds(world: TwilightWorld) -> void:
	for row: Dictionary in _rows:
		var left: float = _remaining(world, row)
		if left <= 0.0: # Taken away without its owner's change counter.
			_publish(world)
			return
		row.effect.remaining = left
	counts.seconds += 1
	world.hud.publish_debuff_seconds(_rows)
	_schedule()

static func _remaining(world: TwilightWorld, row: Dictionary) -> float:
	if row.effect.has("buff_id"): return float(world.patch523_npc_spells.player_buffs.get(row.effect.buff_id, {}).get("remaining", 0.0))
	return float(world.player.get(row.effect.player_status))

## The next look is when the debuff that ends first shows another second.
func _schedule() -> void:
	var least: float = INF
	for row: Dictionary in _rows: least = minf(least, float(row.effect.remaining))
	_clock = fposmod(least, 1.0) + 0.002 if is_finite(least) else 0.0

## [{"key", "effect", "kind"}] of the debuffs on the player. A timer whose state a
## listed BuffClass effect already shows is left out. Order: BuffListPriority,
## the smaller first, then as they landed. The tables do not state the direction
## (추정): the permanent rows (랭크, 혈맹, 성향치) hold the largest numbers.
static func rows(world: Object) -> Array:
	var effects: Array = monster_effects(world, false)
	var player: Variant = world.get("player") if world != null else null
	var found: Array = []
	if is_instance_valid(player):
		for kind: String in STATUS:
			var left: Variant = player.get(kind + "_remaining")
			var state: String = STATUS[kind][0]
			if left == null or float(left) <= 0.0 or effects.any(func(row: Dictionary) -> bool: return row.kind == kind or row.key == state): continue
			var effect: Dictionary = {"remaining":float(left), "desc":"", "player_status":kind + "_remaining"}
			var source: Dictionary = Rows.row("BuffClass", STATUS[kind][1]) if STATUS[kind][1] > 0 and not Rows.not_installed() else {}
			if not source.is_empty(): effect.merge({"source_buff_class":source, "source_snapshot":"patch523"})
			found.append({"key":state, "effect":effect, "kind":kind})
	found.append_array(effects)
	var order: Array = []
	for index: int in found.size(): order.append([int(found[index].effect.get("source_buff_class", {}).get("BuffListPriority", 5)), index])
	order.sort()
	return order.map(func(place: Array) -> Dictionary: return found[place[1]])

## The original BuffClass effects monsters put on the player (good or not) that
## the original shows in a list.
static func monster_effects(world: Object, good: bool) -> Array:
	var service: Variant = world.get("patch523_npc_spells") if world != null else null
	if not service is Object or not service.get("player_buffs") is Dictionary: return []
	var found: Array = []
	for id: Variant in service.player_buffs:
		var buff: Variant = service.player_buffs[id]
		if not buff is Dictionary: continue
		var source: Dictionary = service.catalog.row("BuffClass", int(id))
		if source.is_empty() or bool(source.get("IsGood", false)) != good or source.get("IsShownBuffIcon", true) == false or source.get("IsHide", false) == true: continue
		var name: String = title(source)
		var key: String = name
		if found.any(func(row: Dictionary) -> bool: return row.key == key): key = "%s #%d" % [name, int(id)]
		found.append({"key":key, "kind":str(buff.get("kind", "")), "effect":{"display_name":name, "remaining":float(buff.get("remaining", 0.0)), "desc":desc(int(source.get("EffectDescID", 0))),
			"source_buff_class":source, "source_snapshot":"patch523", "buff_id":int(id), "npc_values":buff.get("values", {})}})
	return found

static func title(source: Dictionary) -> String:
	var name: String = desc(int(source.get("DescID", 0)))
	return name if not name.is_empty() else str(source.get("Name", source.get("ID", "")))

static func desc(id: int) -> String:
	if id <= 0: return ""
	var found: Array[Dictionary] = Rows.related("DescData_Korean", "ID", id)
	return str(found[-1].get("Description", "")).replace("\r\n", "\n") if not found.is_empty() else ""
