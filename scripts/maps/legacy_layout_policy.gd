extends RefCounted
## Historical layouts are development fixtures, not a production fallback.
## Keep existing repository test/capture commands working, but ignore legacy
## switches on ordinary game launches or unrelated external helper scripts.
static func validation_script() -> bool:
	return validation_script_for(OS.get_cmdline_args(), OS.has_feature("template"))

## An exported build (export template: APK, update pack) is never a
## validation run, whatever arguments it is given: res://tests/ is excluded
## from every export preset, and this keeps the rule even if it were not.
static func validation_script_for(args: PackedStringArray, exported: bool) -> bool:
	if exported:return false
	for i: int in range(args.size()-1):
		if args[i] not in ["--script","-s"]:continue
		var path: String=args[i+1]
		if path.begins_with("res://tests/") or path.begins_with(ProjectSettings.globalize_path("res://tests/")):return true
		if path in ["res://tools/map_restore/capture_maps.gd",ProjectSettings.globalize_path("res://tools/map_restore/capture_maps.gd")]:return true
	return false

static func active(flag: String) -> bool:
	if flag not in OS.get_cmdline_user_args():return false
	# No legacy switch (--png-review included) works on an ordinary launch.
	return validation_script()
