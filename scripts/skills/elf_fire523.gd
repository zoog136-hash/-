extends RefCounted
## 요정: 피닉스's two forms and the heat 오버 히트 leaves for 선 버스트. Values and
## row IDs: data/skills/elf_original523.json. Nothing here is saved.
const ELF = preload("res://scripts/skills/elf_original523.gd")
const CARD = preload("res://scripts/ui/original_ui/source_name_card.gd")
const OVERHEAD = preload("res://scripts/ui/original_ui/source_overhead.gd")
const PHOENIX := "lmref_55d14b18db11893e"
const OVERHEAT := "lmref_5b10c791265516b1"
const COLORS := [Color("#ffe14a"), Color("#ff9a2e"), Color("#ff4b32"), Color("#ff2020")] # OVERHEAD_NODE_OVERHEAT_YELLOW, ORANGE, RED, RED_ZIN
## The way to a followed target is measured again at most this often.
const PATH_MSEC := 250

var service: RefCounted:
	get: return _owner.get_ref() if _owner != null else null
var world: Node
var heats: Dictionary = {} # target instance -> {count, left, target, life, label}
var _owner: WeakRef
var _waltz: Dictionary = {}
var _arrow: Dictionary = {}
var _pictures: Array = []
var _sunburst_id: String = ""

func configure(owner: RefCounted) -> void:
	_owner = weakref(owner)
	world = owner.world
	_sunburst_id = str(owner.catalog.record_for("선 버스트").get("id", ""))

func clear() -> void:
	for key: int in heats.keys(): _drop_heat(key)
	_end_waltz()
	_arrow = {}
	_pictures.clear()

func tick(delta: float) -> void:
	if not heats.is_empty(): _tick_heats(delta)
	if not _waltz.is_empty(): _tick_waltz(delta)
	if not _arrow.is_empty():
		_arrow.left -= delta
		if _arrow.left <= 0.0: _arrow = {}
	if not _pictures.is_empty(): _tick_pictures(delta)

func _enabled(id: String) -> bool:
	return service.catalog.enabled(service.catalog.by_id.get(id, {"runtime_blocked":true}))

static func _alive(entry: Dictionary) -> TwilightMonster:
	var target: Variant = entry.target.get_ref()
	return target if is_instance_valid(target) and not target.dead and target.life_id == int(entry.life) else null

# --- 오버 히트 --------------------------------------------------------------------

func _phoenix() -> bool: return int(service.catalog.learned.get(PHOENIX, 0)) > 0

func heat_of(target: TwilightMonster) -> int:
	var entry: Dictionary = heats.get(target.get_instance_id(), {}) if is_instance_valid(target) else {}
	return int(entry.count) if not entry.is_empty() and _alive(entry) != null else 0

func add_heat(target: TwilightMonster, count: int) -> void:
	if not is_instance_valid(target) or target.dead: return
	var rule: Dictionary = ELF.data()[OVERHEAT].heat
	var key: int = target.get_instance_id()
	var entry: Dictionary = heats.get(key, {})
	if entry.is_empty() or _alive(entry) == null:
		_drop_heat(key)
		entry = {"count":0, "target":weakref(target), "life":target.life_id, "label":_label(target)}
		heats[key] = entry
	entry.count = mini(int(entry.count) + count, int(rule.phoenix_limit if _phoenix() else rule.limit))
	entry.left = float(rule.seconds)
	_show_heat(entry)

## IsDecreaseStackOnTimeEnd: each time the seconds run out one stack goes.
func _tick_heats(delta: float) -> void:
	for key: int in heats.keys():
		var entry: Dictionary = heats[key]
		entry.left -= delta
		if _alive(entry) == null: _drop_heat(key)
		elif entry.left <= 0.0:
			entry.count -= 1
			entry.left += float(ELF.data()[OVERHEAT].heat.seconds)
			if entry.count <= 0: _drop_heat(key)
			else: _show_heat(entry)

func _drop_heat(key: int) -> void:
	if not heats.has(key): return
	if is_instance_valid(heats[key].label): heats[key].label.queue_free()
	heats.erase(key)

func _label(target: TwilightMonster) -> Label:
	var label := Label.new()
	# Drawn like the target's own name, over the world.
	CARD.style(label, target.name_label.get_theme_font("font") as FontFile, COLORS[0])
	OVERHEAD.lift(label)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(80, 18)
	label.position = Vector2(-40, 6)
	target.add_child(label)
	return label

