extends SceneTree
## Run with one isolated 523 original selection and a built-in APK or staged OTA
## whose game pack already installed the published startup shards (nothing is
## downloaded any more: the shards come inside the game pack).

func _initialize() -> void:
	_verify.call_deferred()

func _fail(reason: String) -> void:
	printerr("PUBLISHED_STARTUP_FAIL ", reason)
	quit(1)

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
	var apk_mode := mode in ["apk_installed", "apk_blocked"]
	if (apk_mode and not updater.active.is_empty()) \
			or (not apk_mode and (expected_sha.is_empty() or updater.active.get("sha256") != expected_sha)):
		_fail("unexpected mounted update")
		return
	var seed := load("res://scripts/boot/startup_bake_pack.gd") as Script
	var cache := load("res://scripts/resources/current523_bake_cache.gd") as Script
	if mode == "blocked" or mode == "apk_blocked":
		if not seed.build_pins(source).is_empty() or not seed._installed_reuse.is_empty():
			_fail("an unproved selection authorized installed shards")
			return
	elif mode == "installed" or mode == "apk_installed":
		var template: Variant = seed._installed_reuse.get("native_item_templates")
		if not template is Dictionary or cache.verified_file("native_item_templates", template.key).is_empty() \
				or not seed.entry("native_item_templates", "f".repeat(64)).is_empty():
			_fail("installed shards did not publish the authenticated template for its precise current key")
			return
	else:
		_fail("unknown mode")
		return
	var result := {"mode":mode,"builtin":updater.builtin.get("version_name"),"active":updater.version_name(),
		"models":seed._installed_reuse.size(),"elapsed_ms":Time.get_ticks_msec()-started}
	print("PUBLISHED_STARTUP_OK ", JSON.stringify(result))
	quit(0)
