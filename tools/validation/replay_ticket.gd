extends SceneTree
# Private pack replay in a per-run, non-exported user directory.
const QA=preload("res://tests/qa_class_selection.gd")
const SRC=preload("res://scripts/resources/current523_definition_rows.gd")
const CACHE=preload("res://scripts/resources/current523_bake_cache.gd")
const RULES=preload("res://scripts/crafting/patch523_rules.gd")
func _initialize() -> void:run.call_deferred()
func run() -> void:
	var t:=Time.get_ticks_msec()
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w)
	current_scene=w
	w.set_process(false)
	w.save_timer=-100000
	if not QA.enter_game(w):
		quit(3)
		return
	await QA.wait_for_aden_source(self,w)
	var r: RefCounted=w.patch523_equipment
	var ok: bool=not r._bake_key.is_empty() and not r.recipes.is_empty()
	var count:=0
	for id: String in ["patch523:251312","patch523:251322"]:
		if w.crafting.recipes.has(id):count+=1
	print("PAIR_JOB ",JSON.stringify({"scope":"craft","key":r._bake_key,"code":CACHE.code_key(RULES.BAKE_CODE),"sha":r.digest,"hit":r.loaded_from_bake,"tickets":count,"compiled":ok,"ms":Time.get_ticks_msec()-t,"map":w.current523_aden_source_active()}))
	if OS.get_cmdline_user_args().has("--audit-tables"):tables()
	w.queue_free()
	await process_frame
	quit(0 if ok else 1)

func tables() -> void:
	var grades: Dictionary={}
	for row: Dictionary in SRC.rows("ItemClass"):
		grades[int(row.ID)]=int(row.get("GradeID",-1))
	var groups: Dictionary={}
	for row: Dictionary in SRC.rows("RefineItemGroup"):
		groups[int(row.ID)]={"targets":{},"outputs":{},"powder":0}
	var counts: Dictionary={}
	var missing:=0
	for kind: String in ["RefineItem","RefineInput","RefineOutput"]:
		for row: Dictionary in SRC.rows(kind):
			var g: Dictionary=groups.get(int(row.RefineItemGroupID),{})
			if g.is_empty():
				missing+=1
				continue
			if kind=="RefineInput":
				g.powder+=1
				continue
			var slot: String="targets" if kind=="RefineItem" else "outputs"
			var grade: int=grades.get(int(row.ItemClassID),-1)
			g[slot][grade]=int(g[slot].get(grade,0))+1
			var label: String=slot+"/"+str(grade)
			counts[label]=int(counts.get(label,0))+1
	var matrix: Dictionary={}
	for g: Dictionary in groups.values():
		var key: String=str(g.targets.keys())+"->"+str(g.outputs.keys())+"/powder="+str(g.powder>0)
		matrix[key]=int(matrix.get(key,0))+1
	print("PAIR_JOB ",JSON.stringify({"scope":"order","grades":counts,"matrix":matrix,"missing":missing,"groups":groups.size()}))
	for table: String in ["Land","Territories","NpcClass","Castle","EarthObjectClass"]:
		var matches: Array=[]
		for row: Dictionary in SRC.rows(table):
			var name:=str(row.get("Name","")).replace(" ","")
			if not name.contains("켄트") and not name.contains("수호탑"):continue
			var role: String="tower" if name.contains("수호탑") else "gate" if name.contains("성문") else "castle" if name.contains("켄트성") else "other"
			if role=="other" and table!="Land":continue
			matches.append([int(row.ID),int(row.get("LandID",0)),role])
		print("PAIR_JOB ",JSON.stringify({"scope":"region."+table,"count":matches.size(),"hints":matches.slice(0,18)}))
