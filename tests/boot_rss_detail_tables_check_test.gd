extends SceneTree
## Boot diagnostics (no behaviour change):
## - each VmRSS rise credited to a stage is also split into its RssAnon and
##   RssFile parts and names the worker-thread stages open at that sample
##   (BOOT_LOG.summary().rss_detail; 523.1884 credited 334 MB to
##   shop_cash_bind, which allocates ~21 MB on the desktop harness);
## - loading_tables_check records the archive open (definitions SHA-256 unless
##   this process already opened the ZIP) and the per-table loop apart
##   (summary().tables_check);
## - the performance report keeps both, labels and numbers only.
const BOOT_LOG=preload("res://scripts/boot/boot_progress_log.gd")
const REPORT=preload("res://scripts/boot/performance_report_session.gd")
const DIR:="user://boot_rss_detail_tables_check_test"
const ACTIVE:="2026-11-23T044501Z-012345678901234567890123"
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("BOOT_RSS_DETAIL_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func open_worker_stage(name: String) -> void:
	BOOT_LOG.begin(name)

func close_worker_stage(name: String) -> void:
	BOOT_LOG.end(name,Time.get_ticks_msec())

func run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	BOOT_LOG.reset_for_test(DIR)
	# Stage events sample the real process; keep VmRSS out of them here.
	var readable: bool=BOOT_LOG._proc_readable
	BOOT_LOG._proc_readable=false
	BOOT_LOG._note_memory("vmrss_kb=100000 rssanon_kb=60000 rssfile_kb=40000","world_load_data")
	var task: int=WorkerThreadPool.add_task(open_worker_stage.bind("prebake_images"))
	WorkerThreadPool.wait_for_task_completion(task)
	check(BOOT_LOG._worker_open.has("prebake_images"),"a stage begun on a worker thread is open")
	BOOT_LOG._note_memory("vmrss_kb=300000 rssanon_kb=80000 rssfile_kb=220000","shop_cash_bind")
	BOOT_LOG._note_memory("vmrss_kb=290000 rssanon_kb=79000 rssfile_kb=211000","shop_cash_bind")
	task=WorkerThreadPool.add_task(close_worker_stage.bind("prebake_images"))
	WorkerThreadPool.wait_for_task_completion(task)
	check(not BOOT_LOG._worker_open.has("prebake_images"),"its end on the worker closes it")
	BOOT_LOG._note_memory("vmrss_kb=310000 rssanon_kb=99000 rssfile_kb=211000","shop_cash_bind")
	var summary: Dictionary=BOOT_LOG.summary()
	var detail: Array=summary.get("rss_detail",[])
	check(summary.rss_growth==[["shop_cash_bind",220000]],"the VmRSS growth row is unchanged: "+str(summary.rss_growth))
	check(detail.size()==1 and detail[0]==["shop_cash_bind",220000,40000,180000,["prebake_images"]],
		"the rise splits into anon (+20000, then +20000) and file (+180000) parts and names the open worker stage: "+str(detail))
	BOOT_LOG.note_tables_check({"tables":2,"open":true,"open_ms":812,"archive_reused":false,"loop_ms":6400,"checked":310,"lookups_est":346,"slowest_table_ms":90})
	BOOT_LOG.note_tables_check({"tables":2,"open":true,"open_ms":0,"archive_reused":true,"loop_ms":6200,"checked":310,"lookups_est":346,"slowest_table_ms":80})
	var passes: Array=BOOT_LOG.summary().get("tables_check",[])
	check(passes.size()==2 and int(passes[0].open_ms)==812 and int(passes[1].loop_ms)==6200 and passes[1].archive_reused==true,"both passes are kept: "+str(passes))
	var cleaned: Dictionary=REPORT.clean_snapshot({"session":ACTIVE,"boot":{"rss_detail":[["shop_cash_bind",220000,40000,180000,["prebake_images","/sdcard/x"]],["/data/secret",5,1,1,[]],["x",1,"y",1,[]]],
		"tables_check":[{"open_ms":812,"loop_ms":6400,"checked":310,"tables":2,"lookups_est":346,"slowest_table_ms":90,"archive_reused":false,"path":"/data/secret"}]}})
	check(cleaned.boot.get("rss_detail")==[["shop_cash_bind",220000,40000,180000,["prebake_images"]]],"the report keeps labelled detail rows only: "+str(cleaned.boot.get("rss_detail")))
	check(cleaned.boot.get("tables_check")==[{"open_ms":812,"loop_ms":6400,"checked":310,"tables":2,"lookups_est":346,"slowest_table_ms":90,"archive_reused":false}],"the report keeps the pass numbers only: "+str(cleaned.boot.get("tables_check")))
	check(not JSON.stringify(cleaned).contains("secret") and not JSON.stringify(cleaned).contains("sdcard"),"no paths reach the report")
	# The loading screen records the split for each pass (source check: the
	# real pass needs the original definitions).
	var loader: String=FileAccess.get_file_as_string("res://scripts/boot/loading_screen.gd")
	check(loader.contains('"open_ms": open_ms') and loader.contains('"loop_ms":') and loader.contains("BOOT_LOG.note_tables_check(timing)"),"loading_tables_check records open and loop time")
	BOOT_LOG.reset_for_test(DIR)
	check(BOOT_LOG.summary().rss_detail.is_empty() and BOOT_LOG.summary().tables_check.is_empty() and BOOT_LOG._worker_open.is_empty(),"a reset clears the diagnostics")
	BOOT_LOG._proc_readable=readable
	BOOT_LOG.reset_for_test("user://")
	print("BOOT_RSS_DETAIL_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
