extends RefCounted
## Reuse PR270's actual item/skill image APIs. Native UI owns no identity join.
const ITEM_API="res://scripts/ui/source523_image_assets.gd"
const SKILL_API="res://scripts/ui/source523_skill_buff_images.gd"

static func resolve(hud: Node, row: Dictionary, context: Dictionary={}) -> Dictionary:
	if not is_instance_valid(hud):return _fail("source_quickslot_image_hud_unavailable")
	var world: Node=hud.get_parent()
	var entry: Variant=row.get("entry")
	if world==null or not entry is Dictionary or entry.is_empty():return _fail("source_quickslot_existing_entry_required")
	var id: String=str(entry.get("id",""))
	var info: Dictionary
	if entry.get("kind")=="item":
		var bag: Variant=hud.get("lineage_inventory_ui")
		if not is_instance_valid(bag) or not bag.has_method("_find_item_record") or not preload("res://scripts/resources/retired_assets.gd").usable(ITEM_API):return _fail("source_quickslot_item_image_owner_required")
		var record: Dictionary=item_record(hud,entry)
		if record.is_empty():return _fail("source_quickslot_existing_item_record_required")
		var api: Script=load(ITEM_API)
		if not _has_api(api,"describe_item"):return _fail("source_quickslot_item_image_owner_version_required")
		info=api.describe_item(record,id)
	elif entry.get("kind")=="skill":
		if not world.has_method("_skill_record") or not preload("res://scripts/resources/retired_assets.gd").usable(SKILL_API):return _fail("source_quickslot_skill_image_owner_required")
		var record: Variant=world.call("_skill_record",str(entry.get("skill_id",id)))
		if not record is Dictionary or record.is_empty():return _fail("source_quickslot_existing_skill_record_required")
		var api: Script=load(SKILL_API)
		# Public 46921c04: the existing producer owns guardian identity and the
		# single current-level spell relation. Never pass it through host lm_*.
		if record.get("origin")=="TWILIGHT_GUARDIAN523":
			if not _has_api(api,"describe_guardian_skill"):return _fail("source_quickslot_guardian_image_owner_version_required")
			info=api.describe_guardian_skill(record,world.get("growth"),"IconID")
		else:
			if not _has_api(api,"describe_skill"):return _fail("source_quickslot_skill_image_owner_version_required")
			info=api.describe_skill(record,"IconID")
	else:return _fail("source_quickslot_entry_kind_not_connected")
	if info.get("reason")=="unsupported_csb":return preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd").request(hud,info,context)
	if info.get("route")!="source523_images" or info.get("status")!="original_linked" or info.get("original_bytes_unchanged")!=true or not info.get("texture") is Texture2D:
		return {"ok":false,"code":"source_quickslot_original_image_unavailable","owner_result":info,"visible_index":row.get("visible_index")}
	var result: Dictionary=info.duplicate(true)
	result["ok"]=true
	result["status"]=str(info.get("source_status",""))
	return result

## The record the bag shows for a quick slot's item entry ({} when none):
## the same picture and bless state as the bag slot of that held unit (a held
## quest copy keeps its receipt-proven presentation record).
static func item_record(hud: Node, entry: Dictionary) -> Dictionary:
	if not is_instance_valid(hud) or entry.get("kind")!="item":return {}
	var world: Node=hud.get_parent()
	var bag: Variant=hud.get("lineage_inventory_ui")
	if world==null or not is_instance_valid(bag) or not bag.has_method("_find_item_record"):return {}
	var reference: String=world._quickslot_item_reference(entry) if world.has_method("_quickslot_item_reference") else str(entry.get("id",""))
	var record: Variant=world._quickslot_display_item(entry) if entry.has("catalog_source") and world.has_method("_quickslot_display_item") else bag.call("_find_item_record",reference)
	if not record is Dictionary or record.is_empty():return {}
	if not entry.has("catalog_source") and bag.has_method("_item_visual_record"):
		var visual: Variant=bag.call("_item_visual_record",reference,record)
		if visual is Dictionary and not visual.is_empty():record=visual
	return record

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"code":code}

static func _has_api(api: Script, method: String) -> bool:
	if api==null:return false
	for entry: Dictionary in api.get_script_method_list():
		if str(entry.get("name",""))==method:return true
	return false
