extends RefCounted
## Where a player touches a placed 523 town NPC: on a pixel its displayed
## body actually draws. Since 4b355077 (2026-12-17, displayed_body_pick.gd)
## an NPC touch must hit a drawn pixel of the body, and the former fixed point
## 28 px above the feet falls outside some bodies (the mounted Aden buyer,
## 혈맹 상인, 창고지기). town_npc_far_tap_main_test (#1868) samples the same way.
## Without a mounted body (no pack, synthetic fixtures) the former point stays.
const COORD := preload("res://scripts/maps/world_coordinates.gd")
const PICK := preload("res://scripts/input/displayed_body_pick.gd")

static func screen_point(root: Window, world: Node, npc: Dictionary) -> Vector2:
	var ground: Vector2 = COORD.array_vector(npc.position)
	var fallback: Vector2 = COORD.world_to_screen(root, ground + Vector2(0, -28))
	var controller: Variant = world.get("_current523_aden_play_controller")
	var owner: Variant = controller.get("_town_npc_bodies") if is_instance_valid(controller) else null
	if not is_instance_valid(owner): return fallback
	var body: Variant = owner.bodies.get(str(npc.get("id", "")))
	if not is_instance_valid(body) or not body.has_meta("preview"): return fallback
	var preview: Variant = body.get_meta("preview")
	var r: Rect2 = preview.displayed_body_bounds()
	for bias: Vector2 in [Vector2(0.5,0.5), Vector2(0.5,0.3), Vector2(0.5,0.65), Vector2(0.4,0.45), Vector2(0.6,0.45)]:
		var actual: Vector2 = COORD.world_to_screen(root, r.position + bias * r.size)
		if PICK.preview(preview, actual) == PICK.HIT: return actual
	return fallback
