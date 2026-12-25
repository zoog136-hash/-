extends RefCounted
## The roulette of a committed 숙련 옵션 획득 / 변경 하기 over the window's option
## rows: Mastery_List_Option's own reels (Panel_Text_*) and lights, field by
## field, then the light of the stop (Fx_Roulette__End01_*) over the new row and,
## for a newly matched row, Fx_Mastery_List in its colour. The result is saved
## and mounted before it starts; `stop` leaves the rows as they are. Every
## touch goes to Bt_Compose_Touch (즉시 결과 확인), which ends it.
## 미확인 (the client code is not in the data): which of the three authored
## stops (Fx_Roulette_Stop1..3) and two ends the client picks; the shortest
## stop and the first end are played here.
const OPTION_ROW="UI/Mastery/Mastery_List_Option.csb"
const BONUS_LIGHT="UI/Mastery/Fx_Mastery_List.csb"
const START="Fx_Roulette_Start"
const SPIN="Fx_Roulette_Stop2"
const END="Fx_Roulette_End1"
const BONUS_CLIPS: Dictionary={2:"Fx_Bonus_Green",3:"Fx_Bonus_Blue",4:"Fx_Bonus_Red",5:"Fx_Bonus_Pulple"}
const REELS: Array[String]=["Panel_Text_Stat","Panel_Text_Stat_Num","Panel_Text_Stat_Symbol","Panel_Text_Stat_Symbol_Num"]
const LABELS: Array[String]=["Label_Stat","Label_Stat_Num","Label_Symbol_Name","Label_Symbol_Num"]
const VALUES: Array[String]=["1name","1value","2name","2value"]
const ENDS: Array[String]=["Stat","Stat_Num","Symbol","Symbol_Num"]
const LIGHTS="Fx_Roulette_Start_0%d"
## Fx_Mastery_List in Mastery_List_Option: its authored ProjectNode position
## (338, 36) from Panel_1's lower left (-437, -39).
const BONUS_AT=Vector2(-99.0,-3.0)
const Z_INDEX: int=160
const LIGHT_GAP: int=6
var touch: Node2D
var _window: RefCounted
var _list: Dictionary
var _rows: Array[Dictionary]
var _done: Callable
var _gap: int=0
var _playing: Array[Node2D]=[]

func start(window: RefCounted, parent: Node, list: Dictionary, rows: Array[Dictionary], done: Callable) -> bool:
	_window=window
	_list=list
	_rows=rows
	_done=done
	for row: Dictionary in rows:
		if not _spin(row):return false
	var built: Dictionary=window._scene_of(window.SKIP,{"Bt_Touch":{"activate":_skip}},{})
	if not built.get("ok",false):return false
	touch=built.scene
	touch.position=window._root_position()
	parent.add_child(touch)
	touch.z_index=Z_INDEX
	touch.clip_finished.connect(func(clip: String) -> void:
		# A scene freed this frame may still finish its clip.
		if clip=="Start" and is_instance_valid(touch):touch.play("Loop",true))
	touch.play("Start")
	var first: Node2D=rows[0].spin
	first.clip_finished.connect(_clip_finished)
	return true

## The row's reels in place of its unlocked fields, still in the old colours.
func _spin(row: Dictionary) -> bool:
	var spec: Dictionary=row.spec.duplicate()
	for name: String in row.colors:spec[name]={"color":row.colors[name]}
	var fields: Array[int]=row.fields
	# Nothing of the row takes a press while it spins.
	for name: String in ["Panel_1/Btn_Normal","Panel_1/Btn_Pressed","Mastery_List_Bonus/Panel_1/Btn_Normal","Mastery_List_Bonus/Panel_1/Btn_Pressed"]:spec[name]={"exclude":true}
	spec[_window.BONUS_TEXT]={"role":"source_text","text":str(row.old.get(_window.BONUS_TEXT,{}).get("text",""))}
	for field: int in 4:
		spec["Nd_Contents/Nd_Lock_Btn0%d" % (field+1)]={"exclude":true}
		if field not in fields:continue
		var label: String="Nd_Contents/"+LABELS[field]
		var result: String=str(spec[label].text)
		spec[label]={"exclude":true}
		spec.erase("Nd_Contents/"+REELS[field])
		spec.erase("Nd_Contents/"+LIGHTS % (field+1))
		spec["Nd_Contents/"+LIGHTS % (field+1)]={"visible":true}
		# The reel ends on its sixth line and wraps to its first.
		var others: Array=row.values[VALUES[field]]
		for line: int in range(1,7):
			var text: String=result if line==6 or others.is_empty() else str(others[line%others.size()])
			if line==1 and not row.old.is_empty():text=str(row.old[label].text)
			spec["%s/Text_Dummy/Label_Dummy0%d" % [REELS[field],line]]={"role":"source_text","text":text}
	var out: Dictionary={}
	var built: Dictionary=_window._scene_of(OPTION_ROW,spec,out)
	if not built.get("ok",false):return false
	row.spin=built.scene
	row.out=out
	row.spin.position=row.scene.position
	_list.content.add_child(row.spin)
	row.scene.hide()
	_playing.append(row.spin)
	return row.spin.play(START).get("ok",false)

