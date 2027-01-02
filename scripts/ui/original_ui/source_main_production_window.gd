extends RefCounted
## The original 523 제작 window: ProductionScene with Production_All (frame,
## close, 장비 / 기타 tabs) and Production_Tab_List (category list, recipe list
## of Production_List_Item rows, the selected product, material rows of
## Production_List_Material_Set, +1/+10/+50 and ▲▼ amount, 제 작).
## Recipes, quotes, owned counts, material choices, the confirmation and the
## transaction stay with the existing owners (world.crafting / patch523
## rules, renewal_crafting.confirm_target → craft_requested).
## 메인 / 이벤트 / 한정 / 서버한정 list the registry recipes of the original
## recommendation list and MainCategoryID 31 / 41 / 51 (scripts/crafting/
## craft_tabs523.gd).
## Original categories (audit 2026-12-10 A1): 장비 / 기타 are ItemCraftView
## MainCategoryID 1 (Equipment) / 21 (Other); the Nd_List category list is the
## tab's ItemCraftSubCategory rows (SortOrder, DescID text); the selected one
## lists its ItemCraftSub2Category groups (SortOrder) right below it. TWILIGHT
## 근사: the client shows them in Nd_Button_List (ListView_Sort_Sub), whose
## frame only its Btn_Sort_Sub_On clip reveals; here they share ListView_Sort.
## A recipe without an ItemCraftView row keeps its TWILIGHT category (TABS).
## The native search/favorites tabs reuse this recipe list and its actions.
## (비법서 제작 opens from the bag: ComposeScene, not from this window.)
## Not connected: the class filter,
## 컬렉션 이동, 결과 상세 보기, the progress bar, the limits /
## period texts, the 출처 popup, the keypad, every effect layer.
## The recipe list shows 제작 가능 우선 from the start (사용자 목록 28): recipes
## the existing quote allows first, the rest after in their own order; the
## list's Btn_Sort (Normal / Enable) turns it off and on again (TWILIGHT
## 근사(근거 약함), docs/original_ui523_approx.md). A recipe that cannot be
## made now shows the row's original Btn_Disabled dim layer (Img_Bg, black
## at 40%; its 품절 mark stays hidden) and stays selectable.
const NamedTree=preload("res://scripts/ui/original_ui/source_main_named_tree.gd")
const SourceImages=preload("res://scripts/ui/source523_image_assets.gd")
const NativeIcons=preload("res://scripts/ui/original_ui/source_native_icon_scenes.gd")
const Craft=preload("res://scripts/ui/renewal_crafting.gd")
const Search=preload("res://scripts/ui/original_ui/source_main_inventory_search.gd")
const QueryEdit=preload("res://scripts/ui/native_touch_line_edit.gd")
const FRAME_HITCH=preload("res://scripts/boot/frame_hitch_log.gd")
const UI_TRACE=preload("res://scripts/ui/original_ui/source_action_timing.gd")
## Receipted-stack scan shared by every recipe quote of one build.
const STOCK_MEMO=preload("res://scripts/crafting/quest_material_inputs.gd")
const RULES_MEMO=preload("res://scripts/crafting/patch523_rules.gd")
## ProductionScene is a layout source only; Production_All is mounted at
## its Production_All_Layout position (600, 337.5).
const ALL="UI/Production/Production_All.csb"
const ROOT=ALL
const LAYOUT_POSITION=Vector2(600.0,-337.5)
const TAB_LIST="UI/Production/Production_Tab_List.csb"
const ROW_ITEM="UI/Production/Production_List_Item.csb"
const ROW_SORT="UI/Production/Production_List_Sort.csb"
const ROW_MATERIAL="UI/Production/Production_List_Material_Set.csb"
const MATERIAL="UI/Production/Production_List_Material.csb"
const SLOT="UI/CommonUi/Common_Slot.csb"
const MEMBER_SCOPES={SLOT:[15728,15316,15012,9004,6880]}
const REQUIRED: Array[String]=[ALL,TAB_LIST,ROW_ITEM,ROW_SORT,ROW_MATERIAL,MATERIAL,SLOT]
## 메인's own scene: 추천 (one item and a list) and 즐겨 찾기 (a list). Without its members the tab uses the ordinary list.
const TAB_MAIN="UI/Production/Production_Tab_Main.csb"
const P_MAIN="Production_Tab_Main/"
const P_ALL=""
const P_LIST="Production_Tab_List/"
const P_PROD="Production_Tab_List/Nd_Production/"
## 장비 / 기타: TWILIGHT categories of recipes without an ItemCraftView row.
const TABS: Dictionary={"equip":["무기","방어구","장신구"],"other":["물약","재료"]}
## 장비 / 기타: ItemCraftMainCategory of original recipes.
const TAB_MAIN_CATEGORY: Dictionary={"equip":1,"other":21}
## Category keys of original recipes ("" = 전체; TWILIGHT ones are names).
const SUB_PREFIX="sub:"
const SUB_TABLE="ItemCraftSubCategory"
const SUB2_TABLE="ItemCraftSub2Category"
const LOOKUP_TABS={"favorites":"Btn_Bookmark","search":"Btn_Search"}
const FAVORITES_KEY="craft_recipe_favorites"
const SEARCH_KEYPAD="UI/Production/Production_Popup_Keypad.csb"
## Original-table tabs (craft_tabs523): tab -> its Nd_TabMenu button.
const SOURCE_TABS: Dictionary={"main":"Btn_Main","event":"Btn_Event","limited":"Btn_LimitedAccount","server":"Btn_LimitedServer"}
## The 대장간 제작 list: ItemCraftMainCategory 68 (Forge), opened from the
## forge window's 제작 tab (its Forge_Panel_Item_Craft member is not in the
## 523 pack). No Nd_TabMenu button is on while it is shown.
const FORGE_TAB="forge"
const FORGE_MAIN_CATEGORY: int=68
const CraftTabs=preload("res://scripts/crafting/craft_tabs523.gd")
## The recipe ids of the shown original-table tab (made when the tab opens).
var _source_ids: Array[String]=[]
signal closed
var _pack: RefCounted
var _tree: RefCounted
var _hud: WeakRef
var _world: WeakRef
var _parent: WeakRef
var _scene: Node2D
var _tab: String="equip"
var _category: String=""
## Selected ItemCraftSub2Category of the selected sub category (0 = 전체).
var _sub2: int=0
## A focused recipe no original tab lists (ItemCraftView MainCategoryID 0 such
## as the two ElixirCraft recipes): shown first in 기타 until the tab or
## category changes, so 엘릭서 제조 and 획득처 → 제작 still open on it.
var _pinned: String=""
var _selected: String=""
var _count: int=1
var _ready_first: bool=true
var _scrolls: Dictionary={}
var _last_out: Dictionary={}
var _shown_recipe: Dictionary={}
var _shown_quantity: Dictionary={}
var _shown_duplicates: Dictionary={}
var last_result: Dictionary={}
## The recipe list builds only the rows near its visible part (a tab holds
## hundreds of recipes; building every row stalled and ran out of memory).
const ITEM_WINDOW_OVERSCAN: int=1
## Recipe rows another stage may keep (index -> [recipe id, row scene]):
## a selection or amount change rebuilds only the rows whose state changed.
var _reuse_except: Array[String]=[]
var _reuse_by_state: bool=false
## Sort / material rows of the last tree by list: index -> scene; a row whose
## member, spec and pictures read the same is moved, not rebuilt.
var _fill_rows: Dictionary={}
var _item_ids: Array[String]=[]
var _item_content: Node2D
var _item_size: Vector2
var _item_rows: Dictionary={}
var _search: RefCounted
var _query_editor: LineEdit
var _search_supported: bool=false
var _main_supported: bool=false
var _query: String=""
var _search_kind: String="material"
var _search_picker: bool=false

## Drag scrolling of one original ListView content (rows placed by add_row).
class ListScroll extends RefCounted:
	var content: Node2D
	var minimum: float=0.0
	var y: float=0.0
	var drag: bool=false
	var moved: float=0.0
	var on_move: Callable
	var on_press: Callable

	func bind(list_content: Node2D, list_height: float, rows_height: float) -> void:
		content=list_content
		minimum=minf(0.0,list_height-rows_height)
		y=clampf(y,minimum,0.0)
		content.position.y=y

	func input(event: InputEvent) -> void:
		if not is_instance_valid(content):return
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT):
			drag=event.pressed and not (event is InputEventScreenTouch and event.canceled)
			moved=0.0
			if drag and on_press.is_valid():on_press.call()
			return
		var delta: float=0.0
		if event is InputEventScreenDrag:delta=event.relative.y
		elif event is InputEventMouseMotion and drag:delta=event.relative.y
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			delta=60.0*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0)
		if delta==0.0:return
		var scale_y: float=absf(content.get_global_transform_with_canvas().get_scale().y)
		if scale_y>0.0 and not event is InputEventMouseButton:delta/=scale_y
		if not event is InputEventMouseButton:moved+=absf(delta)
		y=clampf(content.position.y+delta,minimum,0.0)
		content.position.y=y
		if on_move.is_valid():on_move.call()

func configure(pack: RefCounted, hud: Node) -> Dictionary:
	for member: String in REQUIRED:
		if not pack.manifest.get("scenes",{}).has(member):return {"ok":false,"handled":false,"code":"source_production_window_member_missing","member":member}
	discard_parked()
	_pack=pack
	_search_supported=pack.manifest.get("scenes",{}).has(SEARCH_KEYPAD)
	_tree=NamedTree.new(pack,MEMBER_SCOPES,true)
	_list_sizes={}
	_hud=weakref(hud)
	_main_supported=pack.manifest.get("scenes",{}).has(TAB_MAIN)
	for name: String in ["sort","items","materials","recommend","bookmark"]:
		var list:=ListScroll.new()
		list.on_press=_begin_list_press.bind(name)
		_scrolls[name]=list
	return {"ok":true,"configured":true}

func is_open() -> bool:
	return is_instance_valid(_scene) and not _scene.is_queued_for_deletion()

## A closed window is kept, hidden and not processed, for REOPEN_WINDOW_MS:
## reopening 제작 shows it again through the same in-place refresh a craft
## uses (refresh()), so only what changed since (materials, 제작 가능 marks,
## the order, the selected recipe) is rebuilt; anything that cannot be
## updated in place takes the normal full build. 523.1335: 제작 창 1.76 s on
## the phone, most of it rebuilding unchanged lists (window_lists 556 ms).
const REOPEN_WINDOW_MS: int=60000
var _parked: Node2D
var _parked_until: int=0
## Reopens served from the kept window (the in-place refresh or its fallback).
var reopens: int=0

## `sliced`: the player's own open. Its lists and recipe come over the next
## frames (_begin_fill); every other caller gets the whole window at once.
func open(parent: Node, world: Node, focus_id: String="", sliced: bool=false) -> Dictionary:
	if not is_instance_valid(parent) or not is_instance_valid(world):return _fail("source_production_window_host_unavailable")
	_parent=weakref(parent)
	_world=weakref(world)
	_count=1
	_detail_choices_for=""
	_fresh_detail_choices(world,_selected)
	# An acquisition link already identifies the wanted recipe. Choose it
	# before mounting any nodes, including when returning from a parked tab.
	var focus: bool=not focus_id.is_empty() and world.crafting.recipes.has(focus_id)
	if focus:_prepare_recipe(world,focus_id)
	elif SOURCE_TABS.has(_tab):_source_ids=source_tab_ids(world,_tab)
	var kept: bool=_take_parked(parent)
	sliced=sliced and (kept or filling() or not is_open())
	# Opened again, or shown again from its old place: over every other window.
	if is_open():_scene.move_to_front()
	for scroll: ListScroll in _scrolls.values():
		scroll.y=0.0
		if kept and is_instance_valid(scroll.content):scroll.content.position.y=0.0
	(_scrolls.items as ListScroll).on_move=Callable(self,"_sync_item_rows")
	if not kept:return _begin_fill() if sliced else _stage()
	reopens+=1
	if focus and last_result.get("selected")!=focus_id:return _begin_fill() if sliced else _stage()
	# The kept tree draws another tab or category: it is built anew.
	if sliced and (last_result.get("tab")!=_tab or last_result.get("category")!=_category or last_result.get("sub2")!=_sub2):return _begin_fill()
	# Another bag than the kept order was made with.
	if sliced and _ready_first and _order_inputs(world)!=_order_key:return _begin_fill(not str(last_result.get("selected","")).is_empty())
	return _show_kept()

func _show_kept() -> Dictionary:
	# The kept rows were mounted for the scroll at close; mount the top ones.
	var synced: Dictionary=_sync_item_rows()
	if not synced.get("ok",false):
		discard_parked()
		close(false)
		return _stage()
	# A fresh order (as an ordinary open), then the craft refresh path.
	return _stage(true)

## Shows the kept window again when it belongs to `parent` and has not expired.
func _take_parked(parent: Node) -> bool:
	if not is_instance_valid(_parked) or _parked.is_queued_for_deletion():
		_parked=null
		return false
	if Time.get_ticks_msec()>=_parked_until or _parked.get_parent()!=parent:
		discard_parked()
		return false
	_scene=_parked
	_parked=null
	_scene.process_mode=Node.PROCESS_MODE_INHERIT
	_scene.show()
	return true

## Frees the kept window after its time. Without this it stayed, 4,179 nodes
## and 21 MB, until 제작 was opened again.
func expire_parked() -> void:
	if is_instance_valid(_parked) and Time.get_ticks_msec()>=_parked_until:discard_parked(true)

## Frees a kept window (expired, pack change, app paused or released), at once
## or over several frames.
func discard_parked(slice_release: bool=false) -> void:
	var kept: Node2D=_parked
	_parked=null
	if not is_instance_valid(kept) or kept.is_queued_for_deletion():return
	# The row bookkeeping is the kept window's unless another one is open.
	if not is_open():_clear_rows()
	kept.hide()
	if slice_release:preload("res://scripts/ui/original_ui/source_idle_release.gd").retire(kept)
	else:kept.queue_free()

## A fresh quote drives the post-craft refresh. Retain the original scene
## when the recipe list and selected recipe still show the same state.
func refresh() -> Dictionary:
	if not is_open():return {"ok":true,"handled":false}
	# The window shows the craft in progress; it refreshes once when done.
	if not _progress.is_empty():
		_progress["deferred"]=true
		return {"ok":true,"handled":true,"deferred":true}
	# Each step of the fill looks at the bag itself.
	if filling():return last_result
	_refresh_keeps_order=true
	_keeps_place=true
	var result: Dictionary=_stage(true)
	_refresh_keeps_order=false
	return result

## A bag refresh (제작 완료, 물약 사용, 습득) keeps the shown 제작 가능 우선
## order while the same recipes are listed: only the mounted rows and the
## selected recipe are quoted again, not every recipe of the tab (제작 지연
## 2026-12-06: ~820 full quotes per craft). Opening the window, a tab,
## category, search or the sort button orders the list afresh.
var _refresh_keeps_order: bool=false
## The next stage leaves the recipe list where the finger put it: a bag change,
## an amount, a star or a 교체. Opening the window, another recipe, tab,
## category, search or order brings the chosen recipe into view.
var _keeps_place: bool=false

func _kept_order(world: Node) -> Array[String]:
	if not _refresh_keeps_order or not _ready_first or _item_ids.is_empty() or not is_open():return []
	if last_result.get("tab")!=_tab or last_result.get("category")!=_category or last_result.get("sub2")!=_sub2:return []
	var listed: Array[String]=_recipes(world,false)
	if listed.size()!=_item_ids.size():return []
	var shown: Dictionary={}
	for id: String in _item_ids:shown[id]=true
	for id: String in listed:
		if not shown.has(id):return []
	return _item_ids.duplicate()

## The listed order of the last build and what it was ordered from. Reopening
## 제작 (or returning to a tab) with the same bag, wallet, level and choices
## reuses it instead of quoting every recipe of the tab again for the 제작
## 가능 우선 sort (first open ~0.4 s PC / ~1 s phone). Only the order is kept:
## every mounted row still asks its own craftable mark when it is built. A
## hand-picked 대체 choice is not part of the key (opening a detail clears it),
## nor is the physical table's shape: the per-name balances already change
## with every spend or gain, while folding stacks after a craft does not.
var _order_key: Array=[]
var _order_ids: Array[String]=[]

