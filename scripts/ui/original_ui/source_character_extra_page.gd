extends "res://scripts/ui/original_ui/source_pack.gd"
## UI52 carries the Common_Slot and both atlases. The installed icon selection
## carries the omitted equipment layout. Keep this verified record local to
## its renderer, never changing the active UI52 manifest or page cache.
const MEMBER="UI/FloatingUi/CharacterInfo_EquipSlotSet_C.csb"
const SOURCE_SHA="21a56555e4590923754405db07c11e3eb8a37aa22df636080fd300a33bf631d1"
const RECORD_SHA="21fb8a4c85e322be6f5481b47c03683b876bc4c98f4e2aa10a59c49acc52ba86"
const START=87960052
const LENGTH=108980
## The card page (source_character_card_page): the same index's record of D.
const CARDS={"member":"UI/FloatingUi/CharacterInfo_EquipSlotSet_D.csb","sha256":"7ff36884b3aa2bafb0fd98eb00c2554215a72b87ccd19eaac96ca87252148aaa",
	"record_sha256":"6dc63e25dbefbc930665fe593bf428c945cb7012d217d9d7dad0fd24f3588168","start":88148441,"length":116832,"bytes":30320}
## The equipment window's page dot (Sp_On / Sp_Off of Atlas_Common).
const PAGE_ICON={"member":"UI/FloatingUi/CharacterInfo_EquipInfo_PageIcon.csb","sha256":"409272b6b049f5a96b2470ef16deea4c6c0514cb9cc53c950cd20b9608ab7139",
	"record_sha256":"bae9e9c7e91bb954ed77b6b369827033cabe0db663b3208f21fa1d3a9aadcce1","start":87667978,"length":5002,"bytes":1716}
const EQUIPMENT={"member":MEMBER,"sha256":SOURCE_SHA,"record_sha256":RECORD_SHA,"start":START,"length":LENGTH,"bytes":35660}
var _ui: RefCounted
var _page_member: String

func select(ui: RefCounted, path: String, page: Dictionary=EQUIPMENT) -> bool:
	if path.is_empty():return false
	var input:=FileAccess.open(path.get_base_dir().path_join("complete_pack/original_ui.json"),FileAccess.READ)
	if input==null or input.get_length()<page.start+page.length:return false
	input.seek(page.start)
	var bytes:=input.get_buffer(page.length)
	if bytes.size()!=page.length or _sha256(bytes)!=page.record_sha256:return false
	var record: Variant=JSON.parse_string(bytes.get_string_from_utf8())
	if not record is Dictionary or record.get("_source_sha256")!=page.sha256:return false
	_ui=ui
	_page_member=page.member
	manifest_sha256=page.record_sha256
	manifest=ui.manifest.duplicate()
	manifest.files=ui.manifest.files.duplicate()
	manifest.files[_page_member]={"sha256":page.sha256,"bytes":page.bytes}
	manifest.scenes={_page_member:record}
	return true

func scene(member: String) -> Dictionary:
	return super.scene(member) if member==_page_member else _ui.scene(member)

func scope_input(member: String) -> Dictionary:
	return super.scope_input(member) if member==_page_member else _ui.scope_input(member)

func texture(reference: Dictionary, cocos_pixels: bool=false) -> Texture2D:
	return _ui.texture(reference,cocos_pixels)

func font(reference: Dictionary) -> FontFile:
	return _ui.font(reference)