func _clip_finished(clip: String) -> void:
	if touch==null:return
	match clip:
		START:
			for row: Dictionary in _rows:_stop_reels(row)
			_prepare_lights()
		SPIN:_land()
		_:_done.call()

func _stop_reels(row: Dictionary) -> void:
	for field: int in row.fields:
		var first: Dictionary=_window._locate(row.spin,row.out,"%s/Text_Dummy/Label_Dummy01" % REELS[field])
		if first.get("ok",false):first.player.set_bound_text(first.offset,str(row.spec["Nd_Contents/"+LABELS[field]].text))
		var light: Dictionary=_window._locate(row.spin,row.out,"Nd_Contents/"+LIGHTS % (field+1))
		if light.get("ok",false):light.player.set_bound_visible(light.offset,false)
	row.spin.play(SPIN)
	row.spin.skip_still()

## The lights of the stop are built while the reels turn, one row a few frames
## after the other: building all of them at the stop held one frame 280 ms.
func _prepare_lights() -> void:
	if touch==null:return
	for row: Dictionary in _rows:
		if row.has("end"):continue
		row.end=_end_light(row)
		_gap=LIGHT_GAP
		Engine.get_main_loop().process_frame.connect(_wait_light,CONNECT_ONE_SHOT)
		return

func _wait_light() -> void:
	_gap-=1
	if _gap>0:Engine.get_main_loop().process_frame.connect(_wait_light,CONNECT_ONE_SHOT)
	else:_prepare_lights()

## The new row stands, with the light of the stop over its changed fields.
func _land() -> void:
	_clear()
	for row: Dictionary in _rows:
		row.scene.show()
		var end: Variant=row.end if row.has("end") else _end_light(row)
		row.end=null
		if is_instance_valid(end):_light(end,row,END)
		if row.matched!=0 and str(row.old.get(_window.BONUS_TEXT,{}).get("text",""))!=str(row.spec[_window.BONUS_TEXT].text):
			var bonus: Dictionary=_window._scene_of(BONUS_LIGHT,{},{})
			if bonus.get("ok",false):
				_light(bonus.scene,row,BONUS_CLIPS[row.matched])
				bonus.scene.position+=Vector2(BONUS_AT.x,-BONUS_AT.y)
	if _playing.is_empty():
		_done.call()
		return
	# The longest light ends the show.
	var last: Node2D=_playing[0]
	for scene: Node2D in _playing:
		if scene.source_member==BONUS_LIGHT:last=scene
	last.clip_finished.connect(_clip_finished)

func _light(scene: Node2D, row: Dictionary, clip: String) -> void:
	scene.position=row.scene.position
	_list.content.add_child(scene)
	scene.play(clip)
	scene.skip_still()
	_playing.append(scene)

func _end_light(row: Dictionary) -> Node2D:
	var spec: Dictionary={}
	for name: String in ["Nd_Level","Nd_Bg","Btn_Normal","Btn_Pressed","Btn_Lock","Nd_NotApply","Fx_Panel","Mastery_List_Bonus","Fx_Line","Fx_Mastery_List"]:spec["Panel_1/"+name]={"exclude":true}
	for field: int in 4:
		for name: String in [LABELS[field],"Nd_Lock_Btn0%d" % (field+1),REELS[field],LIGHTS % (field+1),"Fx_Roulette__End02_"+ENDS[field]]:spec["Nd_Contents/"+name]={"exclude":true}
		spec["Nd_Contents/Fx_Roulette__End01_"+ENDS[field]]={"visible":true} if field in row.fields else {"exclude":true}
	var built: Dictionary=_window._scene_of(OPTION_ROW,spec,{})
	return built.scene if built.get("ok",false) else null

func _skip() -> Dictionary:
	_done.call()
	return {"ok":true}

func _clear() -> void:
	for scene: Node2D in _playing:
		if is_instance_valid(scene):
			scene.hide()
			scene.queue_free()
	_playing.clear()

func stop() -> void:
	_clear()
	for row: Dictionary in _rows:
		if is_instance_valid(row.scene):row.scene.show()
		if is_instance_valid(row.get("end")):row.end.free()
		row.end=null
	if is_instance_valid(touch):
		touch.hide()
		touch.queue_free()
	touch=null
