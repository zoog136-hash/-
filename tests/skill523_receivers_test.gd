extends SceneTree
## 참고 스킬 근사 (6) — 받는 곳 추가 (data/skills/source_approx523.json receivers,
## player_skills523.APPROX_TARGET_FIELDS), docs/skill523_source_hold_report.md.
## With the original ZIP, in actual Main: skills held only because PierceMelee/RangeEvasion,
## MeleeDamageReductionPercent or a target AttackedMeleeDamageScale had no receiver now
## open, each with the new receiver among its rows; the total held count goes down.
## Pierce*Evasion uses evasion ignore, not accuracy (decision a-2, 2026-12-10).
const SOURCE = preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const QA = preload("res://tests/qa_class_selection.gd")
const PIERCE_CANDIDATES = ["피어스 애로우","라이트닝 어택(미스틱)","세인트 블로우(디바인)"]
const PIERCE_STATS = {"PierceMeleeEvasion":"meleeEvasionIgnore","PierceRangeEvasion":"rangedEvasionIgnore"}
var checks: int = 0
var failures: Array[String] = []
var evidence: Dictionary = {}

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition: failures.append(label); printerr("SKILL523_RECEIVERS_FAIL: ",label)
	return condition

func _initialize() -> void: call_deferred("run")

func stats_of(record: Dictionary) -> Array:
	var out: Array = []
	var spec: Variant = record.get("source_approx523", {})
	if spec is Dictionary:
		for row: Variant in spec.get("rows", []):
			if row is Dictionary: out.append(str(row.get("stat","")))
	return out

func pierce_rows(record: Dictionary) -> Array:
	var out: Array = []
	var spec: Variant = record.get("source_approx523", {})
	if spec is Dictionary:
		for row: Variant in spec.get("rows", []):
			if row is Dictionary and PIERCE_STATS.has(str(row.get("type",""))) and row.get("stat") == PIERCE_STATS[str(row.type)]: out.append(row)
	return out

func runtime() -> void:
	var world: Node = load("res://Main.tscn").instantiate()
	root.add_child(world); world.set_process(false); world.save_timer = -100000
	check(QA.enter_game(world, "기사"), "actual Main map entry")
	var catalog = world.original_skills.catalog
	var adapter = catalog.source523
	var opened: Dictionary = {}
	var pierce_candidates: Dictionary = {}
	var blocked: int = 0
	for key: String in adapter.profiles:
		if not key.begins_with("lmref_"): continue
		var record: Dictionary = catalog.record_for(key)
		var name: String = "%s/%s" % [str(record.get("class","")), str(record.get("name",""))]
		var stats: Array = stats_of(record)
		if str(record.get("name","")) in PIERCE_CANDIDATES:
			pierce_candidates[name] = {"id":key,"blocked":bool(record.get("runtime_blocked",false)),"stats":stats,"matched_rows":pierce_rows(record)}
		if record.get("runtime_blocked", false): blocked += 1; continue
		if record.has("source_approx523_active"):
			var active: Dictionary = record.source_approx523_active
			var text: String = JSON.stringify(active)
			if text.contains("\"taken\""): opened[name] = ["taken"]
			elif text.contains("\"magicCrit\"") or text.contains("\"magicHit\""): opened[name] = ["magic"]
			elif text.contains("\"speed\""): opened[name] = ["speed"]
		elif stats.has("receivedReductionPct") or stats.has("meleeHit") or stats.has("rangedHit") or stats.has("magicCrit") or stats.has("magicHit") or stats.has("moveSpeedPct") or stats.has("meleeEvasionIgnore") or stats.has("rangedEvasionIgnore"):
			opened[name] = stats
	evidence["blocked"] = blocked
	evidence["opened"] = opened
	evidence["pierce_candidates"] = pierce_candidates
	var reduction: Array = []; var pierce: Array = []; var taken: Array = []; var magic: Array = []
	for name: String in opened:
		if (opened[name] as Array).has("receivedReductionPct"): reduction.append(name)
		if (opened[name] as Array).has("taken"): taken.append(name)
		if (opened[name] as Array).has("magic") or (opened[name] as Array).has("magicCrit") or (opened[name] as Array).has("magicHit"): magic.append(name)
	for name: String in PIERCE_CANDIDATES:
		for key: String in opened:
			if key.ends_with("/"+name) and not pierce_candidates.get(key,{}).get("matched_rows",[]).is_empty(): pierce.append(key)
	evidence["groups"] = {"reduction":reduction,"pierce":pierce,"taken":taken,"magic":magic}
	check(blocked < 145, "held reference skills below 145 (근사 (8)): %d" % blocked)
	check(magic.size() >= 1, "MagicCritical / MagicHit open magic skills "+str(magic))
	check(reduction.size() >= 2, "MeleeDamageReductionPercent opens 받는 피해 % 감소 skills "+str(reduction))
	check(pierce.size() >= 1, "Pierce*Evasion opens evasion-ignore skills "+str(pierce))
	check(taken.size() >= 1, "AttackedMeleeDamageScale gives a 'taken' target debuff "+str(taken))
	world.queue_free()
	for frame: int in 5: await process_frame

func run() -> void:
	var policy: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/skills/source_approx523.json"))
	evidence["pierce_receivers"] = {}
	for type: String in PIERCE_STATS:
		var receiver: Dictionary = policy.get("receivers",{}).get(type,{})
		evidence.pierce_receivers[type] = receiver
		check(receiver.get("stat") == PIERCE_STATS[type], type+" uses evasion ignore, not accuracy")
	if not SOURCE.not_installed(): await runtime()
	else:
		check(policy.receivers.has("PierceMeleeEvasion") and policy.receivers.has("MeleeDamageReductionPercent") and policy.receivers.has("MagicCritical") and policy.receivers.has("FixedMoveSpeedBonus"), "receivers declared")
	print("SKILL523_RECEIVERS_RESULT " + JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence}, not SOURCE.not_installed(), "approximated receivers on original rows")))
	quit(0 if failures.is_empty() else 1)
