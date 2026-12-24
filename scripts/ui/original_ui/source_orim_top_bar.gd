extends RefCounted
## Record of the original 오림의 흔적 top bar (UI/Main/Set_T_Top_TracesOrim.csb):
## level and experience gauge, and the token count with its clip
## Fx_ItemInfo_On. No installed manifest lists this scene (neither the main UI
## pack's nor the complete one's), so its authored layout is written out here,
## node by node, for the same renderer that draws every other original scene.
## Pictures and fonts come from the installed pack.
## Left out: the light running over the gauge (FX_Hud_Bar_0nn and
## FX_Hud_BarEnd_0nn, not in the main UI pack), the hidden Sp_Bg and Img_Line
## (its picture is in no pack).
const MEMBER="UI/Main/Set_T_Top_TracesOrim.csb"
const SOURCE_SHA="f0ea8f540170c72529c4255a5f0e8af70f076105dc59f75050c76f4462d58d7d"
const COMMON="UI_Resource/Atlas_Common.plist"
const COMMON2="UI_Resource/Atlas_Common2.plist"
const HUD="UI_Resource/Atlas_Hud.plist"
const FONT="Font/font_B.ttf"
const TOKEN_CLIP="Fx_ItemInfo_On"
const TOKEN_TEXT: int=7464
const GLOW: int=8388
## [offset, parent, class, name, position, size, anchor, scale, picture / text...]
const NODES: Array=[
	[7068,148,"SingleNode","Nd_ItemInfo",[60.0,-53.5]],
	[8916,7068,"ImageView","Img_Bg",[160.05,0.0],[385.0,110.0],[1.0,0.5],[0.3,0.3],COMMON,"Fx_Glow_04.png",[62.0,0.0,4.0,128.0]],
	[7900,7068,"SingleNode","Nd_Fx_Select",[0.0,0.0]],
	[GLOW,7900,"ImageView","Img_Bg",[160.05,0.0],[385.0,110.0],[1.0,0.5],[0.3,0.3],COMMON,"Fx_Glow_04.png",[63.0,0.0,3.0,128.0]],
	[TOKEN_TEXT,7068,"Text","Label_TokenOfOrim",[149.0,0.0],[72.0,24.0],[1.0,0.5],[1.0,1.0],17,2,1,1,[0.5,-1.0]],
	[7132,7068,"Sprite","Sp_Icon",[66.0,0.0],[32.0,32.0],[0.5,0.5],[0.9,0.9],COMMON2,"Com_Icn_TokenOfOrim.png"],
	[3852,148,"SingleNode","Nd_Gauge_Orim",[0.0,-25.0]],
	[6512,3852,"Sprite","Sp_Bg01",[0.0,1.0],[168.0,30.0],[1.0,0.5],[1.46,1.0],HUD,"Hud_SkillCharge_Bg03.png"],
	[6100,3852,"Sprite","Sp_Bg02",[0.0,1.0],[168.0,30.0],[0.0,0.5],[1.46,1.0],HUD,"Hud_SkillCharge_Bg03.png"],
	[5764,3852,"Sprite","Sp_Gauge_BG",[0.0,0.0],[472.0,42.0],[0.5,0.5],[1.0,1.0],COMMON2,"Com_Orim_GaugeFrame.png"],
	[3916,3852,"LoadingBar","LoadingBar_Orim",[0.0,3.5],[447.0,15.0],[0.5,0.5],[1.0,1.0],COMMON2,"Com_Orim_Gauge.png"],
	[956,148,"SingleNode","Nd_Gauge_Orim_Hard",[0.0,-25.0]],
	[3360,956,"Sprite","Sp_Bg01",[0.0,1.0],[168.0,30.0],[1.0,0.5],[1.46,1.0],HUD,"Hud_SkillCharge_Bg03.png"],
	[3032,956,"Sprite","Sp_Bg02",[0.0,1.0],[168.0,30.0],[0.0,0.5],[1.46,1.0],HUD,"Hud_SkillCharge_Bg03.png"],
	[2696,956,"Sprite","Sp_Gauge_BG",[0.0,0.0],[472.0,42.0],[0.5,0.5],[1.0,1.0],COMMON2,"Com_Orim_GaugeFrame.png"],
	[1020,956,"LoadingBar","LoadingBar_Orim",[0.0,3.5],[447.0,15.0],[0.5,0.5],[1.0,1.0],COMMON2,"Com_Orim_Gauge_Hard.png"],
	[588,148,"Text","Label_Title",[-210.0,-21.5],[16.0,16.0],[0.0,0.5],[1.0,1.0],16,0,0,0,[1.0,-1.0]],
	[216,148,"Text","Label_Level",[-191.0,-19.5],[18.0,20.0],[0.0,0.5],[1.0,1.0],20,0,2,0,[1.0,-1.5]],
]
## offset -> [alpha, r, g, b] where not opaque white.
const COLORS: Dictionary={8916:[33,255,255,255],GLOW:[0,255,208,111],TOKEN_TEXT:[255,255,245,224],588:[255,255,246,221],216:[255,255,246,221]}
## The clip's two tracks: the glow behind the count and the count's own size.
const CLIP: Array=[140,160]
const GLOW_ALPHA: Array=[[140,0],[145,168],[160,0]]
const TEXT_SCALE: Array=[[140,1.0],[145,1.3],[154,1.0]]

