extends RefCounted
const DESTINATION_COPY=preload("res://scripts/ui/original_ui/source_destination_copy.gd")
## Cocos Image PNG premultiplication and Sprite opacityModifyRGB travel together.
static var _materials: Dictionary={}
static func for_blend(texture: Texture2D, blend: String, grayscale: bool=false) -> ShaderMaterial:
	var pma: bool=bool(texture.get_meta("cocos_premultiplied",false))
	var key: String=blend+":"+str(pma)+":"+str(grayscale)
	if _materials.has(key):return _materials[key]
	var mode: String={"770:1":"blend_add","770:771":"blend_mix","1:771":"blend_premul_alpha"}.get(blend,"")
	if mode.is_empty():return null
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded, %s;
uniform bool source_pma;
uniform bool source_display_bound = false;
uniform vec4 source_display_color = vec4(1.0);
uniform bool source_gray;
varying vec4 original_modulation;
void vertex() {
    original_modulation = COLOR;
    if (source_display_bound) original_modulation *= source_display_color;
    if (source_pma) {
        original_modulation.rgb = floor(original_modulation.rgb * original_modulation.a * 255.0 + 0.00001) / 255.0;
    }
}
void fragment() {
    vec4 sampled = texture(TEXTURE, UV);
    if (source_gray) {
        // ccShader_UI_Gray.frag intentionally does not apply vertex color.
        float luminance = dot(sampled.rgb, vec3(0.2126, 0.7152, 0.0722));
        COLOR = vec4(vec3(luminance), sampled.a);
    } else {
        COLOR = sampled * original_modulation;
    }
}
"""%mode
	# Reads only its own picture, like gray_blur below: no screen copy before it.
	DESTINATION_COPY.mark_copy_free(shader)
	var valid: bool=false
	for uniform: Dictionary in shader.get_shader_uniform_list():
		if uniform.get("name")=="source_pma":valid=true
	if not valid:return null
	var material:=ShaderMaterial.new()
	material.shader=shader
	material.set_shader_parameter("source_pma",pma)
	material.set_shader_parameter("source_gray",grayscale)
	_materials[key]=material
	return material
static func original_default(texture: Texture2D, grayscale: bool=false) -> ShaderMaterial:
	return for_blend(texture,"1:771" if bool(texture.get_meta("cocos_premultiplied",false)) else "770:771",grayscale)

## A not-yet-owned slot icon: ccShader_UI_Gray's luminance over a small
## 3x3 blur, slightly darkened. A shader on the original picture only (no
## new image). Shared per PMA kind.
static var _gray_blur: Dictionary={}
static func gray_blur(texture: Texture2D) -> ShaderMaterial:
	var pma: bool=bool(texture.get_meta("cocos_premultiplied",false))
	if _gray_blur.has(pma):return _gray_blur[pma]
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded, %s;
uniform float blur_texels = 1.2;
uniform float brightness = 0.78;
void fragment() {
    vec2 step = TEXTURE_PIXEL_SIZE * blur_texels;
    vec4 sum = vec4(0.0);
    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            sum += texture(TEXTURE, UV + vec2(float(x), float(y)) * step) * ((x == 0 && y == 0) ? 4.0 : 1.0);
        }
    }
    vec4 sampled = sum / 12.0;
    float luminance = dot(sampled.rgb, vec3(0.2126, 0.7152, 0.0722)) * brightness;
    COLOR = vec4(vec3(luminance), sampled.a);
}
"""%("blend_premul_alpha" if pma else "blend_mix")
	DESTINATION_COPY.mark_copy_free(shader)
	var material:=ShaderMaterial.new()
	material.shader=shader
	_gray_blur[pma]=material
	return material

## Cocos display colour/opacity per node. Nodes with the same base material
## and the same display colour share one material, so an original window
## with thousands of nodes holds only a few materials (2026-11-14 phone:
## 11,133 nodes each with its own duplicated material, 18.8 s frame).
## #522 used instance uniforms instead. Those live in the global shader
## uniform buffer, which the GLES3 driver clamps to the device's uniform
## block size (a phone's 16-64 KB = 1,024-4,096 slots, two per node). Past
## that the allocation fails ("Too many instances using shader instance
## variables") and the nodes read other slots: original windows and quick
## slots showed random colour blocks instead of their art on the phone.
const DISPLAY_CACHE_LIMIT: int=4096
## Material instance ID -> display colour -> shared variant.
static var _display_variants: Dictionary[int,Dictionary]={}
static var _display_variant_count: int=0
static var _display_shaders: Dictionary={}
## Only shaders that declare the display parameters take them; a foreign
## shader (SP2 kernels, panel layers) is left alone.
static func takes_display(material: ShaderMaterial) -> bool:
	var shader: Shader=material.shader
	if shader==null:return false
	var key: int=shader.get_instance_id()
	if not _display_shaders.has(key):
		_display_shaders[key]=shader.code.contains("uniform vec4 source_display_color") and shader.code.contains("uniform bool source_display_bound") and not shader.code.contains("instance uniform")
	return _display_shaders[key]
static func bind_display(item: CanvasItem, color: Color) -> void:
	var current: ShaderMaterial=item.material as ShaderMaterial
	if current==null:return
	var base: ShaderMaterial=display_base(current)
	if not takes_display(base):return
	var base_id: int=base.get_instance_id()
	var colors: Variant=_display_variants.get(base_id)
	var variant: ShaderMaterial=(colors as Dictionary).get(color) as ShaderMaterial if colors!=null else null
	# A cached variant whose parameters were written externally is replaced.
	if variant==null or variant.shader!=base.shader or not _bound_to(variant,color):
		if _display_variant_count>=DISPLAY_CACHE_LIMIT:
			_display_variants.clear()
			_display_variant_count=0
			colors=null
		if colors==null:colors={}
		if not colors.has(color):_display_variant_count+=1
		variant=base.duplicate()
		variant.set_meta("source_display_base",base)
		variant.set_shader_parameter("source_display_bound",true)
		variant.set_shader_parameter("source_display_color",color)
		colors[color]=variant
		_display_variants[base_id]=colors
	if current!=variant:item.material=variant
static func _bound_to(material: ShaderMaterial, color: Color) -> bool:
	var bound: Variant=material.get_shader_parameter("source_display_bound")
	var displayed: Variant=material.get_shader_parameter("source_display_color")
	if typeof(bound)!=TYPE_BOOL or bound!=true:return false
	# A vec4 uniform may read back as Vector4 rather than Color.
	if typeof(displayed)==TYPE_VECTOR4:return displayed==Vector4(color.r,color.g,color.b,color.a)
	return typeof(displayed)==TYPE_COLOR and displayed==color
## The shared factory material a display variant was made from.
static func display_base(material: ShaderMaterial) -> ShaderMaterial:
	var base: Variant=material.get_meta("source_display_base") if material!=null and material.has_meta("source_display_base") else null
	return base if base is ShaderMaterial else material
static func bind_tree_display(node: Node, color: Color) -> void:
	if node is CanvasItem:bind_display(node,color)
	# The slices of a scale-9 picture share one material: the variant found for
	# one is the variant of the next.
	var shared: Material=null
	var bound: Material=null
	for child: Node in node.get_children():
		if child.get_child_count()>0:
			bind_tree_display(child,color)
			continue
		if not child is CanvasItem:continue
		var item: CanvasItem=child
		var current: Material=item.material
		if current==null:continue
		if current!=shared:
			bind_display(item,color)
			shared=current
			bound=item.material
		elif bound!=current:item.material=bound
