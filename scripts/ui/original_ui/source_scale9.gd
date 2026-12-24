extends Control
## Source cap-inset geometry, including negative center scales in small controls.
## Cocos 3.6 Scale9Sprite uses source corners, not a minimum control size.
const MATERIAL=preload("res://scripts/ui/original_ui/source_material.gd")
## Center/edge/corner drawing order (kept when negative scales overlap): cell, node name.
const CELLS: Array=[[1,1,"SourceSlice_1_1"],[1,0,"SourceSlice_1_0"],[1,2,"SourceSlice_1_2"],[0,1,"SourceSlice_0_1"],[2,1,"SourceSlice_2_1"],
	[0,0,"SourceSlice_0_0"],[2,0,"SourceSlice_2_0"],[0,2,"SourceSlice_0_2"],[2,2,"SourceSlice_2_2"]]

func configure(texture: Texture2D, target: Vector2, source_cap: Array, grayscale: bool=false) -> Dictionary:
	var extent: Vector2=texture.get_size()
	var cap:=Rect2(float(source_cap[0]),float(source_cap[1]),float(source_cap[2]),float(source_cap[3]))
	if cap==Rect2():cap=Rect2(extent/3.0,extent/3.0)
	if cap.size.x<=0 or cap.size.y<=0:return {"ok":false,"error":"unsupported_zero_center"}
	# Upstream disables clipping for this legacy case, possibly sampling outside
	# the source sprite. A reconstructed frame cannot prove those outside pixels.
	if cap.end.x>extent.x and cap.end.y>extent.y:return {"ok":false,"error":"unsupported_unclipped_cap_overrun"}
	var sx: Array[float]=[0.0,cap.position.x,cap.end.x,extent.x]
	var sy: Array[float]=[0.0,cap.position.y,cap.end.y,extent.y]
	var dx: Array[float]=[0.0,sx[1],target.x-(extent.x-sx[2]),target.x]
	var dy: Array[float]=[0.0,sy[1],target.y-(extent.y-sy[2]),target.y]
	# All slices show the same texture with the same shared material.
	var slice_material: ShaderMaterial=null
	for cell: Array in CELLS:
		var x: int=cell[0]
		var y: int=cell[1]
		var source:=Rect2(sx[x],sy[y],sx[x+1]-sx[x],sy[y+1]-sy[y])
		if source.size.x<=0 or source.size.y<=0:continue
		var clipped: Rect2=source.intersection(Rect2(Vector2.ZERO,extent))
		if not clipped.has_area():continue
		var factor:=Vector2((dx[x+1]-dx[x])/source.size.x,(dy[y+1]-dy[y])/source.size.y)
		if slice_material==null:slice_material=MATERIAL.original_default(texture,grayscale)
		if slice_material==null:return {"ok":false,"error":"original_material_unavailable"}
		var part:=Sprite2D.new()
		part.name=cell[2]
		part.texture=texture
		part.material=slice_material
		part.centered=false
		part.region_enabled=true
		part.region_rect=clipped
		part.region_filter_clip_enabled=true
		part.scale=factor
		part.position=Vector2(dx[x],dy[y])+(clipped.position-source.position)*factor
		add_child(part)
	size=target
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	return {"ok":true}
