extends SceneTree
## Every equipment, bag and quick slot picture names the same original
## Common_Slot node. Its read-only pack record is read once per controller, not
## once per picture, with the same contract as a direct read.
const MEMBER := "UI/CommonUi/Common_Slot.csb"
const PICTURES := 21

class FixturePack extends RefCounted:
	var manifest_sha256 := "a".repeat(64)
	var manifest := {"externally_bound_texture_nodes": {MEMBER: [10, 99]}}
	var width := 64
	var reads := 0

	func layout_source(_member: String) -> Dictionary:
		reads += 1
		return {}

	func scene(member: String) -> Dictionary:
		if member != MEMBER: return {}
		var widget := {"name": "Icon", "position": [3, 5], "size": [width, 64], "anchorPoint": [0.5, 0.5]}
		var icon := {"_offset": 10, "classname": "Sprite", "options": {"widgetOptions": widget, "blendFunc": {"src": 1, "dst": 771}}, "children": []}
		return {"_source_sha256": "b".repeat(64), "nodeTree": {"_offset": 1, "classname": "Node", "options": {}, "children": [icon]}}

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("ICON_SLOT_CONTRACT_FAIL: ", label)

func _run() -> void:
	var scene: Script = load("res://scripts/ui/original_ui/sprite_scene.gd")
	var controller: Node = (load("res://scripts/ui/original_ui/source_main_hud.gd") as Script).new()
	var pack := FixturePack.new()
	controller._pack = pack
	var direct: Dictionary = scene.external_scene_slot_contract(pack, MEMBER, 10)
	check(direct.get("ok", false), "the fixture slot has a contract")
	pack.reads = 0
	var same := true
	for index: int in PICTURES:
		var context := {"member": MEMBER, "node_offset": 10, "physical_slot": str(index)}
		var result: Dictionary = controller._native_icon_context(context)
		same = same and result.source_slot_contract == direct and result.physical_slot == str(index) and not context.has("source_slot_contract")
		# A receiver that writes into its contract changes no other picture's.
		result.source_slot_contract.stable_component_target["node_offset"] = -1
		result.source_slot_contract.original_widget_options.position[0] = 999
	check(same, "every picture gets the contract of a direct read")
	check(pack.reads == 1, "%d pictures read the slot record %d times" % [PICTURES, pack.reads])
	pack.reads = 0
	for _i: int in 2:
		check(not controller._native_icon_context({"member": MEMBER, "node_offset": 99}).source_slot_contract.get("ok", true), "a node that is no picture is refused")
	check(pack.reads == 2, "a refusal is asked again")
	check(not controller._native_icon_context({}).source_slot_contract.get("ok", true), "a context without a node is refused")
	var other := FixturePack.new()
	other.width = 80
	controller._pack = other
	check(controller._native_icon_context({"member": MEMBER, "node_offset": 10}).source_slot_contract == scene.external_scene_slot_contract(other, MEMBER, 10), "another pack is read again")
	controller.free()
	print("ICON_SLOT_CONTRACT_REUSE_RESULT ", JSON.stringify({"checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)
