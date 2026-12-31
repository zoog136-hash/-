extends SceneTree
## Reading world.gd must not keep the parse data of its script cluster
## (2026-12-31, ~180 MB less on every device). Godot 4.7 drops the parse data
## of a script once nothing refers to it. Two scripts whose members or function
## heads name each other hold each other's data, and everything they reach, until
## the game ends; no script call can release it. monster.gd <-> monster_visual /
## boss_foes / field_population did that for ~100 scripts.
## When this fails: a script used by such a base class names that class in a
## member or a function head. Use its native type there (see monster_visual.gd).
##   godot --headless --path . --script res://tests/script_parse_memory_test.gd
## Runs in a process of its own: a script is only read once.
const WORLD: String = "res://scripts/world.gd"
const HUD: String = "res://scripts/ui/renewal_hud.gd"
## Reading both kept 393 MB before and keeps 213 MB now (editor build).
const LIMIT_MB: float = 270.0
## Scripts monster.gd reaches: their members and function heads.
const USED_BY_MONSTER: Array[String] = ["res://scripts/monsters/monster_visual.gd", "res://scripts/monsters/boss_foes.gd",
	"res://scripts/maps/field_population.gd", "res://scripts/maps/source_population.gd", "res://scripts/maps/current523_source_population.gd"]
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("SCRIPT_PARSE_MEMORY_FAIL: ", label)

func _initialize() -> void: run.call_deferred()

## Lines outside function bodies that use TwilightMonster as a type.
static func named(source: String) -> Array[String]:
	var type := RegEx.create_from_string("(:|->|\\bas|\\[)\\s*TwilightMonster\\b(?!\\.)")
	var result: Array[String] = []
	for line: String in source.split("\n"):
		if line.is_empty() or line[0] in ["\t", " ", "#"]: continue
		if type.search(line) != null: result.append(line)
	return result

func run() -> void:
	check(named("var a: TwilightMonster\nfunc f(b: TwilightMonster) -> void:\n\tvar c: TwilightMonster\n## d: TwilightMonster\nvar e: int = TwilightMonster.X").size() == 2, "the search sees members and heads, not bodies")
	for path: String in USED_BY_MONSTER:
		var lines: Array[String] = named(FileAccess.get_file_as_string(path))
		check(lines.is_empty(), "%s names TwilightMonster outside a function: %s" % [path.get_file(), ", ".join(lines)])
	check(not ResourceLoader.has_cached(WORLD) and not ResourceLoader.has_cached(HUD), "the scripts are not read yet")
	var before: int = OS.get_static_memory_usage()
	check(before > 0, "this build counts its memory")
	var kept: Array = [load(WORLD), load(HUD)]
	var used: float = (OS.get_static_memory_usage() - before) / 1048576.0
	check(kept[0] is GDScript and kept[1] is GDScript and (kept[0] as GDScript).can_instantiate(), "both scripts are read")
	check(used < LIMIT_MB, "reading the world and HUD scripts keeps %.0f MB (limit %.0f)" % [used, LIMIT_MB])
	print("SCRIPT_PARSE_MEMORY_RESULT ", JSON.stringify({"checks": checks, "failures": failures, "kept_mb": snappedf(used, 0.1)}))
	quit(0 if failures.is_empty() else 1)
