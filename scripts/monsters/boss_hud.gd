extends CanvasLayer
## Counts the live bosses near the player for the slow-frame record. The large
## HP panel it used to draw at the top of the screen is gone (user 2026-12-24):
## the original has none, and a boss shows its HP over its head
## (source_overhead.style_hp_bar). That bar is kept on the screen from here.
const FRAME_HITCH = preload("res://scripts/boot/frame_hitch_log.gd")

## Bottom of the HUD's top row (HP / MP, potion, wallet, menu buttons) at the
## 720 high viewport.
const TOP_ROW := 80.0

var controller: Node
## Boss slots of the controller's list. Scanning every slot (1,579 on
## aden_world) each frame only to find the few boss ones cost ~0.3 ms per PC
## frame. Rebuilt when the slot list is replaced or resized.
var _boss_cache: Array[Dictionary] = []
var _boss_source: Array = []
var _boss_source_size: int = -1

func _boss_slots() -> Array[Dictionary]:
	var source: Array = controller.slots
	if not is_same(source, _boss_source) or source.size() != _boss_source_size or (not source.is_empty() and not is_same(source[0], _boss_first)):
		_boss_source = source
		_boss_source_size = source.size()
		_boss_first = source[0] if not source.is_empty() else null
		_boss_cache.clear()
		for slot: Dictionary in source:
			if str(slot.region.get("mode","")) == "boss": _boss_cache.append(slot)
	return _boss_cache
var _boss_first: Variant = null

func _process(_delta: float) -> void:
	if not is_instance_valid(controller): return
	var near: int = 0
	for slot: Dictionary in _boss_slots():
		var monster: TwilightMonster = slot.monster as TwilightMonster if is_instance_valid(slot.monster) else null
		if not is_instance_valid(monster) or monster.dead: continue
		if monster.global_position.distance_to(controller.world.player.global_position) >= 1000.0: continue
		near += 1
		monster.hold_overhead_below(TOP_ROW)
	# Read by the frame record of a slow frame; nothing is written otherwise.
	if near > 0: FRAME_HITCH.count_untrailed("boss.near", near)
