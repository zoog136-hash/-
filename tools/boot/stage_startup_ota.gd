extends SceneTree
## Build verification only. A temporary profile exercises the shipped
## download-completion check and install, then a new process mounts the OTA.

func _initialize() -> void:
	_stage.call_deferred()

func _stage() -> void:
	var args := OS.get_cmdline_user_args()
	var updater := root.get_node_or_null("Updater")
	if args.size() != 2 or updater == null or FileAccess.file_exists("user://update/active.json"):
		quit(1)
		return
	var feed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	if not feed is Dictionary or updater.decide(feed, updater.builtin, updater.active) != "download":
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute("user://update") != OK or DirAccess.copy_absolute(args[1], "user://update/incoming.pck") != OK:
		quit(1)
		return
	updater._feed = feed
	updater._on_pack(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), PackedByteArray())
	if updater.state != "ready":
		quit(1)
		return
	print("STARTUP_OTA_STAGED ", feed.sha256)
	quit()
