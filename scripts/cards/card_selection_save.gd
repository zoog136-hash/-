extends RefCounted
## Scoped save ownership for existing validated primary/secondary selections.
## No cost, reward, eligibility or cap rules live here.
const PRIMARY_SCROLL = preload("res://scripts/cards/native_primary_card_scroll.gd")

var _candidate: Dictionary = {}

func authorizes(staged: Dictionary) -> bool:
	return not _candidate.is_empty() and staged == _candidate

func commit(world: Node, quiet: bool, staged: Dictionary) -> Error:
	if not _candidate.is_empty(): return ERR_BUSY
	var owners: int = int(staged.has("equipped_catalog")) + int(staged.has("card_option_awakening"))
	if not staged.has("hp") or not staged.has("mp"):return ERR_INVALID_PARAMETER
	# PR231 carries immutable inventory/physical/option snapshots with a primary
	# selection. PR248 carries only the selected owner and vitals. Both retain
	# their exact atomic boundary; the wider form cannot debit another owner.
	if staged.size()==6:
		for field: String in ["equipped_catalog","inventory","item_instances","card_option_awakening","hp","mp"]:
			if not staged.has(field):return ERR_INVALID_PARAMETER
		if owners!=2 or staged.inventory!=world.inventory or staged.item_instances!=world.item_instances or staged.card_option_awakening!=world.option_awakening.export_state():return ERR_INVALID_DATA
	elif staged.size()!=3 or owners!=1:return ERR_INVALID_PARAMETER
	var key: String = "equipped_catalog" if staged.has("equipped_catalog") else "card_option_awakening"
	if not staged[key] is Dictionary: return ERR_INVALID_PARAMETER
	return _write(world, quiet, staged)

## The scroll owns its exact debit. Publish the bag and selected card only
## after both have crossed the existing card selection writer together.
func commit_scroll(world: Node, selection: Dictionary, equipped: Dictionary, vitals: Dictionary) -> Dictionary:
	if not _candidate.is_empty(): return {"ok": false, "error": "카드 저장 처리 중 · 주문서 보존"}
	var paid: Dictionary = PRIMARY_SCROLL.stage_payment(world, selection)
	if not paid.get("ok", false): return paid
	var staged: Dictionary = paid.overrides
	staged.merge({"equipped_catalog": equipped, "hp": vitals.hp, "mp": vitals.mp})
	if _write(world, true, staged) != OK: return {"ok": false, "error": "저장 실패 · 기존 카드와 주문서 보존"}
	return paid


func _write(world: Node, quiet: bool, staged: Dictionary) -> Error:
	for vital: String in ["hp","mp"]:
		var value: Variant = staged[vital]
		if typeof(value) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(value)) or float(value) != floorf(float(value)) or float(value) < 0: return ERR_INVALID_PARAMETER
	_candidate = staged.duplicate(true)
	var result: Error = world._save_game(quiet, staged)
	_candidate.clear()
	return result
