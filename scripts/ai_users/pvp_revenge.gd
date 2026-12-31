extends RefCounted
## 복수 이동 of the PVP북 (user decision 2026-12-24, docs/ai_users.md): next to
## the AI user of a death record, within 12 hours of the death, three times, for
## 10, 20 and 30 다이아 (original rule text PVPBOOK_POPUP_HELPBOX TEXT_INFO_D_1,
## D_4, D_5). The count is kept per death record (추정).
##
## The move stays in the player's own Land, so no entry rule of another Land is
## passed. An opponent on the field stays where he is. One who is not there takes
## the place of the farthest of the field's users (their number does not change)
## at the named hunting ground of this Land whose monsters are nearest his level.
##
## The price, the used count and the new place are one written save: a refusal or
## a failed write leaves all three as they were.
const TEXT := preload("res://scripts/siege523/castle_rules.gd")
const MAP_LOADING := preload("res://scripts/boot/dungeon_loading.gd")
const TELEPORT := preload("res://scripts/maps/current523_map_teleport.gd")
const AREAS := preload("res://scripts/maps/current523_map_areas.gd")
const CONTENT := preload("res://scripts/content523/content523.gd")
const ERRORS := "UIErrorTextData_Korean"
## ErrorMessage ProtocolID 1906 (code 2..6), 1902 (15) and the move's own texts.
const REFUSED := [17694, "복수 이동을 이용할 수 없는 상태입니다."]
const RESTRICTED := [17704, "사용이 제한된 지역입니다."]
const AWAY := [17714, "상대방이 이동 불가능한 지역에 있거나\n접속을 종료하였습니다."]
const NO_GEMS := [17724, "다이아가 부족합니다. 다이아는 상점에서 구매할 수 있습니다."]
const UNREACHABLE := [17734, "상대방이 이동 불가능한 지역에 있거나\n조건에 맞지 않아 이동이 불가능합니다."]
const SAME_CLAN := [17784, "동일한 혈맹원에게는 복수할 수 없습니다."]
const BUSY := [17002, "지금은 이동할 수 없습니다. 잠시 후 다시 시도해주세요."]
const FAILED := [18222, "텔레포트에 실패하였습니다."]
const ARRIVED := [3791, "텔레포트에 성공했습니다."]
## LandAttribute names that hold a teleport; the original lifts them for this
## move with its own attribute (잊혀진 섬).
const LEAVE_BANS := ["NoTeleport", "NeverTeleport", "CannotEscape"]
const COME_BANS := LEAVE_BANS + ["NoTeleportCome"]
const REVENGE_ALLOWED := "OkPVPRevengeTeleport"
const FIELD_AREA := 5 # UIMapAreaType 필드
const GROUND_RADIUS := 12
const BESIDE := [72.0, 96.0, 128.0, 48.0]

var _service: WeakRef
var _busy: bool = false

func _init(service: RefCounted) -> void: _service = weakref(service)

func service() -> Object: return _service.get_ref()
func world() -> Node: return service().world

static func words(entry: Array) -> String:
	return TEXT.text(ERRORS, entry[0], entry[1]).replace("\r\n", "\n")

static func _no(entry: Array) -> Dictionary: return {"ok":false,"reason":words(entry)}

static func question(name: String) -> String:
	return TEXT.text("UITextData_Korean", 13061, "[{0}]의 주변으로 이동하시겠습니까?", [name])

static func count_text(used: int, limit: int) -> String:
	return TEXT.text("UITextData_Korean", 44134, "복수 횟수 {0} / {1}", [used, limit])

## What the 복수 of the death to `id` at `at` costs now and where it leads:
## {"ok","id","at","name","used","limit","cost","place","opponent","spawn"} or
## {"ok":false,"reason"}. Changes nothing.
func quote(id: String, at: int) -> Dictionary:
	if _busy or MAP_LOADING.busy(world()): return _no(BUSY)
	var record: Dictionary = service().state.revenge_record(id, at)
	var refused: Array = _refusal(id, record)
	if not refused.is_empty(): return _no(refused)
	var route: Dictionary = _route(id)
	if not route.get("ok", false): return _no(route.why)
	var used: int = service().state.revenge_used(record)
	var costs: Array = service().state.revenge_costs()
	var offer: Dictionary = {"ok":true,"id":id,"at":at,"name":str(service().state.member(id).name),"used":used,"limit":costs.size(),"cost":costs[used]}
	offer.merge(route)
	return offer if int(world().inventory.get(TELEPORT.DIAMOND, 0)) >= int(offer.cost) else _no(NO_GEMS)

