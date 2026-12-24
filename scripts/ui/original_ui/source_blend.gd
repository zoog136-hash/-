extends RefCounted
const DESTINATION_COPY = preload("res://scripts/ui/original_ui/source_destination_copy.gd")
## Original GL blend factors evaluated against a copied destination framebuffer.
## Exact shaders need their own preceding copy; generated fixed shaders do not.
const PAIRS=["770:1","1:771","1:1","770:771","1:769","1:772","774:1","772:771","772:1","770:772","1:770","0:769","774:772","774:771","772:769"]
const FACTORS={"0":"vec4(0.0)","1":"vec4(1.0)","769":"(vec4(1.0)-source)","770":"vec4(source.a)","771":"vec4(1.0-source.a)","772":"vec4(destination.a)","774":"destination"}
static var _cache: Dictionary={}
## The exact factors read the copied destination through hint_screen_texture.
## On the Android devices tried that copy samples black (the same failure that
## turned 523 characters into silhouettes, see SourceSP2Compositor), so every
## transparent original-UI pixel (item icons, AUTO/SELF, currency slots) became
## a black box while opaque skill icons looked right. Android draws with the
## nearest fixed-function blend instead until the copy is verified on devices.
static var screen_copy_available: bool = not OS.has_feature("android")
## Pair -> fixed-function canvas blend used without a destination copy.
## DST_ALPHA (772) is 1 on the opaque screen (see PAIR_META below), so the 772
## pairs equal the pair with 1 in its place: 1:772 and 772:769 add, 770:772 adds
## by alpha, 772:771 is premultiplied. 1:770 (source + destination * source
## alpha) is the premultiplied blend with 1 - source alpha written as alpha.
const FIXED={"770:771":"blend_mix","1:771":"blend_premul_alpha","770:1":"blend_add","1:1":"blend_add","1:769":"blend_add","772:1":"blend_add","774:1":"blend_add","774:771":"blend_mul","774:772":"blend_mul","0:769":"blend_mul","1:772":"blend_add","770:772":"blend_add","772:769":"blend_add","772:771":"blend_premul_alpha","1:770":"blend_premul_alpha"}
static func material(texture: Texture2D, pair: String, particle_vertex_color: bool=false) -> ShaderMaterial:
	if pair not in PAIRS:return null
	var pma: bool=bool(texture.get_meta("cocos_premultiplied",false)) and not particle_vertex_color
	var key: String=pair+":"+str(pma)+(":fixed" if not screen_copy_available else "")
	if _cache.has(key):return _cache[key]
	var factors: PackedStringArray=pair.split(":")
	var shader:=Shader.new()
	if not screen_copy_available:
		shader.code=_fixed_code(pair)
		DESTINATION_COPY.mark_copy_free(shader)
	else: shader.code="""shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D original_destination : hint_screen_texture, repeat_disable, filter_nearest;
uniform bool source_pma;
uniform bool source_display_bound = false;
uniform vec4 source_display_color = vec4(1.0);
varying vec4 original_modulation;
void vertex() {
    original_modulation = COLOR;
    if (source_display_bound) original_modulation *= source_display_color;
    if (source_pma) {
        original_modulation.rgb = floor(original_modulation.rgb * original_modulation.a * 255.0 + 0.00001) / 255.0;
    }
}
void fragment() {
    vec4 source = texture(TEXTURE, UV) * original_modulation;
    vec4 destination = textureLod(original_destination, SCREEN_UV, 0.0);
    COLOR = clamp(source * %s + destination * %s, vec4(0.0), vec4(1.0));
}
"""%[FACTORS[factors[0]],FACTORS[factors[1]]]
	var valid: bool=false
	for uniform: Dictionary in shader.get_shader_uniform_list():
		if uniform.get("name")=="source_pma":valid=true
	if not valid:return null
	var result:=ShaderMaterial.new()
	result.shader=shader
	result.set_shader_parameter("source_pma",pma)
	result.set_meta(PAIR_META,pair)
	result.set_meta(KEY_META,key)
	_cache[key]=result
	return result

## Destination alpha on the opaque root framebuffer.
## Cocos draws with glBlendFunc (one factor pair for colour and alpha), so an
## opaque sprite leaves alpha 1 under it and DST_ALPHA (772) / DST_COLOR's
## alpha (774) read 1 under any opaque UI. Godot's canvas blends on an opaque
## render target leave the destination's alpha untouched instead, and World
## canvas text leaves alpha 0 under its glyphs (measured: Label nodes in the
## World canvas, not in a CanvasLayer), so an exact 772/774 shader read 0
## there through a window's opaque background: e.g. ProductionResultScene's
## Sp_Light_13 (772:771) drew dark boxes over the 펌킨 nameplate under the
## 제작 결과 title. On the opaque root viewport those pairs read the
## destination's alpha as 1, as the original framebuffer holds it; SubViewports
## and transparent targets keep the copied alpha. (Android, without the copy,
## already draws the fixed blends, which do not read destination alpha.)
const PAIR_META := &"source_blend_pair"
const KEY_META := &"source_blend_key"
const BASE_META := &"source_blend_base"
## false draws every exact material with its copied destination alpha, as
## before (kept for the GL comparison in ui_blend_root_destination_alpha_main_test).
static var opaque_root_destination_alpha_one: bool=true

