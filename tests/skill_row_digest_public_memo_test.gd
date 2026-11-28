extends SceneTree
## current523_native_item_projection._skill_row_digest() outside registration:
## the digest per spell is kept for the last exact binding text and equals a
## fresh scan; any other text (also same length) is scanned again.
const P = preload("res://scripts/loot/current523_native_item_projection.gd")
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SKILL_ROW_DIGEST_MEMO_FAIL: ", label)

func _fresh(text: String, spell_id: int) -> String:
	return P._skill_row_digest_of(JSON.parse_string(text), spell_id)

func _initialize() -> void:
	var prior = P._swap_registration_scope(null)
	var text: String = JSON.stringify({"skills":{"a":{"spell_id":17,"row_sha256":"one"},"b":{"spell_id":18,"row_sha256":"two"},"c":{"spell_id":19,"row_sha256":"x"},"d":{"spell_id":19,"row_sha256":"y"}}})
	var same: bool = true
	for round: int in 3:
		for id: int in [17, 18, 19, 20]:
			if P._skill_row_digest(text, id) != _fresh(text, id): same = false
	check(same, "kept digests equal a fresh scan (unique, ambiguous, missing)")
	check(P._digest_text == text and P._digest_by_spell.size() == 4, "the last text and its spells are kept")
	var changed: String = text.replace("one", "new")
	check(P._skill_row_digest(changed, 17) == "new" and P._digest_by_spell.size() == 1, "same-length edited text is scanned again")
	check(P._skill_row_digest("[]", 17) == "" and P._skill_row_digest(text, 17) == "one", "non-object text and switching back answer as a scan")
	P._swap_registration_scope(prior)
	print("SKILL_ROW_DIGEST_MEMO_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