## Sort answers per recipe for one state of the character: another category,
## tab or order of the open window asks only the recipes not asked yet.
var _ready_key: Array=[]
var _ready_answers: Dictionary={}

func _ready_sorted(world: Node, ids: Array[String]) -> Array[String]:
	_ready_answers_for(_character_inputs(world))
	return ready_first(ids,_ready_answer.bind(world))

func _ready_answers_for(key: Array) -> void:
	if key==_ready_key:return
	_ready_key=key
	_ready_answers={}

func _ready_answer(id: String, world: Node) -> bool:
	if not _ready_answers.has(id):_ready_answers[id]=_craftable(world,id)
	return _ready_answers[id]

func _order_inputs(world: Node) -> Array:
	return [_tab,_category,_sub2,_pinned,_query,_search_kind,_ready_first,_source_ids.hash(),_favorites(world).hash() if _tab=="favorites" else 0]+_character_inputs(world)

## What the 제작 가능 우선 sort of any list reads from the character.
func _character_inputs(world: Node) -> Array:
	var preferences: Variant=world.get("ui_preferences")
	var locks: Variant=preferences.get("item_locks",{}) if preferences is Dictionary else {}
	return [(world.inventory as Dictionary).hash(),int(world.gold),int(world.level),
		(locks as Dictionary).hash() if locks is Dictionary else 0,
		(world.get("patch523_owned_material_choices") as Dictionary).hash() if world.get("patch523_owned_material_choices") is Dictionary else 0,
		(world.get("patch523_crafting_usage") as Dictionary).hash() if world.get("patch523_crafting_usage") is Dictionary else 0,
		(world.crafting.recipes as Dictionary).size()]

func _cached_order(world: Node) -> Array[String]:
	var key: Array=_order_inputs(world) if _ready_first else []
	if _ready_first and key==_order_key and not _order_ids.is_empty():return _order_ids.duplicate()
	var ids: Array[String]=_recipes(world)
	_order_key=key
	_order_ids.clear()
	if _ready_first:_order_ids.assign(ids)
	return ids

func close(keep_warm: bool=true) -> void:
	# Closing while the bar runs shows the (already saved) result at once.
	if not _progress.is_empty():_end_progress()
	# A window that is still being filled has nothing worth keeping.
	if filling():
		if _opening.moved:_order_key=[]
		_stop_fill()
		keep_warm=false
	close_search()
	if is_instance_valid(_query_editor): _query_editor.queue_free()
	_query_editor=null
	_search_picker=false
	var previous: Node2D=_scene
	_scene=null
	if keep_warm and is_instance_valid(previous) and not previous.is_queued_for_deletion() and previous.is_inside_tree():
		discard_parked()
		_parked=previous
		_parked_until=Time.get_ticks_msec()+REOPEN_WINDOW_MS
		previous.hide()
		previous.process_mode=Node.PROCESS_MODE_DISABLED
		for scroll: ListScroll in _scrolls.values():
			scroll.drag=false
			scroll.moved=0.0
			scroll.on_move=Callable()
		return
	discard_parked()
	_clear_rows()
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

## Row reuse applies while its tree is live. Reopening needs fresh rows
## after the previous scene has been freed.
func _clear_rows() -> void:
	_fill_rows.clear()
	_item_rows.clear()
	_reuse_except.clear()
	_reuse_by_state=false
	_item_content=null
	_last_out.clear()
	for scroll: ListScroll in _scrolls.values():
		scroll.content=null
		scroll.drag=false
		scroll.moved=0.0
		scroll.on_move=Callable()

func selected() -> String:
	return _selected

func count() -> int:
	return _count

func tab() -> String:
	return _tab

func category() -> String:
	return _category

func node_keys() -> Dictionary:
	return _last_out

## --- Model ------------------------------------------------------------------

## Recipe ids of the tab (and category), in the existing registry order.
func _recipes(world: Node, sort: bool=true) -> Array[String]:
	var ids: Array[String]=[]
	var registry: Dictionary=world.crafting.recipes
	if LOOKUP_TABS.has(_tab):
		var favorites: Dictionary=_favorites(world) if _tab=="favorites" else {}
		if (_tab=="favorites" and favorites.is_empty()) or (_tab=="search" and _query.is_empty()):return ids
		var needle: String=_query.to_lower()
		for id: String in registry:
			if _tab=="favorites":
				if favorites.get(id)==true:ids.append(id)
			elif _matches_recipe(registry[id],id,needle,_search_kind):ids.append(id)
		if _ready_first and sort:ids=_ready_sorted(world,ids)
		return ids
	var step: int=FRAME_HITCH.now()
	var views: Dictionary=CraftTabs.view_categories(registry)
	step=FRAME_HITCH.detail_next("craft.order_views",step)
	for id: String in _tab_pool(world,views):
		if not _category.is_empty() and _category_key(registry,views,id)!=_category:continue
		if _sub2>0 and (not views.has(id) or int(views[id][2])!=_sub2):continue
		ids.append(id)
	step=FRAME_HITCH.detail_next("craft.order_list",step)
	if _ready_first and sort:
		ids=_ready_sorted(world,ids)
		FRAME_HITCH.detail("craft.order_ready",step)
	if not _pinned.is_empty() and registry.has(_pinned) and not ids.has(_pinned):ids.push_front(_pinned)
	return ids

## The recipes of an original-table or 장비 / 기타 tab before its category.
func _tab_pool(world: Node, views: Dictionary) -> Array[String]:
	var registry: Dictionary=world.crafting.recipes
	var key: Array=[_tab,registry.size(),_source_ids.hash()]
	if key!=_pool_key or not is_same(registry,_pool_registry):
		_pool=_tab_pool_now(registry,views)
		_pool_key=key
		_pool_registry=registry
		_pool_categories=[]
	return _pool

var _pool: Array[String]=[]
var _pool_key: Array=[]
var _pool_registry: Variant=null
## _categories of that pool.
var _pool_categories: Array=[]

func _tab_pool_now(registry: Dictionary, views: Dictionary) -> Array[String]:
	var ids: Array[String]=[]
	if SOURCE_TABS.has(_tab) or _tab==FORGE_TAB:
		for id: String in _source_ids:
			if registry.has(id):ids.append(id)
		return ids
	var main: int=int(TAB_MAIN_CATEGORY.get(_tab,-1))
	var allowed: Array=TABS.get(_tab,[])
	for raw: Variant in registry.keys():
		var id: String=str(raw)
		if views.has(id):
			if int(views[id][0])==main:ids.append(id)
		elif allowed.has(str((registry[raw] as Dictionary).get("category",""))):ids.append(id)
	return ids

## "sub:<SubCategoryID>" for an original recipe, else its TWILIGHT category.
static func _category_key(registry: Dictionary, views: Dictionary, id: String) -> String:
	if views.has(id):return SUB_PREFIX+str(int(views[id][1]))
	return str((registry.get(id,{}) as Dictionary).get("category",""))

static func _matches_recipe(recipe: Dictionary, id: String, needle: String, kind: String) -> bool:
	if kind=="result":return _title(recipe,recipe.get("result",{}),id).to_lower().contains(needle) or str(recipe.get("name","")).to_lower().contains(needle)
	for material: Dictionary in recipe.get("materials",[]):
		if str(material.get("item","")).to_lower().contains(needle):return true
	for slot: Dictionary in recipe.get("material_slots",[]):
		for candidate: Dictionary in slot.get("candidates",[]):
			if str(candidate.get("item","")).to_lower().contains(needle):return true
	return false

static func _favorites(world: Node) -> Dictionary:
	if not is_instance_valid(world):return {}
	var preferences: Variant=world.get("ui_preferences")
	var saved: Variant=preferences.get(FAVORITES_KEY) if preferences is Dictionary else null
	return saved if saved is Dictionary else {}

## 제작 가능 우선: craftable recipes first, each group in its own order.
static func ready_first(ids: Array[String], craftable: Callable) -> Array[String]:
	var ready: Array[String]=[]
	var rest: Array[String]=[]
	for id: String in ids:
		if craftable.call(id):ready.append(id)
		else:rest.append(id)
	ready.append_array(rest)
	return ready

func _toggle_ready_first() -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	_ready_first=not _ready_first
	_in_place="lists"
	(_scrolls.items as ListScroll).y=0.0
	return _stage()

## The adena held as the shown recipe's rows tell it (its fee, or adena as a
## material); -1 without such a row.
var shown_gold: int=-1
const ADENA_RECORD: Dictionary={"source_item_class_id":26,"name":"아데나","_item_class_only":true}

func _max_count(world: Node) -> int:
	return 1 if world.crafting.recipes.get(_selected,{}).has("outcomes") else 20

## Material rows: every fixed material, then one row per candidate slot (the
## chosen candidate, or the first one while none is chosen).
func _material_rows(world: Node, quote: Dictionary, prepared_recipe: Variant=null) -> Array[Dictionary]:
	var rows: Array[Dictionary]=[]
	if _selected.is_empty():return rows
	var recipe: Dictionary=prepared_recipe if prepared_recipe is Dictionary else Craft.recipe_of(world,_selected)
	var slot_rows: Dictionary={}
	for slot: Dictionary in recipe.get("material_slots",[]):
		if (slot.candidates as Array).size()<2:continue
		for candidate: Dictionary in slot.candidates:slot_rows[int(candidate.get("row_id",-1))]=int(slot.slot_index)
	var statuses: Array=Craft.material_status(world,_selected,_count,quote)
	for status: Dictionary in statuses:
		if slot_rows.has(int(status.material.get("row_id",-2))):continue
		rows.append(status)
	var choices: Dictionary=quote.get("material_choices",world.patch523_material_choices.get(_selected,{}))
	for slot: Dictionary in recipe.get("material_slots",[]):
		var candidates: Array=slot.candidates
		if candidates.size()<2:continue
		var key: String=str(int(slot.slot_index))
		var chosen: Dictionary=candidates[0]
		var picked: bool=false
		for candidate: Dictionary in candidates:
			if int(candidate.get("row_id",-1))==int(choices.get(key,-3)):
				chosen=candidate
				picked=true
		var matched: Dictionary={}
		for status: Dictionary in statuses:
			if int(status.material.get("row_id",-2))==int(chosen.get("row_id",-1)):matched=status
		if matched.is_empty():matched={"item":str(chosen.get("item","")),"available":0,"required":int(chosen.get("quantity",0))*_count,"record":{},"source_id":str(chosen.get("source_id","")),"material":chosen.duplicate(true)}
		matched["slot"]=key
		matched["picked"]=picked
		rows.append(matched)
	# The fee is the recipe's own (a refused quote has no cost, and the row must
	# stay to show what is short); adena paid as a material has its own row.
	var recipe_cost: int=int(recipe.get("adena",0))*_count
	if recipe_cost>0:rows.append({"item":"아데나","available":int(world.gold),"required":recipe_cost,"record":ADENA_RECORD,"source_id":"","material":{}})
	return rows

## 보유 대체 재료 자동 등록 (사용자 보고 2026-12-06 "보유중인 대체재료가 바로
## 등록되게"): the existing quote already registers an owned alternative, but a
## 대체 tap was kept for the whole session, so a recipe opened again still
## showed the earlier hand-picked (often unowned) candidate. A recipe detail
## that is newly shown (window opened, another recipe selected) starts from the
## automatic choice; the 대체 button still overrides it while it stays shown.
var _detail_choices_for: String=""

func _fresh_detail_choices(world: Node, id: String) -> void:
	if id==_detail_choices_for or not is_instance_valid(world):return
	_detail_choices_for=id
	_picked.clear()
	var choices: Variant=world.get("patch523_material_choices")
	if choices is Dictionary and not id.is_empty():(choices as Dictionary).erase(id)

## The held candidates the player took with 대체 in the shown detail
## ({slot: row_id}). The quote lets a choice the bag no longer pays give way to
## another held candidate; one the player took by hand is never replaced like
## that: it stays in its cell and the craft is refused until 대체 is pressed
## again or the recipe is opened anew.
var _picked: Dictionary={}

func _picked_quote(world: Node, id: String, count: int) -> Dictionary:
	var quote: Dictionary=_quote(world,id,count)
	if _picked.is_empty() or id!=_detail_choices_for or not quote.has("material_choices"):return quote
	var stored: Dictionary=world.patch523_material_choices.get(id,{})
	var choices: Dictionary=(quote.material_choices as Dictionary).duplicate()
	for key: String in _picked:
		if int(stored.get(key,-1))==int(_picked[key]):choices[key]=_picked[key]
	if choices==quote.material_choices:return quote
	return {"ok":false,"reason":TEXT_MATERIAL_SHORT,"material_choices":choices}

## --- Stage ------------------------------------------------------------------

## One build of the window reads the same character values for every recipe
## row (carrying capacity, weight, skill stats) and asks each row's 1-count
## quote up to three times (ready-first sort, row, reuse). Nothing changes
## while it is built: derived stats are memoized for the build
## (world._stat_memo_begin/_end) and each row's craftable answer is asked once
## (Twm diag 2026-11-26: opening 제작 asked skill ownership 44,928 times).
## Outside a build (scrolling rows in) every answer is asked fresh.
var _ok_memo: Dictionary = {}
var _preview_quote: Callable
var _building: bool = false

func _stage(quantity_only: bool=false) -> Dictionary:
	# Another action (tab, recipe, count) during 제작 중 ends it first: the
	# result is already saved and the rebuild would drop the playing bar.
	if progress_active():
		# The deferred bag refresh inside is a stage of its own.
		var keeps: bool=_keeps_place
		_end_progress()
		_keeps_place=keeps
	var started: int=FRAME_HITCH.now()
	var nested: int=FRAME_HITCH.nested()
	var world: Node=_world.get_ref() if _world!=null else null
	_build_begin(world)
	# Whatever asks for the window gets all of it, from what the fill has ready.
	var rows: Node=_stop_fill()
	if rows!=null:
		for row: Node in rows.get_children():_offer_spare(row)
	# The bounded window trace (open / replace) and, after it, the built
	# window's node and texture counts (source_action_timing.contents).
	var timing: String=UI_TRACE.window(self,is_open())
	var shown: Node2D=_scene
	var result: Dictionary=_stage_built(quantity_only)
	_free_spares()
	if is_instance_valid(rows):rows.queue_free()
	UI_TRACE.finish(timing)
	if _scene!=shown or rows!=null:UI_TRACE.contents(timing,_scene)
	_build_end(world)
	_keeps_place=false
	FRAME_HITCH.add_self("ui_crafting",started,nested)
	return result

var _build_stock: Array=[]
var _build_memo: bool=false

func _build_begin(world: Node) -> void:
	var memo: bool=world!=null and world.has_method("_stat_memo_begin") and world.has_method("_stat_memo_end")
	if memo:world.call("_stat_memo_begin")
	if world!=null and world.has_method("production_preview_quote"):
		_preview_quote=world.production_preview_quote()
	# The marks asked for the last stage hold while nothing they read changed.
	var stock: Array=_stock_inputs(world)
	var marks: Array=_mark_inputs(world,stock)
	if marks.is_empty() or marks!=_ok_key:_ok_memo={}
	_ok_key=marks
	_building=true
	STOCK_MEMO.memo_begin()
	RULES_MEMO.names_memo_begin()
	if not stock.is_empty() and stock==_stock_key:STOCK_MEMO._memo[world.get_instance_id()]=_stock
	_build_stock=stock
	_build_memo=memo

func _build_end(world: Node) -> void:
	var stock: Array=_build_stock
	_stock_key=stock if STOCK_MEMO._memo.has(stock[0] if not stock.is_empty() else 0) else []
	_stock=STOCK_MEMO._memo[stock[0]] if not _stock_key.is_empty() else {}
	RULES_MEMO.names_memo_end()
	STOCK_MEMO.memo_end()
	_building=false
	_preview_quote=Callable()
	if _build_memo and is_instance_valid(world):world.call("_stat_memo_end")

