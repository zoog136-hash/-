extends "res://scripts/cards/skill_card523.gd"
## Character-local protection of deck 41 duplicates. The static skill index
## producer does not depend on a save, lock state or an open window.
const LOCKS := "skill_card_locks523"

func material_locked(card_id: int) -> bool:
	var locks: Variant = world.ui_preferences.get(LOCKS, {})
	return not locks is Dictionary or locks.get(str(card_id), false) != false

func materials(grade_id: int = -1) -> Array:
	var entries := super.materials(grade_id)
	for entry: Dictionary in entries:
		entry.locked = material_locked(int(entry.card_id))
	return entries

## Resolve only registered cards, using the same exact skill IDs as learning.
## Never pick between two cards or match a translated name.
func registered_card(skill_id: String, spell_id: int) -> int:
	if skill_id.is_empty() or spell_id <= 0 or not problem.is_empty(): return 0
	var ids := book_cards()
	for key: String in state.get(OWNED, {}):
		ids[int(key)] = true
	var match_id := 0
	for id: int in ids:
		if int(card(id).get("SpellClassID", 0)) != spell_id or skill_key(id) != skill_id: continue
		if match_id != 0: return 0
		match_id = id
	return match_id

func change_material_lock(card_id: int, locked: bool) -> Dictionary:
	var issue := _base_problem()
	if not issue.is_empty(): return _fail(issue)
	if card(card_id).is_empty() or (copies(card_id) <= 0 and not book_cards().has(card_id)):
		return _fail("보유한 스킬 카드를 확인하세요")
	var prefs: Dictionary = world.ui_preferences
	var before: Variant = prefs.get(LOCKS, {})
	var key := str(card_id)
	if not before is Dictionary or not before.get(key, false) is bool or material_locked(card_id) == locked:
		return _fail("스킬 카드 잠금 상태를 다시 확인하세요")
	var existed := prefs.has(LOCKS)
	var updated: Dictionary = before.duplicate()
	if locked: updated[key] = true
	else: updated.erase(key)
	prefs[LOCKS] = updated
	if world._save_game_durable(true) != OK:
		if existed: prefs[LOCKS] = before
		else: prefs.erase(LOCKS)
		return _fail("스킬 카드 잠금 저장 실패")
	return {"ok":true,"locked":locked,"card_id":card_id}
