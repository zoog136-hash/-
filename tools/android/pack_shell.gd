extends SceneTree
## Packs every asset of an unpacked APK (except _cl_ and dexopt/) into a PCK,
## bytes unchanged: the "android shell" published_startup.py replays against.
##   godot --headless -s tools/android/pack_shell.gd -- <apk assets dir> <out.pck>
func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var src: String = args[0]
	var out: String = args[1]
	var packer := PCKPacker.new()
	if packer.pck_start(out) != OK:
		quit(2)
		return
	var n: int = 0
	var stack: Array[String] = [""]
	while not stack.is_empty():
		var rel: String = stack.pop_back()
		var dir := DirAccess.open(src.path_join(rel))
		dir.include_hidden = true
		for d: String in dir.get_directories():
			var child: String = rel.path_join(d) if rel != "" else d
			if child == "dexopt":
				continue
			stack.append(child)
		for f: String in dir.get_files():
			var r: String = rel.path_join(f) if rel != "" else f
			if r == "_cl_":
				continue
			if packer.add_file("res://" + r, src.path_join(r)) != OK:
				print("FAIL ", r)
				quit(3)
				return
			n += 1
	print("PACKED ", n, " ", packer.flush())
	quit(0)
