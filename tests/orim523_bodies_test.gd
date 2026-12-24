extends SceneTree
## Every actor the 오림의 흔적 stages name (OrimsTrailNpc) has an original body:
## boxes and healing spheres in the poses they declare, the two bosses the bank
## lacks in another original body of the same creature. Their selections are the
## ones the phone's baked bodies answer.
const VIEW = preload("res://scripts/orim523/orim523_actor_view.gd")
const SELECTION = preload("res://scripts/monsters/current523_source_bank_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
## The full pack run installs the older original bank (pack-63fb1355), which
## compiled only the death of these two boxes. The bank the game ships with
## (cooked_actor_pins.SOURCE_BANK_MANIFEST_SHA256) also has their idle, so every
## actor must have a body there. With the older bank exactly these have none.
const WITHOUT_IDLE := {"587b419b38fd9e66639b315788011c986439a005b2525942162ff71febc81eeb": [23752,23753]}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("ORIM523_BODIES_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func bodies() -> void:
	var missing: Array = []
	var partial: Dictionary = {}
	var bank: String = str(VIEW.BANK_SOURCE.source_tables({}).get("options",{}).get("manifest_sha256",""))
	var no_idle: Array = WITHOUT_IDLE.get(bank,[])
	var refused: Dictionary = {}
	var npc_rows: Array = SOURCE.rows("OrimsTrailNpc")
	for row: Dictionary in npc_rows:
		var id: int = int(row.NpcClassID)
		var own: int = int(SOURCE.row("NpcClass",id).get("Sprite",0))
		var view: Node = VIEW.new()
		if own in no_idle:
			check(not view.configure_orim(id),"%d: this bank has no pose for sprite %d" % [id,own])
			refused[own] = int(refused.get(own,0))+1
		elif not view.configure_orim(id): missing.append([id,own,str(view.selection_status.get("reason","")).left(80)])
		else:
			var drawn: int = int(view.selection_status.sprite_id)
			check(drawn==own or VIEW.BOSS_BODY_ALTERNATES.get(own,0)==drawn,"%d keeps its own sprite %d: %d" % [id,own,drawn])
			var roles: Dictionary = view.selection_status.role_actions
			if roles != SELECTION.CORE_ACTIONS and not partial.has(drawn):
				partial[drawn] = roles.duplicate()
				root.add_child(view)
				var turn: int = 0
				for facing: int in [2,6]:
					for state: String in ["idle","walk","attack","hit"]:
						turn += 1
						view.advance(0.05,state,facing,turn,state=="attack",false)
						check(view.visible and view.last_source_frame>=0,"%d stands visible while %s, facing %d" % [drawn,state,facing])
		view.free()
	evidence["actors"] = npc_rows.size()
	evidence["partial"] = partial
	evidence["bank"] = bank.left(8)
	evidence["without_idle"] = refused
	check(npc_rows.size()>200 and missing.is_empty(),"every actor has an original body, without: "+str(missing))
	for sprite: int in [23752,23753,13274,16258]: check(refused.has(sprite) if sprite in no_idle else partial.has(sprite),"box or sphere %d is drawn with the actions it has" % sprite)
	for id: int in [79252,82651,80122,81781]:
		var selected: Dictionary = VIEW.selection(id)
		check(int(selected.get("sprite_id",0))==(14316 if id in [79252,82651] else 8470),"boss %d has a body of its creature" % id)
	# The bodies borrowed from the field and the sphere are in the phone's pack as
	# field bodies: the same request finds them.
	for id: int in [79252,80122,80642]:
		var selected: Dictionary = VIEW.selection(id)
		var field: Dictionary = SELECTION.cook_selection(int(selected.sprite_id),{})
		check(field.get("ok",false) and STORE.selection_inputs(selected)==STORE.selection_inputs(field),"%d asks for the field's baked body: %s / %s" % [id,str(STORE.selection_inputs(selected)),str(STORE.selection_inputs(field))])

func run() -> void:
	if SOURCE.not_installed(): check(not VIEW.selection(79252).get("ok",true),"without the original pack no body")
	else: bodies()
	print("ORIM523_BODIES_RESULT ",JSON.stringify(PRESENCE.partial({"checks":checks,"failures":failures,"evidence":evidence},not SOURCE.not_installed(),"original bodies of the Orim actors")))
	quit(0 if failures.is_empty() else 1)
