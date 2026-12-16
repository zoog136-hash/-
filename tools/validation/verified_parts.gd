extends SceneTree
const B=preload("res://scripts/boot/startup_bake_pack.gd")
func _initialize() -> void:install.call_deferred()
func install() -> void:
	var pin: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CHECK_PIN")))
	var path: String=OS.get_environment("CHECK_ROOT")
	var digest: String=""
	for i in pin.archives.size():
		var file: String=OS.get_environment("CHECK_PART_%d"%i)
		var pinned: Dictionary=pin.archives[i]
		var installer:=B.new()
		if FileAccess.get_sha256(file)!=pinned.archive_sha256 or not installer.begin(file,path,pinned,pinned.archive_sha256):
			quit(2)
			return
		while not installer.done and installer.problem.is_empty():installer.advance()
		if not installer.done or not installer.problem.is_empty():
			quit(3)
			return
		var index:=B._read_index(path.path_join(B.FOLDER).path_join(pinned.index_sha256),pinned.index_sha256)
		if index.has("equipment_rules"):digest=index.equipment_rules.key
	print("PAIR_JOB verified seed parts ",pin.archives.size()," key ",digest)
	quit(0 if digest.length()==64 else 4)
