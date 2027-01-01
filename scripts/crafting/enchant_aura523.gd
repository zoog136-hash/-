extends RefCounted
## 강화 단계 오라 발동 (InvokeOption type 38 Aura_Spell, 사용자 결정 2026-12-08
## "강화단계마법 구현"). While the item is worn its Param1 spell is cast again
## every SpellClass CastDelay:
##   글루딘의 환희 (#113004 글루딘의 신속): self buff, MoveSpeedBonus +50% for
##     SpellBuffDuration 10 s every 30 s (the chained 충돌 무시 buff has no
##     TWILIGHT receiver and is left out),
##   기르타스 유일 무기 (#119941 데스 락 -> #119951): every 40 s, up to
##     SampleTargetMaxCount 4 monsters within TargetAreaRadius 9 cells, each hit
##     at SpellHitProbabilityBase 55%, are slowed by MoveSpeedPercentDecrease 70%
##     for SpellDebuffMinDuration 4 s (monster.apply_slow; CannotCastSpells,
##     CannotTeleport and CannotUseItem have no monster receiver). Param3 1
##     ("시전 가능한지 체크") waits until a target is in range;
##     CannotUseSafetyZone keeps it quiet in a safe zone.
## Self buff values reach world._active_item_buff_total through buff_value().
## Read at runtime from the definition rows; the baked models are unchanged.
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const DEFENCE = preload("res://scripts/crafting/defence_spell523.gd")
const RECEIVERS = preload("res://scripts/loot/equipment_buff523.gd")
const TYPE_ID := 38
const PER_MILLION := 1000000.0
static var _rows: Dictionary = {}
static var _spells: Dictionary = {}
## world instance id -> {"cooldowns":{key:seconds}, "buffs":{key:{remaining,values}}, "scan":seconds, "active":[]}
static var _state: Dictionary = {}
static var fired: Array[Dictionary] = []

static func _whole(value: Variant) -> bool:
	return (value is int or (value is float and value == floorf(value)))

