extends SceneTree
## #1380 (coordinator 2026-12-08): a new game wrote no legacy-item migration
## marker until its first load, so with the original pack its first reload ran
## the full pre-November pass and deleted TWILIGHT-only bare items it had just
## been given. A new game now records the migration as done. Original 523
## pack, actual Main, a fresh profile (no save file):
## 1. the new game holds a schema-2 "new_game" marker;
## 2. a bare TWILIGHT-only item it holds survives save -> reload, no backup is
##    written and the marker is kept;
## 3. an old save with an empty marker still gets the full pass (the bare item
##    is deleted with a backup), so old saves are unchanged by this.
## Without the pack: SKIPPED (not a pass for the phone scene).
const QA=preload("res://tests/qa_class_selection.gd")
const SOURCE=preload("res://scripts/resources/current523_definition_rows.gd")
const MIG=preload("res://scripts/loot/legacy_item_migration523.gd")
const BARE: String="HP 물약"
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func _initialize() -> void:_run.call_deferred()

func ck(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("NEW_GAME_LEGACY_MARKER_FAIL ",label)
	return ok

func finish(skipped: bool=false) -> void:
	print("NEW_GAME_LEGACY_MARKER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"skipped":skipped}))
	quit(0 if failures.is_empty() else 1)

func backups(path: String) -> Array:
	var out: Array=[]
	var dir: DirAccess=DirAccess.open(path.get_base_dir())
	if dir==null:return out
	for file: String in dir.get_files():
		if file.begins_with(path.get_file()+MIG.BACKUP_SUFFIX):out.append(file)
	return out

func _run() -> void:
	if SOURCE.not_installed():
		print("NEW_GAME_LEGACY_MARKER SKIPPED: run with --source523-pack=<root>")
		finish(true)
		return
	var w: Node=load("res://Main.tscn").instantiate()
	root.add_child(w); w.set_process(false); w.save_timer=-100000
	var path: String=w.save_path()
	if not ck(not FileAccess.file_exists(path),"a fresh profile has no save file: "+path):
		finish();return
	if not ck(QA.enter_game(w),"actual Main entry (new game)"):
		finish();return
	w.field_population.set_process(false); w.player.set_physics_process(false); w.player.auto_enabled=false
	evidence["new_marker"]=w.legacy_item_marker
	ck(MIG.done(w.legacy_item_marker) and w.legacy_item_marker.get("new_game")==true,"the new game records the migration as done: "+str(w.legacy_item_marker))
	ck(MIG.is_legacy(w,BARE),"%s is a TWILIGHT-only legacy key with the pack" % BARE)
	# 2. The new game holds the bare item; save and reload.
	w.inventory[BARE]=7
	ck(w._save_game(true)==OK,"new-game save")
	var before: Array=backups(path)
	w.inventory={}; w.item_instances={}
	w._load_game(true)
	evidence["after_reload"]={"bare":int(w.inventory.get(BARE,0)),"marker":w.legacy_item_marker,"backups":backups(path).size()-before.size()}
	ck(int(w.inventory.get(BARE,0))==7,"the bare item survives the reload: "+str(evidence.after_reload))
	ck(backups(path).size()==before.size(),"no migration backup was written")
	ck(w.legacy_item_marker.get("new_game")==true and MIG.done(w.legacy_item_marker),"the marker is kept")
	# 3. An old save (empty marker) still gets the full pass.
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not ck(data is Dictionary,"readable save"):
		finish();return
	data["legacy_item_migration523"]={}
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	w.inventory={}; w.item_instances={}; w.legacy_item_marker={}
	w._load_game(true)
	evidence["old_save"]={"bare":int(w.inventory.get(BARE,0)),"deleted":w.legacy_item_marker.get("deleted",[]),"backups":backups(path).size()-before.size()}
	ck(not w.inventory.has(BARE) and str(w.legacy_item_marker.get("deleted",[])).contains(BARE),"an old save with an empty marker still deletes the bare item: "+str(evidence.old_save))
	ck(backups(path).size()==before.size()+1,"with a backup")
	ck(MIG.done(w.legacy_item_marker) and w.legacy_item_marker.get("new_game")!=true,"and records the full pass")
	w.queue_free()
	await process_frame
	finish()