func _show_heat(entry: Dictionary) -> void:
	if not is_instance_valid(entry.label): return
	entry.label.text = "과열 %d" % int(entry.count)
	entry.label.add_theme_color_override("font_color", COLORS[mini((int(entry.count) - 1) / 5, 3)])

## 선 버스트 on a target this elf heated: the stage's own weapon hit takes the
## place of the magic one and uses the heat up, landed or not.
func sunburst(skill: Dictionary, target: TwilightMonster) -> Dictionary:
	if heats.is_empty() or str(skill.get("id", "")) != _sunburst_id or not is_instance_valid(target): return skill
	var count: int = heat_of(target)
	if count <= 0 or not _enabled(OVERHEAT): return skill
	var rule: Dictionary = ELF.data()[OVERHEAT].heat
	var phoenix: bool = _phoenix()
	var stage: Dictionary = {}
	for row: Dictionary in rule.phoenix_stages if phoenix else rule.stages:
		if count >= int(row.from): stage = row
	_drop_heat(target.get_instance_id())
	var hit: Dictionary = skill.duplicate(false)
	for field: String in ["source_spell_ignores", "approx_child", "status"]: hit.erase(field)
	hit.merge({"heat_stage523":stage, "source_spell":int(stage.spell), "power":int(stage.base), "source_damage_dice":{"number":1, "sides":1}, "source523_weapon_based":true, "attack_type":"melee"}, true)
	if phoenix: hit.merge({"source_addition_hit":int(rule.phoenix_hit), "source_ignore_dodge":1.0}, true)
	if stage.has("hp_share"): hit["hp_share523"] = stage
	var row: Dictionary = service.elf523._row(int(stage.spell))
	if not row.is_empty():
		hit["source523_effect_row"] = row
		# With an explosion of its own, only that one plays on the hit.
		if int(row.get("EffectExplosionSpriteID", 0)) > 0: service.elf523.show(int(stage.spell), "effect", target.combat_hit_position())
	service.event_counts["heat:%d" % int(stage.spell)] = int(service.event_counts.get("heat:%d" % int(stage.spell), 0)) + 1
	return hit

## The share of the target's full HP, at least hp_min, at most hp_max_share of
## this hit's weapon attack: a boss's millions never count.
func hp_share(stage: Dictionary, target: TwilightMonster, weapon_attack: int) -> int:
	return maxi(int(stage.hp_min), mini(int(target.max_hp * float(stage.hp_share)), int(weapon_attack * float(stage.hp_max_share))))

## After a hit of _held_impact landed.
func landed(skill: Dictionary, target: TwilightMonster) -> void:
	if skill.has("heat_stage523"):
		if skill.heat_stage523.has("after") and is_instance_valid(target):
			_pictures.append({"left":float(skill.heat_stage523.after.seconds), "spell":int(skill.heat_stage523.after.spell), "target":weakref(target), "life":target.life_id})
	elif skill.has("weapon_forms523") and is_instance_valid(target) and not target.dead:
		var rule: Dictionary = ELF.data()[PHOENIX].arrow
		_arrow = {"left":float(rule.seconds), "target":weakref(target), "life":target.life_id, "key":[], "near":false, "at":-PATH_MSEC}

func _tick_pictures(delta: float) -> void:
	for entry: Dictionary in _pictures.duplicate():
		entry.left -= delta
		if entry.left > 0.0: continue
		_pictures.erase(entry)
		var target: TwilightMonster = _alive(entry)
		if target == null: continue
		for stage: String in ["effect", "impact"]: service.elf523.show(int(entry.spell), stage, target.combat_hit_position())

# --- 피닉스 애로우 -----------------------------------------------------------------

## Whether the bow reaches `target` round obstacles: the one 피닉스 애로우 hit,
## for its seconds, while the way to it is short enough.
func reaches(target: Node2D) -> bool:
	if _arrow.is_empty() or _alive(_arrow) != target or world._current_weapon_type() != "활": return false
	var from: Vector2i = world._world_to_cell(world.player.global_position)
	var to: Vector2i = world._world_to_cell(target.global_position)
	var now: int = Time.get_ticks_msec()
	if _arrow.key == [from, to] or now - int(_arrow.at) < PATH_MSEC: return _arrow.near
	var cells: int = 0
	var last: Vector2i = from
	var path: PackedVector2Array = world.find_world_path(world.player.global_position, target.global_position)
	for point: Vector2 in path:
		var cell: Vector2i = world._world_to_cell(point)
		cells += maxi(absi(cell.x - last.x), absi(cell.y - last.y))
		last = cell
	cells += maxi(absi(to.x - last.x), absi(to.y - last.y))
	_arrow.merge({"key":[from, to], "at":now, "near":not path.is_empty() and cells <= int(ELF.data()[PHOENIX].arrow.path_cells)}, true)
	return _arrow.near

