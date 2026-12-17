extends RefCounted
## Cold name-only store rows can otherwise run Identity._ensure_index()
## inside a single icon binding. Only the two verified disk tables use
## this path. Nothing here holds a world, slot, scene or item instance.
const Identity=preload("res://scripts/ui/source523_item_identity.gd")
const Source=preload("res://scripts/resources/current523_definition_rows.gd")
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
	# both tables are available. In that case derive only the needed IDs
	# on the worker, without building a shared relation on the input frame.
	var relation: Dictionary=Source._relations.get("DescData_Korean:ID",{})
	var items:=_reader("ItemClass")
	var labels:=_reader("DescData_Korean")
	if items==null or labels==null:return true
	var result: Dictionary={}
	_task=WorkerThreadPool.add_task(_build.bind(items,labels,relation,result),false,"NPC item names")
	if _task<0:return true
	_publish(generation,result)
	return false

## Never seek the shared main-thread handle. Reopen via the same storage
## verifier (including compressed seeds), keeping immutable index arrays.
static func _reader(table: String) -> Source.DiskTable:
	var live: Source.DiskTable=Source._tables.get(table,{}).get("disk")
	var name:="disk_"+table
	var key:=Source._existing_store_key(name,table,Source._bake_key(table))
	if key.is_empty():return null
	if live==null:return Source._open_disk(table,key).get("disk")
	var file:=Source.BAKE.open_verified_file(name,key)
	if file==null or file.get_length()!=live.file.get_length():return null
	var copy:=Source.DiskTable.new()
	copy.file=file
	copy.row_offsets=live.row_offsets
	copy.column_offsets=live.column_offsets
	copy.columns=live.columns
	return copy

static func _label(labels: Source.DiskTable, relation: Dictionary, id: Variant) -> String:
	if not Identity._integer(id):return ""
	var at:=Source._unique_relation_row(relation,int(id))
	if at<0:return ""
	return str(labels.row(at).get("Description","")).strip_edges()

## Preserve source order and all candidates. Identity.by_name still decides
## same-icon ties and rejects ambiguous names. Never publish a partial scan.
static func _build(items: Source.DiskTable, labels: Source.DiskTable, relation: Dictionary, result: Dictionary) -> void:
	var columns: Array=[]
	for field: String in ["ID","DescID","IdentifiedDescID","IconID","TestItem"]:
		var position:=items.columns.find(field)
		var column: Variant=items.column(position) if position>=0 else []
		if column.size()!=items.row_offsets.size():
			if field!="IdentifiedDescID" and field!="TestItem":return
			column=[]
			column.resize(items.row_offsets.size())
		columns.append(column)
	if relation.is_empty():
		var id_pos:=labels.columns.find("ID")
		if id_pos<0:return
		var ids: Variant=labels.column(id_pos)
		if ids.size()!=labels.row_offsets.size():return
		var wanted: Dictionary={}
		for field: int in [1,2]:
			for value: Variant in columns[field]:
				if Identity._integer(value):wanted[int(value)]=PackedInt32Array()
		for index: int in ids.size():
			var value: Variant=ids[index]
			if Source._integer(value) and wanted.has(int(value)):
				var matches: PackedInt32Array=wanted[int(value)]
				matches.append(index)
				wanted[int(value)]=matches
		relation={"groups":wanted}
	var names: Dictionary={}
	for at: int in items.row_offsets.size():
		if columns[4][at]==true or not Identity._integer(columns[3][at]):continue
		var text:=_label(labels,relation,columns[2][at])
		if text.is_empty():text=_label(labels,relation,columns[1][at])
		if text.is_empty():continue
		if not names.has(text):names[text]=[]
		names[text].append([int(columns[0][at]),int(columns[3][at])])
	if items.file.get_error()==OK and labels.file.get_error()==OK:result.names=names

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
