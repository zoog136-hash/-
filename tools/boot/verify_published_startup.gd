extends SceneTree
## Run with one isolated 523 original selection and a built-in APK or staged OTA.
## Call the Android entry point explicitly on Linux to exercise real HTTP.

func _initialize() -> void:
	_verify.call_deferred()

func _fail(reason: String) -> void:
	printerr("PUBLISHED_STARTUP_FAIL ", reason)
	quit(1)

func _configure_test_proxy(child: Node) -> void:
	var host := OS.get_environment("TWILIGHT_QA_HTTPS_PROXY_HOST")
	var port := OS.get_environment("TWILIGHT_QA_HTTPS_PROXY_PORT").to_int()
	if child is HTTPRequest and not host.is_empty() and port > 0:
		child.set_https_proxy(host, port)

func _verify() -> void:
	var started := Time.get_ticks_msec()
	var source := OS.get_environment("TWILIGHT_EXPECT_STARTUP_SOURCE")
	var expected_sha := OS.get_environment("TWILIGHT_EXPECT_STARTUP_OTA_SHA")
	var mode := OS.get_environment("TWILIGHT_PUBLISHED_STARTUP_MODE")
	var updater := root.get_node_or_null("Updater")
	var pack := root.get_node_or_null("Source523Pack")
	if updater == null or pack == null or not pack.configured or pack.startup_source_key != source:
		_fail("unexpected source or missing updater")
		return
	var apk_mode := mode in ["apk_offer", "apk_blocked"]
	if (apk_mode and not updater.active.is_empty()) \
			or (not apk_mode and (expected_sha.is_empty() or updater.active.get("sha256") != expected_sha)):
		_fail("unexpected mounted update")
		return
	var seed := load("res://scripts/boot/startup_bake_pack.gd") as Script
	var cache := load("res://scripts/resources/current523_bake_cache.gd") as Script
	var pending: Array = seed.pending_downloads(source)
	pack.root = pack._base
	pack.child_entered_tree.connect(_configure_test_proxy)
	if mode == "apk_offer" or mode == "ota_offer":
		if pending.is_empty() or pending.size() != seed.build_pins(source).size():
			_fail("the running build did not offer all approved ZIPs")
			return
	elif mode == "blocked" or mode == "apk_blocked":
		if not pending.is_empty() or not seed.build_pins(source).is_empty() or pack._start_startup_recovery():
			_fail("an unproved selection offered the published ZIPs")
			return
	elif mode == "cancel":
		if pending.is_empty() or not pack._start_startup_recovery():
			_fail("the verified download could not start")
			return
		pack._later.pressed.emit()
		if pack.installer_open() or FileAccess.file_exists(pack.root.path_join("startup-recovery-download.zip.part")) \
				or not seed._installed_reuse.is_empty():
			_fail("cancellation kept the modal, partial file, or unverified products")
			return
	elif mode == "installed" or mode == "download":
		if mode == "download":
			if pending.is_empty() or not pack._start_startup_recovery():
				_fail("the verified download could not start")
				return
			while pack.installer_open(): await process_frame
		elif not pending.is_empty() or pack._start_startup_recovery():
			_fail("already installed shards caused another download")
			return
		var template: Variant = seed._installed_reuse.get("native_item_templates")
		if not seed.pending_downloads(source).is_empty() or not template is Dictionary \
				or cache.verified_file("native_item_templates", template.key).is_empty() \
				or not seed.entry("native_item_templates", "f".repeat(64)).is_empty():
			_fail("download did not publish the authenticated template for its precise current key")
			return
	else:
		_fail("unknown mode")
		return
	var result := {"mode":mode,"builtin":updater.builtin.get("version_name"),"active":updater.version_name(),
		"pending_before":pending.size(),"models":seed._installed_reuse.size(),"elapsed_ms":Time.get_ticks_msec()-started}
	print("PUBLISHED_STARTUP_OK ", JSON.stringify(result))
	quit(0)