## --- Opening over several frames ---------------------------------------------
## The first 제작 open asked every quote of its order and built every row in the
## frame of the tap (1,301 ms, phone 523.2622). The player's open now shows the
## window with its list and recipe empty, asks the same quotes and builds the
## same rows, FILL_USEC a frame, and then runs the ordinary stage, which finds
## them ready: what it shows never depends on what the steps prepared. Nothing
## is drawn before that stage, and whatever else stages the window meanwhile (an
## order or category tap, a chosen recipe) finishes it at once the same way.
## Nothing prepared outlives the fill.
const FILL_USEC: int=24000
## A bag that changed under the fill starts its answers again, this many times.
## After that, and when only the adena or the worn arrows moved (every kill and
## every shot), the fill goes on: the list keeps the order its answers gave, as
## an open window does when the bag changes (_kept_order), and the stage that
## ends the fill asks every shown mark, amount and the chosen recipe afresh.
const FILL_RESTARTS: int=1
## {frame: begun in, at: next step, key, seen, ids, next, restarts, moved, kept, reads, jobs, rows}
var _opening: Dictionary={}
## The window _stage_empty made, until the stage that fills it.
var _empty_scene: Node2D

func filling() -> bool:
	return not _opening.is_empty()

## The whole window now, for a caller that cannot wait for the fill.
func complete() -> Dictionary:
	if not filling():return last_result
	return _show_kept() if _opening.kept else _stage()

func _begin_fill(kept: bool=false) -> Dictionary:
	# 메인 and 검색 are drawn with other parts, 즐겨찾기 is short.
	if _tab in ["main","favorites","search"]:return _show_kept() if kept else _stage()
	var reused: bool=filling() and not _opening.kept
	if filling() and _opening.moved:_order_key=[]
	var rows: Node=_stop_fill()
	if rows!=null:rows.queue_free()
	_in_place=""
	var timing: String=UI_TRACE.window(self,is_open())
	if reused:reused=_write_quantity_fields(_field_rules([_tab_spec(),_order_spec()]))
	if not kept and not reused:
		var shown: Dictionary=_stage_empty()
		if not shown.get("ok",false):return shown
	UI_TRACE.finish(timing)
	if not _cover(true):
		_cover(false)
		return _stage()
	_empty_scene=null
	_opening={"frame":Engine.get_process_frames(),"at":"book","key":[],"seen":[],"ids":[],"next":0,"restarts":-1,"moved":false,"kept":kept,"reads":{},"jobs":[],"rows":null}
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_fill_frame)
	_publish_stage(0,0,{},0,0)
	last_result["filling"]=true
	return last_result

## The place of the recipe (and a kept recipe list) is empty while covered.
func _cover(covered: bool) -> bool:
	if is_instance_valid(_item_content):_item_content.visible=not covered
	return _write_quantity_fields({P_PROD.trim_suffix("/"):{"visible":not covered}})

## The window of this tab without its rows, its recipe's texts unwritten.
func _stage_empty() -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var world: Node=_world.get_ref() if _world!=null else null
	if parent==null or world==null:return _fail("source_production_window_host_unavailable")
	var started: int=FRAME_HITCH.now()
	var quantity: Dictionary=_quantity_spec(0,1,false)
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,_spec(world,[],{},quantity,true),out,{})
	if not built.get("ok",false):
		last_result=built
		return built
	_clear_rows()
	(_scrolls.items as ListScroll).on_move=Callable(self,"_sync_item_rows")
	_windows.erase("sort")
	_item_ids=[]
	_shown_recipe={}
	_shown_quantity=quantity
	_shown_duplicates=_tree.duplicate_paths.duplicate()
	_mount(parent,built.scene,out)
	FRAME_HITCH.detail("craft.window_root",started)
	return {"ok":true}

## Ends the fill and uncovers the window; the rows made so far are the caller's.
func _stop_fill() -> Node:
	if not filling():return null
	var rows: Variant=_opening.rows
	var kept: bool=_opening.kept
	# Answers of more than one state of the bag are this fill's only.
	if _opening.moved:_ready_key=[]
	_opening={}
	(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_fill_frame)
	if is_open():
		_cover(false)
		if not kept:_empty_scene=_scene
	return rows if is_instance_valid(rows) else null

func _fill_frame() -> void:
	# The frame of the tap has done its part.
	if int(_opening.frame)==Engine.get_process_frames():return
	var world: Variant=_world.get_ref() if _world!=null else null
	if not is_instance_valid(world) or not is_open():
		_stop_fill()
		return
	var key: Array=_character_inputs(world)
	if key!=_opening.key:
		var seen: Array=_fill_inputs(world,key)
		if seen!=_opening.seen and int(_opening.restarts)<FILL_RESTARTS:
			_opening.restarts+=1
			_opening.moved=false
			_opening.next=0
			if _opening.at!="book":_opening.at="list"
			if is_instance_valid(_opening.rows):_opening.rows.free()
		else:
			_opening.moved=true
			_ready_key=key
			if _opening.at in ["rows","done"] and _ready_first:_order_key=_order_inputs(world)
		_opening.key=key
		_opening.seen=seen
	# The finished window has a frame of its own.
	if _opening.at=="done":
		var result: Dictionary=complete()
		var hud: Variant=_hud.get_ref() if _hud!=null else null
		if is_instance_valid(hud) and hud.get("original_main_ui_status") is Dictionary:hud.original_main_ui_status["production_window"]=result
		if not result.get("ok",false):
			close(false)
			closed.emit()
		return
	var started: int=FRAME_HITCH.now()
	var nested: int=FRAME_HITCH.nested()
	var until: int=Time.get_ticks_usec()+FILL_USEC
	_build_begin(world)
	_ready_answers_for(key)
	while _opening.at!="done":
		_fill_step(world)
		if Time.get_ticks_usec()>=until:break
	_build_end(world)
	FRAME_HITCH.detail("craft.fill",started)
	FRAME_HITCH.add_self("ui_crafting",started,nested)

## _character_inputs without what fighting moves: the adena, and how many of the
## worn arrows are left.
static func _fill_inputs(world: Node, key: Array) -> Array:
	var seen: Array=key.duplicate()
	seen[1]=0
	var arrows: String=world._current_ammo_name() if world.has_method("_current_ammo_name") else ""
	if int((world.inventory as Dictionary).get(arrows,0))>0:
		var bag: Dictionary=(world.inventory as Dictionary).duplicate()
		bag[arrows]=1
		seen[0]=bag.hash()
	return seen

## One piece of work for the coming stage.
func _fill_step(world: Node) -> void:
	match str(_opening.at):
		"book":
			# The product's 컬렉션 numbers read the item book (once a run).
			_opening.at="list"
			var book: Object=world.get("item_book523")
			if book!=null and book.has_method("production_collections"):book.ready()
		"list":
			_opening.ids=_recipes(world,false)
			_opening.at="ask" if _ready_first else "order"
		"ask":
			if int(_opening.next)<(_opening.ids as Array).size():
				_ready_answer(_opening.ids[_opening.next],world)
				_opening.next+=1
			else:_opening.at="order"
		"order":
			_opening.jobs=_fill_jobs(world,_cached_order(world))
			_opening.at="rows"
		"rows":
			var job: Variant=(_opening.jobs as Array).pop_front()
			var built: Dictionary=_row_scene((job as Callable).call(),_opening.reads) if job!=null else {}
			if not built.get("ok",false):
				_opening.at="done"
				return
			if not is_instance_valid(_opening.rows):
				_opening.rows=Node2D.new()
				_opening.rows.hide()
				_scene.add_child(_opening.rows)
			_opening.rows.add_child(built.scene)

## The rows the coming stage will ask for, each as the call that describes it.
func _fill_jobs(world: Node, ids: Array[String]) -> Array:
	var jobs: Array=[]
	if ids.is_empty():return jobs
	var chosen: String=_selected if ids.has(_selected) else ids[0]
	var height: float=_item_height(_opening.reads)
	if _opening.kept:
		# Its rows are mounted for the scroll at close.
		_sync_item_rows(_opening.reads)
	else:
		_item_size=_list_size(_last_out,TAB_LIST,"Nd_ItemList/ListView",_opening.reads)
		for row: Dictionary in _sort_rows(world):jobs.append(func() -> Dictionary:return row)
		for row: Dictionary in _as_chosen(chosen,func() -> Array:return _material_set_rows(world,_material_rows(world,_picked_quote(world,chosen,1)))):jobs.append(func() -> Dictionary:return row)
	if height<=0.0:return jobs
	# The first rows, or the ones from the chosen recipe on when it lies below.
	var first: int=ids.find(chosen)
	if float(first+1)*height<=_item_size.y:first=0
	first=clampi(first,0,maxi(0,ids.size()-floori(_item_size.y/height)))
	for index: int in range(maxi(0,first-ITEM_WINDOW_OVERSCAN),mini(ids.size(),first+ceili(_item_size.y/height)+ITEM_WINDOW_OVERSCAN)):
		var id: String=ids[index]
		var held: Variant=_item_rows.get(index)
		if is_instance_valid(held) and str(held.get_meta("recipe_id",""))==id and bool(held.get_meta("row_ok",false))==_craftable(world,id):continue
		jobs.append(func() -> Dictionary:return _as_chosen(chosen,_item_row.bind(world,id)))
	return jobs

func _as_chosen(id: String, call: Callable) -> Variant:
	var selected_before: String=_selected
	_selected=id
	var result: Variant=call.call()
	_selected=selected_before
	return result

## The bag's receipted stacks as the last stage scanned them (quest_material_inputs
## .automatic_stock) and what they were read from. Every press scanned the whole
## bag again for its first quote (~16 ms on PC for 650 items). Previews only: a
## craft still takes its own fresh quote. production_preview_quote() has just
## synchronized the bag, so its content signature is current.
var _stock_key: Array=[]
var _stock: Dictionary={}

static func _stock_inputs(world: Node) -> Array:
	if world==null or not world.has_method("production_preview_quote") or not "ownership_revision" in world or int(world._instance_sync_key)==0:return []
	var preferences: Dictionary=world.ui_preferences
	@warning_ignore("integer_division")
	return [world.get_instance_id(),world.ownership_revision,world._instance_sync_key,(preferences.get("item_locks",{}) as Dictionary).hash(),
		preferences.get("patch523_source_clock_offset_minutes",540),int(Time.get_unix_time_from_system())/60]

## Everything a row's 제작 가능 mark reads: the bag as scanned, and the character.
static func _mark_inputs(world: Node, stock: Array) -> Array:
	if stock.is_empty() or not world.has_method("_carrying_capacity"):return []
	return stock+[int(world.gold),int(world.level),world.job_class,world.hp>0,world._carrying_capacity(),(world.crafting.recipes as Dictionary).size(),
		(world.patch523_material_choices as Dictionary).hash(),(world.patch523_owned_material_choices as Dictionary).hash(),(world.patch523_crafting_usage as Dictionary).hash()]

var _ok_key: Array=[]

## Full craftable quotes asked so far (the budget test reads it).
var craftable_checks: int=0

func _craftable(world: Node, id: String) -> bool:
	if _building and _ok_memo.has(id):return bool(_ok_memo[id])
	craftable_checks+=1
	var ready: bool = world.production_recipe_craftable(id, _preview_quote) if world.has_method("production_recipe_craftable") else bool(_quote(world,id,1).get("ok",false))
	if _building:_ok_memo[id]=ready
	return ready

func _quote(world: Node, id: String, count: int) -> Dictionary:
	return _preview_quote.call(id,count) if _preview_quote.is_valid() else world._craft_quote(id,count)

var _book_revision: int=-1

func _stage_built(quantity_only: bool) -> Dictionary:
	var parent: Object=_parent.get_ref() if _parent!=null else null
	var world: Node=_world.get_ref() if _world!=null else null
	if parent==null or world==null:return _fail("source_production_window_host_unavailable")
	# A retained list may predate an item-book registration. Invalidate the
	# visible row badges and the selected jump text together.
	var book: Object=world.get("item_book523")
	var revision:=int(book.state.revision) if book!=null and book.has_method("production_collections") and book.preserved_raw==null else -1
	if revision!=_book_revision:
		_book_revision=revision
		quantity_only=false
		_reuse_by_state=false
		_reuse_except.clear()
	var in_place: String=_in_place
	_in_place=""
	var empty: bool=is_open() and _empty_scene==_scene and _tab!="search"
	_empty_scene=null
	if _tab=="main" and _main_supported:return _stage_main(parent,world)
	var started: int=FRAME_HITCH.now()
	var ids: Array[String]=_kept_order(world)
	if ids.is_empty():ids=_cached_order(world)
	elif _ready_first:
		# The kept order is the one on screen: reopening with this bag shows it.
		_order_key=_order_inputs(world)
		_order_ids.assign(ids)
	started=FRAME_HITCH.detail_next("craft.recipe_order",started)
	if not ids.has(_selected):_selected=ids[0] if not ids.is_empty() else ""
	_fresh_detail_choices(world,_selected)
	empty=empty and not _selected.is_empty()
	_count=clampi(_count,1,_max_count(world))
	var quote: Dictionary=_picked_quote(world,_selected,_count) if not _selected.is_empty() else {}
	var recipe: Dictionary=Craft.recipe_of(world,_selected) if not _selected.is_empty() else {}
	var materials: Array[Dictionary]=_material_rows(world,quote,recipe)
	shown_gold=int(world.gold) if materials.any(func(row: Dictionary) -> bool:return str(row.item).get_slice(" · 원본#",0)=="아데나") else -1
	var product: Dictionary=recipe.get("result",{})
	var quantity: Dictionary=_quantity_spec(int(product.get("quantity",0))*_count,_max_count(world),bool(quote.get("ok",false)))
	started=FRAME_HITCH.detail_next("craft.recipe_detail",started)
	if empty:in_place="lists"
	elif quantity_only:
		if _can_refresh_quantity(world,ids,recipe):
			var updated: Dictionary=_refresh_quantity(world,quantity,materials)
			if updated.get("ok",false) and not _stale_rows.is_empty():updated=_rebuild_stale_rows(updated)
			if updated.get("ok",false):
				FRAME_HITCH.detail("craft.quantity_nodes",started)
				return _publish_stage(ids.size(),materials.size(),quote,int(updated.pictures),_item_rows.size())
		_reuse_by_state=true
		# The order or the recipe changed: the same lists are written again.
		in_place="lists"
	if not in_place.is_empty() and (empty or _can_refresh_list(ids,in_place)):
		var updated: Dictionary=_refresh_list(world,ids,recipe,quantity,materials,in_place!="select")
		if updated.get("ok",false):
			FRAME_HITCH.detail("craft.quantity_nodes",started)
			return _publish_stage(ids.size(),materials.size(),quote,int(updated.get("pictures",0)),int(updated.get("reused",0)))
	var spec: Dictionary=_spec(world,ids,recipe,quantity)
	FRAME_HITCH.detail("craft.window_spec",started)
	var out: Dictionary={}
	# Root projects and rows can share read-only source geometry this stage.
	var reads: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,spec,out,reads)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	var duplicates: Dictionary=_tree.duplicate_paths.duplicate()
	var pictures: int=0
	if not _selected.is_empty():
		if _picture(next,out,"Slot_Gauge/Slot_Gauge/Production_List_Slot/Sp_IconSample",_record(world,str(product.get("item","")),str(product.get("source_id",""))),str(product.get("item",""))):pictures+=1
	var list_started: int=FRAME_HITCH.detail_next("craft.window_root",started)
	var lists: Array=[
		_fill_windowed(next,out,P_LIST+"Nd_List/ListView_Sort","sort",_sort_rows(world),reads),
		_fill_items(next,out,ids,reads),
	]
	if not _selected.is_empty():
		lists.append(_fill(next,out,P_PROD+"Material/ListView_Material","materials",_material_set_rows(world,materials),reads))
	var reused: int=int(lists[1].get("reused",0))
	for filled: Dictionary in lists:
		if not filled.get("ok",false):
			next.free()
			last_result=filled
			return filled
		pictures+=int(filled.get("pictures",0))
	FRAME_HITCH.detail("craft.window_lists",list_started)
	FRAME_HITCH.detail("craft.window_nodes",started)
	_mount(parent,next,out)
	if _selected.is_empty():
		_fill_rows.erase("materials")
		var scroll: ListScroll=_scrolls.materials
		scroll.content=null
		scroll.y=0.0
		scroll.drag=false
		scroll.moved=0.0
	_shown_recipe=recipe.duplicate(true)
	_shown_quantity=quantity
	_shown_duplicates=duplicates
	return _publish_stage(ids.size(),materials.size(),quote,pictures,reused)