# --- 피닉스 블레이드 ---------------------------------------------------------------

## The chosen target behind an obstacle: the dash finds its own way there
## (PathBasedCastRange) and refuses one that is too long.
func path_target(reach: float) -> TwilightMonster:
	var locked: TwilightMonster = world._equipment523_locked_target()
	var target: TwilightMonster = locked if locked != null else world.selected_monster
	if not is_instance_valid(target) or target.dead or target.concealed523 or world._source_combat_targets_hidden() or not world.equipment523_can_detect(target): return null
	return target if world.player.global_position.distance_to(target.global_position) <= reach else null

func dancing() -> bool: return not _waltz.is_empty()

## The dash ended beside the target: the strokes start.
func arrived(skill: Dictionary, target: TwilightMonster) -> bool:
	if str(skill.get("id", "")) != PHOENIX: return false
	var rule: Dictionary = ELF.data()[PHOENIX].waltz
	_waltz = {"skill":skill, "target":weakref(target), "life":target.life_id, "done":0, "wait":float(rule.delay)}
	# BuffClass 94842: no damage meanwhile. IsHide, so no list shows it.
	var spells: Object = world.patch523_npc_spells
	spells.player_buffs[int(rule.buff)] = {"id":int(rule.buff), "remaining":float(rule.delay) * int(rule.count) + 0.1, "values":{"Invulnerable":1}, "kind":""}
	spells.player_buffs_changed()
	return true

func _end_waltz() -> void:
	if _waltz.is_empty(): return
	_waltz = {}
	if world.patch523_npc_spells.player_buffs.erase(int(ELF.data()[PHOENIX].waltz.buff)): world.patch523_npc_spells.player_buffs_changed()

func _tick_waltz(delta: float) -> void:
	var rule: Dictionary = ELF.data()[PHOENIX].waltz
	var target: TwilightMonster = _alive(_waltz)
	if target == null or world.hp <= 0 or not rule.weapons.has(float(service.catalog.source_weapon_type_id())) \
			or world.player.global_position.distance_to(target.global_position) > float(rule.cells) * service.spell_move.cell_length():
		_end_waltz()
		return
	_waltz.wait -= delta
	if _waltz.wait > 0.0: return
	# No stroke from or into a village, like every other attack.
	if world._skill_zone_blocked() or world.field_map != null and world.field_map.is_safe(target.global_position):
		_end_waltz()
		return
	_waltz.wait += float(rule.delay)
	_waltz.done += 1
	var last: bool = _waltz.done >= int(rule.count)
	_stroke(rule, target)
	if last: _end_waltz()

func _stroke(rule: Dictionary, target: TwilightMonster) -> void:
	var skill: Dictionary = _waltz.skill
	var hit: Dictionary = {"id":PHOENIX, "name":str(skill.name), "power":int(skill.power), "source_damage_dice":skill.source_damage_dice, "source523_weapon_based":true,
		"attack_type":"melee", "element":"physical", "shape":"single", service.COMBAT_LOG_HIT:[int(_waltz.done), int(rule.count)]}
	if world.pending_attack.is_empty():
		world.player.face_target(target.global_position)
		world.player.pulse_attack()
	service.combat_elapsed = 0
	if world.rng.randf() >= service.hit_chance(hit, target):
		target.show_miss()
		service.log_multi_hit(hit, target, 0, false, true)
		return
	service.deal_damage(hit, target, Vector2.INF, true)
	if not is_instance_valid(target) or target.dead: return
	if world.rng.randf() < service.Status.row_chance(service.catalog.source523.level_rows(int(rule.cancel.spell)), float(rule.cancel.chance), target, world): world.patch523_npc_spells.extensions.dispel_reference_target(target, rule.cancel.groups.map(func(group: float) -> int: return int(group)))
	if _enabled(OVERHEAT): add_heat(target, int(rule.heat))
