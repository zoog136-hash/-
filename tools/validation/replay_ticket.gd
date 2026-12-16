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
	# compile_original_bound() deliberately clears _bake_key before publishing.
	# Read the committed metadata on a cold start, and the validated read key on a hit.
	var meta: Variant=CACHE._meta_value(RULES.BAKE_NAME)
	var key: String=r._bake_key if r.loaded_from_bake else str(meta.get("key","")) if meta is Dictionary else ""
	var installed: Dictionary=CACHE.STARTUP_BAKES._prepared_files
	var old: Dictionary=installed.get(RULES.BAKE_NAME,{}).get("meta",{})
	var used: Dictionary=CACHE.STARTUP_BAKES.entry(RULES.BAKE_NAME,key)
	var log: Dictionary=preload("res://scripts/boot/boot_progress_log.gd").summary()
	print("PAIR_JOB ",JSON.stringify({"scope":"cache","hits":log.cache_hits,"misses":log.cache_misses,"seed_entries":installed.size(),"old_key":old.get("key",""),"eligible":not used.is_empty(),"persisted":meta is Dictionary and meta.key==key,"model_sha":meta.get("sha256","") if meta is Dictionary else ""}))
	var ok: bool=key.length()==64 and not r.digest.is_empty() and CACHE.present(RULES.BAKE_NAME,key)
	var count:=0
	for id: String in ["patch523:251312","patch523:251322"]:
		if w.crafting.recipes.has(id):count+=1
	print("PAIR_JOB ",JSON.stringify({"scope":"craft","key":key,"code":CACHE.code_key(RULES.BAKE_CODE),"sha":r.digest,"hit":r.loaded_from_bake,"tickets":count,"compiled":ok,"ms":Time.get_ticks_msec()-t,"map":w.current523_aden_source_active()}))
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
			if table=="Territories":
				if int(row.LandID)!=4:continue
				if name.contains("수호탑"):role="tower"
				elif name.contains("성문"):role="gate"
				elif name.contains("공성"):role="siege"
				elif name.contains("외성"):role="outside"
				elif name.contains("내성"):role="inside"
				elif name!="켄트성":continue
				matches.append([int(row.ID),role,int(row.EndX)-int(row.StartX),int(row.EndY)-int(row.StartY)])
			else:matches.append([int(row.ID),int(row.get("LandID",0)),role])
		print("PAIR_JOB ",JSON.stringify({"scope":"region."+table,"count":matches.size(),"hints":matches.slice(0,44)}))