func _mount(parent: Object, next: Node2D, out: Dictionary) -> void:
	var previous: Node2D=_scene
	next.position=LAYOUT_POSITION
	parent.add_child(next)
	# Keeps its place: a window opened over this one stays over it (HUD touches
	# follow the tree order, not z).
	if is_instance_valid(previous) and not previous.is_queued_for_deletion() and previous.get_parent()==parent:parent.move_child(next,previous.get_index())
	next.z_index=150
	_scene=next
	_last_out=out
	if is_instance_valid(previous) and not previous.is_queued_for_deletion():
		previous.hide()
		previous.queue_free()

func _publish_stage(recipes: int, materials: int, quote: Dictionary, pictures: int, reused: int) -> Dictionary:
	last_result={"ok":true,"handled":true,"member":ROOT,"tab":_tab,"category":_category,"sub2":_sub2,"recipes":recipes,"selected":_selected,"count":_count,
		"choices":quote.get("material_choices",{}),"materials":materials,"quote_ok":quote.get("ok",false),"quote_reason":str(quote.get("reason","")),"pictures":pictures,"reused_rows":reused}
	return last_result

## Preserve the normal rebuild when the order, visible readiness or selected
## definition changed. A count edit alone does not need another scene.
func _can_refresh_quantity(world: Node, ids: Array[String], recipe: Dictionary) -> bool:
	if not is_open() or _selected.is_empty() or last_result.get("selected")!=_selected or _shown_quantity.is_empty():return false
	if last_result.get("tab")!=_tab or last_result.get("category")!=_category or last_result.get("sub2")!=_sub2:return false
	if ids!=_item_ids or recipe!=_shown_recipe or not is_instance_valid(_item_content):return false
	var row_height: float=_item_height()
	var top: float=-row_height*float(ids.find(_selected))
	var scroll: ListScroll=_scrolls.items
	if not _keeps_place and (scroll.y<top or scroll.y>top+_item_size.y-row_height):return false
	var favorites: Dictionary=_favorites(world)
	_stale_rows.clear()
	for index: int in _item_rows:
		var row: Node2D=_item_rows[index]
		if index>=ids.size() or not is_instance_valid(row) or str(row.get_meta("recipe_id",""))!=ids[index]:return false
		# A row whose 제작 가능 mark or favorite changed (the crafted recipe
		# used up its materials) is rebuilt alone in the kept scene; the whole
		# window was rebuilt for it (~100 ms a craft on PC).
		if bool(row.get_meta("row_ok",false))!=_craftable(world,ids[index]) or bool(row.get_meta("row_favorite",false))!=(favorites.get(ids[index])==true):_stale_rows.append(index)
	return true

## What the next stage may change in the open window: "select" (another recipe
## of the same list) or "lists" (another category or order) or "tab"; "" rebuilds it.
var _in_place: String=""

func _can_refresh_list(ids: Array[String], change: String) -> bool:
	if not is_open() or _selected.is_empty() or str(last_result.get("selected","")).is_empty() or last_result.get("tab")!=_tab and change!="tab":return false
	# 메인 and 검색 are drawn with other parts.
	if change=="tab" and (_tab in ["main","search"] or last_result.get("tab") in ["main","search"]):return false
	if not is_instance_valid(_item_content) or _shown_quantity.is_empty():return false
	return change!="select" or ids==_item_ids

## Shows the selected recipe (and, for `lists`, the category and recipe lists)
## in the kept window: only the changed rows, texts and pictures are made.
func _refresh_list(world: Node, ids: Array[String], recipe: Dictionary, quantity: Dictionary, materials: Array[Dictionary], lists: bool) -> Dictionary:
	var reads: Dictionary={}
	var fields: Dictionary=_field_rules([_tab_spec(),_order_spec(),_recipe_spec(world,recipe),quantity])
	if not _write_quantity_fields(fields):return {"ok":false}
	var product: Dictionary=recipe.get("result",{})
	var icon: String="Slot_Gauge/Slot_Gauge/Production_List_Slot/Sp_IconSample"
	var pictures: int=int(_picture(_scene,_last_out,icon,_record(world,str(product.get("item","")),str(product.get("source_id",""))),str(product.get("item",""))))
	var filled: Dictionary=_fill(_scene,_last_out,P_PROD+"Material/ListView_Material","materials",_material_set_rows(world,materials),reads)
	if not filled.get("ok",false):return filled
	pictures+=int(filled.get("pictures",0))
	_shown_recipe=recipe.duplicate(true)
	_shown_quantity=quantity
	_reuse_except=[]
	if not lists:
		_stale_rows.clear()
		for index: int in _item_rows:
			if bool((_item_rows[index] as Node).get_meta("row_chosen",false))!=(_item_ids[index]==_selected):_stale_rows.append(index)
		return _rebuild_stale_rows({"ok":true,"pictures":pictures},reads)
	_reuse_by_state=true
	var listed: Dictionary=_fill_items(_scene,_last_out,ids,reads)
	if not listed.get("ok",false):return listed
	var categories: Dictionary=_fill_windowed(_scene,_last_out,P_LIST+"Nd_List/ListView_Sort","sort",_sort_rows(world),reads)
	if not categories.get("ok",false):return categories
	return {"ok":true,"pictures":pictures+int(listed.pictures),"reused":int(listed.get("reused",0))}

## What a mounted tree can be told of these specs.
static func _field_rules(parts: Array) -> Dictionary:
	var fields: Dictionary={}
	for part: Dictionary in parts:
		for path: String in part:
			if part[path].has("exclude"):continue
			if part[path].has("text") or part[path].has("visible") or part[path].has("displaystate"):fields[path]=part[path]
	return fields

## Mounted rows _can_refresh_quantity found out of date.
var _stale_rows: Array[int]=[]

func _rebuild_stale_rows(updated: Dictionary, reads: Dictionary={}) -> Dictionary:
	for index: int in _stale_rows:
		var old: Variant=_item_rows.get(index)
		_item_rows.erase(index)
		if is_instance_valid(old):_spares.append(old)
	_stale_rows.clear()
	var synced: Dictionary=_sync_item_rows(reads)
	_free_spares()
	if not synced.get("ok",false):return synced
	updated["pictures"]=int(updated.get("pictures",0))+int(synced.get("pictures",0))
	return updated

func _refresh_quantity(world: Node, quantity: Dictionary, materials: Array[Dictionary]) -> Dictionary:
	var quantity_changed: bool=quantity!=_shown_quantity
	if quantity_changed and not _write_quantity_fields(quantity):
		_write_quantity_fields(_shown_quantity)
		return {"ok":false}
	var rows: Array=_material_set_rows(world,materials)
	var filled: Dictionary={"ok":true,"pictures":0}
	if not _update_material_amounts(rows):
		filled=_fill(_scene,_last_out,P_PROD+"Material/ListView_Material","materials",rows)
	if not filled.get("ok",false):
		if quantity_changed:_write_quantity_fields(_shown_quantity)
		return filled
	_shown_quantity=quantity
	return filled

## Where a field of the open tree is drawn; each is looked up once per tree.
var _field_targets: Dictionary={}
var _field_scene: int=0

func _field_target(path: String) -> Dictionary:
	if _field_scene!=_scene.get_instance_id():
		_field_scene=_scene.get_instance_id()
		_field_targets={}
	var kept: Variant=_field_targets.get(path)
	if kept is Dictionary and is_instance_valid(kept.player):return kept
	var found: Dictionary=NamedTree.locate_exact(_scene,_last_out,path,_shown_duplicates)
	if found.get("ok",false):_field_targets[path]=found
	return found

func _write_quantity_fields(spec: Dictionary) -> bool:
	var targets: Dictionary={}
	for path: String in spec:
		var target: Dictionary=_field_target(path)
		if not target.get("ok",false):return false
		targets[path]=target
	var setters: Dictionary={"text":"set_bound_text","visible":"set_bound_visible","displaystate":"set_bound_displaystate"}
	for path: String in spec:
		var target: Dictionary=targets[path]
		for field: String in setters:
			if not spec[path].has(field):continue
			var result: Dictionary=target.player.call(setters[field],target.offset,spec[path][field])
			if not result.get("ok",false):return false
	return true

## `empty`: the list and the recipe follow (_begin_fill).
func _spec(world: Node, ids: Array[String], recipe: Dictionary, quantity: Dictionary, empty: bool=false) -> Dictionary:
	var spec: Dictionary={}
	# Frame.
	spec[P_ALL+"FullFrameType_A/Fx_Img_BG_Particle"]={"exclude":true}
	spec[P_ALL+"Nd_TopMenu/Btn_Close"]={"activate":Callable(self,"_close_requested")}
	spec.merge(_tab_spec())
	spec[P_ALL+"Production_Tab_Main"]={"exclude":true}
	if _tab=="main" and _main_supported:
		for name: String in ["Production_Tab_List","Nd_SearchBar","Production_Popup_Keypad_Layout","Nd_Notice"]:spec[P_ALL+name]={"exclude":true}
		return spec
	if _tab=="search" and _search_supported:spec.merge(_search_spec())
	else:spec[P_ALL+"Nd_SearchBar"]={"exclude":true}
	spec[P_ALL+"Production_Popup_Keypad_Layout"]={"exclude":true}
	spec[P_ALL+"Nd_Notice"]={"visible":true,"exclude":empty or not ids.is_empty()}
	# Tab_List: lists.
	for name: String in ["Nd_Block","Btn_Back","Nd_List/Nd_Button_List","Nd_ItemList/Common_ButtonSet_Class"]:spec[P_LIST+name]={"exclude":true}
	spec[P_LIST+"Nd_ItemList/Btn_Sort"]={"activate":Callable(self,"_toggle_ready_first")}
	spec.merge(_order_spec())
	# The caption names the order the button holds (its authored text is the
	# class filter's 전체; the button is the 제작 가능 우선 toggle here).
	spec[P_LIST+"Nd_ItemList/Btn_Sort/Normal/Text_Class"]={"role":"source_text","text":"전체"}
	spec[P_LIST+"Nd_ItemList/Btn_Sort/Enable/Text_Class"]={"role":"source_text","text":"제작 가능"}
	# "클래스에 맞는 …" belongs to the class filter, which this list does not
	# have; an empty list shows Nd_Notice alone (the two lay over each other).
	spec[P_LIST+"Nd_ItemList/Label_Notice"]={"exclude":true}
	spec[P_LIST+"Nd_List/ListView_Sort"]={"input":Callable(_scrolls.sort,"input")}
	spec[P_LIST+"Nd_ItemList/ListView"]={"input":Callable(_scrolls.items,"input")}
	var list_notice: bool=_selected.is_empty() and not ids.is_empty()
	spec[P_LIST+"Label_Notice"]={"visible":list_notice,"exclude":not list_notice}
	# Nd_Production: the selected recipe.
	if _selected.is_empty() and not empty:
		spec[P_LIST+"Nd_Production"]={"exclude":true}
		return spec
	spec[P_LIST+"Nd_Production"]={"visible":true}
	spec.merge(_recipe_spec(world,recipe))
	spec.merge(quantity)
	return spec

## Both states of every tab button are mounted, so another tab of the same
## window only shows the other one.
func _tab_spec() -> Dictionary:
	var nodes: Dictionary={"equip":"Btn_Equip","other":"Btn_Other"}
	nodes.merge(SOURCE_TABS)
	nodes.merge(LOOKUP_TABS)
	var spec: Dictionary={}
	for key: String in nodes:
		var path: String=P_ALL+"Nd_TabMenu/"+str(nodes[key])
		if key=="search" and not _search_supported:
			for state: String in ["_On","_Off"]:spec[path+state]={"visible":true,"exclude":true}
			continue
		spec[path+"_On"]={"visible":_tab==key}
		spec[path+"_Off"]={"visible":_tab!=key,"activate":Callable(self,"_set_tab").bind(key)}
	return spec

## The order button. It and the selected recipe's nodes are written in place
## when the order or the selection changes, so both faces stay mounted.
func _order_spec() -> Dictionary:
	return {P_LIST+"Nd_ItemList/Btn_Sort/Normal":{"visible":not _ready_first},P_LIST+"Nd_ItemList/Btn_Sort/Enable":{"visible":_ready_first}}