static func record() -> Dictionary:
	var root: Dictionary=_node(148,"Node",_widget("Node",0,[0.0,0.0],[0.0,0.0],[0.0,0.0],[1.0,1.0],[255,255,255,255]))
	var by_offset: Dictionary={148:root}
	for row: Array in NODES:
		var plain: bool=row.size()==5
		var widget: Dictionary=_widget(row[3],row[0],row[4],[0.0,0.0] if plain else row[5],[0.0,0.0] if plain else row[6],[1.0,1.0] if plain else row[7],COLORS.get(row[0],[255,255,255,255]))
		var options: Dictionary={"nodeOptions":widget} if row[2] in ["SingleNode","Sprite"] else {"widgetOptions":widget}
		match row[2]:
			"Sprite":options.merge({"fileNameData":_file(row[8],row[9]),"blendFunc":[1,771]})
			"LoadingBar":options.merge({"textureData":_file(row[8],row[9]),"percent":90,"direction":0})
			"ImageView":options.merge({"fileNameData":_file(row[8],row[9]),"capInsets":row[10].duplicate(),"scale9Size":row[5].duplicate(),"scale9Enabled":1})
			"Text":
				widget.rotationSkew=[10.0,0.0]
				options.merge({"fontResource":_file("",FONT),"fontName":"","fontSize":row[8],"text":"Lv" if row[3]=="Label_Title" else "0",
					"areaWidth":0,"areaHeight":0,"hAlignment":row[9],"vAlignment":row[10],"touchScaleEnable":0,"isCustomSize":row[11],
					"outlineEnabled":0,"outlineColor":[255,0,0,0],"outlineSize":1,"shadowEnabled":1,"shadowColor":[255,0,0,0],
					"shadowOffsetX":row[12][0],"shadowOffsetY":row[12][1],"shadowBlurRadius":0})
		var node: Dictionary=_node(row[0],row[2],options)
		by_offset[row[0]]=node
		(by_offset[row[1]].children as Array).append(node)
	var tracks: Array=[
		{"property":"Alpha","actionTag":GLOW,"frames":GLOW_ALPHA.map(func(key: Array) -> Dictionary:return {"intFrame":_key("IntFrame",key[0],{"value":key[1]})})},
		{"property":"Scale","actionTag":TOKEN_TEXT,"frames":TEXT_SCALE.map(func(key: Array) -> Dictionary:return {"scaleFrame":_key("ScaleFrame",key[0],{"scale":[key[1],key[1]]})})}]
	return {"nodeTree":root,"action":{"duration":CLIP[1],"speed":1.0,"timeLines":tracks},"animationList":[{"name":TOKEN_CLIP,"startIndex":CLIP[0],"endIndex":CLIP[1]}],
		"textures":[],"_source_sha256":SOURCE_SHA,"_decode_blockers":[]}

static func _node(offset: int, kind: String, options: Dictionary) -> Dictionary:
	return {"_offset":offset,"classname":kind,"customClassName":"","options":options,"children":[]}

## The node's offset stands in for the authored action tag: it only links a
## track to its node.
static func _widget(name: String, tag: int, position: Array, size: Array, anchor: Array, scale: Array, color: Array) -> Dictionary:
	return {"name":name,"actionTag":tag,"rotationSkew":[0.0,0.0],"zOrder":0,"visible":1,"alpha":color[0],"tag":0,"position":position.duplicate(),
		"scale":scale.duplicate(),"anchorPoint":anchor.duplicate(),"color":[255,color[1],color[2],color[3]],"size":size.duplicate(),"flipX":0,"flipY":0,
		"ignoreSize":0,"touchEnabled":0,"frameEvent":"","customProperty":"","callBackType":"","callBackName":"","layoutComponent":{}}

static func _file(atlas: String, path: String) -> Dictionary:
	return {"path":path,"plistFile":atlas,"resourceType":0 if atlas.is_empty() else 1}

static func _key(type: String, frame: int, value: Dictionary) -> Dictionary:
	return {"_type":type,"_offset":0,"frameIndex":frame,"tween":1,"easingData":{"type":0,"points":[]}}.merged(value)
