extends SceneTree
const QA = preload("res://tests/qa_class_selection.gd")
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var bindings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/player_skills523_bindings.json")).get("skills", {})
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world)
	world.save_timer = -100000
	QA.enter_game(world)
	for i: int in 4: await process_frame
	var catalog = world.original_skills.catalog
	var out: Dictionary = {"native": not catalog.source523.profiles.is_empty(), "skills": {}}
	for id: String in bindings:
		var record: Dictionary = catalog.record_for(id)
		if record.is_empty(): continue
		var job: String = str(record.get("classes", [record.get("class", "")])[0])
		if job == "공용": job = "마법사"
		world.job_class = job
		catalog.revision += 1
		var r: Dictionary = catalog.resolve(record)
		out.skills[id] = {"name": str(r.get("name", record.get("name", ""))), "mode": str(r.get("mode", "")), "power": r.get("power"), "dice": r.get("source_damage_dice"), "spell_id": int(bindings[id].get("spell_id", 0))}
	var f := FileAccess.open(OS.get_environment("DUMP_OUT"), FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("DUMP_DONE ", out.skills.size())
	quit(0)
