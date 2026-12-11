extends RefCounted
## The installed original UI add-on (twilight523-addon-ui.zip) by its "ui"
## section manifest SHA-256: a readable name for the 설정 정보 tab and the
## loading screen, and whether it is older than the add-on this code expects.
## The manifest carries no version number, so the names are the published
## add-on builds. An unknown SHA (a newer or a local build) counts as current
## when it has every scene the expected add-on added; otherwise it is old.
## An old pack never blocks the game: the windows it lacks keep their
## TWILIGHT fallback; the player is told once to reinstall.
const EXPECTED_NAME: String="ui52"
const EXPECTED_SHA256: String="5cfa18bb592e9aeacbf1a2ea2a6a79e706c006c4b6318a9b10cf38da980b5be2"
## Every published build by SHA: an installed one is never "확인되지 않은 팩",
## and only an unknown SHA makes installed() read the whole manifest (66 MB).
const KNOWN: Dictionary={
	"5cfa18bb592e9aeacbf1a2ea2a6a79e706c006c4b6318a9b10cf38da980b5be2":"ui52",
	"9056ebe9d8faf2c1a43d813fcdfb34c42eb5acfebf8c150dd50916db20babf2d":"ui51",
	"19b95140a09833db1018b7d2a7ba1904ef931219ffd5ab68731265d9d1ddbbb6":"ui50",
	"d8a5d843528c16ffa509914eec41aa108da7c935eef655b51e262c0ddec0314e":"ui49",
	"cb46f61b691234edc27727e3234b27c2b750cabfa818c2f850e321c1b98e30fc":"ui48",
	"b03daec1db8ed2fd722d7b7afe6e1452b4c6c4589f0ca5f76ffa77b5d9223b0a":"ui47",
	"91e2c03b21d2f5da3f285b6cf1377af4d8c83bd4c8b0675312bc5c15f0f3b71a":"ui46",
	"47e593f4fa682dc4a8e839fd0af181687926e757ce57d1e09dddd190cd44c407":"ui45",
	"5263d92594e8f44248ad799d6b56ba7816fc5f30bdc4ead0bafaf0bf2dd0b94c":"ui44",
	"7a2b59859b8c8abdead63e19fa4cd1c602c0324b7e0ca81d3e36e37186122371":"ui43",
	"335af82d2794bafa4a9273cb309cde3a59f06a764467e66b58e29321c98eebaa":"ui42",
	"1137ccbca08c61fb64607c01bb4ccd1b19d06dd58b34b95320b0ab74656b87ef":"ui41",
	"21daecf510dc83ca9b155c80227b2d6812dd34155a3a69dbbbdd3b4354092d3d":"ui40",
	"a573fdf94784f51ec97dfb016a92ed47c7796ae92ea32e5d7db1a7f48b4113ca":"ui39",
	"ae1c2cf492492d10bfb0fba173374963bc1daf8c87d08985c29bf7403568868a":"ui38",
	"697a90518879ac8d00a70f884426373e3f5944d2d61707699f1c996789efc605":"ui37",
	"cf1d58f94b0c282ec2b103f357ac62ac91776818d6b7a5c39b93caaaa5c055fc":"ui36",
	"9cb718404e61ed1685b8522e1bfe8661a49fd1ac8d9cb542f3f7f3c3c880c0c2":"ui35",
	"075e5a757611e52237032ea30bebb0301ff75183acafb85b6919c0c50a69fe12":"ui34",
	"1b4e352118731d9951db9e5e00458c2b8a9069e92cab3892526883b7e11a9da7":"ui33",
	"e1e8295c1105e786706b7ce4ef6fa97ca253be985d5b73882e48c8f2428beb88":"ui32",
	"d587efcb87cd7bcfa1b6a2bdd5fa31619595d4c7d450e5fc9d1c165d04417e10":"ui31",
}
## Scenes ui52 adds over ui51 (user decision 2026-12-11): the original skill
## awakening candidate row (UI/Change/Change_Upgrade_Skill_List_Text.csb,
## #1683) and the schedule tooltip (UI/Schedule/Schedule_Tooltip.csb, #1657).
## ui52 keeps every ui51 member. ui51 had added the original character
## select/create lobby, 우편, PvP 도감, 패스 and 출석 roots (#1586) over ui50.
const EXPECTED_SCENES: Array[String]=["UI/Change/Change_Upgrade_Skill_List_Text.csb","UI/Schedule/Schedule_Tooltip.csb"]
const WARNING: String="UI 리소스 팩이 오래됐습니다. twilight523-addon-ui.zip(최신)을 다시 설치하세요"
static var _warned: bool=false

## {installed, name, sha8, outdated, missing_scenes}. `scenes` is the
## manifest's scene table when known (only an unknown SHA needs it).
static func describe(sha256: String, scenes: Variant=null) -> Dictionary:
	var sha: String=sha256.strip_edges().to_lower()
	if sha.is_empty():return {"installed":false,"name":"설치 안 됨","sha8":"","outdated":false,"missing_scenes":[]}
	if sha==EXPECTED_SHA256:return {"installed":true,"name":EXPECTED_NAME,"sha8":sha.left(8),"outdated":false,"missing_scenes":[]}
	if KNOWN.has(sha):return {"installed":true,"name":str(KNOWN[sha]),"sha8":sha.left(8),"outdated":true,"missing_scenes":[]}
	var missing: Array[String]=[]
	if scenes is Dictionary:
		for member: String in EXPECTED_SCENES:
			if not (scenes as Dictionary).has(member):missing.append(member)
	else:missing.assign(EXPECTED_SCENES)
	return {"installed":true,"name":"확인되지 않은 팩","sha8":sha.left(8),"outdated":not missing.is_empty(),"missing_scenes":missing}

## One line: "UI 팩 ui44 (5263d925)" (+ " · 오래됨").
static func label(info: Dictionary) -> String:
	if not bool(info.get("installed",false)):return "UI 팩 설치 안 됨"
	return "UI 팩 %s (%s)%s" % [str(info.name),str(info.sha8)," · 오래됨" if bool(info.outdated) else ""]

## The installed pack of the current run: the boot selection's environment
## (TWILIGHT_SOURCE_UI / _SHA256, set by source523_pack). The manifest is read
## only for an unknown SHA.
static func installed() -> Dictionary:
	var sha: String=OS.get_environment("TWILIGHT_SOURCE_UI_SHA256")
	var scenes: Variant=null
	if not sha.is_empty() and not KNOWN.has(sha.to_lower()):
		var path: String=OS.get_environment("TWILIGHT_SOURCE_UI").path_join("original_ui.json")
		var parsed: Variant=JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		if parsed is Dictionary:scenes=parsed.get("scenes",{})
	return describe(sha,scenes)

## Shows WARNING once per run through `hud.show_message` when the pack is old.
static func warn_once(hud: Object, info: Dictionary) -> bool:
	if _warned or not bool(info.get("outdated",false)) or hud==null or not hud.has_method("show_message"):return false
	_warned=true
	hud.call("show_message",WARNING)
	return true