func _recipe_spec(world: Node, recipe: Dictionary) -> Dictionary:
	var spec: Dictionary={}
	for name: String in ["Panel_Limited","Label_Limited_Level","Label_Limited_Class","Nd_Storage_Charge","Btn_DetailInfo"]:spec[P_PROD+name]={"exclude":true}
	# The client's 제작 중 presentation, built hidden; _start_progress shows
	# and plays it after a committed craft.
	for name: String in PROGRESS_NODES:spec[P_PROD+name]={"visible":false}
	# A fully registered product still has a collection page to inspect.
	var counts:=_collection_counts(world,recipe)
	var collections:=counts.x
	spec[P_PROD+"Btn_Collection"]={"visible":true,"activate":Callable(self,"_collection_pressed"),"displaystate":collections>0}
	spec[P_PROD+"Btn_Collection/Normal"]={"visible":collections>0}
	spec[P_PROD+"Btn_Collection/Disabled"]={"visible":collections<=0}
	for state: String in ["Normal","Disabled"]:spec[P_PROD+"Btn_Collection/%s/Label_Amount" % state]={"role":"source_text","text":"(%d)" % counts.y}
	# Fx_Slot_Gauge holds the product slot (its glow is an effect layer).
	spec[P_PROD+"Fx_Slot_Gauge"]={"visible":true}
	spec[P_PROD+"Fx_Slot_Gauge/Slot_Gauge"]={"visible":true}
	var result: Dictionary=recipe.get("result",{})
	spec["Slot_Gauge/Slot_Gauge/Production_List_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec["Slot_Gauge/Slot_Gauge/Production_List_Slot/Sp_Select"]={"visible":false}
	spec[P_PROD+"Fx_Slot_Gauge/Btn_Tooltip"]={"activate":Callable(self,"_product_info")}
	spec["Slot_Gauge/Slot_Gauge/Production_List_Slot/Btn"]={"activate":Callable(self,"_product_info")}
	var level: int=int(result.get("level",0))
	spec[P_PROD+"ProgressBar/Label_Item_Name"]={"role":"source_text","text":("+%d " % level if level>0 else "")+str(result.get("item","")).get_slice(" · 원본#",0)}
	var outcomes: bool=recipe.has("outcomes")
	# UITextData 60588 "제작 실패 확률이 존재하는 아이템입니다.": only then.
	var can_fail: bool=recipe.has("missing_failure_policy") or recipe.get("outcomes",[]).any(func(row: Dictionary) -> bool:return bool(row.get("empty_result",false)) or str(row.get("label",""))=="실패")
	spec[P_PROD+"Material/Label_Notice"]={"visible":can_fail}
	spec[P_PROD+"Material/ListView_Material"]={"input":Callable(_scrolls.materials,"input")}
	spec[P_PROD+"Btn_Probability"]={"visible":outcomes,"activate":Callable(self,"_probability")}
	spec[P_PROD+"Btn_Production/Normal/Sp_Block"]={"visible":false}
	return spec

func _search_spec() -> Dictionary:
	var bar: String=P_ALL+"Nd_SearchBar/"
	var picker: String=bar+"Nd_Popup_Select/"
	return {P_ALL+"Nd_SearchBar":{"visible":true},
		bar+"Btn_Search":{"activate":Callable(self,"open_search")},
		bar+"Btn_Search/Text":{"role":"source_text","text":_query if not _query.is_empty() else "아이템 이름"},
		bar+"Btn_Reset_All":{"activate":Callable(self,"_clear_search")},
		bar+"Btn_Reset_All/Normal":{"visible":not _query.is_empty()},
		bar+"Btn_Reset_All/Disabled":{"visible":_query.is_empty()},
		bar+"Btn_Select/Btn_Material":{"visible":_search_kind=="material","activate":Callable(self,"_toggle_search_kind")},
		bar+"Btn_Select/Btn_Result":{"visible":_search_kind=="result","activate":Callable(self,"_toggle_search_kind")},
		bar+"Nd_Popup_Select":{"visible":true,"exclude":not _search_picker},
		picker+"Btn_All_On":{"visible":_search_kind=="material","activate":Callable(self,"_set_search_kind").bind("material")},
		picker+"Btn_All_Off":{"visible":_search_kind!="material","activate":Callable(self,"_set_search_kind").bind("material")},
		picker+"Btn_Premium_On":{"visible":_search_kind=="result","activate":Callable(self,"_set_search_kind").bind("result")},
		picker+"Btn_Premium_Off":{"visible":_search_kind!="result","activate":Callable(self,"_set_search_kind").bind("result")}}

func _quantity_spec(produced: int, most: int, can: bool) -> Dictionary:
	var spec: Dictionary={}
	spec["Slot_Gauge/Slot_Gauge/Production_List_Slot/Text_Amount"]={"role":"source_text","text":_number(produced),"visible":produced>1}
	spec[P_PROD+"ProgressBar/Label_Amount"]={"role":"source_text","text":str(_count)}
	spec[P_PROD+"ProgressBar/Btn_Arrow_Top"]={"activate":Callable(self,"_add_count").bind(1),"displaystate":_count<most}
	spec[P_PROD+"ProgressBar/Btn_Arrow_Bottom"]={"activate":Callable(self,"_add_count").bind(-1),"displaystate":_count>1}
	# 수량 초기화 (Btn_Count_01), +10, +50.
	spec[P_PROD+"Nd_Count/Btn_Count_01"]={"activate":Callable(self,"_reset_count"),"displaystate":_count>1}
	spec[P_PROD+"Nd_Count/Btn_Count_01/Normal"]={"visible":_count>1}
	spec[P_PROD+"Nd_Count/Btn_Count_01/Disabled"]={"visible":_count<=1}
	for amount: int in [10,50]:
		var key: String=P_PROD+"Nd_Count/Btn_Count_%02d" % amount
		spec[key]={"activate":Callable(self,"_add_count").bind(amount),"displaystate":_count<most}
		spec[key+"/Normal"]={"visible":_count<most}
		spec[key+"/Disabled"]={"visible":_count>=most}
	spec[P_PROD+"Btn_Production"]={"activate":Callable(self,"_craft_requested"),"displaystate":can}
	spec[P_PROD+"Btn_Production/Normal"]={"visible":can}
	spec[P_PROD+"Btn_Production/Disabled"]={"visible":not can}
	return spec

## --- Rows -------------------------------------------------------------------

## --- 메인 ---------------------------------------------------------------------
## 추천 (what ItemCraftRecommend gives this character) and 즐겨 찾기, each with
## its authored empty text. 한정 제작 (Nd_Limited) stays out: its title is
## authored hidden and no table says what its two cards hold.
## TWILIGHT 근사: the scene does not say what Nd_Recommend's list holds; here the
## first recommendation is the item above it and the others are the list.
const P_FEATURED=P_MAIN+"Nd_Recommend/Nd_Item/"
const MAIN_SLOT_HIDDEN: Array[String]=["Common_Slot/Sp_Select","Common_Slot/Text_Amount"]
var _main_ids: Dictionary={}

func _collect_main(world: Node) -> void:
	var saved: Dictionary=_favorites(world)
	var starred: Array[String]=[]
	for id: String in world.crafting.recipes:
		if saved.get(id)==true:starred.append(id)
	_main_ids={"recommend":_source_ids,"bookmark":starred}
	_item_ids=[]
	for ids: Array in _main_ids.values():
		for id: String in ids:
			if not _item_ids.has(id):_item_ids.append(id)

func _main_item_spec(world: Node, prefix: String, id: String) -> Dictionary:
	var recipe: Dictionary=world.crafting.recipes.get(id,{})
	var spec: Dictionary={prefix+"Label_Item":{"role":"source_text","text":_title(recipe,recipe.get("result",{}),id)},
		prefix+"Label_Production":{"visible":_craftable(world,id)},
		prefix+"Common_Slot/Sp_IconSample":{"role":"source_asset_slot","visible":false},
		prefix+"Common_Slot/Btn":{"activate":Callable(self,"_select").bind(id)}}
	for name: String in MAIN_SLOT_HIDDEN:spec[prefix+name]={"visible":false}
	spec.merge(_main_star_spec(world,prefix,id))
	for star: String in ["Btn_Normal","Btn_Enable"]:spec[prefix+"Btn_CheckBox/"+star]["activate"]=Callable(self,"_toggle_favorite").bind(id)
	return spec

func _main_star_spec(world: Node, prefix: String, id: String) -> Dictionary:
	var starred: bool=_favorites(world).get(id)==true
	return {prefix+"Btn_CheckBox/Btn_Normal":{"visible":not starred},prefix+"Btn_CheckBox/Btn_Enable":{"visible":starred}}

func _main_spec(world: Node) -> Dictionary:
	var spec: Dictionary=_spec(world,[],{},{})
	spec[P_ALL+"Production_Tab_Main"]={"visible":true}
	spec[P_MAIN+"Nd_Limited"]={"exclude":true}
	var featured: Array=(_main_ids.recommend as Array).slice(0,1)
	spec[P_MAIN+"Nd_Recommend/Label_Notice"]={"visible":featured.is_empty()}
	if featured.is_empty():spec[P_FEATURED.trim_suffix("/")]={"exclude":true}
	else:
		spec.merge(_main_item_spec(world,P_FEATURED,featured[0]))
		spec[P_FEATURED+"Btn_Pressed"]={"activate":Callable(self,"_select").bind(featured[0])}
		spec[P_FEATURED+"ListView"]={"input":Callable(_scrolls.recommend,"input")}
	spec[P_MAIN+"Nd_Bookmark/Label_Notice"]={"visible":(_main_ids.bookmark as Array).is_empty()}
	spec[P_MAIN+"Nd_Bookmark/Nd_Item/ListView"]={"input":Callable(_scrolls.bookmark,"input")}
	return spec

func _stage_main(parent: Object, world: Node) -> Dictionary:
	_selected=""
	_collect_main(world)
	var out: Dictionary={}
	var reads: Dictionary={}
	var built: Dictionary=_tree.scene_of(ROOT,_main_spec(world),out,reads)
	if not built.get("ok",false):
		last_result=built
		return built
	var next: Node2D=built.scene
	_shown_duplicates=_tree.duplicate_paths.duplicate()
	var pictures: int=0
	var pictured: Dictionary={}
	if not (_main_ids.recommend as Array).is_empty():pictured[P_FEATURED]=_main_ids.recommend[0]
	for prefix: String in pictured:
		var product: Dictionary=world.crafting.recipes.get(pictured[prefix],{}).get("result",{})
		if _picture(next,out,prefix+"Common_Slot/Sp_IconSample",_record(world,str(product.get("item","")),str(product.get("source_id",""))),str(product.get("item",""))):pictures+=1
	_windows.erase("recommend")
	_windows.erase("bookmark")
	var filled: Dictionary=_fill_main(world,next,out)
	if not filled.get("ok",false):
		next.free()
		last_result=filled
		return filled
	_mount(parent,next,out)
	_fill_rows.clear()
	_item_rows={}
	_item_content=null
	_shown_quantity={}
	for name: String in ["sort","items","materials"]:
		var scroll: ListScroll=_scrolls[name]
		scroll.content=null
		scroll.drag=false
		scroll.moved=0.0
	return _publish_stage(_item_ids.size(),0,{},pictures,0)

## The two lists and every star of 메인 (a star press changes only these).
func _fill_main(world: Node, root: Node2D, out: Dictionary) -> Dictionary:
	if root==_scene:
		_collect_main(world)
		var stars: Dictionary={P_MAIN+"Nd_Bookmark/Label_Notice":{"visible":(_main_ids.bookmark as Array).is_empty()}}
		if not (_main_ids.recommend as Array).is_empty():stars.merge(_main_star_spec(world,P_FEATURED,_main_ids.recommend[0]))
		if not _write_quantity_fields(stars):return _stage()
	for column: Array in [["recommend",P_FEATURED+"ListView",(_main_ids.recommend as Array).slice(1)],["bookmark",P_MAIN+"Nd_Bookmark/Nd_Item/ListView",_main_ids.bookmark]]:
		if column[0]=="recommend" and (_main_ids.recommend as Array).is_empty():continue
		var old: Dictionary=_windows.get(column[0],{})
		for row: Variant in (old.mounted as Dictionary).values() if is_instance_valid(old.get("content")) else []:
			if is_instance_valid(row):
				(row as Node).get_parent().remove_child(row)
				(row as Node).queue_free()
		var rows: Array=[]
		for id: String in column[2]:
			var row: Dictionary=_item_row(world,id)
			row.spec["Panel"]={"input":Callable(_scrolls[column[0]],"input")}
			rows.append(row)
		var filled: Dictionary=_fill_windowed(root,out,column[1],column[0],rows)
		if not filled.get("ok",false):return filled
	return last_result if root==_scene else {"ok":true}

## [[key, title]] of the tab's categories: 전체, its ItemCraftSubCategory
## rows in SortOrder, then the TWILIGHT categories of recipes without a row.
func _categories(world: Node) -> Array:
	var registry: Dictionary=world.crafting.recipes
	var views: Dictionary=CraftTabs.view_categories(registry)
	var subs: Dictionary={}
	var names: Dictionary={}
	var pool: Array[String]=_tab_pool(world,views)
	if not _pool_categories.is_empty():return _pool_categories
	for id: String in pool:
		if views.has(id):subs[int(views[id][1])]=true
		else:names[str((registry[id] as Dictionary).get("category",""))]=true
	var ordered: Array=[]
	for sub: int in subs:
		var entry: Array=CraftTabs.category_entry(SUB_TABLE,sub)
		ordered.append([int(entry[0]),sub,str(entry[1]) if not str(entry[1]).is_empty() else "분류 %d" % sub])
	ordered.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	var out: Array=[["","전체"]]
	for entry: Array in ordered:out.append([SUB_PREFIX+str(entry[1]),entry[2]])
	var known: Array=[]
	for tab_name: String in TABS:known.append_array(TABS[tab_name])
	for name: String in known:
		if names.has(name):out.append([name,name])
	_pool_categories=out
	return out

## [[Sub2CategoryID, title]] of the selected original sub category's recipes
## in SortOrder ([] for one group or a TWILIGHT category).
func _sub2_groups(world: Node) -> Array:
	if not _category.begins_with(SUB_PREFIX):return []
	var registry: Dictionary=world.crafting.recipes
	var views: Dictionary=CraftTabs.view_categories(registry)
	var sub: int=int(_category.trim_prefix(SUB_PREFIX))
	var groups: Dictionary={}
	for id: String in _tab_pool(world,views):
		if views.has(id) and int(views[id][1])==sub and int(views[id][2])>0:groups[int(views[id][2])]=true
	if groups.size()<2:return []
	var ordered: Array=[]
	for group: int in groups:
		var entry: Array=CraftTabs.category_entry(SUB2_TABLE,group)
		ordered.append([int(entry[0]),group,str(entry[1]) if not str(entry[1]).is_empty() else "분류 %d" % group])
	ordered.sort_custom(func(a: Array, b: Array) -> bool: return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	var out: Array=[]
	for entry: Array in ordered:out.append([entry[1],entry[2]])
	return out

func _sort_rows(world: Node) -> Array:
	var rows: Array=[]
	for category: Array in _categories(world):
		var value: String=str(category[0])
		var title: String=str(category[1])
		var chosen: bool=value==_category
		var spec: Dictionary={"Panel":{"input":Callable(_scrolls.sort,"input")}}
		for state: String in ["Btn_Normal","Btn_Pressed"]:
			var shown: bool=(state=="Btn_Pressed")==chosen
			spec[state]={"visible":shown,"exclude":not shown,"activate":Callable(self,"_set_category").bind(value)}
			if shown:spec[state+"/Label"]={"role":"source_text","text":title}
		rows.append({"member":ROW_SORT,"spec":spec})
		if chosen:
			# The selected category's Sub2 groups, right below it.
			for group: Array in _sub2_groups(world):
				var picked: bool=int(group[0])==_sub2
				var sub: Dictionary={"Panel":{"input":Callable(_scrolls.sort,"input")}}
				for state: String in ["Btn_Normal","Btn_Pressed"]:
					var on: bool=(state=="Btn_Pressed")==picked
					sub[state]={"visible":on,"exclude":not on,"activate":Callable(self,"_set_sub2").bind(int(group[0]))}
					if on:sub[state+"/Label"]={"role":"source_text","text":"· "+str(group[1])}
				rows.append({"member":ROW_SORT,"spec":sub})
	return rows

func _item_row(world: Node, id: String) -> Dictionary:
	var recipe: Dictionary=world.crafting.recipes.get(id,{})
	var result: Dictionary=recipe.get("result",{})
	var chosen: bool=id==_selected
	var ok: bool=_craftable(world,id)
	var spec: Dictionary={"Panel":{"input":Callable(_scrolls.items,"input")}}
	# Selection, readiness and bookmark changes already remount this row.
	# Omit the hidden button and arrow subtrees for its current authored state.
	# "Panel/": a bare "Btn_Normal" also named the star's own Btn_Normal and
	# left the selected row without its star.
	var visible_button: String="Panel/Btn_Pressed" if chosen else "Panel/Btn_Normal"
	var hidden_button: String="Panel/Btn_Normal" if chosen else "Panel/Btn_Pressed"
	spec[visible_button]={"visible":true,"activate":Callable(self,"_select").bind(id)}
	spec[hidden_button]={"visible":false,"exclude":true}
	spec[visible_button+"/Sp_Arrow_Close"]={"visible":not chosen,"exclude":chosen}
	spec[visible_button+"/Sp_Arrow_Open"]={"visible":chosen,"exclude":not chosen}
	# Not craftable now: the original dim layer over the row (Img_Bg, 40%
	# black); the row still selects (its tap goes to the same select).
	spec["Btn_Disabled"]={"visible":not ok,"exclude":ok,"activate":Callable(self,"_select").bind(id)}
	spec["Btn_Disabled/Nd_SoldOut"]={"visible":false,"exclude":true}
	var pending:=_collection_counts(world,recipe).y
	spec["Nd_Collection"]={"visible":pending>0}
	for variant: String in ["Nd_On","Nd_Off"]:
		var path: String="Nd_Collection/"+variant
		var show: bool=ok==(variant=="Nd_On")
		spec[path]={"visible":show,"exclude":not show}
		if show:spec[path+"/Label"]={"role":"source_text","text":"(%d)"%pending}
	spec["Label_Production"]={"visible":ok,"exclude":not ok}
	spec["Label_Item"]={"role":"source_text","text":_title(recipe,result,id)}
	spec["Common_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
	spec["Common_Slot/Sp_Select"]={"visible":false}
	var quantity: int=int(result.get("quantity",1))
	spec["Common_Slot/Text_Amount"]={"role":"source_text","text":_number(quantity),"visible":quantity>1}
	spec["Common_Slot/Btn"]={"activate":Callable(self,"_select").bind(id)}
	var bookmark: String="Panel/Btn_CheckBox/"
	var starred: bool=_favorites(world).get(id)==true
	spec[bookmark+"Btn_Normal"]={"activate":Callable(self,"_toggle_favorite").bind(id),"visible":not starred}
	spec[bookmark+"Btn_Enable"]={"activate":Callable(self,"_toggle_favorite").bind(id),"visible":starred}
	return {"member":ROW_ITEM,"ok":ok,"favorite":starred,"spec":spec,"picture":["Common_Slot/Sp_IconSample",_record(world,str(result.get("item","")),str(result.get("source_id",""))),str(result.get("item",""))]}

func _fill_items(root: Node2D, out: Dictionary, ids: Array[String], reads: Dictionary) -> Dictionary:
	var list: Dictionary=NamedTree.locate(root,out,P_LIST+"Nd_ItemList/ListView")
	var node: Variant=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_production_window_list_content_missing")
	# Only the first fill can borrow a row from the previous tree. A
	# partial-row selection may scroll the new window past some candidates.
	# Those nodes stay with their old parent and die with it after this frame.
	var reusable: Dictionary={}
	var by_state: bool=_reuse_by_state
	_reuse_by_state=false
	if by_state and is_instance_valid(_item_content):
		var world: Node=_world.get_ref() if _world!=null else null
		var favorites: Dictionary=_favorites(world)
		for index: Variant in _item_rows:
			if world==null or not is_instance_valid(_item_rows[index]):continue
			var kept: Node2D=_item_rows[index]
			var id: String=str(kept.get_meta("recipe_id",""))
			if int(index)>=ids.size() or ids[int(index)]!=id:continue
			if bool(kept.get_meta("row_chosen",false))==(id==_selected) and bool(kept.get_meta("row_ok",false))==_craftable(world,id) and bool(kept.get_meta("row_favorite",false))==(favorites.get(id)==true):reusable[int(index)]=kept
	elif not _reuse_except.is_empty() and is_instance_valid(_item_content):
		for index: Variant in _item_rows:
			if not is_instance_valid(_item_rows[index]):continue
			var kept: Node2D=_item_rows[index]
			var id: String=str(kept.get_meta("recipe_id",""))
			if not _reuse_except.has(id) and int(index)<ids.size() and ids[int(index)]==id:reusable[int(index)]=kept
	_reuse_except=[]
	for index: Variant in _item_rows:
		if not reusable.has(int(index)):_offer_spare(_item_rows[index])
	_item_ids=ids
	_item_content=content
	_item_size=_list_size(out,TAB_LIST,"Nd_ItemList/ListView",reads)
	_item_rows={}
	var row_height: float=_item_height(reads)
	var height: float=row_height*float(ids.size())
	var scroll: ListScroll=_scrolls.items
	# Keep the selected recipe in view when it moved out of the window.
	var at: int=ids.find(_selected) if not _keeps_place else -1
	if at>=0:
		var top: float=-row_height*float(at)
		if scroll.y<top or scroll.y>top+_item_size.y-row_height:scroll.y=top
	scroll.bind(content,_item_size.y,height)
	var synced: Dictionary=_sync_item_rows(reads,reusable)
	# A kept row outside the part that is now in view.
	for index: int in reusable:
		if _item_rows.get(index)!=reusable[index]:_offer_spare(reusable[index])
	return synced

## Authored list sizes of this pack; reading one parses its whole member.
var _list_sizes: Dictionary={}

func _list_size(out: Dictionary, member: String, suffix: String, reads: Dictionary) -> Vector2:
	var key: String=member+"|"+suffix
	if not _list_sizes.has(key):
		var size: Vector2=NamedTree.list_size(out,_pack,member,suffix,reads)
		if size==Vector2.ZERO:return size
		_list_sizes[key]=size
	return _list_sizes[key]

func _item_height(reads: Dictionary={}) -> float:
	return float(_tree.row_panel(ROW_ITEM,reads).size[1])

func _sync_item_rows(reads: Dictionary={},reusable: Dictionary={}) -> Dictionary:
	if not is_instance_valid(_item_content):return {"ok":true,"pictures":0}
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_production_window_host_unavailable")
	var row_height: float=_item_height(reads)
	if row_height<=0.0:return _fail("source_production_item_geometry_missing")
	var top: float=-(_scrolls.items as ListScroll).y
	var first: int=maxi(0,floori(top/row_height)-ITEM_WINDOW_OVERSCAN)
	var last: int=mini(_item_ids.size(),ceili((top+_item_size.y)/row_height)+ITEM_WINDOW_OVERSCAN)
	for index: Variant in _item_rows.keys():
		if int(index)<first or int(index)>=last:
			var old: Node2D=_item_rows[index]
			_item_rows.erase(index)
			if is_instance_valid(old):old.queue_free()
	var pictures: int=0
	var reused: int=0
	for index: int in range(first,last):
		if _item_rows.has(index):continue
		if reusable.has(index) and is_instance_valid(reusable[index]):
			var kept: Node2D=reusable[index]
			var parent: Node=kept.get_parent()
			if parent!=null and not kept.is_queued_for_deletion():
				parent.remove_child(kept)
				_item_content.add_child(kept)
				_item_rows[index]=kept
				reused+=1
				continue
		var row: Dictionary=_item_row(world,_item_ids[index])
		var built: Dictionary=_row_scene(row,reads)
		if not built.get("ok",false):return built
		_tree.add_row(_item_content,row.member,built.scene,index,_item_size,0.0,reads)
		built.scene.set_meta("recipe_id",_item_ids[index])
		built.scene.set_meta("row_chosen",_item_ids[index]==_selected)
		built.scene.set_meta("row_ok",bool(row.get("ok",false)))
		built.scene.set_meta("row_favorite",row.favorite)
		_item_rows[index]=built.scene
		pictures+=int(built.pictures)
	return {"ok":true,"pictures":pictures,"rows":_item_rows.size(),"reused":reused}

## Rows that left a list while this stage is built. A new row of the same shape
## (member, drawn parts and states) takes one over: only its texts, pictures and
## tap targets are written. Building a row cost ~8 ms on PC, and a category press
## builds ~20 of them. Scrolling keeps its own fresh rows: a finger may still
## hold one that left.
var _spares: Array[Node2D]=[]

## Only while a stage is built: it frees what no new row took.
func _offer_spare(row: Variant) -> void:
	if _building and is_instance_valid(row) and not (row as Node).is_queued_for_deletion():_spares.append(row)

func _free_spares() -> void:
	for scene: Node2D in _spares:
		if not is_instance_valid(scene) or scene.is_queued_for_deletion():continue
		if scene.get_parent()!=null:scene.get_parent().remove_child(scene)
		scene.queue_free()
	_spares.clear()

static func _row_shape(row: Dictionary) -> String:
	var parts: PackedStringArray=[str(row.member)]
	var spec: Dictionary=row.spec
	for path: String in spec:
		var rule: Dictionary=spec[path]
		parts.append("%s|%s|%s|%d%d%d%d" % [path,rule.get("role",""),rule.get("exclude",""),int(rule.has("visible")),int(rule.has("text")),int(rule.has("activate")),int(rule.has("input"))])
	return "\n".join(parts)

static func _row_pictures(row: Dictionary) -> Array:
	return [row.picture] if row.has("picture") else row.get("pictures",[])

static func _row_texts(row: Dictionary) -> Array:
	return (row.spec as Dictionary).values().map(func(rule: Dictionary) -> String:return str(rule.get("text","")))

## The scene of a list row: a spare of the same shape, else a new one.
func _row_scene(row: Dictionary, reads: Dictionary) -> Dictionary:
	var shape: String=_row_shape(row)
	var same: int=-1
	for index: int in _spares.size():
		if not is_instance_valid(_spares[index]) or str(_spares[index].get_meta("row_shape",""))!=shape:continue
		if same<0:same=index
		if _row_texts(_spares[index].get_meta("row_source"))==_row_texts(row):
			same=index
			break
	if same>=0:
		var spare: Node2D=_spares[same]
		_spares.remove_at(same)
		if _rewrite_row(spare,row):return {"ok":true,"scene":spare,"pictures":_row_pictures(row).size()}
		if spare.get_parent()!=null:spare.get_parent().remove_child(spare)
		spare.queue_free()
	var out: Dictionary={}
	var built: Dictionary=_tree.scene_of(row.member,row.spec,out,reads)
	if not built.get("ok",false):return built
	var scene: Node2D=built.scene
	if bool(row.get("ok",false)):_clear_ready_label(scene,out)
	var pictures: int=0
	var wanted: Array=_row_pictures(row)
	for picture: Array in wanted:
		if _picture(scene,out,str(picture[0]),picture[1],str(picture[2])):pictures+=1
	# A slot without its picture stays hidden: such a row is not taken over.
	scene.set_meta("row_shape",shape if pictures==wanted.size() else "")
	var shown: Dictionary={}
	for picture: Array in wanted:shown[picture[0]]=picture
	scene.set_meta("row_pictures",shown)
	scene.set_meta("row_source",row)
	scene.set_meta("row_out",out)
	scene.set_meta("row_duplicates",_tree.duplicate_paths.duplicate())
	return {"ok":true,"scene":scene,"pictures":pictures}

## Two bound Callables are equal whatever values they hold.
static func _same_target(a: Callable, b: Callable) -> bool:
	return a==b and a.get_bound_arguments()==b.get_bound_arguments()

## Writes `row` into a scene of the same shape. False when a part cannot be
## written: the caller drops that scene.
func _rewrite_row(scene: Node2D, row: Dictionary) -> bool:
	var old: Dictionary=scene.get_meta("row_source")
	var out: Dictionary=scene.get_meta("row_out")
	var duplicates: Dictionary=scene.get_meta("row_duplicates")
	for path: String in row.spec:
		var rule: Dictionary=row.spec[path]
		var before: Dictionary=old.spec[path]
		var text: bool=rule.has("text") and str(rule.text)!=str(before.text)
		var target: bool=rule.has("activate") and not _same_target(rule.activate,before.activate)
		var drawn: bool=rule.has("visible") and bool(rule.visible)!=bool(before.visible)
		if rule.get("exclude",false) or not (text or target or drawn):continue
		var located: Dictionary=NamedTree.locate_exact(scene,out,path,duplicates)
		if not located.get("ok",false):return false
		if text and not located.player.set_bound_text(located.offset,str(rule.text)).get("ok",false):return false
		if drawn and not located.player.set_bound_visible(located.offset,bool(rule.visible)).get("ok",false):return false
		if target:
			var node: Variant=located.player.source_nodes.get(located.offset)
			if not is_instance_valid(node) or not node.has_meta("source_button"):return false
			node.get_meta("source_button").rebind_activation(rule.activate)
	# The picture of a hidden side stays in its slot.
	var shown: Dictionary=scene.get_meta("row_pictures")
	for picture: Array in _row_pictures(row):
		if picture==shown.get(picture[0]):continue
		shown[picture[0]]=picture
		if not _picture(scene,out,str(picture[0]),picture[1],str(picture[2])):return false
	scene.set_meta("row_source",row)
	return true

## Nd_Collection and Label_Production are authored on the same spot of the
## row. TWILIGHT 근사: with both on, the collection mark stands left of the
## 제작 가능 text (56 wide, its icon 42 around -14).
const READY_LABEL_WIDTH: float=96.0
func _clear_ready_label(scene: Node2D, out: Dictionary) -> void:
	var mark: Dictionary=NamedTree.locate(scene,out,"Nd_Collection")
	var node: Variant=mark.player.source_nodes.get(mark.offset) if mark.get("ok",false) else null
	if node is Node2D:node.position.x-=READY_LABEL_WIDTH

## Two materials per Production_List_Material_Set row (_L, _R).
func _material_set_rows(world: Node, materials: Array[Dictionary]) -> Array:
	var rows: Array=[]
	for start: int in range(0,materials.size(),2):
		var spec: Dictionary={"Panel":{"input":Callable(_scrolls.materials,"input")}}
		var pictures: Array=[]
		var amounts: Dictionary={}
		for side: int in range(2):
			var key: String="Production_List_Material_"+("L" if side==0 else "R")+"/"
			var at: int=start+side
			# An odd last material hides the right side, which keeps its parts:
			# another recipe's row can take this one over.
			var held: bool=at<materials.size()
			spec[key.trim_suffix("/")]={"visible":held}
			var row: Dictionary=materials[at] if held else {"item":"","available":0,"required":0}
			spec[key+"Btn_Pressed"]={"visible":false,"exclude":true}
			spec[key+"Btn_Normal"]={"activate":Callable(self,"_material_info").bind(at)}
			spec[key+"Btn_Normal/Label_Item_Name"]={"role":"source_text","text":str(row.item).get_slice(" · 원본#",0)}
			var label: String=key+"Btn_Normal/Label_Item_Count"
			amounts[label]="선택 필요" if row.has("slot") and not bool(row.get("picked",false)) else "%s/%s" % [_number(int(row.get("held",row.available))),_number(int(row.required))]
			spec[label]={"role":"source_text","text":amounts[label]}
			spec[key+"Btn_Normal/Btn_Replace"]={"visible":row.has("slot"),"activate":Callable(self,"_replace").bind(str(row.get("slot","")))}
			spec[key+"Btn_Normal/Production_Slot/Sp_IconSample"]={"role":"source_asset_slot","visible":false}
			spec[key+"Btn_Normal/Production_Slot/Sp_Select"]={"visible":false}
			spec[key+"Btn_Normal/Production_Slot/Text_Amount"]={"visible":false}
			spec[key+"Btn_Normal/Production_Slot/Btn"]={"activate":Callable(self,"_material_info").bind(at)}
			if held:pictures.append([key+"Btn_Normal/Production_Slot/Sp_IconSample",_record(world,str(row.item),str(row.source_id),row.get("record",{})),str(row.item)])
		rows.append({"member":ROW_MATERIAL,"spec":spec,"pictures":pictures,"amounts":amounts})
	return rows

## The layout signature covers the original images, bindings and visibility.
## Only when it agrees can the live rows retain everything except the count text.
func _update_material_amounts(rows: Array) -> bool:
	var current: Dictionary=_fill_rows.get("materials",{})
	if current.size()!=rows.size():return false
	var updates: Array[Array]=[]
	for index: int in range(rows.size()):
		var scene: Node2D=current.get(index)
		var row: Dictionary=rows[index]
		if not is_instance_valid(scene):return false
		var previous: Dictionary=scene.get_meta("material_row",{})
		if previous.is_empty() or _material_layout_signature(previous)!=_material_layout_signature(row):return false
		var out: Dictionary=scene.get_meta("material_bindings",{})
		var duplicates: Dictionary=scene.get_meta("material_duplicates",{})
		for path: String in row.amounts:
			var old_text: Variant=previous.amounts.get(path)
			if row.amounts[path]==old_text:continue
			var target: Dictionary=NamedTree.locate_exact(scene,out,path,duplicates)
			if not old_text is String or not target.get("ok",false) or not is_instance_valid(target.player):return false
			updates.append([target.player,target.offset,row.amounts[path],old_text])
	for index: int in range(updates.size()):
		var step: Array=updates[index]
		if step[0].set_bound_text(step[1],step[2]).get("ok",false):continue
		for undo: int in range(index):
			var prior: Array=updates[undo]
			prior[0].set_bound_text(prior[1],prior[3])
		return false
	for index: int in range(rows.size()):
		var scene: Node2D=current[index]
		scene.set_meta("material_row",rows[index])
		scene.set_meta("row_source",rows[index])
		scene.set_meta("row_signature",_row_signature(rows[index]))
	return true

static func _material_layout_signature(row: Dictionary) -> String:
	var spec: Dictionary=row.spec.duplicate()
	for path: String in row.amounts:
		var binding: Dictionary=spec[path].duplicate()
		binding.erase("text")
		spec[path]=binding
	return str(spec)+str(row.pictures)

static func _row_signature(row: Dictionary) -> String:
	var targets: Array=[]
	for rule: Dictionary in (row.spec as Dictionary).values():
		if rule.get("activate") is Callable:targets.append((rule.activate as Callable).get_bound_arguments())
	return str(row.member)+str(row.spec)+str(targets)+str(row.get("pictures",[]))+str(row.get("picture",[]))

func _fill(root: Node2D, out: Dictionary, suffix: String, scroll: String, rows: Array, reads: Dictionary={}) -> Dictionary:
	var list: Dictionary=NamedTree.locate(root,out,suffix)
	var node: Variant=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_production_window_list_content_missing")
	var size: Vector2=_list_size(out,TAB_LIST,suffix.trim_prefix(P_LIST),reads)
	var height: float=0.0
	var pictures: int=0
	var gap: float=4.0 if scroll=="materials" else 0.0
	var previous: Dictionary=_fill_rows.get(scroll,{})
	var kept_rows: Dictionary={}
	var signatures: Array[String]=[]
	for index: int in range(rows.size()):
		signatures.append(_row_signature(rows[index]))
		var old: Variant=previous.get(index)
		if is_instance_valid(old) and str((old as Node).get_meta("row_signature",""))==signatures[index]:kept_rows[index]=old
	for index: int in previous:
		if not kept_rows.has(index):_offer_spare(previous[index])
	for index: int in range(rows.size()):
		if kept_rows.has(index):continue
		var built: Dictionary=_row_scene(rows[index],reads)
		if not built.get("ok",false):return built
		built.scene.set_meta("row_signature",signatures[index])
		if rows[index].has("amounts"):
			built.scene.set_meta("material_row",rows[index])
			built.scene.set_meta("material_bindings",built.scene.get_meta("row_out"))
			built.scene.set_meta("material_duplicates",built.scene.get_meta("row_duplicates"))
		kept_rows[index]=built.scene
		pictures+=int(built.pictures)
	for index: int in range(rows.size()):
		var scene: Node2D=kept_rows[index]
		height+=_tree.add_row(content,rows[index].member,scene,index,size,gap,reads)
	_fill_rows[scroll]=kept_rows
	(_scrolls[scroll] as ListScroll).bind(content,size.y,height)
	return {"ok":true,"pictures":pictures,"rows":rows.size()}

## A list that mounts only the rows near its visible part, like the recipe
## list: 기타 has 22 original categories, and a ListView_Sort holding more rows
## than it shows turned every label of the window into white boxes (GL).
var _windows: Dictionary={}

func _fill_windowed(root: Node2D, out: Dictionary, suffix: String, scroll: String, rows: Array, reads: Dictionary={}) -> Dictionary:
	var list: Dictionary=NamedTree.locate(root,out,suffix)
	var node: Variant=list.player.source_nodes.get(list.offset) if list.get("ok",false) else null
	var content: Variant=node.get_meta("source_list_content",null) if is_instance_valid(node) and node.has_meta("source_list_content") else null
	if not content is Node2D:return _fail("source_production_window_list_content_missing")
	if rows.is_empty():
		_windows[scroll]={"content":content,"size":Vector2.ZERO,"rows":rows,"height":1.0,"mounted":{}}
		return {"ok":true,"pictures":0,"rows":0}
	var size: Vector2=_list_size(out,TAB_MAIN if suffix.begins_with(P_MAIN) else TAB_LIST,suffix.trim_prefix(P_LIST).trim_prefix(P_MAIN),reads)
	var height: float=float(_tree.row_panel(str(rows[0].member),reads).size[1])
	if height<=0.0:return _fail("source_production_window_row_geometry_missing")
	for row: Variant in (_windows.get(scroll,{}) as Dictionary).get("mounted",{}).values():_offer_spare(row)
	_windows[scroll]={"content":content,"size":size,"rows":rows,"height":height,"mounted":{}}
	var scroller: ListScroll=_scrolls[scroll]
	scroller.bind(content,size.y,height*float(rows.size()))
	scroller.on_move=Callable(self,"_sync_window").bind(scroll)
	return _sync_window(scroll,reads)

func _sync_window(scroll: String, reads: Dictionary={}) -> Dictionary:
	var state: Variant=_windows.get(scroll)
	if not state is Dictionary or not is_instance_valid(state.content):return {"ok":true,"pictures":0}
	var top: float=-(_scrolls[scroll] as ListScroll).y
	var rows: Array=state.rows
	var first: int=maxi(0,floori(top/float(state.height))-ITEM_WINDOW_OVERSCAN)
	var last: int=mini(rows.size(),ceili((top+(state.size as Vector2).y)/float(state.height))+ITEM_WINDOW_OVERSCAN)
	var mounted: Dictionary=state.mounted
	for index: Variant in mounted.keys():
		if int(index)<first or int(index)>=last:
			var old: Node2D=mounted[index]
			mounted.erase(index)
			if is_instance_valid(old):old.queue_free()
	for index: int in range(first,last):
		if mounted.has(index):continue
		var row: Dictionary=rows[index]
		var built: Dictionary=_row_scene(row,reads)
		if not built.get("ok",false):return built
		_tree.add_row(state.content,row.member,built.scene,index,state.size,0.0,reads)
		mounted[index]=built.scene
	return {"ok":true,"pictures":0,"rows":mounted.size()}

## The item record the existing image owner reads (patch523 rows by their
## ItemClass source_id, others by the TWILIGHT catalog record).
func _record(world: Node, item_name: String, source_id: String, record: Dictionary={}) -> Dictionary:
	if source_id.is_valid_int() and int(source_id)>0:return {"source_item_class_id":int(source_id),"name":item_name,"_item_class_only":true}
	if not record.is_empty():return record
	if world.has_method("production_item_record"):return world.production_item_record(item_name)
	return world._craft_item_index().get(item_name,{})

func _picture(root: Node2D, out: Dictionary, suffix: String, record: Dictionary, title: String) -> bool:
	if record.is_empty():return false
	var located: Dictionary=NamedTree.locate(root,out,suffix)
	if not located.get("ok",false):return false
	var info: Dictionary=SourceImages.describe_item_class(int(record.source_item_class_id),title) if record.get("_item_class_only",false) else SourceImages.describe_item(record,title)
	return NativeIcons.show_item(located.player,located.offset,info,_hud.get_ref())

## --- Actions -----------------------------------------------------------------

# A virtual recipe row can leave the tree mid-drag, before the router
# forwards its release. A new list capture supersedes that gesture.
func _begin_list_press(key: String) -> void:
	for name: String in _scrolls:
		if name==key:continue
		var other: ListScroll=_scrolls[name]
		other.drag=false
		other.moved=0.0

func _moved() -> bool:
	for scroll: ListScroll in _scrolls.values():
		if scroll.moved>12.0:return true
	return false

func _set_tab(value: String) -> Dictionary:
	if value==_tab:return {"ok":true}
	close_search()
	_search_picker=false
	_tab=value
	_category=""
	_sub2=0
	_pinned=""
	_selected=""
	_count=1
	_source_ids=source_tab_ids(_world.get_ref() if _world!=null else null,value)
	for scroll: ListScroll in _scrolls.values():scroll.y=0.0
	if filling():return _begin_fill()
	_in_place="tab"
	return _stage()

func search_is_open() -> bool:
	return _search!=null and _search.is_open()

func search_presentation() -> Dictionary:
	return _search.presentation() if search_is_open() else {}

func focus_search_at(point: Vector2) -> bool:
	return search_is_open() and _search.focus_input_at(point)

func close_search() -> void:
	if _search!=null:_search.close()
	_search=null

func open_search() -> Dictionary:
	var parent: Variant=_parent.get_ref() if _parent!=null else null
	if not is_open() or _tab!="search" or not _search_supported or not is_instance_valid(parent):return _fail("source_craft_search_unavailable")
	if search_is_open():return {"ok":true,"handled":true}
	if _search_picker:_toggle_search_kind()
	if not is_instance_valid(_query_editor):
		_query_editor=QueryEdit.new()
		_query_editor.name="ProductionQueryEditor"
		_query_editor.hide()
		parent.add_child(_query_editor)
		_query_editor.text_submitted.connect(_keyboard_query)
	_query_editor.text=_query
	_search=Search.new()
	var configured: Dictionary=_search.configure_production(_pack,self,_query_editor)
	var opened: Dictionary=_search.open(parent) if configured.get("ok",false) else configured
	if not opened.get("handled",false):
		close_search()
		_notice("원본 제작 검색창을 열 수 없습니다.")
	return opened

func _keyboard_query(_text: String) -> void:
	if search_is_open():_search.apply_query()

func apply_search_query(text: String) -> Dictionary:
	if not is_open() or _tab!="search" or not search_is_open():return _fail("source_craft_search_current_owner_changed")
	close_search()
	_search_picker=false
	_query=text.strip_edges()
	return _restage_lookup()

func _clear_search() -> Dictionary:
	_query=""
	_search_picker=false
	return _restage_lookup()

func _toggle_search_kind() -> Dictionary:
	_search_picker=not _search_picker
	return _stage()

func _set_search_kind(kind: String) -> Dictionary:
	_search_kind=kind
	_search_picker=false
	return _restage_lookup()

func _restage_lookup() -> Dictionary:
	_selected=""
	_count=1
	(_scrolls.items as ListScroll).y=0.0
	return _stage()

func _toggle_favorite(id: String) -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	var world: Node=_world.get_ref() if _world!=null else null
	if not is_instance_valid(world) or not id in _item_ids or not world.crafting.recipes.has(id):return _fail("source_production_window_recipe_missing")
	var favorites: Dictionary=_favorites(world).duplicate()
	if favorites.get(id)==true:favorites.erase(id)
	else:favorites[id]=true
	world.ui_preferences[FAVORITES_KEY]=favorites
	world._request_deferred_save()
	if _tab=="main" and _main_supported and is_open():return _fill_main(world,_scene,_last_out)
	if _tab!="favorites" and is_open():
		_stale_rows=[_item_ids.find(id)]
		return _rebuild_stale_rows(last_result)
	_reuse_except=[id]
	_keeps_place=true
	return _stage()

## The recipe ids of an original-table tab for this character now.
static func source_tab_ids(world: Node, tab_name: String, reader: RefCounted=null) -> Array[String]:
	if world==null or not (SOURCE_TABS.has(tab_name) or tab_name==FORGE_TAB):return []
	var registry: Dictionary=world.crafting.recipes
	if tab_name==FORGE_TAB:return CraftTabs.by_main_category(registry,FORGE_MAIN_CATEGORY,reader)
	if tab_name=="event":return CraftTabs.by_main_category(registry,CraftTabs.EVENT,reader)
	if tab_name=="limited":return CraftTabs.by_main_category(registry,CraftTabs.LIMITED_ACCOUNT,reader)
	if tab_name=="server":return CraftTabs.by_main_category(registry,CraftTabs.LIMITED_SERVER,reader)
	return CraftTabs.recommended(registry,CraftTabs.context(world,reader),reader)

func _set_category(value: String) -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	_in_place="lists"
	_category=value
	_sub2=0
	_pinned=""
	_selected=""
	_count=1
	(_scrolls.items as ListScroll).y=0.0
	return _stage()

## A Sub2 group of the selected category: lists it; its category row lists
## the whole category again.
func _set_sub2(value: int) -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	_in_place="lists"
	_sub2=value
	_selected=""
	_count=1
	(_scrolls.items as ListScroll).y=0.0
	return _stage()

func _select(id: String) -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	# 메인 has no 제 작 button: its items open in their own tab.
	if _tab=="main" and _main_supported:return select_recipe(id)
	if id==_selected and is_open() and last_result.get("selected")==id:return last_result
	_in_place="select"
	_reuse_except=[_selected,id]
	if id!=_selected:
		_fresh_detail_choices(_world.get_ref() if _world!=null else null,id)
		_selected=id
		_count=1
		(_scrolls.materials as ListScroll).y=0.0
	return _stage()

## The forge window's 제작 tab: the 대장간 제작 list (MainCategoryID 68).
func show_forge() -> Dictionary:
	return _set_tab(FORGE_TAB)

func select_recipe(id: String) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or not world.crafting.recipes.has(id):return _fail("source_production_window_recipe_missing")
	_prepare_recipe(world,id)
	_in_place="tab"
	return _stage()

func _prepare_recipe(world: Node,id: String) -> void:
	var views: Dictionary=CraftTabs.view_categories(world.crafting.recipes)
	_pinned=""
	if views.has(id):
		var main: int=int(views[id][0])
		var source_tab: String={CraftTabs.EVENT:"event",CraftTabs.LIMITED_ACCOUNT:"limited",CraftTabs.LIMITED_SERVER:"server",FORGE_MAIN_CATEGORY:FORGE_TAB}.get(main,"")
		var listed: bool=false
		for name: String in TAB_MAIN_CATEGORY:
			if main==int(TAB_MAIN_CATEGORY[name]):_tab=name;listed=true
		if not listed and not source_tab.is_empty():
			_tab=source_tab
			_source_ids=source_tab_ids(world,_tab)
			listed=_source_ids.has(id)
		if not listed:
			_tab="other"
			_pinned=id
	else:
		var category_name: String=str(world.crafting.recipes[id].get("category",""))
		for name: String in TABS:
			if (TABS[name] as Array).has(category_name):_tab=name
	_category=""
	_sub2=0
	_detail_choices_for=""
	_fresh_detail_choices(world,id)
	_selected=id
	_count=1

func _reset_count() -> Dictionary:
	return _change_count(1)

func _add_count(delta: int) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_production_window_host_unavailable")
	return _change_count(clampi(_count+delta,1,_max_count(world)))

func _change_count(value: int) -> Dictionary:
	if value==_count and is_open() and last_result.get("ok",false):return last_result
	var previous: int=_count
	_count=value
	_keeps_place=true
	var result: Dictionary=_stage(true)
	if not result.get("ok",false):_count=previous
	return result

## 대체: the next candidate of a material slot (the existing choice store).
## 사용자 보고 2026-12-07 (Android, 523.1290) "각성서 조각 제작도 대체 재료
## 등록안돼": the 각성서 조각 slot has ~120 alternative skill books and the
## button stepped to the next row of that list, almost always a book the
## player does not hold; the tap replaced the automatically registered held
## book with an unowned one (0/1, 제 작 disabled) and getting back took up to
## ~120 taps. While other candidates are held in the needed amount the
## button steps through the held candidates only (TWILIGHT 근사: the original
## opens a substitute picker); from an unheld candidate it returns to the
## next held one. With one held candidate shown it steps on to the next row
## (the next tap comes back); with none held it walks the whole list.
func _replace(slot_key: String) -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or _selected.is_empty():return _fail("source_production_window_recipe_missing")
	var recipe: Dictionary=world.crafting.recipes.get(_selected,{})
	for slot: Dictionary in recipe.get("material_slots",[]):
		if str(int(slot.slot_index))!=slot_key:continue
		var candidates: Array=slot.candidates
		var chosen: Dictionary=world.patch523_material_choices.get(_selected,{}).duplicate(true)
		var quote: Dictionary=_picked_quote(world,_selected,_count)
		var effective: Dictionary=quote.get("material_choices",{})
		var current: int=-1
		for index: int in range(candidates.size()):
			if int(candidates[index].row_id)==int(effective.get(slot_key,chosen.get(slot_key,-3))):current=index
		var held: Array[int]=held_candidates(world,candidates,_count)
		var next: int=(current+1)%candidates.size()
		if not held.is_empty():
			next=held[0]
			for index: int in held:
				if index>current:
					next=index
					break
			# The only held candidate is shown: step on through the list (to
			# look at the other substitutes); the next tap comes back to it.
			if next==current:next=(current+1)%candidates.size()
		if held.has(next):_picked[slot_key]=int(candidates[next].row_id)
		elif held.is_empty():_picked.erase(slot_key)
		# The one held candidate, taken by hand, stays taken.
		chosen[slot_key]=int(_picked.get(slot_key,candidates[next].row_id))
		world.patch523_material_choices[_selected]=chosen
		_reuse_except=[_selected]
		_keeps_place=true
		return _stage()
	return _fail("source_production_window_slot_missing")

## A 교체 choice whose material the committed craft used up gives way to the
## automatic (held-first) choice, unless it was a held one taken by hand
## (_picked: that one stays until the recipe is opened anew); before, the spent book stayed in the cell
## (0/1, 제 작 disabled) while another held book was in the bag.
func _drop_spent_choices(world: Node, recipe_id: String) -> void:
	var store: Variant=world.get("patch523_material_choices")
	if not store is Dictionary or not (store as Dictionary).has(recipe_id):return
	var chosen: Dictionary=(store[recipe_id] as Dictionary).duplicate()
	for slot: Dictionary in world.crafting.recipes.get(recipe_id,{}).get("material_slots",[]):
		var key: String=str(int(slot.slot_index))
		if not chosen.has(key):continue
		if recipe_id==_detail_choices_for and int(_picked.get(key,-1))==int(chosen[key]):continue
		var candidates: Array=slot.candidates
		var held: Array[int]=held_candidates(world,candidates,1)
		var still_held: bool=false
		for index: int in held:
			if int(candidates[index].row_id)==int(chosen[key]):still_held=true
		if not still_held:chosen.erase(key)
	if chosen.is_empty():(store as Dictionary).erase(recipe_id)
	else:store[recipe_id]=chosen

## Indexes of the slot candidates the bag holds in the amount `count` crafts
## need (the bag's own count of the candidate's key: plain balance plus every
## receipted stack and supply entity under it). The quote still decides.
static func held_candidates(world: Object, candidates: Array, count: int) -> Array[int]:
	var held: Array[int]=[]
	var bag: Variant=world.get("inventory")
	if not bag is Dictionary:return held
	for index: int in range(candidates.size()):
		var candidate: Dictionary=candidates[index]
		if candidate.get("wallet",false):continue
		var key: String=str(candidate.get("inventory_key",candidate.get("item","")))
		if key.is_empty():key=str(candidate.get("item",""))
		var need: int=maxi(1,int(candidate.get("quantity",1)))*maxi(1,count)
		if int((bag as Dictionary).get(key,0))>=need or int((bag as Dictionary).get(str(candidate.get("item","")),0))>=need:held.append(index)
	return held

func _notice(text: String) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud!=null and hud.has_method("show_message"):hud.call("show_message",text)
	return {"ok":true,"notice":text}

func _material_info(index: int) -> Dictionary:
	if _moved():return {"ok":true,"ignored_after_drag":true}
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null:return _fail("source_production_window_host_unavailable")
	var quote: Dictionary=_picked_quote(world,_selected,_count) if _selected.begins_with("patch523:") else {}
	var rows: Array[Dictionary]=_material_rows(world,quote)
	if index<0 or index>=rows.size():return {"ok":true}
	var row: Dictionary=rows[index]
	var sources: Dictionary=_material_sources(world,row)
	if sources.get("handled",false):return sources
	var detail: Dictionary=_recipe_item_info(world,row)
	if detail.get("handled",false):return detail
	return _notice("%s · 보유 %s / 필요 %s" % [str(row.item).get_slice(" · 원본#",0),_number(int(row.get("held",row.available))),_number(int(row.required))])

## A material's 재료 아이템 출처 popup (Production_Popup_Source, the one 거래소
## 제작 이동 opens): drops, other ways, or crafts. Unhandled when the tables
## name no source, so the item information opens instead of an empty popup.
func _material_sources(world: Node, row: Dictionary) -> Dictionary:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	var id: int=int(_record(world,str(row.item),str(row.source_id),row.get("record",{})).get("source_item_class_id",0))
	if hud==null or id<=0 or not hud.has_method("open_item_acquisition523"):return {"ok":false,"handled":false}
	var opened: Dictionary=hud.call("open_item_acquisition523",id,str(row.item).get_slice(" · 원본#",0))
	if opened.get("handled",false) and int(opened.get("rows",0))==0:
		hud.get("original_main_ui_controller").close_acquisition()
		return {"ok":false,"handled":false}
	return opened

func _product_info() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or _selected.is_empty():return _fail("source_production_window_recipe_missing")
	var detail: Dictionary=_recipe_item_info(world,Craft.recipe_of(world,_selected).get("result",{}))
	if detail.get("handled",false):return detail
	var quote: Dictionary=_picked_quote(world,_selected,_count)
	return _notice("제작 가능" if quote.get("ok",false) else str(quote.get("reason","제작 불가")))

## The product's original ItemClassID (0 without a source record).
func _product_class_id(world: Node, recipe: Dictionary) -> int:
	var row: Dictionary=recipe.get("result",{})
	return int(_record(world,str(row.get("item","")),str(row.get("source_id","")),row.get("record",{})).get("source_item_class_id",0))

func _collection_counts(world: Node, recipe: Dictionary) -> Vector2i:
	var book: Object=world.get("item_book523")
	if book==null or not book.has_method("production_collections"):return Vector2i.ZERO
	return book.production_collections(_product_class_id(world,recipe))

func _collection_count(world: Node, recipe: Dictionary) -> int:
	return _collection_counts(world,recipe).x

## 컬렉션 이동: the product's collection page over this window.
func _collection_pressed() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or _selected.is_empty():return _fail("source_production_window_recipe_missing")
	var recipe: Dictionary=Craft.recipe_of(world,_selected)
	if _collection_count(world,recipe)<=0:return _notice("이 아이템이 포함된 컬렉션이 없습니다.")
	var hud: Object=_hud.get_ref() if _hud!=null else null
	var controller: Variant=hud.get("original_main_ui_controller") if hud!=null else null
	if not is_instance_valid(controller) or not controller.has_method("try_open_overlay_window"):return _fail("source_production_collection_controller_unavailable")
	var opened: Dictionary=controller.try_open_overlay_window("item_book",[_product_class_id(world,recipe),"",false])
	if not opened.get("ok",false):return _notice("이 아이템의 컬렉션을 열 수 없습니다.")
	controller.close_feature_windows("item_book")
	# As 거래소 does: the collection takes this window's place. Left open under
	# it, the category names (authored zOrder 1) lay over the collection's own.
	controller.close_production_window()
	return opened

func _recipe_item_info(world: Node, row: Dictionary) -> Dictionary:
	var record: Dictionary=_record(world,str(row.get("item","")),str(row.get("source_id","")),row.get("record",{}))
	return preload("res://scripts/ui/original_ui/source_reward_item_info.gd").toggle(_hud.get_ref() if _hud!=null else null,int(record.get("source_item_class_id",0)))

func _probability() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	if world==null or _selected.is_empty():return _fail("source_production_window_recipe_missing")
	var chances: PackedStringArray=[]
	for outcome: Dictionary in Craft.recipe_of(world,_selected).get("outcomes",[]):
		chances.append("%s %.2f%%" % ["지급 없음" if outcome.get("empty_result",false) else str(outcome.label),float(outcome.probability)/10000.0])
	return _notice(" / ".join(chances))

func _craft_requested() -> Dictionary:
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if world==null or hud==null or _selected.is_empty():return _fail("source_production_window_recipe_missing")
	# The item information would lie over the confirmation and the result.
	var controller: Variant=hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("close_item_tooltip"):controller.close_item_tooltip()
	var execute: Callable=Callable(self,"_craft_confirmed").bind(_selected,_count)
	# Only the materials in the cells may be asked for: a bag that changed since
	# they were drawn shows its new ones first.
	var quote: Dictionary=_picked_quote(world,_selected,_count)
	var shown: Dictionary=last_result.get("choices",{})
	if quote.has("material_choices") and not shown.is_empty() and quote.material_choices!=shown:
		quote={"ok":false,"reason":TEXT_MATERIAL_SHORT,"material_choices":shown}
		_refusal_notice(world,quote)
		refresh()
		return {"ok":false,"confirmation_owner":"renewal_crafting.confirm_craft"}
	var asked: bool=quote.get("ok",false) and Craft.confirm_craft(hud,world,_selected,_count,execute)
	if not asked:_refusal_notice(world,quote)
	return {"ok":asked,"confirmation_owner":"renewal_crafting.confirm_craft"}

## 제 작 drawn disabled still answers the tap with the reason: the client's
## own line (UIErrorTextData_Korean 30808) with the first short material, else
## the quote's reason (아데나, 무게, 조건 …).
const TEXT_MATERIAL_SHORT="재료가 부족합니다."
func _refusal_notice(world: Node, quote: Dictionary) -> void:
	if quote.get("ok",false):return
	for row: Dictionary in _material_rows(world,quote if _selected.begins_with("patch523:") else {}):
		# The fee has the quote's own sentence.
		if int(row.get("held",row.available))<int(row.required) and not row.material.is_empty():
			_notice("%s %s · 보유 %s / 필요 %s" % [TEXT_MATERIAL_SHORT,str(row.item).get_slice(" · 원본#",0),_number(int(row.get("held",row.available))),_number(int(row.required))])
			return
	var reason: String=str(quote.get("reason",""))
	_notice(reason if not reason.is_empty() else "지금은 제작할 수 없습니다")

static func _last_craft(world: Node) -> Dictionary:
	var log: Variant=world.get("crafting_log")
	return log[-1] if log is Array and not (log as Array).is_empty() and log[-1] is Dictionary else {}

func _craft_confirmed(_amount: int, recipe: String, count: int) -> void:
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if world==null or hud==null or not is_open():return
	if not _picked.is_empty() and recipe==_selected:
		var quote: Dictionary=_picked_quote(world,recipe,count)
		if not quote.get("ok",false):
			_refusal_notice(world,quote)
			return
	var before: Dictionary=_last_craft(world)
	# The craft commits (pays, grants, saves) right here; the refresh it asks
	# for waits for the presentation.
	_progress={"pending":true,"recipe":recipe,"before":before}
	hud.emit_signal("craft_requested",recipe,count)
	var entry: Dictionary=_last_craft(world)
	if is_same(before,entry) or str(entry.get("recipe_id",""))!=recipe:
		var waited: bool=bool(_progress.get("deferred",false))
		_progress={}
		if waited:refresh()
		return
	_drop_spent_choices(world,recipe)
	var report: Array=_progress.get("report",[])
	_progress={"entry":entry,"deferred":true}
	_progress["report"]=report
	if not _start_progress():_end_progress()

## --- 제작 중 (the client's own presentation) -------------------------------
## Nd_Production/ProgressBar/ProgressBar (Production_ProgressBar.csb at
## (316, 93), scale (1, 0.6)) plays Gauge_Active [5..190] under
## Label_Loading "제작 중...", the product slot's Slot_Gauge shows
## FX_Back_OutGlow with Fx_Idle, and Btn_Production_Cancel "취 소" takes
## Btn_Production's place. The craft is already committed and saved, so the
## presentation only shows it: the cancel button stays disabled (nothing is
## left to cancel), there is no tap skip (the client has no skip node here),
## and a batch shows the bar once. The result window opens when it ends.
const PROGRESS_NODES: Array[String]=["ProgressBar/ProgressBar","ProgressBar/Label_Loading","Fx_Slot_Gauge/Slot_Gauge/Slot_Gauge/FX_Back_OutGlow","Btn_Production_Cancel"]
const GAUGE_CLIP="Gauge_Active"
## {entry, deferred, shown: [[node, visible before]], gauge} while it runs.
var _progress: Dictionary={}
## Presentations started / ended (tests read them).
var progress_runs: int=0

## Keeps back the world's result line (notice and log) of the craft this window
## has just committed: it names the result, which the bar has yet to reveal.
## Any other text, such as a refusal, is not kept (false): it shows at once.
func hold_craft_report(text: String, notice: bool) -> bool:
	if not _progress.get("pending",false):return false
	var world: Node=_world.get_ref() if _world!=null else null
	var entry: Dictionary=_last_craft(world) if world!=null else {}
	if entry.is_empty() or is_same(entry,_progress.before) or str(entry.get("recipe_id",""))!=str(_progress.recipe):return false
	var made: int=int(entry.get("quantity",0))
	if not text.contains(" · 지급 없음" if made<=0 else " · %s ×%d" % [str(entry.get("output","")),made]):return false
	_progress["report"]=(_progress.get("report",[]) as Array)+[[text,notice]]
	return true

func progress_active() -> bool:
	return _progress.has("gauge")

func _progress_node(suffix: String) -> Dictionary:
	var located: Dictionary=NamedTree.locate(_scene,_last_out,P_PROD+suffix)
	if not located.get("ok",false):return {}
	var node: Variant=located.player.source_nodes.get(located.offset)
	return {"node":node,"player":located.player} if node is Node2D else {}

func _start_progress() -> bool:
	var world: Node=_world.get_ref() if _world!=null else null
	if not is_open() or world==null:return false
	if world.get("presentation_settings") is Dictionary and world.get("presentation_settings").get("reduced_motion",false):return false
	var bar: Dictionary=_progress_node("ProgressBar/ProgressBar")
	var gauge: Dictionary=_progress_node("ProgressBar/ProgressBar/Sp_Bar_BG")
	var label: Dictionary=_progress_node("ProgressBar/Label_Loading")
	var glow: Dictionary=_progress_node("Fx_Slot_Gauge/Slot_Gauge/Slot_Gauge/FX_Back_OutGlow")
	var cancel: Dictionary=_progress_node("Btn_Production_Cancel")
	var craft: Dictionary=_progress_node("Btn_Production")
	if bar.is_empty() or gauge.is_empty() or label.is_empty() or cancel.is_empty() or craft.is_empty():return false
	var player: Node2D=gauge.player
	if not player.play(GAUGE_CLIP,false).get("ok",false):return false
	var shown: Array=[]
	for pair: Array in [[bar,true],[label,true],[cancel,true],[craft,false]]+([[glow,true]] if not glow.is_empty() else []):
		var node: Node2D=(pair[0] as Dictionary).node
		shown.append([node,node.visible])
		node.visible=pair[1]
	var cancel_disabled: Dictionary=_progress_node("Btn_Production_Cancel/Disabled")
	var cancel_normal: Dictionary=_progress_node("Btn_Production_Cancel/Normal")
	for pair: Array in [[cancel_normal,false],[cancel_disabled,true]]:
		if (pair[0] as Dictionary).is_empty():continue
		var node: Node2D=(pair[0] as Dictionary).node
		shown.append([node,node.visible])
		node.visible=pair[1]
	if not glow.is_empty():glow.player.play("Fx_Idle",true)
	player.clip_finished.connect(_progress_clip_finished,CONNECT_ONE_SHOT)
	_progress["gauge"]=player
	_progress["shown"]=shown
	progress_runs+=1
	return true

func _progress_clip_finished(_clip: String) -> void:
	_end_progress()

## Ends the presentation: restores the window, applies the refresh the
## craft asked for, then shows the result and the line that was kept back.
func _end_progress() -> void:
	if _progress.is_empty():return
	var ended: Dictionary=_progress
	_progress={}
	var player: Variant=ended.get("gauge")
	if is_instance_valid(player) and (player as Object).is_connected("clip_finished",_progress_clip_finished):(player as Object).disconnect("clip_finished",_progress_clip_finished)
	for pair: Array in ended.get("shown",[]):
		if is_instance_valid(pair[0]):(pair[0] as Node2D).visible=bool(pair[1])
	if bool(ended.get("deferred",false)) and is_open():refresh()
	_present_saved_result(ended.get("entry",{}))
	_report_craft(ended.get("report",[]))

func _report_craft(report: Array) -> void:
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if hud==null:return
	for told: Array in report:
		if told[1]:hud.show_message(told[0])
		else:hud.append_log(told[0])

func _present_saved_result(entry: Dictionary) -> void:
	var world: Node=_world.get_ref() if _world!=null else null
	var hud: Node=_hud.get_ref() if _hud!=null else null
	if entry.is_empty() or world==null or hud==null:return
	var controller: Variant=hud.get("original_main_ui_controller")
	if is_instance_valid(controller) and controller.has_method("try_open_feature_window"):
		# Material sources opened during the bar would lie hidden under it.
		if controller.has_method("close_acquisition"):controller.close_acquisition()
		controller.try_open_feature_window("craft_result",[craft_result(world,entry)])

## The finished craft of the existing log as the 제작 결과 window shows it:
## an outcome recipe's label by its produced item (대성공 / 성공 / 실패).
static func craft_result(world: Node, entry: Dictionary) -> Dictionary:
	var name: String=str(entry.get("output",""))
	var label: String=""
	var recipe: Dictionary=Craft.recipe_of(world,str(entry.get("recipe_id","")))
	# The original ItemBlessCodeID the craft's output row grants.
	var planned: Variant=recipe.get("result")
	var own: Dictionary=planned if planned is Dictionary and str(planned.get("item",""))==name else {}
	var bless: int=int(own.get("bless_code",1))
	var enchant: int=int(own.get("level",0))
	for outcome: Dictionary in recipe.get("outcomes",[]):
		if int(entry.get("quantity",0))<=0 or str(outcome.get("item",""))!=name:continue
		# 성공 and 대성공 can give the same item: the amount tells them apart.
		if label.is_empty() or int(outcome.get("quantity",0))==int(entry.quantity):
			label=str(outcome.get("label",""))
			bless=int(outcome.get("bless_code",1))
			enchant=int(outcome.get("level",0))
	var record: Variant=world.call("_find_catalog_item_record",name) if world.has_method("_find_catalog_item_record") else {}
	var id: Variant=record.get("source_item_class_id",0) if record is Dictionary else 0
	return {"name":name.get_slice(" · 원본#",0),"quantity":int(entry.get("quantity",0)),"batch":int(entry.get("batch",1)),"label":label,
		"item_class_id":int(id) if typeof(id) in [TYPE_INT,TYPE_FLOAT] else 0,"bless_raw":bless,"enchant":enchant}

func _close_requested() -> Dictionary:
	# Closing the workspace also dismisses feature windows. Only an explicit
	# close during the clip carries its already-committed result across that step.
	var entry: Dictionary=_progress.get("entry",{})
	_progress.erase("entry")
	close()
	closed.emit()
	if not entry.is_empty():_present_saved_result(entry)
	return {"ok":true,"closed":true}

## The product name (the recipe's "원본523 · " prefix and the source id
## suffix are TWILIGHT bookkeeping, not item names).
static func _title(recipe: Dictionary, result: Dictionary, id: String) -> String:
	var title: String=str(result.get("item","")).get_slice(" · 원본#",0)
	if title.is_empty():title=str(recipe.get("name",id)).trim_prefix("원본523 · ")
	var level: int=int(result.get("level",0))
	return ("+%d " % level if level>0 else "")+title

static func _number(value: int) -> String:
	var digits: String=str(absi(value))
	var grouped: String=""
	while digits.length()>3:
		grouped=","+digits.right(3)+grouped
		digits=digits.left(digits.length()-3)
	return ("-" if value<0 else "")+digits+grouped

static func _fail(code: String) -> Dictionary:
	return {"ok":false,"handled":false,"code":code}

## Double tap (presentation_skip.gd): the 제작 중 bar of a craft already saved.
func skippable() -> bool:
	return not _progress.is_empty()

func skip_presentation() -> bool:
	_end_progress()
	return true