static func _values(spell_id: int) -> Dictionary:
	var values: Dictionary = {}
	for link: Dictionary in SOURCE.related("SpellBonus", "SpellClassID", spell_id):
		if int(link.get("MinSpellLevel", 0)) > 1: continue
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		if bonus.is_empty() or not _whole(bonus.get("Value")): continue
		values[str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", ""))] = int(bonus.Value)
	return values

static func _buff_values(buff_id: int) -> Dictionary:
	var out: Dictionary = {}
	for link: Dictionary in SOURCE.related("BuffBonus", "BuffClassID", buff_id):
		var bonus: Dictionary = SOURCE.row("Bonus", int(link.get("BonusID", -1)))
		if bonus.is_empty() or not _whole(bonus.get("Value")): continue
		var name: String = str(SOURCE.row("BonusType", int(bonus.get("BonusTypeID", -1))).get("Name", ""))
		out[name] = int(out.get(name, 0)) + int(bonus.Value)
	return out

## {"self":{key:value}, "duration", "debuff":{slow, duration, radius, count, chance}, "cast_delay", "safety"} or {}.
static func spell(id: int) -> Dictionary:
	var key: String = "%s|%d" % [SOURCE.verified_key(), id]
	if _spells.has(key): return _spells[key]
	var out: Dictionary = {}
	var raw: Dictionary = SOURCE.row("SpellClass", id) if id > 0 else {}
	if not raw.is_empty() and raw.get("TestSpell") == false and int(raw.get("TargettingTypeID", -1)) == 1 and int(raw.get("CastDelay", 0)) > 0:
		var values: Dictionary = _values(id)
		var self_values: Dictionary = {}
		if values.has("BuffClassID") and int(values.get("SpellBuffDuration", 0)) > 0 and int(raw.get("TargetKindID", -1)) == 2:
			var buff: Dictionary = _buff_values(int(values.BuffClassID))
			for name: String in buff:
				if RECEIVERS.RECEIVERS.has(name) and int(buff[name]) > 0:
					var receiver: Array = RECEIVERS.RECEIVERS[name]
					self_values[str(receiver[0])] = int(buff[name]) / int(receiver[1])
		var debuff: Dictionary = {}
		var next_id: int = int(values.get("NextSpellClassID", 0))
		if next_id > 0:
			var next: Dictionary = SOURCE.row("SpellClass", next_id)
			var after: Dictionary = _values(next_id)
			if not next.is_empty() and int(next.get("TargetAreaRadius", 0)) > 0 and after.has("BuffClassID"):
				var slow: int = int(_buff_values(int(after.BuffClassID)).get("MoveSpeedPercentDecrease", 0))
				var duration: int = int(after.get("SpellDebuffMinDuration", 0))
				if slow > 0 and duration > 0:
					debuff = {"slow": clampf(float(slow) / PER_MILLION, 0.0, 0.8), "duration": float(duration), "radius": int(next.TargetAreaRadius),
						"count": maxi(1, int(after.get("SampleTargetMaxCount", 1))), "chance": clampi(int(after.get("SpellHitProbabilityBase", 1000000)), 0, 1000000)}
		if not self_values.is_empty() or not debuff.is_empty():
			out = {"id": id, "name": str(raw.get("Name", "")), "self": self_values, "duration": float(values.get("SpellBuffDuration", 0)), "debuff": debuff,
				"cast_delay": float(raw.CastDelay) / 1000.0, "safety": int(values.get("CannotUseSafetyZone", 0)) == 1}
	if _spells.size() >= 512: _spells.clear()
	_spells[key] = out
	return out

## [{option, spell}] Aura_Spell rows of one item at one level/bless.
static func item_options(item_class_id: int, level: int, bless: int) -> Array:
	var key: String = "%s|%d|%d|%d" % [SOURCE.verified_key(), item_class_id, level, bless]
	if _rows.has(key): return _rows[key]
	var out: Array = []
	var seen: Dictionary = {}
	for group: int in DEFENCE.groups(item_class_id):
		var rows: Array[Dictionary] = SOURCE.related("ItemEnchantBonus", "ItemEnchantBonusGroupID", group)
		var codes: Dictionary = {}
		for row: Dictionary in rows: codes[int(row.get("BlessCode", -1))] = true
		var code: int = bless if codes.has(bless) else 0
		for row: Dictionary in rows:
			if int(row.get("EnchantLevel", -1)) != level or int(row.get("BlessCode", -1)) != code or not _whole(row.get("BonusID")): continue
			var bonus: Dictionary = SOURCE.row("Bonus", int(row.BonusID))
			if bonus.is_empty() or not _whole(bonus.get("BonusTypeID")) or not _whole(bonus.get("BonusApplicationTargetID")): continue
			if str(SOURCE.row("BonusType", int(bonus.BonusTypeID)).get("Name", "")) != "InvokeOption": continue
			var option: Dictionary = SOURCE.row("InvokeOption", int(bonus.BonusApplicationTargetID))
			if int(option.get("InvokeOptionTypeID", -1)) != TYPE_ID or seen.has(int(option.get("ID", 0))): continue
			var effect: Dictionary = spell(int(option.get("Param1", 0)))
			if effect.is_empty(): continue
			seen[int(option.ID)] = true
			# probability/row_id: the original Bonus value and ItemEnchantBonus row (read by tests).
			out.append({"option": option, "spell": effect, "probability": clampi(int(bonus.get("Value", 0)) if _whole(bonus.get("Value")) else 0, 0, 1000000), "row_id": int(row.get("ID", 0)) if _whole(row.get("ID")) else 0})
	if _rows.size() >= 512: _rows.clear()
	_rows[key] = out
	return out

## The worn items' aura rows (one per option).
static func active(world: Node) -> Array:
	var out: Dictionary = {}
	var visited: Dictionary = {}
	for slot: String in world.EQUIPMENT_SLOT_ORDER:
		var worn: Variant = world.equipped_items.get(slot, {})
		if not worn is Dictionary: continue
		var id: String = str(worn.get("instance_id", ""))
		if id.is_empty() or visited.has(id): continue
		visited[id] = true
		var physical: Dictionary = world.item_instances.get(id, {})
		if physical.is_empty(): continue
		var record: Dictionary = physical.get("record", {}) if physical.get("record") is Dictionary else {}
		var class_id: Variant = record.get("source_item_class_id")
		if record.get("source_m_native_item") != true or not _whole(class_id) or int(class_id) <= 0: continue
		var bless: int = int(world.patch523_equipment.bless_code(physical)) if world.get("patch523_equipment") != null else 1
		for entry: Dictionary in item_options(int(class_id), int(physical.get("level", 0)), bless):
			var key: String = str(int(entry.option.ID))
			if not out.has(key):
				var chosen: Dictionary = entry.duplicate()
				chosen["item_name"] = str(worn.get("name", ""))
				out[key] = chosen
	return out.values()

static func _of(world: Node) -> Dictionary:
	var id: int = world.get_instance_id()
	if not _state.has(id):
		if _state.size() > 8: _state.clear()
		_state[id] = {"cooldowns": {}, "buffs": {}, "scan": 0.0, "active": []}
	return _state[id]

static func reset(world: Node) -> void:
	_state.erase(world.get_instance_id())
	_publish_immunity(world)

## Changes with any running aura self buff.
static func signature(world: Node) -> int:
	var state: Variant = _state.get(world.get_instance_id())
	return hash(state.buffs) if state is Dictionary else 0

## The running aura self buffs and what they give, whatever time they have left.
static func values_signature(world: Node) -> int:
	var state: Variant = _state.get(world.get_instance_id())
	if not state is Dictionary or state.buffs.is_empty(): return 0
	return hash(state.buffs.keys().map(func(key: Variant) -> Array: return [key, state.buffs[key].values]))

## Sum of the running aura self buffs for one item-buff key.
static func buff_value(world: Node, key: String) -> int:
	var state: Variant = _state.get(world.get_instance_id())
	if not state is Dictionary: return 0
	var total: int = 0
	for buff: Dictionary in state.buffs.values(): total += int(buff.values.get(key, 0))
	return total

## The part of a percent below one point that buff_value() leaves out
## (쿠거의 권능: 12.5 %).
static func buff_fraction(world: Node, key: String) -> float:
	var state: Variant = _state.get(world.get_instance_id())
	if not state is Dictionary: return 0.0
	var total: float = 0.0
	for buff: Dictionary in state.buffs.values():
		var value: float = float(buff.values.get(key, 0))
		total += value - float(int(value))
	return total

## A timed self buff of an equipment proc (equipment_proc_spell523). It keeps
## its time after the item is taken off and is renewed, never added twice.
## `immune` names player controls, `groups` original BuffGroup IDs refused
## while it lasts, `held_hp` the HP no hit goes below (held_hp()).
static func grant(world: Node, key: String, seconds: float, values: Dictionary, immune: Dictionary = {}, groups: Dictionary = {}, held_hp: int = 0) -> void:
	_of(world).buffs["proc|" + key] = {"remaining": seconds, "values": values, "immune": immune, "groups": groups, "held_hp": held_hp}
	# The speeds follow on the next tick: a grant can come inside a hit, whose
	# derived stats are held (world._stat_memo_begin).
	_of(world)["granted"] = true
	_publish_immunity(world)

static func _publish_immunity(world: Node) -> void:
	if world.player == null or not "status_immunities" in world.player: return
	var kinds: Dictionary = {}
	for buff: Dictionary in _of(world).buffs.values(): kinds.merge(buff.get("immune", {}))
	world.player.status_immunities = kinds

## The HP a hit of `damage` leaves the player: a running 슈퍼 아머 keeps what they
## had when it fired. HP already below that (paid for a skill) stays, never rises.
static func hp_after(world: Node, damage: int) -> int:
	var left: int = maxi(0, int(world.hp) - damage)
	var state: Variant = _state.get(world.get_instance_id())
	if not state is Dictionary or damage <= 0: return left
	for buff: Dictionary in state.buffs.values():
		if int(buff.get("held_hp", 0)) > 0 and float(buff.remaining) > 0.0: left = maxi(left, mini(int(world.hp), int(buff.held_hp)))
	return left

static func blocks_buff_group(world: Node, group: int) -> bool:
	var state: Variant = _state.get(world.get_instance_id())
	if not state is Dictionary: return false
	for buff: Dictionary in state.buffs.values():
		if buff.get("groups", {}).has(group): return true
	return false

static func _targets(world: Node, debuff: Dictionary) -> Array:
	var near: Array = []
	var centre: Vector2i = world._world_to_cell(world.player.global_position)
	for node: Node in world.monsters_root.get_children():
		if not node is TwilightMonster or bool(node.get("dead")) or not node.visible: continue
		var delta: Vector2i = world._world_to_cell(node.global_position) - centre
		var distance: int = maxi(absi(delta.x), absi(delta.y))
		if distance <= int(debuff.radius): near.append([distance, node])
	near.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	return near.slice(0, int(debuff.count)).map(func(pair): return pair[1])

## Called every frame from the world.
static func tick(world: Node, delta: float) -> void:
	if SOURCE.not_installed() or world.player == null: return
	var state: Dictionary = _of(world)
	var buff_changed: bool = state.get("granted", false)
	state["granted"] = false
	for key: String in state.buffs.keys():
		state.buffs[key].remaining = float(state.buffs[key].remaining) - delta
		if float(state.buffs[key].remaining) <= 0.0: state.buffs.erase(key); buff_changed = true
	state.scan = float(state.scan) - delta
	if float(state.scan) <= 0.0:
		state.scan = 0.5
		state.active = active(world)
	var live: Dictionary = {}
	for entry: Dictionary in state.active: live[str(int(entry.option.ID))] = true
	for key: String in state.buffs.keys():
		if not live.has(key) and not key.begins_with("proc|"): state.buffs.erase(key); buff_changed = true
	if buff_changed: _publish_immunity(world)
	for key: String in state.cooldowns.keys():
		state.cooldowns[key] = float(state.cooldowns[key]) - delta
	if world.hp > 0:
		var safe: bool = world.field_map != null and world.field_map.is_safe(world.player.global_position)
		for entry: Dictionary in state.active:
			var key: String = str(int(entry.option.ID))
			if float(state.cooldowns.get(key, 0.0)) > 0.0: continue
			var effect: Dictionary = entry.spell
			if bool(effect.safety) and safe: continue
			if cast(world, state, key, entry): buff_changed = buff_changed or not effect.self.is_empty()
	if buff_changed and world.has_method("_refresh_speed_modifiers"): world._refresh_speed_modifiers()

## One cast of an aura row; false when it waits for a target.
static func cast(world: Node, state: Dictionary, key: String, entry: Dictionary) -> bool:
	var effect: Dictionary = entry.spell
	var record: Dictionary = {"option": int(entry.option.ID), "spell": int(effect.id), "item": entry.item_name, "self": effect.self, "slowed": 0, "targets": 0}
	if not effect.debuff.is_empty():
		var targets: Array = _targets(world, effect.debuff)
		if targets.is_empty() and int(entry.option.get("Param3", 0)) == 1: return false
		record.targets = targets.size()
		for monster: TwilightMonster in targets:
			if not world.rng.randi_range(0, 999999) < int(effect.debuff.chance): continue
			monster.apply_slow(float(effect.debuff.duration), 1.0 - float(effect.debuff.slow))
			record.slowed = int(record.slowed) + 1
	if not effect.self.is_empty():
		state.buffs[key] = {"remaining": float(effect.duration), "values": effect.self}
	state.cooldowns[key] = float(effect.cast_delay)
	fired.append(record)
	if fired.size() > 32: fired.pop_front()
	if world.get("hud") != null and world.hud.has_method("append_log"):
		world.hud.append_log("원본 장비 오라 · %s · %s%s" % [str(entry.item_name), str(effect.name), (" · 감속 %d명" % int(record.slowed)) if not effect.debuff.is_empty() else ""])
	return true
