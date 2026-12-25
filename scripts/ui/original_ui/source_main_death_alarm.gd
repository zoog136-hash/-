extends RefCounted
## Hud_TopMenu's 복구 알림 (Hud_DeathPenalty_Layout, CsbFile/HudAlarm/
## Hud_DeathPenalty.csb): shown while the death runtime holds unclaimed
## experience or item losses. Nd_DP_01 is the plain alarm; Nd_DP_03 (with
## Text_Time and 복구 종료 시간 임박) replaces it when the first loss expires
## within IMMINENT_SEC. Its tooltip lists the 경험치 / 아이템 복구 counts and
## shows for TOOLTIP_MSEC after a new loss. A tap opens 사망 복구
## (death_recovery.open_ui, the original DeathPenalty_All when available).
## Refreshed from the HUD's state publish (refresh_menu_state); a 1 s timer
## runs only while the imminent alarm counts down.

const Scene = preload("res://scripts/ui/original_ui/sprite_scene.gd")
const MENU = "UI/Main/Hud_TopMenu.csb"
const PROJECT = 25516
## Hud_TopMenu Btn_All (전체 메뉴), always in the top menu's scope.
const ALL_BUTTON = 37304
const MEMBER = "UI/CsbFile/HudAlarm/Hud_DeathPenalty.csb"
## Losses are recoverable for 3 days (death runtime active_losses).
const KEEP_SEC = 259200
const IMMINENT_SEC = 3600
const TOOLTIP_MSEC = 5000
## Over the field map: OriginalMainSourceCoordinates is Z 35 and FieldMinimap
## 35 + 36 in V20GameplayHUD; the windows are Z 150 in the same coordinates.
const TOOLTIP_Z = 37
## [root, button, tooltip, exp count, item count, time text or -1].
const PLAIN = [15436, 21136, 16756, 18328, 17992, -1]
const IMMINENT = [256, 5900, 1424, 3300, 2964, 5952]
## Nd_DP_02 (the second art variant), the particles and the authored-hidden
## percent texts and the touch-enabled light-sweep panels stay out of the scope.
const EXCLUDED = [8192, 22960, 7748, 17612, 2628, 10216, 15500, 320]

var _pack: RefCounted
var _hud: WeakRef
var _scene: Node2D
var _timer: Timer
var _counts: Array = [-1, -1]
var _tooltip_until: int = 0
var last_state: Dictionary = {}

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	if pack == null or not pack.manifest.get("scenes", {}).has(MEMBER): return {"ok": false, "code": "source_death_alarm_member_missing"}
	_pack = pack
	_hud = weakref(hud)
	return {"ok": true}

func scene() -> Node2D:
	return _scene if is_instance_valid(_scene) else null

## Mounts the alarm into the top menu scene (at the ProjectNode's place).
func mount(menu_scene: Node2D) -> Dictionary:
	if _pack == null or not is_instance_valid(menu_scene): return {"ok": false, "code": "source_death_alarm_host_unavailable"}
	if is_instance_valid(_scene): return {"ok": true, "mounted": true}
	var tree: Dictionary = _pack.scene(MEMBER).get("nodeTree", {})
	var scope: Array[int] = []
	_collect(tree, scope, false)
	var bindings: Dictionary = {}
	# Authored labels (복구 알림, 사망패널티 복구, ...) stay as authored.
	_static_texts(tree, scope, bindings)
	for set_nodes: Array in [PLAIN, IMMINENT]:
		bindings[int(set_nodes[0])] = {"visible": false}
		bindings[int(set_nodes[1])] = {"role": "button", "activate": Callable(self, "open_recovery")}
		bindings[int(set_nodes[2])] = {"visible": false}
		for text_at: int in [3, 4, 5]:
			if int(set_nodes[text_at]) >= 0: bindings[int(set_nodes[text_at])] = {"role": "source_text", "text": ""}
	var next = Scene.new()
	var configured: Dictionary = next.configure_project(_pack, MENU, PROJECT, bindings, scope)
	if not configured.get("ok", false):
		next.free()
		return configured
	_menu_root(menu_scene).add_child(next)
	# The ProjectNode is authored hidden (the game shows it on a death); the
	# two sets' own visibility bindings decide what is drawn.
	next.visible = true
	var layout: Node = next.find_child("Hud_DeathPenalty_Layout", false, false)
	if layout is CanvasItem: (layout as CanvasItem).visible = true
	# The tooltip reaches under the field map: drawn over it (still below the
	# windows, which are Z 150 in the same coordinates).
	for set_nodes: Array in [PLAIN, IMMINENT]:
		var tooltip: Variant = next.source_nodes.get(int(set_nodes[2]))
		if tooltip is CanvasItem: (tooltip as CanvasItem).z_index = TOOLTIP_Z
	_scene = next
	_timer = Timer.new()
	_timer.wait_time = 1.0
	_timer.timeout.connect(refresh)
	_scene.add_child(_timer)
	return {"ok": true, "mounted": true}

