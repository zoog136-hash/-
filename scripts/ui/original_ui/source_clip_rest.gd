extends RefCounted
## A clip leaves its nodes in its last pose. A page that keeps its nodes takes
## them back to the pose they were built in, as a newly built page shows them.
const META="source_clip_rest"

## Plays `clip`; the first time, what the player's timelines move is kept.
static func play(player: Node2D, clip: String, repeat: bool) -> bool:
	if not player.has_meta(META):player.set_meta(META,_pose(player))
	return player.play(clip,repeat).get("ok",false)

## Ends the clip and shows the built pose again. A player that never played
## already has it.
static func rest(player: Node2D) -> void:
	if not player.has_meta(META):return
	player.stop()
	for row: Dictionary in player.get_meta(META):
		var node: Node2D=row.node
		if not is_instance_valid(node):continue
		if row.has("visible"):node.visible=row.visible
		node.transform=row.transform
		for key: String in row.meta:node.set_meta(key,_copy(row.meta[key]))
		if row.has("origin"):(node.get_node("SourceContentOrigin") as Node2D).position=row.origin
		if row.has("texture"):
			var sprite: Sprite2D=node.get_meta("source_sprite")
			sprite.texture=row.texture
			sprite.material=row.material
			sprite.position=row.at
	player._sync_source_display(player,player._source_parent_display())
	player.remove_meta(META)

static func _pose(player: Node2D) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	var seen: Dictionary={}
	for timeline: Dictionary in player.source_tree.get("action",{}).get("timeLines",[]):
		var tag:=int(timeline.actionTag)
		var node: Node2D=player._tags.get(tag)
		if node==null:continue
		# Only a clip that shows or hides a node gives its visibility back; the
		# page itself decides the others.
		if timeline.property=="VisibleForFrame" and seen.has(tag):seen[tag]["visible"]=node.visible
		if seen.has(tag):continue
		var row: Dictionary={"node":node,"transform":node.transform,"meta":{}}
		seen[tag]=row
		if timeline.property=="VisibleForFrame":row["visible"]=node.visible
		var origin: Node2D=node.get_node_or_null("SourceContentOrigin")
		if origin!=null:row["origin"]=origin.position
		for key: String in ["source_rgba","source_scale","source_rotation","source_anchor","source_blend"]:
			if node.has_meta(key):row.meta[key]=_copy(node.get_meta(key))
		if node.has_meta("source_sprite"):
			var sprite: Sprite2D=node.get_meta("source_sprite")
			row.merge({"texture":sprite.texture,"material":sprite.material,"at":sprite.position})
		rows.append(row)
	return rows

static func _copy(value: Variant) -> Variant:
	return value.duplicate() if value is Array else value
