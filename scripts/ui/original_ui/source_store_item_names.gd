extends RefCounted
## Cold name-only store rows can otherwise run Identity._ensure_index()
## inside a single icon binding. Only the two verified disk tables use
## this path. Nothing here holds a world, slot, scene or item instance.
const Identity=preload("res://scripts/ui/source523_item_identity.gd")
const Source=preload("res://scripts/resources/current523_definition_rows.gd")
const HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const Images=preload("res://scripts/ui/source523_image_assets.gd")

static var _task: int=-1
static var _failed_generation: int=-1

static func ready(record: Dictionary, title: String) -> bool:
	if Identity._integer(record.get("source_item_class_id")):return true
	var generation:=Source.cache_generation()
	if Identity._indexed_generation==generation and not Identity._by_name.is_empty():return true
	if generation==_failed_generation or not Source._open():return true
	generation=Source.cache_generation()
	for key: String in ["sourceId","source_id"]:
		var raw:=str(record.get(key,""))
		if raw.begins_with("m523:item:") and raw.trim_prefix("m523:item:").is_valid_int():return true
	for label: String in [title,str(record.get("name",""))]:
		var start:=label.get_slice("@@@",0).rfind(Identity.NATIVE_SUFFIX)
		if start>=0:
			var digits:=label.substr(start+Identity.NATIVE_SUFFIX.length()).get_slice(" ",0)
			if digits.is_valid_int() and int(digits)>0:return true
	if Images._shop_item_class_id(record)>0 or Images._wallet_item_class_id(record,title)>0:return true
	var publisher:=str(record.get("sourceId",""))
	if publisher.is_valid_int() and int(publisher)>0 and Identity._bare_name(record,title)==Identity.original_name(int(publisher)):return true
	if _task>=0:return false
	# A memory trim can have evicted the description relation even when
	# both tables are available. Build the same compact ID relation from
	# its verified column on the worker, never on the input frame.
	var relation: Dictionary=Source._relations.get("DescData_Korean:ID",{})
	var phase:=HITCH.now()
	var items:=_item_columns()
	if HITCH.enabled:phase=HITCH.detail_next("store.names_items",phase)
	var labels:=_label_input()
	if HITCH.enabled:HITCH.detail("store.names_labels",phase)
	if items.is_empty() or labels.is_empty():return true
	var result: Dictionary={}
	_task=WorkerThreadPool.add_task(_build.bind(items,labels,relation,result),false,"NPC item names")
	if _task<0:return true
	_publish(generation,result)
	return false

## The five input columns are the same verified columns Identity already
## reads on Main. Copy their scalar values, never the shared file cursor.
## Opening the large ItemClass file a second time repeated its verification.
static func _item_columns() -> Array:
	var items: Source.DiskTable=Source._tables.get("ItemClass",{}).get("disk")
	if items==null:return []
	var columns: Array=[]
	for field: String in ["ID","DescID","IdentifiedDescID","IconID","TestItem"]:
		var column: Variant=Source.column("ItemClass",field)
		if column.size()!=items.row_offsets.size():
			if field!="IdentifiedDescID" and field!="TestItem":return []
			column=[]
			column.resize(items.row_offsets.size())
		columns.append(column.duplicate())
	return columns

## Tens of thousands of random description reads need an independent cursor.
## Keep the original verifier, including support for compressed seeds.
## Resolve selection on Main, then hash and open through the existing
## mutex-protected verifier on the worker. Even a missing verification
## stamp must not cause the touch handler to hash DescData_Korean.
static func _label_input() -> Dictionary:
	const table:="DescData_Korean"
	var live: Source.DiskTable=Source._tables.get(table,{}).get("disk")
	if live==null:return {}
	var name:="disk_"+table
	var key:=Source._existing_store_key(name,table,Source._bake_key(table))
	if key.is_empty():return {}
	var entry:=Source.BAKE._checked_entry(name,key)
	if entry.is_empty() or int(entry.meta.get("bytes",-1))!=live.file.get_length():return {}
	var copy:=Source.DiskTable.new()
	copy.row_offsets=live.row_offsets
	copy.column_offsets=live.column_offsets
	copy.columns=live.columns
	return {"disk":copy,"entry":entry.duplicate(true)}

static func _label(labels: Source.DiskTable, relation: Dictionary, id: Variant, description: int) -> String:
	if not Identity._integer(id):return ""
	var at:=Source._unique_relation_row(relation,int(id))
	if at<0:return ""
	# Read only the required value of the same validated DiskTable row.
	labels.file.seek(labels.row_offsets[at])
	var values: Variant=labels.file.get_var()
	if not values is Array or values.size()!=labels.columns.size():return ""
	return str(values[description]).strip_edges()

## Preserve source order and all candidates. Identity.by_name still decides
## same-icon ties and rejects ambiguous names. Never publish a partial scan.
static func _build(columns: Array, input: Dictionary, relation: Dictionary, result: Dictionary) -> void:
	var labels: Source.DiskTable=input.disk
	labels.file=Source.BAKE._open_storage("disk_DescData_Korean",input.entry)
	if labels.file==null or labels.file.get_length()!=int(input.entry.meta.bytes):return
	if relation.is_empty():
		var id_pos:=labels.columns.find("ID")
		if id_pos<0:return
		var ids: Variant=labels.column(id_pos)
		if not ids is PackedFloat64Array or ids.size()!=labels.row_offsets.size():return
		# Pure column-to-index helper. Preserves duplicates and unsorted IDs.
		relation=Source._npc_compact_relation(ids)
		if relation.is_empty():return
	var description:=labels.columns.find("Description")
	if description<0:return
	var names: Dictionary={}
	for at: int in columns[0].size():
		if columns[4][at]==true or not Identity._integer(columns[3][at]):continue
		var text:=_label(labels,relation,columns[2][at],description)
		if text.is_empty():text=_label(labels,relation,columns[1][at],description)
		if text.is_empty():continue
		if not names.has(text):names[text]=[]
		names[text].append([int(columns[0][at]),int(columns[3][at])])
	if labels.file.get_error()==OK:result.names=names

static func _publish(generation: int, result: Dictionary) -> void:
	while not WorkerThreadPool.is_task_completed(_task):
		await Engine.get_main_loop().process_frame
	WorkerThreadPool.wait_for_task_completion(_task)
	_task=-1
	if generation!=Source.cache_generation():return
	if Identity._indexed_generation==generation and not Identity._by_name.is_empty():return
	if result.get("names",{}).is_empty():
		_failed_generation=generation
		return
	Identity._cache.clear()
	Identity._by_name=result.names
	Identity._indexed_generation=generation