## Everything that refuses apart from the place and the price, or [].
func _refusal(id: String, record: Dictionary) -> Array:
	var s: Object = service()
	var w: Node = world()
	if record.is_empty() or s.state.revenge_used(record) >= s.state.revenge_costs().size(): return REFUSED
	if not s.state.state.roster.has(id): return AWAY
	if s.state.same_clan(id, s.PLAYER): return SAME_CLAN
	if not w.current523_aden_source_active() or not s.war._travel_block().is_empty() or w.auto_hunting_move_in_progress or w._enhancement_batch_open(): return REFUSED
	if s.battle() != null or not s.hunting_field() or _in_dungeon(): return REFUSED
	if not s.enabled(): return AWAY
	return [] if _open(w.player.global_position, LEAVE_BANS) else RESTRICTED

## A run, a stage, or a Land with a dungeon's hours.
func _in_dungeon() -> bool:
	var w: Node = world()
	var land: int = int(w.orim_current_land().get("land_id", -1))
	var run: Dictionary = w.dungeon_play.state.active
	if not run.is_empty() and str(run.get("kind", "")) != "special": return true
	var tower: Dictionary = w.source_dungeon_runs.state.active
	if not tower.is_empty() and str(tower.get("status", "")) in ["active", "cleared"]: return true
	return not w.dungeon_play.timed_land(land).is_empty() or CONTENT.content_land_ids().has(land)

## No teleport ban and no running siege of any castle at a point of this Land.
func _open(point: Vector2, bans: Array) -> bool:
	var w: Node = world()
	var land: int = int(w.field_map.data.get("source_land_id", -1))
	for castle: Object in service().wars:
		if not castle.running(): continue
		if land == int(castle.plan.inner): return false
		if land == castle.land() and castle.zone().has_point(Vector2i(w.field_map.coordinates.to_source(point).floor())): return false
	var names: Array = w._aden_play_controller().area_declarations(point)
	return REVENGE_ALLOWED in names or not bans.any(func(ban: String) -> bool: return ban in names)

## {"ok","opponent": his point, "place": the player's, "spawn"} or {"why"}.
func _route(id: String) -> Dictionary:
	var s: Object = service()
	var actor: Variant = s.actors.get(id)
	if is_instance_valid(actor) and actor.get_parent() == world().monsters_root:
		if actor.dead or actor.retreating: return {"why":AWAY}
		if not _open(actor.global_position, COME_BANS): return {"why":RESTRICTED}
		var place: Vector2 = _beside(actor.global_position)
		return {"ok":true,"opponent":actor.global_position,"place":place,"spawn":false} if place.is_finite() else {"why":UNREACHABLE}
	# A raid calls its own users to this field.
	if not s.raid.active().is_empty(): return {"why":AWAY}
	for ground: Dictionary in grounds(int(s.state.member(id).get("level", 1))):
		var at: Vector2 = _ground_point(ground.row)
		var place: Vector2 = _beside(at) if at.is_finite() else Vector2.INF
		if place.is_finite(): return {"ok":true,"opponent":at,"place":place,"spawn":true,"ground":str(ground.row.name)}
	return {"why":AWAY}

## The named fields of this Land the player may teleport to with 아데나, nearest
## monster level first: [{"row": current523_map_teleport row, "level"}].
func grounds(level: int) -> Array:
	var w: Node = world()
	var field: Object = w.field_map
	var land: int = int(w.orim_current_land().get("land_id", -1))
	var found: Array = []
	for row: Dictionary in TELEPORT.destinations():
		if int(row.land_id) != land or int(row.type_id) != FIELD_AREA or int(row.currency_id) != TELEPORT.ADENA or not (row.unsupported_prerequisites as Array).is_empty(): continue
		if int(w.level) < int(row.min_level) or (int(row.max_level) > 0 and int(w.level) > int(row.max_level)): continue
		var sum: float = 0.0
		var count: int = 0
		for region: Dictionary in AREAS._owned_regions(int(row.world_id), land, field).get(int(row.area_id), []):
			if str(region.get("mode", "")) != "normal" or int(region.get("source_npc_level", 0)) <= 0: continue
			sum += float(region.source_npc_level) * int(region.max_count)
			count += int(region.max_count)
		if count > 0: found.append({"row":row,"level":sum / count})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var by: float = absf(a.level - level) - absf(b.level - level)
		return by < 0.0 if not is_zero_approx(by) else int(a.row.area_id) < int(b.row.area_id))
	return found