static func reads_destination_alpha(pair: String) -> bool:
	var factors: PackedStringArray=pair.split(":")
	return "772" in factors or "774" in factors

## True when `item` draws straight into the opaque root window.
static func on_opaque_root(item: CanvasItem) -> bool:
	if item==null or not item.is_inside_tree():return false
	var viewport: Viewport=item.get_viewport()
	return viewport!=null and viewport==item.get_tree().root and not viewport.transparent_bg

## The material `item` should draw with for its target: the exact material
## itself, or on the opaque root its twin reading destination alpha as 1.
## Any other material is returned unchanged.
static func for_target(material: Material, item: CanvasItem) -> Material:
	if not material is ShaderMaterial:return material
	var copied: ShaderMaterial=material.get_meta(BASE_META,material)
	var pair: String=str(copied.get_meta(PAIR_META,""))
	if pair.is_empty() or str(copied.get_meta(KEY_META,"")).ends_with(":fixed") or not reads_destination_alpha(pair):return material
	return _opaque_root_twin(copied) if opaque_root_destination_alpha_one and on_opaque_root(item) else copied

## Exact material (or its display-colour variant) -> the same material with
## the destination's alpha read as 1. Display parameters are kept.
static var _twins: Dictionary={}
static var _twin_shaders: Dictionary={}
const TWIN_LIMIT: int=4096
static func _opaque_root_twin(copied: ShaderMaterial) -> ShaderMaterial:
	var id: int=copied.get_instance_id()
	var cached: Variant=_twins.get(id)
	if cached is ShaderMaterial and (cached as ShaderMaterial).get_meta(BASE_META,null)==copied:return cached
	var shader: Shader=_twin_shader(copied.shader)
	if shader==null:return copied
	if _twins.size()>=TWIN_LIMIT:_twins.clear()
	# A fresh material with the twin shader first, then the parameters (a
	# duplicate whose shader is swapped afterwards drew without source_pma).
	var twin:=ShaderMaterial.new()
	twin.shader=shader
	for parameter: String in ["source_pma","source_display_bound","source_display_color"]:
		var value: Variant=copied.get_shader_parameter(parameter)
		if value!=null:twin.set_shader_parameter(parameter,value)
	for meta: StringName in copied.get_meta_list():twin.set_meta(meta,copied.get_meta(meta))
	twin.set_meta(BASE_META,copied)
	_twins[id]=twin
	return twin

const DESTINATION_SAMPLE := "    vec4 destination = textureLod(original_destination, SCREEN_UV, 0.0);\n"
static func _twin_shader(shader: Shader) -> Shader:
	if shader==null:return null
	var id: int=shader.get_instance_id()
	if _twin_shaders.has(id):return _twin_shaders[id]
	var twin: Shader=null
	if shader.code.contains(DESTINATION_SAMPLE):
		twin=Shader.new()
		twin.code=shader.code.replace(DESTINATION_SAMPLE,DESTINATION_SAMPLE+"    destination.a = 1.0;\n")
	_twin_shaders[id]=twin
	return twin

## Same modulation/premultiply handling as the exact shader, written straight
## to the canvas with a fixed blend. 1:1 and the other additive pairs keep the
## source colour at full weight (alpha 1 under blend_add).
static func _fixed_code(pair: String) -> String:
	var mode: String=str(FIXED.get(pair,"blend_mix"))
	var output: String="source"
	if pair in ["1:1","1:769","774:1","1:772","772:769"]: output="vec4(source.rgb, 1.0)"
	elif pair=="772:1": output="vec4(source.rgb, 1.0)"
	elif pair=="1:770": output="vec4(source.rgb, 1.0-source.a)"
	elif pair=="0:769": output="vec4(vec3(1.0)-source.rgb, 1.0)"
	elif pair=="774:771": output="vec4(source.rgb+vec3(1.0-source.a), 1.0)"
	return """shader_type canvas_item;
render_mode unshaded, %s;
uniform bool source_pma;
uniform bool source_display_bound = false;
uniform vec4 source_display_color = vec4(1.0);
varying vec4 original_modulation;
void vertex() {
    original_modulation = COLOR;
    if (source_display_bound) original_modulation *= source_display_color;
    if (source_pma) {
        original_modulation.rgb = floor(original_modulation.rgb * original_modulation.a * 255.0 + 0.00001) / 255.0;
    }
}
void fragment() {
    vec4 source = texture(TEXTURE, UV) * original_modulation;
    COLOR = clamp(%s, vec4(0.0), vec4(1.0));
}
"""%[mode,output]
