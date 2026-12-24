extends RefCounted
## Original pictures named by AssetView ID (its AssetType gives the folder) for
## the 오림의 흔적 windows: the installed image pack's file, else the same frame of
## the main UI pack's own atlases (장 1·2 and 카스파 are in both).
## No texture when neither holds it: only that picture stays out.
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const Rows=preload("res://scripts/resources/current523_definition_rows.gd")
const ATLASES: Array[String]=["UI_Resource/Atlas_Orim_Traces1.plist","UI_Resource/Atlas_Texture9.plist","UI_Resource/Atlas_Hud.plist"]

static func ui_image(pack: RefCounted, asset_id: int) -> Dictionary:
	if asset_id<=0:return {}
	var views: Array[Dictionary]=Rows.related("AssetView","AssetId",asset_id)
	if views.size()!=1:return {}
	var type: int=int(views[0].get("AssetTypeId",-1))
	var file: String=str(views[0].get("FilePath",""))
	var path: String=str(Rows.row("AssetType",type).get("Path","")).path_join(file)
	var found: Dictionary=SourceImages.resolve_asset_value(asset_id,type,path)
	if found.get("ok",false) and found.get("texture") is Texture2D:return found
	for atlas: String in ATLASES:
		if not pack.manifest.get("atlases",{}).get("UI/"+atlas,{}).get("frames",{}).has(file):continue
		var frame: Texture2D=pack.texture({"plistFile":atlas,"path":file,"resourceType":1},true)
		if frame!=null:return {"ok":true,"texture":frame,"status":"main_ui_atlas_frame","provenance":{"member":{"format":"PNG","path":atlas+"#"+file}}}
	return {}

## A picture of Image/UIImage that no AssetView row names.
static func ui_file(file: String) -> Dictionary:
	return SourceImages.resolve_path("Image/UIImage/"+file,5)

## Uploads `info` into a source_asset_slot and shows it.
static func show(player: Node2D, offset: int, info: Dictionary) -> bool:
	if not info.get("texture") is Texture2D:return false
	var owner: Dictionary={"ok":true,"texture":info.texture,"status":str(info.get("status","")),"provenance":info.get("provenance",{})}
	return player.set_bound_source_asset_result(offset,owner).get("ok",false) and player.set_bound_visible(offset,true).get("ok",false)
