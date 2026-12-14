extends "res://scripts/ui/original_ui/source_pack.gd"
## UI52 carries the Common_Slot and both atlases. The installed icon selection
## carries the omitted equipment layout. Keep this verified record local to
## its renderer, never changing the active UI52 manifest or page cache.
const MEMBER="UI/FloatingUi/CharacterInfo_EquipSlotSet_C.csb"
const SOURCE_SHA="21a56555e4590923754405db07c11e3eb8a37aa22df636080fd300a33bf631d1"
const RECORD_SHA="21fb8a4c85e322be6f5481b47c03683b876bc4c98f4e2aa10a59c49acc52ba86"
const START=87960052
const LENGTH=108980
var _ui: RefCounted

func select(ui: RefCounted, path: String) -> bool:
	if path.is_empty():return false
	var input:=FileAccess.open(path.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if input==null or input.get_length()<START+LENGTH:return false
	input.seek(START)
	var bytes:=input.get_buffer(LENGTH)
	if bytes.size()!=LENGTH or _sha256(bytes)!=RECORD_SHA:return false
	var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	if not record is Dictionary or record.get("_source_sha256")!=SOURCE_SHA:return false
	_ui=ui
	manifest_sha256=RECORD_SHA
	manifest=ui.manifest.duplicate()
	manifest.files=ui.manifest.files.duplicate()
	manifest.files[MEMBER]={"sha256":SOURCE_SHA,"bytes":35660}
	manifest.scenes={MEMBER:record}
	return true

func scene(member: String) -> Dictionary:
	return super.scene(member) if member==MEMBER else _ui.scene(member)

func scope_input(member: String) -> Dictionary:
	return super.scope_input(member) if member==MEMBER else _ui.scope_input(member)

func texture(reference: Dictionary, cocos_pixels: bool=false) -> Texture2D:
	return _ui.texture(reference,cocos_pixels)

func font(reference: Dictionary) -> FontFile:
	return _ui.font(reference)
