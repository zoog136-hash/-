extends RefCounted
## Test the current draw, not an animation envelope, effect, label or shadow.
## Sprite2D handles the texture region, frame, flips and Godot's cached opacity.
const NONE := -1
const MISS := 0
const HIT := 1

static func layer(sprite: Sprite2D, point: Vector2) -> int:
	if not is_instance_valid(sprite) or not sprite.is_visible_in_tree() or sprite.texture == null:return NONE
	if sprite.self_modulate.a<=0.0 or sprite.modulate.a<=0.0 or sprite.get_meta("source_layer_kind","")=="shadow":return NONE
	var matrix:=sprite.get_global_transform_with_canvas()
	if is_zero_approx(matrix.determinant()):return NONE
	var local:=matrix.affine_inverse()*point
	if not sprite.get_rect().has_point(local):return MISS
	return HIT if sprite.is_pixel_opaque(local) else MISS

static func preview(view: Node,point: Vector2) -> int:
	if not is_instance_valid(view):return NONE
	if not view.is_visible_in_tree() or view.modulate.a<=0.0:return MISS
	var composite: int=layer(view._composite_nodes.get("body"),point)
	if composite!=NONE:return composite
	var result:=NONE
	var sprites: Array=view._cooked_sprites if view._cooked!=null else view._layers
	for sprite: Sprite2D in sprites:
		if sprite.z_index!=0:continue
		result=maxi(result,layer(sprite,point))
		if result==HIT:break
	return result

static func actor(monster: TwilightMonster,point: Vector2) -> int:
	if monster.modulate.a<=0.0:return MISS
	var body: Node=monster.get("source_body")
	if is_instance_valid(body):return preview(body.get("preview"),point)
	var source: Node=monster.source_m_view
	if is_instance_valid(source):
		var current: Node=source.get("_preview")
		if is_instance_valid(current):return preview(current,point)
		var native_layers: Variant=source.get("_layers")
		if not native_layers is Array:return MISS
		var result:=NONE
		for sprite: Sprite2D in native_layers:
			result=maxi(result,layer(sprite,point))
			if result==HIT:break
		return result
	var flat:=layer(monster.sprite,point)
	return MISS if flat==NONE and "source_body" in monster else flat

static func front(candidate: Node2D, prior: Node2D) -> bool:
	if prior==null:return true
	if candidate.z_index!=prior.z_index:return candidate.z_index>prior.z_index
	if candidate.global_position.y!=prior.global_position.y:return candidate.global_position.y>prior.global_position.y
	return candidate.is_greater_than(prior)
