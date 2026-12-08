extends SceneTree
## current523_native_stack.forget_proofs(): a plain-stack handoff forgets only
## the handed physical IDs. The other cached per-entry proofs and the source
## archive identity stay, so the next save does not rebuild every definition of
## the bag (a 400-item bag spent ~160 ms in save.own_proofs on the return save
## when clear_proof_cache() emptied the dictionary forget_proofs() kept).
const STACK = preload("res://scripts/loot/current523_native_stack.gd")

var checks: int = 0
var failures: Array = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label)

func _init() -> void:
	STACK.clear_proof_cache()
	var identity: Dictionary = {"source_sha256":"proof-identity-fixture"}
	STACK._proof_identity = identity
	for uid: String in ["kept-a","kept-b","handed"]:
		STACK._proof_cache[uid] = [{"name":uid},{"remaining":1},null]
	STACK._last_valid_inputs = ["whole-bag proof"]
	STACK.forget_proofs(["handed"])
	check(STACK._proof_cache.has("kept-a") and STACK._proof_cache.has("kept-b"),"the other physical items keep their per-entry proofs")
	check(not STACK._proof_cache.has("handed"),"the handed physical item's proof is forgotten")
	var kept: Array = STACK._proof_cache.get("kept-a",[])
	check(kept.size() == 3 and kept[1] == {"remaining":1},"a kept proof is unchanged")
	check(STACK._proof_identity == identity,"the source archive identity is kept")
	check(STACK._last_valid_inputs.is_empty(),"the whole-bag proof is cleared as clear_proof_cache() clears it")
	STACK.clear_proof_cache()
	check(STACK._proof_cache.is_empty() and STACK._proof_identity == null,"clear_proof_cache() still clears everything")
	print("NATIVE_STACK_FORGET_PROOFS_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
