extends SceneTree

const SGC := preload("res://scripts/skills/spell_group_conversion.gd")
const ADAPTER := preload("res://scripts/skills/player_skills523.gd")
const ROWS := preload("res://scripts/resources/current523_definition_rows.gd")

class Catalog extends RefCounted:
	var by_id: Dictionary = {}
	var source523: Object

class Service extends RefCounted:
	var catalog: Object

class Host extends Node:
	var job_class := "요정"
	var original_skills: Object

class ConversionProbe extends "res://scripts/skills/spell_group_conversion.gd":
	var source_row: Dictionary = {}
	var source_reads: int = 0
	var source_available: bool = true
	func _bound_source_generation() -> int:
		return ROWS.cache_generation() if source_available else -1
	func _read_verified_spell_row(id: int) -> Dictionary:
		source_reads += 1
		return source_row.duplicate(true) if id == int(source_row.get("ID", 0)) else {}

var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SPELL_GROUP_BOUND_MEMO_FAIL: ", label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var original := {"ID":77,"Name":"test","TestSpell":false,"TargetKindID":1,"TargettingTypeID":1,
		"IsRequireSpellGroupMastery":true,"SpellGroupID":5}
	var document: String = JSON.stringify(original)
	var source_row: Dictionary = JSON.parse_string(document)
	var binding := {"spell_id":77,"row_sha256":document.sha256_text()}
	var bonus := {"link":{},"bonus":{"Value":1,"BonusApplicationTypeID":0,"BonusApplicationTargetID":0},
		"type":{"Name":"Synthetic"},"unit":{"Name":"Value"}}
	var profile := {"row":source_row.duplicate(true),"target_kind":{"ID":1},"targeting_type":{"ID":1},
		"learn_limits":[],"bonuses":[],"buffs":[{"row":{},"bonuses":[bonus]}],"costs":[],"cast_groups":[]}
	var adapter = ADAPTER.new()
	adapter.bindings = {"source_zip_sha256":SGC.SOURCE_SHA,"skills":{"s1":binding}}
	adapter.profiles = {"s1":profile}
	var record := {"id":"s1"}
	var catalog := Catalog.new()
	catalog.source523 = adapter
	catalog.by_id = {"s1":record}
	var service := Service.new()
	service.catalog = catalog
	var host := Host.new()
	host.original_skills = service
	root.add_child(host)
	var conversion := ConversionProbe.new()
	conversion.world = host
	conversion.source_row = source_row
	conversion.members = {77:source_row.duplicate(true)}
	conversion.source_input_identity = {"kind":"twilight.spell-group.current523.input.v1",
		"source_snapshot":"patch523","archive_sha256":SGC.SOURCE_SHA,"source_sha256":SGC.SOURCE_SHA}
	conversion.state.classes = {"요정":{"group":5},"마법사":{"group":1}}

	check(conversion.source_id(record) == 0, "missing document rejects")
	var rejected: Variant = conversion._bound_memo.get("s1")
	check(rejected is Dictionary and conversion.source_id(record) == 0 and is_same(conversion._bound_memo.get("s1"),rejected),
		"identical invalid document reuses its rejection")
	profile.row_json = document
	check(conversion.source_id(record) == 77 and conversion.source_reads == 1, "adding a valid document in place admits it")
	check(conversion.source_id(record) == 77 and conversion.source_reads == 1, "unchanged verified row reuses the source lookup")
	profile.row_json = StringName(document)
	check(conversion.source_id(record) == 0, "an equal-looking value of the wrong type rejects")
	profile.row_json = document
	check(conversion.source_id(record) == 77, "restored document can be verified again")
	var valid_reads := conversion.source_reads
	bonus.unit.Name = 1
	check(conversion.source_id(record) == 0 and conversion.source_reads == valid_reads, "nested bonus changes are checked without repeating the row lookup")
	bonus.unit.Name = "Value"
	check(conversion.source_id(record) == 77 and conversion.source_reads == valid_reads, "restored nested bonus is admitted without a stale refusal")
	profile.target_kind.ID = 2
	check(conversion.source_id(record) == 0, "in-place target-kind change rejects")
	profile.target_kind.ID = {}
	check(conversion.source_id(record) == 0, "invalid target-kind type rejects")
	profile.target_kind.ID = 1
	profile.row.Name = "changed"
	check(conversion.source_id(record) == 0, "in-place row body change rejects")
	profile.row.Name = source_row.Name
	conversion.members[77].SpellGroupID = 4
	check(conversion.source_id(record) == 0, "in-place group member change rejects")
	conversion.members[77].SpellGroupID = source_row.SpellGroupID
	conversion.source_input_identity.source_sha256 = "wrong"
	check(conversion.source_id(record) == 0, "in-place input identity change rejects")
	conversion.source_input_identity.source_sha256 = SGC.SOURCE_SHA
	check(conversion.allows(record) and conversion.source_reads == valid_reads, "restoring live gates does not repeat original row decoding")
	conversion.state.classes["요정"].group = 4
	check(not conversion.allows(record) and conversion.source_reads == valid_reads, "changing selected group applies to an already cached row")
	host.job_class = "마법사"
	conversion.state.classes["마법사"].group = 5
	check(conversion.allows(record), "active character's group is read live")
	host.job_class = "요정"
	check(not conversion.allows(record), "returning to previous character's group keeps its restriction")
	binding.row_sha256 = "a".repeat(64)
	check(conversion.source_id(record) == 0, "in-place binding digest change rejects")
	binding.row_sha256 = document.sha256_text()
	check(conversion.source_id(record) == 77, "restoring the binding is admitted")
	valid_reads = conversion.source_reads
	adapter.revision += 1
	check(conversion.source_id(record) == 77 and conversion.source_reads == valid_reads + 1, "adapter revision starts a new row lifetime")
	ROWS.reset()
	check(conversion.source_id(record) == 77 and conversion.source_reads == valid_reads + 2, "definition reset starts a new row lifetime")
	var replacement = ADAPTER.new()
	replacement.bindings = adapter.bindings
	replacement.profiles = adapter.profiles
	replacement.revision = adapter.revision
	catalog.source523 = replacement
	check(conversion.source_id(record) == 77 and conversion.source_reads == valid_reads + 3, "a different adapter does not retain the previous cache")
	conversion.source_available = false
	check(conversion.source_id(record) == 0 and conversion.source_reads == valid_reads + 3, "unavailable archive rejects a previously verified document")
	conversion.source_available = true
	conversion.source_row = {}
	check(conversion.source_id(record) == 0 and conversion.source_reads == valid_reads + 4, "unavailable row is not verified")
	conversion.source_row = source_row
	check(conversion.source_id(record) == 77 and conversion.source_reads == valid_reads + 5, "newly readable row has no stale rejection")
	# A non-mastered binding cannot change allows(), even if the original
	# row fails verification. Identity consumers still require the full row.
	conversion._bound_memo.clear()
	conversion.members.clear()
	var reads_before := conversion.source_reads
	check(conversion.allows(record) and conversion.source_reads==reads_before,"unrelated group does not read the source graph")
	check(conversion.source_id(record)==77 and conversion.source_reads==reads_before+1,"identity still validates the full binding")
	conversion.members[77] = source_row.duplicate(true)
	conversion.state.classes["요정"].group = 4
	check(not conversion.allows(record),"newly constrained membership applies immediately")
	conversion.members[77].IsRequireSpellGroupMastery = false
	check(conversion.allows(record) and conversion.source_id(record)==0,"membership mismatch cannot produce an unverified identity")
	conversion.members[77].IsRequireSpellGroupMastery = true
	check(not conversion.allows(record),"an in-place mastery change is observed")
	profile.target_kind.ID = 2
	check(conversion.source_id(record)==0 and conversion.allows(record)==conversion.allows({"spell_class_id":0}),"invalid gated payload retains the previous unknown-ID policy")
	profile.target_kind.ID = 1
	check(not conversion.allows(record),"restored profile applies selected group again")
	check(not conversion.allows({"source_spell_class_id":77}) and conversion.allows({"spell_class_id":78}),"explicit IDs keep their own restrictions")
	_locked_inputs(document, source_row, conversion, catalog, record)
	host.queue_free()
	print("SPELL_GROUP_BOUND_MEMO_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

## A profile is locked when its owner has finished sharing its values. Only then
## is one complete check enough: the same locked object is the same content.
func _locked_inputs(document: String, source_row: Dictionary, conversion: Object, catalog: Object, record: Dictionary) -> void:
	var make: Callable = func() -> Dictionary: return {"row":source_row.duplicate(true),"row_json":document,"target_kind":{"ID":1},"targeting_type":{"ID":1},
		"learn_limits":[],"bonuses":[],"buffs":[],"costs":[],"cast_groups":[]}
	var adapter := ADAPTER.new()
	var binding := {"spell_id":77,"row_sha256":document.sha256_text()}
	adapter.bindings = {"source_zip_sha256":SGC.SOURCE_SHA,"skills":{"s1":binding}}
	adapter.profiles = {"s1":make.call()}
	catalog.source523 = adapter
	conversion.members = {77:source_row.duplicate(true)}
	conversion._lock_members()
	for _i: int in 3: check(conversion.source_id(record) == 77, "a writable profile is accepted")
	check(conversion._locked_accepts.is_empty(), "a writable profile is never remembered")
	adapter._share_pending = PackedStringArray(["s1"])
	while adapter.share_profile_values_step(): pass
	conversion._lock_key = []
	while conversion.lock_profiles_step(adapter): pass
	check(adapter.profiles.s1.is_read_only() and adapter.profiles.s1.row.is_read_only() and binding.is_read_only(), "the pass after sharing locks the profile and binding")
	for _i: int in 5: check(conversion.source_id(record) == 77, "a locked profile is accepted")
	var kept: Variant = conversion._locked_accepts.get("s1")
	check(kept is Array and conversion.source_id(record) == 77 and is_same(kept, conversion._locked_accepts.get("s1")), "a locked profile is checked once")
	conversion.source_input_identity.source_sha256 = "wrong"
	check(conversion.source_id(record) == 0, "the source input is still read live")
	conversion.source_input_identity.source_sha256 = SGC.SOURCE_SHA
	var other: Dictionary = source_row.duplicate(true)
	other.SpellGroupID = 4
	conversion.members[77] = other
	check(conversion.source_id(record) == 0, "another group member row is compared again")
	conversion.members[77] = source_row.duplicate(true)
	conversion._lock_members()
	var bad: Dictionary = make.call()
	bad.target_kind.ID = 2
	adapter.profiles.s1 = bad
	check(conversion.source_id(record) == 0, "another profile object is checked again")
	adapter.profiles.s1 = make.call()
	check(conversion.source_id(record) == 77, "and accepted when valid")
	adapter._share_pending = PackedStringArray(["s1"])
	while adapter.share_profile_values_step(): pass
	conversion._lock_key = []
	while conversion.lock_profiles_step(adapter): pass
	conversion.source_id(record)
	kept = conversion._locked_accepts.get("s1")
	check(is_same(kept[0], adapter.profiles.s1), "the new locked profile is the remembered one")
	adapter.revision += 1
	check(conversion.source_id(record) == 77 and not is_same(kept, conversion._locked_accepts.get("s1")), "a new adapter revision is checked again")
	kept = conversion._locked_accepts.get("s1")
	ROWS.reset()
	check(conversion.source_id(record) == 77 and not is_same(kept, conversion._locked_accepts.get("s1")), "reopened original definitions are checked again")
	conversion.source_available = false
	check(conversion.source_id(record) == 0, "an unavailable archive is not answered from memory")
	conversion.source_available = true
