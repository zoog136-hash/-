extends RefCounted
## Frozen reference for ccd0f03e / e235d97d, shared by the timing and key tests.
const RETIRED_OPTION_FIELD := {
	"cursed": true, "curse": true, "non_damageable": true, "damageable": true,
	"indestructible": true, "weapon_damage_prevention": true,
}

static func _before_options(game_db: Dictionary, catalog_db: Dictionary) -> void:
	for source: Dictionary in [game_db, catalog_db]:
		for category: String in ["아이템"]:
			var raw_entries: Variant = source.get(category, [])
			if not (raw_entries is Array):
				continue
			for raw_entry: Variant in raw_entries as Array:
				if raw_entry is Dictionary:
					_before_entry(raw_entry as Dictionary)

static func _before_entry(entry: Dictionary) -> void:
	for key: Variant in entry.keys():
		if RETIRED_OPTION_FIELD.has(str(key)):
			entry.erase(key)
	if str(entry.get("bless_state", "")).to_lower() in ["cursed", "저주"]:
		entry.erase("bless_state")
	var description: String = str(entry.get("desc", ""))
	var kept: PackedStringArray = []
	for fragment: String in description.split("·"):
		var part: String = fragment.strip_edges()
		if part.contains("손상") or part.contains("저주"):
			continue
		kept.append(part)
	entry["desc"] = " · ".join(kept)
	# Keep the encyclopedia detail lines aligned with the summary description.
	var options_value: Variant = entry.get("sourceOptions", null)
	if options_value is Array:
		var normalized_options: Array = []
		for raw_option: Variant in options_value as Array:
			var option_text: String = str(raw_option).strip_edges()
			if option_text.contains("손상") or option_text.contains("저주"):
				continue
			normalized_options.append(option_text)
		entry["sourceOptions"] = normalized_options
