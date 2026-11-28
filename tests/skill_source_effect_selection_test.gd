extends SceneTree
## Original 523 skill effects: every one of the 103 job/skill rows of the
## 2026-11-29 skill audit whose original effect did not appear.
## Causes fixed (tests/fixtures/skill_source_effects523.json keeps the rows):
## - the installed bank manifest has no source_action_domains; the effect
##   selection reads the pinned cooked effect index first (no domain invented
##   when it is absent),
## - EffectSpriteActionNo 1/18/19/51 against an effect sprite whose only
##   original action is 0: the sole action plays (TWILIGHT 근사, labelled),
## - attack/status/heal spells never requested their EffectSpriteID: target
##   stages now show it, and a row with an explosion travels on the flight.
## 18 rows have no effect sprite in their SpellClass row (or no row): they
## stay empty (no TWILIGHT image is made for them).
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const STORE = preload("res://scripts/resources/cooked_actor_store.gd")
const SERVICE = preload("res://scripts/skills/skill_service.gd")
const FIXTURE = "res://tests/fixtures/skill_source_effects523.json"
const SPRITE_FIELDS = ["CasterEffectSpriteID","EffectSpriteID","EffectExplosionSpriteID","SuccessEffectSpriteID","FailEffectSpriteID","CriticalEffectSpriteID"]
const SELF_APPLY_MODES = ["buff","counter","stealth"]
var checks: int = 0
var failures: Array[String] = []

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		printerr("SKILL_SOURCE_EFFECT_SELECTION_FAIL: " + label)

## Stages the existing skill owner requests for this skill (skill_service.gd).
func requested_stages(skill: Dictionary, row: Dictionary) -> Array[String]:
	var stages: Array[String] = ["cast","impact","success","fail","critical"]
	var self_apply: bool = str(skill.mode) in SELF_APPLY_MODES or (bool(skill.get("local_design",false)) and skill.has("reference_visual523"))
	if self_apply or SERVICE.hit_effect_stage(skill,row,"impact") or SERVICE.hit_effect_stage(skill,row,"success") or not SERVICE.source_projectile_row(skill,row).is_empty():
		stages.append("effect")
	return stages

