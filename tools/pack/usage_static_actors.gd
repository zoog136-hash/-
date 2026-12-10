extends "res://tools/cook/cook_actors.gd"
## Static reachable-actor list for the pack usage set (tools/pack/usage_static.py).
##
## Reuses the cook's own job builder (tools/cook/cook_actors.gd build_jobs),
## i.e. the game's runtime selections for every reachable identity: spawn-
## admitted NPCs, town NPC bodies, class bodies x weapon, transform bodies,
## magic doll / relic bodies and every effect sprite of the effect callers.
## Writes JSON: {"jobs":[{"kind","sprite","sprites":[...],"actions":{sprite:[ids]}}], "filters":{...}}
## (sprite and action IDs only; no member names, no pack bytes).
## With --cooked=<cooked root holding FORMAT_TAG/actors> every job also gets
## "cooked": true only when the cooked pack holds exactly that entry (same
## entry key and inputs, the lookup the runtime makes), so the phone basis of
## usage_static.py judges coverage per entry, not per bundle file (2026-12-09:
## npc_17821.twca held only the town idle entry, the field body was absent).
##   godot --headless --path <repo> -s res://tools/pack/usage_static_actors.gd -- \
##     --pack=<extracted pack dir> --out=<file.json> [--kinds=npc,town,class,transform,doll,relic,effect] [--cooked=<dir>]

func run() -> void:
	var base: String = argument("--pack=", "")
	var out_file: String = argument("--out=", "")
	if base.is_empty() or out_file.is_empty():
		printerr("usage: --pack=<dir> --out=<file.json>")
		quit(2)
		return
	STORE.disabled = true
	# The phone's path, as the cook runs it (cook_actors.gd run): no screen
	# copy and no GPU layer textures, so the job inputs (and their cooked
	# entry keys) are the ones the phone looks up.
	COMPOSITOR.screen_copy_available = false
	GPU_TEXTURE.enabled = false
	var read: Dictionary = PACK.read_descriptor(base.path_join("source523_pack.json"))
	if not read.ok:
		printerr("descriptor: ", read.reason)
		quit(2)
		return
	var selected_pack: Dictionary = PACK.selections(base, read.descriptor)
	var bank_options: Dictionary = selected_pack.bank
	for key: String in selected_pack.environment: OS.set_environment(key, str(selected_pack.environment[key]))
	var context: Dictionary = {"current523_source_bank":bank_options}
	var tables: Dictionary = SOURCE.source_tables(context)
	if not tables.ok:
		printerr("tables: ", tables.get("reason", ""))
		quit(3)
		return
	var kinds: PackedStringArray = argument("--kinds=", "npc,town,class,transform,doll,relic,effect").split(",")
	var jobs: Array = build_jobs(kinds, context, bank_options, base)
	var cooked_dir: String = argument("--cooked=", "")
	if not cooked_dir.is_empty() and DirAccess.dir_exists_absolute(cooked_dir.path_join(FORMAT.FORMAT_TAG)):
		cooked_dir = cooked_dir.path_join(FORMAT.FORMAT_TAG)
	if not cooked_dir.is_empty() and not DirAccess.dir_exists_absolute(cooked_dir.path_join("actors")):
		printerr("cooked: no actors folder under ", cooked_dir)
		quit(2)
		return
	var bundles: Dictionary = {}
	var cooked_count: int = 0
	var rows: Array = []
	for job: Dictionary in jobs:
		var actions: Dictionary = {}
		_collect(job.get("selected", {}), int(job.sprite), actions)
		_collect(job.get("request", {}), int(job.sprite), actions)
		var sprites: Array = actions.keys()
		sprites.sort()
		var row: Dictionary = {"kind":job.kind,"sprite":int(job.sprite),"label":str(job.label),"sprites":sprites,"actions":actions}
		if not cooked_dir.is_empty():
			row["cooked"] = _cooked_entry(cooked_dir, job.inputs, bundles)
			if row.cooked: cooked_count += 1
		rows.append(row)
	var file := FileAccess.open(out_file, FileAccess.WRITE)
	if file == null:
		quit(4)
		return
	file.store_string(JSON.stringify({"schema":"twilight-pack-usage-actors-v1","jobs":rows,"filters":_filters,"stats":_effect_index_stats,"effect_rejections":_effect_reasons}))
	file.close()
	var summary: Dictionary = {"jobs":rows.size(),"counts":_job_counts(jobs)}
	if not cooked_dir.is_empty(): summary["cooked_entries"] = cooked_count
	print("USAGE_STATIC_ACTORS ", JSON.stringify(summary))
	quit(0)

## Every sprite ID and action ID a selection/request names:
## sprite_id/sprite + role_actions/bindings values, role_actor_ids values.
func _collect(value: Variant, sprite: int, actions: Dictionary) -> void:
	if not value is Dictionary or value.is_empty(): return
	var own: int = int(value.get("sprite_id", value.get("sprite", sprite)))
	var ids: Array = actions.get(str(own), [])
	for field: String in ["role_actions", "bindings"]:
		var roles: Variant = value.get(field)
		if roles is Dictionary:
			for role: Variant in roles:
				var action: Variant = roles[role]
				if action is int or action is float:
					if not int(action) in ids: ids.append(int(action))
	actions[str(own)] = ids
	var others: Variant = value.get("role_actor_ids")
	if others is Dictionary:
		for role: Variant in others:
			var other: Variant = others[role]
			if (other is int or other is float) and int(other) > 0 and not actions.has(str(int(other))):
				actions[str(int(other))] = []

## Whether the cooked pack holds exactly this job's entry: its bundle file
## (STORE.file_for) loads and has the entry key with the same inputs.
## bundles caches file -> entries Dictionary (empty when absent or unreadable).
func _cooked_entry(cooked_dir: String, inputs: Dictionary, bundles: Dictionary) -> bool:
	var file: String = STORE.file_for(inputs)
	if not bundles.has(file):
		var path: String = cooked_dir.path_join(file)
		var entries: Dictionary = {}
		if FileAccess.file_exists(path):
			var loaded: Dictionary = STORE.load_actor(path)
			if loaded.get("ok", false): entries = loaded.actor.entries
		bundles[file] = entries
	var entry: Variant = (bundles[file] as Dictionary).get(STORE.entry_key(inputs))
	return entry is Dictionary and entry.get("inputs") == inputs
