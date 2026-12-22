extends RefCounted
## A check that needs a new character in the Giran start village sets aside
## what earlier checks of a shared test profile left there before Main is
## created, and puts it back when it ends, so later checks see the profile as
## before and nothing of its own is left behind. A lane shares one profile
## (tools/ci_core.py): npc_own_destination_main_test used to leave a save in a
## dungeon (Land 63), where the next checks reopened the character, or it died
## there.
## - The character save, its backups and the account (twilight_v20_save*)
##   are moved into ASIDE.
## - The device's 523 play settings (current523_aden_play.cfg) stay: the pack
##   installer wrote the map and tile selection there. Only its remembered
##   spot (native_land_id, source_position) is set to the start village; the
##   file's bytes are kept in ASIDE and written back.
## A set-aside left by a check that stopped before restore() (crash, timeout)
## is put back by the next set_aside(), so a crash cannot lose the lane's save.
## Only inside an isolated test profile (XDG_DATA_HOME set and holding user://,
## not the default data directory); anywhere else it refuses and changes nothing.
const VILLAGE = preload("res://scripts/maps/current523_start_village.gd")
const SAVE_PREFIX := "twilight_v20_save"
const SETTINGS := "user://current523_aden_play.cfg"
const SETTINGS_COPY := "current523_aden_play.cfg.fresh_start"
const ASIDE := "user://_fresh_start_aside"
const START_LAND := 4

static func isolated() -> bool:
	var xdg: String = OS.get_environment("XDG_DATA_HOME")
	if xdg.is_empty(): return false
	var home: String = OS.get_environment("HOME")
	if not home.is_empty() and xdg.simplify_path() == (home + "/.local/share").simplify_path(): return false
	return OS.get_user_data_dir().simplify_path().begins_with(xdg.simplify_path() + "/")

## {"moved": [names], "settings": bool, "recovered": [names]}, or
## {"error": reason}.
static func set_aside() -> Dictionary:
	if not isolated(): return {"error":"not an isolated test profile: " + OS.get_user_data_dir()}
	var recovered: Array = []
	if DirAccess.dir_exists_absolute(ASIDE):
		# An earlier check stopped before restore(): drop its own save and put
		# the lane's files it set aside back first.
		recovered = Array(DirAccess.get_files_at(ASIDE))
		var moved_back: Array = recovered.filter(func(name: String) -> bool: return name != SETTINGS_COPY)
		restore({"moved":moved_back, "settings":recovered.has(SETTINGS_COPY)})
		if DirAccess.dir_exists_absolute(ASIDE): return {"error":"an earlier set-aside could not be put back: " + ASIDE}
	if DirAccess.make_dir_recursive_absolute(ASIDE) != OK: return {"error":"cannot create " + ASIDE}
	var moved: Array = []
	for name: String in DirAccess.get_files_at("user://"):
		if not name.begins_with(SAVE_PREFIX): continue
		if DirAccess.rename_absolute("user://" + name, ASIDE.path_join(name)) != OK:
			restore({"moved":moved})
			return {"error":"cannot set aside " + name}
		moved.append(name)
	var settings: bool = FileAccess.file_exists(SETTINGS)
	if settings:
		if DirAccess.copy_absolute(SETTINGS, ASIDE.path_join(SETTINGS_COPY)) != OK:
			restore({"moved":moved})
			return {"error":"cannot keep a copy of " + SETTINGS}
		var config := ConfigFile.new()
		if config.load(SETTINGS) != OK:
			restore({"moved":moved, "settings":true})
			return {"error":"cannot read " + SETTINGS}
		config.set_value("play", "native_land_id", VILLAGE.LAND_ID)
		config.set_value("play", "source_position", VILLAGE.source_position())
		if config.save(SETTINGS) != OK:
			restore({"moved":moved, "settings":true})
			return {"error":"cannot write the start village into " + SETTINGS}
	return {"moved":moved, "settings":settings, "recovered":recovered}

## Removes the check's own save, puts the set-aside save back and writes the
## device settings back byte for byte.
static func restore(state: Dictionary) -> void:
	if not isolated() or state.has("error"): return
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with(SAVE_PREFIX): DirAccess.remove_absolute("user://" + name)
	for name: Variant in state.get("moved", []):
		DirAccess.rename_absolute(ASIDE.path_join(str(name)), "user://" + str(name))
	if bool(state.get("settings", false)) and FileAccess.file_exists(ASIDE.path_join(SETTINGS_COPY)):
		DirAccess.remove_absolute(SETTINGS)
		DirAccess.rename_absolute(ASIDE.path_join(SETTINGS_COPY), SETTINGS)
	DirAccess.remove_absolute(ASIDE)

## "" for a new character's start (alive, on the start Land when the original
## map is open), else what is wrong with it.
static func start_problem(world: Node) -> String:
	if int(world.hp) <= 0: return "dead (HP %d)" % int(world.hp)
	if bool(world.get("current523_aden_play_active")):
		var land: int = int(world._aden_play_controller().current_source_land().get("land_id", -1))
		if land != START_LAND: return "opened in Land %d, not Land %d" % [land, START_LAND]
	return ""