func _center(row: Dictionary) -> Vector2:
	return world()._aden_play_controller().source_cell_point(Vector2i((int(row.bounds[0]) + int(row.bounds[2])) / 2, (int(row.bounds[1]) + int(row.bounds[3])) / 2))

## The entry rules the map teleport judges at the same box hold here too.
func _ground_point(row: Dictionary) -> Vector2:
	var w: Node = world()
	var field: Object = w.field_map
	if not _open(_center(row), COME_BANS) or not w._aden_play_controller().entry_refusal(int(row.land_id), row.bounds, w.MAP523_ARRIVAL_WAIVE).is_empty(): return Vector2.INF
	var landing: Dictionary = field.nearest_clear_point(_center(row), GROUND_RADIUS, func(point: Vector2) -> bool:
		return field.point_clear(point) and not field.is_safe(point) and _open(point, COME_BANS))
	return landing.position if landing.get("ok", false) else Vector2.INF

## A clear point beside `at` with a straight way to it.
func _beside(at: Vector2) -> Vector2:
	var field: Object = world().field_map
	for distance: float in BESIDE:
		for i: int in range(16):
			var point: Vector2 = at + Vector2.from_angle(TAU * i / 16.0) * distance
			if field.walkable(point) and field.point_clear(point, 4.0) and field.line_clear(point, at) and _open(point, COME_BANS): return point
	return Vector2.INF

## The confirmed move. `cost` is the price that was shown.
func use(id: String, at: int, cost: int) -> Dictionary:
	var offer: Dictionary = quote(id, at)
	if not offer.ok: return offer
	if int(offer.cost) != cost: return _no(REFUSED)
	_busy = true
	var result: Dictionary = await world().travel_map_point(offer.place, _commit.bind(offer))
	_busy = false
	return result if result.get("ok", false) or result.has("reason") else _no(UNREACHABLE)

## Runs without a pause from the last check to the written save.
func _commit(offer: Dictionary) -> Dictionary:
	var s: Object = service()
	var w: Node = world()
	var record: Dictionary = s.state.revenge_record(offer.id, offer.at)
	var refused: Array = _refusal(offer.id, record)
	if refused.is_empty() and s.state.revenge_used(record) != int(offer.used): refused = REFUSED
	if not refused.is_empty(): return _no(refused)
	var actor: Variant = s.actors.get(offer.id)
	var here: bool = is_instance_valid(actor)
	if here == bool(offer.spawn) or (here and (actor.dead or actor.retreating or not actor.global_position.is_equal_approx(offer.opponent))): return _no(AWAY)
	var paid: Dictionary = TELEPORT.gem_quote(w, offer.cost)
	if not paid.get("ok", false): return _no(REFUSED if paid.get("reload_required", false) else NO_GEMS)
	var before: Vector2 = w.player.global_position
	s.state.set_revenge_used(record, int(offer.used) + 1)
	w.player.global_position = offer.place
	if w._save_game_durable(true, paid.changes) != OK:
		w.player.global_position = before
		s.state.set_revenge_used(record, int(offer.used))
		if w.failed_save_left_file_unchanged(): return _no(FAILED)
		# The file may already hold the paid move: only a reload can tell.
		w.quest_service.save_blocked = true
		return {"ok":false,"uncertain":true,"reason":"저장 결과를 확인할 수 없습니다. 게임을 다시 시작해 주세요."}
	w.inventory = (paid.changes.inventory as Dictionary).duplicate(true)
	w.deferred_save.cancel()
	w.player.global_position = before
	w.combat_generation += 1
	w.pending_attack.clear()
	w.player.cancel_attack()
	if is_instance_valid(w.combat_flights): w.combat_flights.clear()
	if w.original_skills != null: w.original_skills.spell_move.clear()
	w.loot_pickup.cancel()
	if w.player.auto_enabled: w.player.set_auto_enabled(false)
	w.consumable_service._teleport_player(offer.place)
	w.portal_cooldown = 2.0
	if offer.spawn: s.bring(offer.id, offer.opponent)
	w.hud.refresh_inventory(w.inventory)
	w._update_hud("pvp_revenge._commit")
	w.hud.append_log("복수 이동 · %s · 다이아 %d · %s" % [offer.name, offer.cost, count_text(int(offer.used) + 1, offer.limit)])
	return {"ok":true,"saved":true,"reason":words(ARRIVED),"cost":offer.cost,"used":int(offer.used) + 1}