## The top menu's own root node (its MainScene ProjectNode place): the
## ancestor of the 전체 메뉴 button directly under the menu scene. The menu
## scene itself sits at the screen origin.
static func _menu_root(menu_scene: Node2D) -> Node2D:
	var nodes: Variant = menu_scene.get("source_nodes")
	var at: Node = nodes.get(ALL_BUTTON) if nodes is Dictionary else null
	while at != null and at.get_parent() != menu_scene: at = at.get_parent()
	return at if at is Node2D else menu_scene

func _static_texts(node: Dictionary, scope: Array[int], bindings: Dictionary) -> void:
	if str(node.get("classname", "")) in ["Text", "TextBMFont"] and int(node.get("_offset", -1)) in scope: bindings[int(node._offset)] = {"role": "static_source_text"}
	for child: Dictionary in node.get("children", []): _static_texts(child, scope, bindings)

func _collect(node: Dictionary, scope: Array[int], inside: bool) -> void:
	var offset: int = int(node.get("_offset", -1))
	if offset in EXCLUDED: return
	var retain: bool = inside or offset in PLAIN or offset in IMMINENT
	if retain and offset not in scope: scope.append(offset)
	for child: Dictionary in node.get("children", []): _collect(child, scope, retain)

func _service() -> Object:
	var hud: Node = _hud.get_ref() if _hud != null else null
	var world: Node = hud.get_parent() if hud != null else null
	var service: Variant = world.get("death_recovery") if world != null else null
	return service if service is Object and is_instance_valid(service) else null

## {exp, item, expires_in} of the unclaimed losses (expires_in: seconds until
## the first one expires, -1 when none).
static func losses(service: Object) -> Dictionary:
	if service == null: return {"exp": 0, "item": 0, "expires_in": -1}
	var now: int = int(service.call("now"))
	var exp_ids: Array = service.call("active_losses", "exp")
	var item_ids: Array = service.call("active_losses", "item")
	var first: int = -1
	var state: Variant = service.get("state")
	if state is Dictionary:
		for entry: Variant in state.get("records", []):
			if not entry is Dictionary: continue
			var id: String = str(entry.get("id", ""))
			if not (id in exp_ids or id in item_ids): continue
			var left: int = int(entry.get("at", 0)) + KEEP_SEC - now
			if first < 0 or left < first: first = left
	return {"exp": exp_ids.size(), "item": item_ids.size(), "expires_in": first}

func refresh() -> Dictionary:
	if not is_instance_valid(_scene): return {"ok": true, "mounted": false}
	var counted: Dictionary = losses(_service())
	var total: int = int(counted.exp) + int(counted.item)
	var imminent: bool = total > 0 and int(counted.expires_in) >= 0 and int(counted.expires_in) <= IMMINENT_SEC
	var now_msec: int = Time.get_ticks_msec()
	var counts: Array = [int(counted.exp), int(counted.item)]
	# A new loss (either count grew) shows the tooltip for a while.
	if _counts[0] >= 0 and (counts[0] > _counts[0] or counts[1] > _counts[1]): _tooltip_until = now_msec + TOOLTIP_MSEC
	_counts = counts
	var tooltip: bool = total > 0 and now_msec < _tooltip_until
	for set_nodes: Array in [PLAIN, IMMINENT]:
		var shown: bool = total > 0 and (set_nodes == IMMINENT) == imminent
		_scene.set_bound_visible(int(set_nodes[0]), shown)
		_scene.set_bound_visible(int(set_nodes[2]), shown and tooltip)
		if not shown: continue
		_scene.set_bound_text(int(set_nodes[3]), "%d건 남음" % int(counted.exp))
		_scene.set_bound_text(int(set_nodes[4]), "%d건 남음" % int(counted.item))
		if int(set_nodes[5]) >= 0:
			var left: int = maxi(0, int(counted.expires_in))
			_scene.set_bound_text(int(set_nodes[5]), "%02d:%02d" % [left / 60, left % 60])
	# The 1 s tick runs only for the countdown or a showing tooltip.
	var ticking: bool = imminent or tooltip
	if is_instance_valid(_timer) and _timer.is_inside_tree():
		if ticking and _timer.is_stopped(): _timer.start()
		elif not ticking and not _timer.is_stopped(): _timer.stop()
	last_state = {"ok": true, "mounted": true, "shown": total > 0, "imminent": imminent, "tooltip": tooltip, "exp": counted.exp, "item": counted.item, "expires_in": counted.expires_in}
	return last_state

func open_recovery() -> Dictionary:
	var service: Object = _service()
	if service == null or not service.has_method("open_ui"): return {"ok": false, "code": "source_death_alarm_service_missing"}
	_tooltip_until = 0
	service.call("open_ui")
	return {"ok": true, "handled": true, "opened": "death523"}
