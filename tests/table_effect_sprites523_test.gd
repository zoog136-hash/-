extends SceneTree
## One walk over every original 523 effect sprite the tables name outside the
## cast fields (table_effect_sprites523.gd): the cook tool must ask for each of
## them with the action the runtime selection accepts, because a phone draws an
## effect only from the cooked pack.
const LIST = preload("res://scripts/resources/table_effect_sprites523.gd")
const SOURCE = preload("res://scripts/resources/current523_source_bank.gd")
const PRESENCE = preload("res://tests/pack_presence.gd")
const EFFECT = preload("res://scripts/resources/current523_source_effect_selection.gd")
const COOKED = preload("res://scripts/resources/cooked_actor_store.gd")
const COOK_TOOL := "res://tools/cook/cook_actors.gd"
var checks: int = 0
var failures: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("TABLE_EFFECT_SPRITES523_FAIL: ", label)

func _initialize() -> void:
	check(LIST.absent_name("[이벤트][신화변신][각성] 기사") and LIST.absent_name("BattleRoyale_SurvivalCell"), "rows of absent modes are left out")
	check(not LIST.absent_name("[디버프] 쇼크 스턴") and not LIST.absent_name("Magic_Doll_Spell"), "ordinary rows are kept")
	var ran: bool = PRESENCE.definitions()
	if ran: original()
	print("TABLE_EFFECT_SPRITES523_RESULT ", JSON.stringify(PRESENCE.partial({"checks":checks, "failures":failures}, ran, "original effect rows")))
	quit(0 if failures.is_empty() else 1)

func original() -> void:
	check(SOURCE.source_tables({}, ["InvokeOption", "SpecialSprite"]).get("ok", false), "original tables")
	var sources: Dictionary = {}
	for pair: Array in LIST.pairs():
		check(int(pair[1]) > 0, "%s names a sprite" % pair[0])
		if not sources.has(pair[1]): sources[pair[1]] = []
		sources[pair[1]].append(pair[0])
	# Rows a player meets in every fight or journey.
	for expected: Array in [[15873, "status:8"], [15868, "status:8"], [2177, "status:8"], [18953, "status:48"], [28291, "status:213"], [28306, "status:213"], [27310, "status:213"], [26930, "status:261"], [25312, "group"], [24759, "skill_awaken"], [24535, "element_weapon"], [28615, "table:ChallengeExtraRewardSection"], [15877, "teleport"], [15884, "teleport"], [20152, "special:Block"], [16309, "special:Magic_Doll_Spell"], [23543, "special:Fire_Critical"], [18951, "bonus:AttackEffectSpriteID"], [27120, "table:TotemResonance"], [15791, "table:GameClassSpellGroup"]]:
		check(sources.get(expected[0], []).has(expected[1]), "%s sprite %d is listed" % [expected[1], expected[0]])
	# The cook tool: one action as it is, a body aura for both body actions.
	var tool: Object = load(COOK_TOOL).new()
	tool.set("_effect_index", {"domains":{"sprite:15873":PackedInt32Array([0]), "sprite:18953":PackedInt32Array([0, 3]), "sprite:13758":PackedInt32Array([3])}})
	var asked: Dictionary = {}
	# The bank options the cook run itself puts in its context.
	var bank: Dictionary = SOURCE.options({})
	check(bank.get("ok", false), "original bank options")
	var rows: Variant = tool.call("effect_sprites", {"current523_source_bank":bank.get("options", {})})
	check(rows is Array and rows.any(func(row: Array) -> bool: return row[0] == "orim") and rows.any(func(row: Array) -> bool: return row[0] == "death"), "the cook tool's walk reaches its last fields")
	for row: Array in rows if rows is Array else []:
		if row[0] != "table": continue
		if not asked.has(row[1]): asked[row[1]] = []
		asked[row[1]].append(row[2])
	for sprite: int in sources: check(asked.has(sprite), "sprite %d is asked of the cook tool" % sprite)
	check(asked.get(15873) == [-1] and asked.get(18953) == [0, 3] and asked.get(13758) == [-1], "sole action by itself, body aura walking and standing")
	tool.free()
	same_pictures()

## A sprite listed as drawing the same in its two actions really does: every
## facing, frame, layer, place and time of the original files.
func same_pictures() -> void:
	var folder: String = str(SOURCE.options({}).options.manifest_path).get_base_dir().path_join("actors")
	for sprite: int in EFFECT.SAME_PICTURE_ACTIONS:
		var drawn: Array = []
		for action: int in [0, 3]:
			var path: String = folder.path_join("%d/action-%d.json" % [sprite, action])
			if not FileAccess.file_exists(path): continue
			var roles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path)).actor.roles
			drawn.append(JSON.stringify(picture(roles["source_action:%d" % action].directions)))
		if drawn.size() == 2: check(drawn[0] == drawn[1], "sprite %d draws the same in actions 0 and 3" % sprite)
		check(int(EFFECT._action(SOURCE.options({}).options, sprite).get("action_id", -1)) == 0 or not COOKED.available(), "sprite %d is asked as action 0" % sprite)

## A role without the names that only say which action it belongs to.
func picture(value: Variant) -> Variant:
	if value is Array: return value.map(picture)
	if not value is Dictionary: return value
	var out: Dictionary = {}
	for key: String in value:
		if not ["binding", "instance", "action", "line", "declaration"].any(func(word: String) -> bool: return key.contains(word)): out[key] = picture(value[key])
	return out
