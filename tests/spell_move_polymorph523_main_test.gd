extends SceneTree
const ITEM_FIXTURE = preload("res://tests/support/original_item_fixture.gd")
## Actual Main: transform weapon limit at equip/attack and the original
## SpellMove cast path. The original archive is optional (absent in CI).
const QA = preload("res://tests/qa_class_selection.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const DEF = preload("res://scripts/resources/current523_definition_rows.gd")
const FLASH_ID := "lmref_f7afaf54afcbb439"
var checks: int = 0
var failures: Array[String] = []
var real: Dictionary = {}

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok: failures.append(message)

func _initialize() -> void: call_deferred("run")

## Original 523 only (#1513): with the pack every weapon in the catalogue is an
## original native record (the old Inven catalog_v19 weapons this used to pick
## are gone), so native records are accepted. The type is read the way the
## runtime reads it (_normalized_weapon_type), not as raw text.
func first_weapon(world: Node, type: String) -> Dictionary:
	for item: Variant in world.catalog_db.get("아이템", []):
		if not item is Dictionary or str(item.get("slot", "")) != "weapon" or bool(item.get("source_test_item", false)): continue
		if world._normalized_weapon_type(str(item.get("type", ""))) == type: return item
	return {}

func run() -> void:
	var world = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	world.save_timer = -100000.0
	check(QA.enter_game(world, "요정"), "actual Main class confirmation")
	world.player.set_physics_process(false)
	# Synthetic fixture monster (same pattern as symbol_offline_combat_test).
	var fixture: TwilightMonster = world.MONSTER_SCENE.instantiate()
	world.monsters_root.add_child(fixture)
	fixture.setup({"name":"이동 검증", "hp":999999, "lv":1, "ac":0, "crit":0}, world.player, world, null)
	fixture.set_physics_process(false)
	fixture.global_position = world.player.global_position + Vector2(20, 0)
	var archive: bool = not DEF.identity().is_empty()
	# No original pack (CI): the test fixture's sword and bow
	# (tests/support/original_item_fixture.gd).
	if not archive: ITEM_FIXTURE.install(world, ["sword", "bow"])
	var sword: Dictionary = first_weapon(world, "한손검")
	var bow: Dictionary = first_weapon(world, "활")
	var weapons_found: bool = not sword.is_empty() and not bow.is_empty()
	check(weapons_found, "catalog has a one-handed sword and a bow")
	world.source_gender_id = 2
	# Original Orc Archer transform record, as a loaded save would hold it.
	var archer: Dictionary = {}
	for value: Variant in world.catalog_db.get("변신", []):
		if value is Dictionary and int(value.get("source_card_id", -1)) == 66: archer = value; break
	real["archive"] = archive
	real["archer_found"] = not archer.is_empty()
	# Without both weapons the check above already failed; reading sword.name
	# on an empty record raised a SCRIPT ERROR that left run() hanging until
	# the 900 s check timeout (pack run 48456399211).
	if archive and not archer.is_empty() and weapons_found:
		world.equipped_catalog["변신"] = archer.duplicate(true)
		world._invalidate_equipment_static()
		world._equip_or_acquire_item(sword)
		check(str(world.equipped_items.get("weapon", {}).get("name", "")) != str(sword.name), "sword is rejected while transformed into the ranged form")
		real["sword_message"] = str(world.hud.message_label.text) if world.hud.get("message_label") != null else ""
		world._equip_or_acquire_item(bow)
		check(str(world.equipped_items.get("weapon", {}).get("name", "")) == str(bow.name), "bow is accepted while transformed")
		# A weapon worn before the transform stays worn; attacks are refused.
		world.equipped_catalog["변신"] = {}
		world._invalidate_equipment_static()
		world._equip_or_acquire_item(sword)
		check(str(world.equipped_items.get("weapon", {}).get("name", "")) == str(sword.name), "sword equips without a transform")
		world.equipped_catalog["변신"] = archer.duplicate(true)
		world._invalidate_equipment_static()
		var near: TwilightMonster = fixture
		if near != null:
			near.global_position = world.player.global_position + Vector2(20, 0)
			world.selected_monster = near
		world.auto_attack_timer = 0.0
		world.pending_attack = {}
		world._attack()
		check(world.pending_attack.is_empty(), "attack with a sword is refused in the ranged form")
		real["attack_blocked_timer"] = world.auto_attack_timer
		world.equipped_catalog["변신"] = {}
		world._invalidate_equipment_static()
		world.auto_attack_timer = 0.0
		world._attack()
		real["attack_monster"] = near != null
		check(near != null and not world.pending_attack.is_empty(), "sword attack works again without the transform")
		world.pending_attack = {}
	elif not archive and weapons_found:
		world._equip_or_acquire_item(sword)
		check(str(world.equipped_items.get("weapon", {}).get("name", "")) == str(sword.name), "no archive: equipping is unchanged")
	# Original SpellMove through the existing skill service.
	var skills = world.original_skills
	var flash: Dictionary = skills.catalog.record_for(FLASH_ID)
	check(not flash.is_empty(), "flash reference record exists")
	check(not skills.cast(flash), "reference flash stays blocked in normal play (cooldown/acquisition missing)")
	if archive and not flash.is_empty():
		world.job_class = "뇌신"
		var resolved: Dictionary = skills.catalog.resolve(flash)
		# The existing profile loader attaches the plan when it admits 523
		# profiles; otherwise the same original plan is attached here.
		real["profile_attached"] = resolved.has("spell_move523")
		if not resolved.has("spell_move523"): resolved["spell_move523"] = preload("res://scripts/skills/spell_move523.gd").plan(69381)
		var move: Dictionary = resolved.get("spell_move523", {})
		check(bool(move.get("ok", false)) and str(move.get("kind", "")) == "caster_dash", "flash carries the original dash plan")
		var target: TwilightMonster = fixture
		var cell: float = skills.spell_move.cell_length()
		var placed: bool = false
		if target != null:
			for direction: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
				var start: Vector2 = world.player.global_position
				var goal: Vector2 = start + direction * 5 * cell
				var clear: bool = true
				for index: int in range(1, 21):
					if not world._is_walkable_world(start.lerp(goal, index / 20.0)): clear = false; break
				if clear: target.global_position = goal; placed = true; break
		real["dash_target_placed"] = placed
		if placed:
			world.selected_monster = target
			world.mp = world._effective_max_mp()
			# Test-only: emulate the missing cooldown/acquisition data so the
			# real cast path runs. Normal play keeps the record blocked (above).
			resolved["cooldown"] = 0
			resolved["runtime_blocked"] = false
			resolved["hp"] = 0 # reference record has no HP cost value
			# The original dash cost (its items, e.g. 명예 코인) is granted through the
			# real receipted inventory path, never waived.
			var cost_items: Dictionary = resolved.get("items", {})
			var granted_costs: bool = true
			for cost_name: String in cost_items:
				# A coin wallet (명예 코인 = ItemClass 3631) is granted by its original
				# class id; a name lookup can return a non-original same-name record.
				var class_id: int = 0
				var wallets: Dictionary = preload("res://scripts/loot/patch523_item_inventory.gd").COIN_WALLETS
				for wallet_id: int in wallets:
					if str(wallets[wallet_id]) == cost_name: class_id = wallet_id
				if class_id <= 0:
					class_id = int(world._find_catalog_item_record(cost_name).get("source_item_class_id", 0))
				real["dash_cost_class_id"] = class_id
				var staged: Dictionary = preload("res://scripts/loot/patch523_item_inventory.gd").stage(world, [{"item_class_id":class_id,"amount":int(cost_items[cost_name]),"bless_raw":1,"enchant":0}], {"kind":"twilight_debug_catalog","initial_level_origin":"twilight_debug_default_zero"})
				if class_id <= 0 or not staged.get("ok", false) or world._save_game(true, staged.overrides) != OK:
					real["dash_cost_error"] = str(staged.get("error", "no class id" if class_id <= 0 else "save"))
					granted_costs = false; continue
				world.inventory = staged.overrides.inventory; world.item_instances = staged.overrides.item_instances
			real["dash_cost_granted"] = granted_costs
			check(granted_costs and str(skills.material_plan(resolved).get("reason", "")).is_empty(), "the original dash cost is granted through the receipted inventory")
			var before: Vector2 = world.player.global_position
			var mp_before: int = int(world.mp)
			var started: bool = skills._cast_spell_move(resolved)
			var guard: int = 0
			while skills.spell_move.busy() and guard < 600:
				skills.spell_move.tick(1.0 / 60.0); guard += 1
			var after: Vector2 = world.player.global_position
			check(started and before.distance_to(after) > 3 * cell - 1 and after.distance_to(target.global_position) <= cell + 1.0, "flash dash moves the player next to the monster")
			if not cost_items.is_empty():
				check(not str(skills.material_plan(resolved).get("reason", "")).is_empty(), "the dash spent its original item cost")
			real["dash_message"] = str(world.hud.message_label.text)
			real["dash_reasons"] = {"cost":skills.cost_reason(resolved), "material":str(skills.material_plan(resolved).get("reason","")), "items":resolved.get("items",{}), "mp":resolved.get("mp")}
			real["flash_dash"] = {"before":str(before), "target":str(target.global_position), "after":str(after), "moved_cells":before.distance_to(after) / cell,
				"mp_before":mp_before, "mp_after":int(world.mp), "state":str(skills.spell_move.last_event.get("state", ""))}
	print("SPELL_MOVE_POLYMORPH523_MAIN_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures, "real":real}, bool(real.get("archive", false)), "original Orc Archer transform and spell move on actual Main")))
	quit(0 if failures.is_empty() else 1)