func _initialize() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var dir: String = OS.get_cache_dir().path_join("twilight_skill_source_effect_selection_test")
	DirAccess.make_dir_recursive_absolute(dir)
	var path: String = dir.path_join("manifest.json")
	# Shape of the installed bank manifest: actors present, no action domains.
	var actors: Dictionary = {}
	for key: String in fixture.compiled:
		actors[key] = {}
		for action: Variant in fixture.compiled[key]: actors[key][str(int(action))] = {}
	var manifest: Dictionary = {"kind":"current523_reference_sp2_action_bank","source_snapshot":"patch523","actors":actors,
		"source_dummy_exclusion_policy":preload("res://scripts/resources/reference_sp2_bank.gd").SOURCE_DUMMY_EXCLUSION_POLICY,"excluded_source_actors":{}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	var sha: String = FileAccess.get_sha256(path)
	var options: Dictionary = {"manifest_path":path,"manifest_sha256":sha}
	var entries: Array = fixture.entries
	check(entries.size() == 103, "the audit's 103 no-effect rows are all listed")
	# Without the cooked index the domain-less bank is still rejected.
	EFFECT.cooked_domain_index = {}
	var bolt: Dictionary = entries.filter(func(e: Dictionary) -> bool: return e.name == "에너지 볼트")[0].row
	var before: Dictionary = EFFECT.spell_row_action(options,bolt,"impact")
	check(not before.ok and before.reason == "current523_effect_original_action_domain_required", "no cooked index: no invented domain")
	var domains: Dictionary = {}
	var compiled: Dictionary = {}
	for key: String in fixture.domains: domains[key] = PackedInt32Array(fixture.domains[key])
	for key: String in fixture.compiled: compiled[key] = PackedInt32Array(fixture.compiled[key])
	EFFECT.cooked_domain_index = {"format":STORE.EFFECT_INDEX_FORMAT,"manifest_sha256":sha,"domain_basis":STORE.EFFECT_DOMAIN_BASIS,
		"domains":domains,"compiled":compiled,"excluded":{}}
	var selected_rows: int = 0
	var empty_rows: int = 0
	var approximated: int = 0
	var flights: int = 0
	var hit_effects: int = 0
	for entry: Dictionary in entries:
		var label: String = "%s %s (%s)" % [entry.job, entry.name, entry.id]
		var row: Dictionary = entry.row
		var has_sprite: bool = false
		for field: String in SPRITE_FIELDS:
			if int(row.get(field,0)) > 0: has_sprite = true
		if not has_sprite:
			# Remaining: the original row itself declares no effect sprite.
			empty_rows += 1
			for stage: String in EFFECT.STAGES:
				if row.is_empty(): continue
				check(EFFECT.spell_row_action(options,row,stage).get("reason","") == "current523_effect_sprite_field_absent", label + ": no sprite, nothing selected for " + stage)
			continue
		var skill: Dictionary = {"id":entry.id,"mode":entry.mode,"local_design":entry.local_design}
		if entry.reference_visual523: skill["reference_visual523"] = {"fixture":true}
		var shown: Array[String] = []
		for stage: String in requested_stages(skill,row):
			var action: Dictionary = EFFECT.spell_row_action(options,row,stage)
			if not action.ok: continue
			shown.append(stage)
			check(int(action.sprite_id) == int(row[EFFECT.STAGES[stage]]), label + ": " + stage + " keeps the original sprite")
			check((action.source_action_domain.action_ids as Array).has(int(action.action_id)), label + ": " + stage + " plays an original action")
			if str(action.action_field).begins_with("TWILIGHT 근사"): approximated += 1
		check(not shown.is_empty(), label + ": an original effect is selected (" + str(entry.audit_reason) + ")")
		if not shown.is_empty(): selected_rows += 1
		if not SERVICE.source_projectile_row(skill,row).is_empty(): flights += 1
		if SERVICE.hit_effect_stage(skill,row,"impact"): hit_effects += 1
	check(selected_rows == 85 and empty_rows == 18, "85 rows select an original effect, 18 have none in the original row: %d/%d" % [selected_rows, empty_rows])
	check(approximated > 0 and flights > 0 and hit_effects > 0, "sole-action, flight and hit-effect paths are all exercised")
	# A self buff keeps its existing apply-time request; no second hit copy.
	check(not SERVICE.hit_effect_stage({"id":"x","mode":"buff"},{"EffectSpriteID":15934},"impact"), "buff EffectSpriteID stays at apply time")
	check(not SERVICE.hit_effect_stage({"id":"x","mode":"attack"},{"EffectSpriteID":15843,"EffectExplosionSpriteID":15844},"impact"), "explosion row: EffectSpriteID travels, not shown on the target")
	check(not SERVICE.hit_effect_stage({"id":SERVICE.HEART_SEEKER,"mode":"attack"},{"EffectSpriteID":25373},"impact"), "하트 시커 keeps its own flight")
	# A sprite with several original actions still needs the declared one.
	domains["sprite:90001"] = PackedInt32Array([0, 2])
	compiled["sprite:90001"] = PackedInt32Array([0, 2])
	var multi: Dictionary = EFFECT.spell_row_action(options,{"ID":1,"EffectSpriteID":90001,"EffectSpriteActionNo":1},"effect")
	check(not multi.ok and multi.reason == "current523_effect_requested_action_not_declared", "several actions: undeclared action still rejected")
	var declared: Dictionary = EFFECT.spell_row_action(options,{"ID":1,"EffectSpriteID":90001,"EffectSpriteActionNo":2},"effect")
	check(declared.ok and int(declared.action_id) == 2 and declared.action_field == "EffectSpriteActionNo", "declared action used as declared")
	var sole: Dictionary = EFFECT.spell_row_action(options,{"ID":1,"EffectSpriteID":15934,"EffectSpriteActionNo":1},"effect")
	check(sole.ok and int(sole.action_id) == 0 and str(sole.action_field).begins_with("TWILIGHT 근사") and int(sole.source_action_domain.declared_action_no) == 1, "sole action labelled TWILIGHT 근사 with the declared number kept")
	check(EFFECT.spell_row_action(options,{"ID":1,"EffectSpriteID":99999,"EffectSpriteActionNo":0},"effect").get("reason","") == "current523_effect_complete_original_action_domain_missing", "unknown sprite: rejected")
	EFFECT.cooked_domain_index["manifest_sha256"] = "0".repeat(64)
	check(not EFFECT.spell_row_action(options,bolt,"impact").ok, "index of a different bank is ignored")
	EFFECT.cooked_domain_index = {}
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	print("SKILL_SOURCE_EFFECT_SELECTION_RESULT " + JSON.stringify({"checks":checks,"failures":failures,"selected":selected_rows,"empty":empty_rows,"approximated_stages":approximated,"flights":flights,"hit_effects":hit_effects}))
	quit(1 if not failures.is_empty() else 0)
