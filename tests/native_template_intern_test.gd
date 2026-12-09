extends SceneTree
## TemplateStore._shared_record() (the flat interning used by item_register)
## returns exactly what the recursive _shared() returns: equal values, the same
## key order and the same nested containers. Synthetic records always; every
## record of the device's baked native item templates when it is present.
const PROJECTION = preload("res://scripts/loot/current523_native_item_projection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("NATIVE_TEMPLATE_INTERN_FAIL ", label)

func _initialize() -> void: call_deferred("run")

func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b): return false
	if a is Dictionary:
		if (a as Dictionary).keys() != (b as Dictionary).keys(): return false
		for key: Variant in a:
			if not _same(a[key], b[key]): return false
		return true
	if a is Array:
		if (a as Array).size() != (b as Array).size() or (a as Array).is_typed() != (b as Array).is_typed(): return false
		for index: int in (a as Array).size():
			if not _same(a[index], b[index]): return false
		return true
	return a == b

func _compare(record: Dictionary, label: String) -> bool:
	var fast := PROJECTION.TemplateStore.new()
	var slow := PROJECTION.TemplateStore.new()
	var left: Dictionary = fast._shared_record(record.duplicate(true))
	var right: Variant = slow._shared(record.duplicate(true))
	var same: bool = right is Dictionary and _same(left, right) and fast.strings.keys() == slow.strings.keys()
	if not same: check(false, "flat interning equals recursive interning: " + label)
	return same

func run() -> void:
	var typed: Array[int] = [7, 8]
	var samples: Array[Dictionary] = [
		{},
		{"name": "검", "sourceId": "m523:item:1", "level": 0, "price": 1.5, "flag": true},
		{"name": "검", "nested": {"a": "검", "b": [1, "검", {"c": "x"}]}, "list": ["a", "a", 2], "typed": typed},
		{&"name": "검", 3: "three", "x": null},
	]
	var all_same: bool = true
	for index: int in samples.size():
		all_same = _compare(samples[index], "sample %d" % index) and all_same
	check(all_same, "synthetic records intern identically")
	# Pooling: a String seen before comes from the pool in both paths.
	var store := PROJECTION.TemplateStore.new()
	store._shared_record({"a": "pooled"})
	check(store.strings.has("pooled") and store.strings.has("a"), "keys and String values join the pool")
	var templates: Variant = PROJECTION._open_templates()
	var compared: int = 0
	if templates != null:
		var ok: bool = true
		for id: String in templates.offsets:
			templates.file.seek(int(templates.offsets[id]))
			var value: Variant = templates.file.get_var()
			if not value is Dictionary or (value as Dictionary).is_empty(): continue
			ok = _compare(value, "template " + id) and ok
			compared += 1
			if not ok: break
		check(ok and compared > 0, "every baked light record interns identically (%d)" % compared)
	print("NATIVE_TEMPLATE_INTERN_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "baked_records_compared": compared}))
	quit(0 if failures.is_empty() else 1)
