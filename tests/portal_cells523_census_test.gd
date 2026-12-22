extends SceneTree
## Every row of the original Portal table (walk-in entrances and stairs): the
## cell the player must step onto, and the box they arrive in, on the original
## terrain under the walk rule the game uses. A player's own steps decide: the
## cell counts when it can be entered from one of its eight neighbours.
## BLOCKED names the rows whose original cell stays inside a wall. The list is
## exact both ways, so a row that closes and a row that opens both show here.
## Terrain only: levels, times and other entry rules are not asked.
const FIELD=preload("res://scripts/maps/current523_source_field.gd")
const PACK=preload("res://scripts/maps/current523_source_pack.gd")
const DEF=preload("res://scripts/resources/current523_definition_rows.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const PROFILE=preload("res://tests/pack_profile.gd")
const BLOCKED: Array[int]=[328,329,517,518,519,520,589,590,761,1061,1211,1421,1491,1561,
	1571,1691,1701,1741,1821,1891,1931,2001,2031,2061,2071,2141,2161,2231,
	2451,2461,2501,2511,2521,2581,2871,2881,2891,2901,3451,4041,4051,4061,
	4071,4081,14662,14672,14732,14772,15174,15184,15194,19173,19642]
const NO_ARRIVAL: Array[int]=[521,522,2911,2921]
## 침묵의 동굴 (the old Land 304) alone has no open portal towards a Land.
const SHUT: Array=[[304,4],[304,305]]
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("PORTAL_CELLS523_FAIL: ",label)
	return ok

func _initialize() -> void:
	var root_path: String=""
	for value: String in OS.get_cmdline_user_args():
		if value.begins_with("--source523-pack="): root_path=value.trim_prefix("--source523-pack=").path_join("maps")
	var installed: bool=PROFILE.pack_configured() and not root_path.is_empty()
	if installed: census(root_path)
	else: check(not "--verify-portals" in OS.get_cmdline_user_args(),"the original pack is required")
	print("PORTAL_CELLS523_RESULT ",JSON.stringify(PRESENCE.skipped({"checks":checks,"failures":failures,"evidence":evidence},installed,"every original portal cell")))
	quit(0 if failures.is_empty() else 1)

func enterable(field: RefCounted,cell: Vector2i) -> bool:
	if not field.walkable(field.cell_to_world(cell)): return false
	for heading: int in FIELD.DIRECTIONS.size():
		if field.can_step(cell-FIELD.DIRECTIONS[heading],heading): return true
	return false

func census(root_path: String) -> void:
	var pin: String=FileAccess.get_sha256(root_path.path_join(PACK.MANIFEST_NAME))
	var catalog=PACK.new()
	if not check(catalog.load_catalog(root_path,pin),"map catalog: %s"%catalog.problem): return
	# Land -> [[portal, cell]] and [[portal, box]], so each Land opens once.
	var sources: Dictionary={};var targets: Dictionary={};var rows: Array=DEF.rows("Portal")
	if not check(rows.size()==1150,"the original Portal table: %d rows"%rows.size()): return
	for row: Dictionary in rows:
		sources.get_or_add(int(row.SourceLandID),[]).append(row)
		var box: Dictionary=DEF.row("Territories",int(row.TargetTerritoryID))
		if check(not box.is_empty(),"portal %d has an arrival territory"%int(row.ID)): targets.get_or_add(int(box.LandID),[]).append([int(row.ID),box])
	var lands: Dictionary={}
	for land: int in sources: lands[land]=true
	for land: int in targets: lands[land]=true
	var blocked: Array[int]=[];var closed: Array[int]=[];var unopened: Array[int]=[];var ways: Dictionary={}
	for land: int in lands:
		var field=FIELD.new()
		if not field.configure_verified_catalog(catalog,pin,land):
			unopened.append(land);continue
		for row: Dictionary in sources.get(land,[]):
			var to: int=int(DEF.row("Territories",int(row.TargetTerritoryID)).get("LandID",-1))
			var open: bool=enterable(field,Vector2i(int(row.SourceX),int(row.SourceY))-field.coordinates.origin)
			var way: Array=ways.get_or_add([land,to],[0,0]);way[0]+=int(open);way[1]+=1
			if not open: blocked.append(int(row.ID))
		for entry: Array in targets.get(land,[]):
			var landing: Dictionary=field.choose_source_landing([int(entry[1].StartX),int(entry[1].StartY),int(entry[1].EndX),int(entry[1].EndY)],"OWN_FIRST_CLEAR_IN_DECLARED_REGION_V1")
			if not landing.get("ok",false): closed.append(int(entry[0]))
		field.close()
	blocked.sort();closed.sort();unopened.sort()
	var shut: Array=ways.keys().filter(func(way: Array) -> bool:return ways[way][0]==0)
	shut.sort_custom(func(a: Array,b: Array) -> bool:return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
	evidence={"portals":rows.size(),"lands":lands.size(),"blocked":blocked.size(),"no_arrival":closed.size(),"unopened_lands":unopened,"ways":ways.size(),"ways_without_an_open_portal":shut}
	check(blocked==BLOCKED,"portal cells no step can enter: new %s, no longer %s"%[difference(blocked,BLOCKED),difference(BLOCKED,blocked)])
	check(closed==NO_ARRIVAL,"arrival boxes without a clear cell: new %s, no longer %s"%[difference(closed,NO_ARRIVAL),difference(NO_ARRIVAL,closed)])
	check(unopened.is_empty(),"every Land with a portal opens: %s"%[unopened])
	check(shut==SHUT,"every way between two Lands has an open portal, but %s: %s"%[SHUT,shut])

static func difference(a: Array,b: Array) -> Array:
	return a.filter(func(value: Variant) -> bool:return not b.has(value))
