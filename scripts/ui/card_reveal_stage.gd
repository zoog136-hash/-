extends Control

# Presentation only. Awards are committed and saved before this screen opens.
# Closing, skipping, pausing or replaying cannot grant or roll a card.
signal finished
const CARD = preload("res://scripts/ui/card_reveal_card.gd")
const PROFILES = preload("res://scripts/ui/card_reveal_profiles.gd")
const UI = preload("res://scripts/ui/renewal_theme.gd")
const SourceCardPresentation = preload("res://scripts/ui/source_card_presentation.gd")
const NativeTouchButton=preload("res://scripts/ui/native_touch_button.gd")
const SourceSurfaces = preload("res://scripts/ui/original_card_surfaces.gd")
const NativeGradeFx=preload("res://scripts/ui/original_ui/source_main_card_grade_fx.gd")
# Fx_Roultte_Stop1 restores a card slot about 2.4 seconds in.
# Use that beat for our success cue (reel time minus the lightning lead).
const FUSION_SUCCESS_REEL_SECONDS: float = 2.5
@export var showcase_on_ready: bool = false
var cards: Array[Control] = []
var results: Array[Dictionary] = []
var category: String = "변신"
var fusion: bool = false
var upgrade: bool = false
var showcase: bool = false
var clock: float = 0.0
var duration: float = 8.0
var playing: bool = true
var reduced_motion: bool = false
var detail_scale: float = 1.0
var intensity_scale: float = 1.0
var board: Control
var title_label: Label
var result_note: Label
var pause_button: Button
var sound_player: AudioStreamPlayer
var sound_played: Dictionary = {}
var silent: bool = false
var closing: bool = false
var emitted: bool = false
var manual_reveal: bool = false

func _ready() -> void:
	name = "CardRevealStage"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	theme = UI.make_theme()
	board = Control.new()
	board.name = "RevealComposition"
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(board)
	title_label = UI.label("등급별 카드 공개",32,UI.GOLD)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	board.add_child(title_label)
	result_note = UI.label("",18,UI.TEXT)
	result_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board.add_child(result_note)
	pause_button = UI.button("일시정지",func() -> void: playing = not playing; _refresh_transport(),Vector2(144,46))
	pause_button.name = "PauseReveal"
	pause_button.set_script(NativeTouchButton)
	board.add_child(pause_button)
	var skip := UI.button("모두 확인",_reveal_all_or_skip,Vector2(144,46))
	skip.name = "SkipReveal"
	skip.set_script(NativeTouchButton)
	board.add_child(skip)
	var confirm := UI.button("확인",close_reveal,Vector2(144,46))
	confirm.name = "ConfirmReveal"
	confirm.set_script(NativeTouchButton)
	board.add_child(confirm)
	sound_player = AudioStreamPlayer.new()
	sound_player.volume_db = -13
	add_child(sound_player)
	resized.connect(_fit)
	_fit()
	if showcase_on_ready:
		present_showcase()

func present(value: Array[Dictionary], candidate_textures: Array[Texture2D], card_category: String, is_fusion: bool = false,
		succeeded: bool = false, source_candidate_records: Array = [], pack: RefCounted=null) -> void:
	results = value.duplicate(true)
	category = card_category
	fusion = is_fusion
	upgrade = succeeded
	manual_reveal = not showcase
	clock = 0.0
	playing = true
	sound_played.clear()
	for card: Control in cards:
		card.hide()
		card.queue_free()
	cards.clear()
	var layers_by_grade: Dictionary = {}
	for i: int in range(results.size()):
		var card: Control = CARD.new()
		card.extra_lightning_seconds=0.0 if fusion else CARD.DRAW_EXTRA_LIGHTNING_SECONDS
		card.reduced_motion = reduced_motion
		card.detail_scale = minf(detail_scale,.6) if (not fusion or results.size() > 1) and (OS.has_feature("mobile") or results.size()>5) else detail_scale
		card.intensity_scale = intensity_scale
		card.show_grade_heading = showcase
		card.waiting_for_press = manual_reveal
		var grade: String = str(results[i].get("grade","일반"))
		var high: bool = int(PROFILES.profile(grade).get("tier",0)) >= 1
		card.open_at = 0.65 if showcase or fusion or results.size() == 1 else 0.45+i*0.16
		card.reel_seconds = 3.0 if high else 0.65
		board.add_child(card)
		# Each card spins its own order, so revealing all at once never shows
		# the same candidate sequence on every card.
		if SourceCardPresentation.native(results[i]):
			var own_source_candidates: Array = source_candidate_records.duplicate(true)
			own_source_candidates.shuffle()
			var no_legacy_candidates: Array[Texture2D] = []
			card.configure(results[i],no_legacy_candidates,category,own_source_candidates,pack if fusion else null,layers_by_grade)
		else:
			var own_candidates: Array[Texture2D] = candidate_textures.duplicate()
			own_candidates.shuffle()
			card.configure(results[i],own_candidates,category)
		card.reveal_requested.connect(_reveal_card.bind(i))
		cards.append(card)
	duration = (6.8 if fusion else 8.0+CARD.DRAW_EXTRA_LIGHTNING_SECONDS)+CARD.CONFIRM_DELAY_SECONDS-CARD.LIGHTNING_EARLY_SECONDS
	title_label.text = "5개 등급 연출 비교" if showcase else category+(" 합성 결과" if fusion else " 뽑기 결과")
	(board.get_node("SkipReveal") as Button).text = "모두 뒤집기" if manual_reveal else "모두 확인"
	_fit()
	seek(0.0)

## Reuse the reveal stage's reel inside an authored result cell. The native
## window owns input, paging, dismissal, and the grade effect after the reel.
static func play_result_cell(host: Node2D, area: Rect2, record: Dictionary, settled: Callable, category_name: String,
		is_fusion: bool, succeeded: bool, source_candidates: Array, settings: Dictionary, pack: RefCounted=null,
		layers_by_grade: Dictionary={}) -> bool:
	var card: Control = CARD.new()
	card.result_cell_illumination=true
	card.name = "CardRevealEffect"
	card.position = area.position
	card.size = area.size
	card.z_index = 1
	card.reduced_motion = bool(settings.get("reduced_motion", false))
	card.intensity_scale = clampf(float(settings.get("impact_intensity", 0.85)), 0.0, 1.5)
	card.detail_scale = 0.6 if OS.has_feature("mobile") or str(settings.get("effect_detail", "full")) == "low" else 1.0
	card.extra_lightning_seconds = 0.0 if is_fusion else CARD.DRAW_EXTRA_LIGHTNING_SECONDS
	card.open_at = 0.0
	card.reel_seconds = 3.0 if int(PROFILES.profile(str(record.get("grade", "일반"))).get("tier", 0)) >= 1 else 0.65
	var shuffled: Array = source_candidates.duplicate()
	shuffled.shuffle()
	var no_legacy: Array[Texture2D] = []
	card.configure(record,no_legacy,category_name,shuffled,pack if is_fusion else null,layers_by_grade)
	var upgraded: bool=is_fusion and not bool(record.get("pity_reward",false)) and bool(record.get("fusion_success",succeeded))
	var show_lightning: bool=(not is_fusion or upgraded) and not card.reduced_motion and card.intensity_scale>0.0
	var lightning: Node2D=NativeGradeFx.prepare_lightning(pack,card.grade,area.size if is_fusion else Vector2.ZERO) if show_lightning else null
	if lightning!=null:
		if is_fusion:card.reel_seconds=FUSION_SUCCESS_REEL_SECONDS
		lightning.position=area.size*0.5
		lightning.modulate.a=clampf(card.intensity_scale,0.0,1.0)
		card.face.get_parent().add_child(lightning)
	_mount_result_cell(host,card,settled,upgraded,lightning)
	return true

static func _mount_result_cell(host: Node2D, card: Control, settled: Callable, upgraded: bool, lightning: Node2D=null) -> void:
	# Leave missing slots out of the reel. Missing art never cancels the
	# original card-back, illumination, or native result timing.
	card.face.candidates = card.face.candidates.filter(func(candidate: Dictionary) -> bool: return candidate.artwork!=null)
	card.result_cell_illumination = true
	card.name_label.modulate.a = 0.0
	card.grade_label.modulate.a = 0.0
	card.seek(0.0, upgraded)
	# Fusion assembles the entire page before it joins the SceneTree.
	card.ready.connect(func() -> void:
		var motion: Tween = card.create_tween()
		card.set_meta(preload("res://scripts/ui/presentation_skip.gd").CLOCK,motion)
		var duration: float = card.reveal_at()
		motion.tween_method(card.seek.bind(upgraded), 0.0, duration, duration)
		if lightning!=null:
			motion.parallel().tween_callback(NativeGradeFx.play_lightning.bind(lightning)).set_delay(duration-CARD.CONFIRM_DELAY_SECONDS)
		motion.tween_callback(func() -> void:
			card.hide()
			if settled.is_valid(): settled.call()
			card.queue_free()), CONNECT_ONE_SHOT)
	host.add_child(card)

func present_showcase() -> void:
	# The old synthetic showcase has no awarded source card identities. Do
	# not substitute arbitrary originals or reuse its retired painted atlas.
	set_meta("source_showcase_status",{"ok":false,"status":"source_showcase_exact_card_identities_required"})
	push_warning("Original card showcase requires explicit source card identities; normal awarded-result presentation is unchanged.")

func layout_for(design: Vector2) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var portrait: bool = design.y > design.x
	for i: int in range(results.size()):
		if showcase:
			var c: Vector2 = Vector2(235+(i%2)*430,370+(i/2)*380) if portrait else Vector2(154+i*243,345)
			if portrait and i == 4:
				c.x = 450
			var s := Vector2(180,225) if portrait else Vector2(160,200)
			rects.append(Rect2(c-s*0.5,s))
		elif results.size() <= 2:
			var c := Vector2(design.x*0.5,design.y*0.48)
			if results.size() == 2:
				c.x += (-1 if i == 0 else 1)*design.x*0.2
			var s := Vector2(220,275) if portrait else Vector2(205,256)
			rects.append(Rect2(c-s*0.5,s))
		elif portrait:
			var s := Vector2(160,200)
			var c := Vector2(160+(i%3)*290,300+(i/3)*270)
			rects.append(Rect2(c-s*0.5,s))
		elif category == "마법인형":
			var s := Vector2(112,140)
			var c := Vector2(130+(i%6)*202,215+(i/6)*240)
			rects.append(Rect2(c-s*0.5,s))
		else:
			var s := Vector2(128,160)
			var c := Vector2(105+(i%5)*203,210+(i/5)*245)
			if i == 10:
				c = Vector2(1140,335)
			if category == "성물":
				s = Vector2(116,145)
				c.y += 6
			rects.append(Rect2(c-s*0.5,s))
	return rects

func _fit() -> void:
	if board == null:
		return
	var design := Vector2(900,1480) if size.y > size.x*1.1 else Vector2(1280,720)
	var factor: float = minf(size.x/design.x,size.y/design.y)
	board.size = design
	board.scale = Vector2(factor,factor)
	board.position = (size-design*factor)*0.5
	title_label.position = Vector2(20,64 if design.x > design.y else 80)
	title_label.size = Vector2(design.x-40,50)
	var rects: Array[Rect2] = layout_for(design)
	for i: int in range(cards.size()):
		cards[i].position = rects[i].position
		cards[i].size = rects[i].size
	var roomy_note: bool = showcase or design.y > design.x
	result_note.position = Vector2(30,design.y-(160 if roomy_note else 125))
	result_note.size = Vector2(design.x-60,54 if roomy_note else 32)
	for i: int in range(3):
		var button: Control = board.get_node(["PauseReveal","SkipReveal","ConfirmReveal"][i])
		button.position = Vector2(design.x*0.5-232+i*160,design.y-82)
		button.size = Vector2(144,46)
	queue_redraw()

func seek(value: float) -> void:
	clock = clampf(value,0,duration)
	for card: Control in cards:
		card.seek(clock,fusion and _card_upgraded(card))
	var complete: bool = _all_revealed()
	if showcase:
		result_note.text = "청색 · 적색 · 보라 · 금빛 · 에메랄드\n연출 비교 전용 · 카드 보상 없음"
	elif complete:
		result_note.text = "승급 성공" if fusion and upgrade else "합성 결과" if fusion else "카드를 획득했습니다"
		if fusion and results.size() > 1:
			var promoted: int = results.filter(func(entry: Dictionary) -> bool: return bool(entry.get("fusion_success", false)) and not bool(entry.get("pity_reward", false))).size()
			var attempts: int = results.filter(func(entry: Dictionary) -> bool: return not bool(entry.get("pity_reward", false))).size()
			result_note.text = "합성 %d회 · 승급 성공 %d회" % [attempts, promoted]
		if results.size() > 1 and bool(results.back().get("pity_reward",false)):
			result_note.text += " · 별도 카드: 누적 실패 보상"
	else:
		var waiting: int = cards.filter(func(card: Control) -> bool: return card.waiting_for_press).size()
		result_note.text = "카드를 눌러 뒤집어 주세요 · 남은 카드 %d장" % waiting if manual_reveal and waiting > 0 else "결과를 확인하고 있습니다."
	(board.get_node("ConfirmReveal") as Button).disabled = manual_reveal and not complete
	if clock >= duration:
		playing = false
	_refresh_transport()
	queue_redraw()

func _process(delta: float) -> void:
	if playing and not closing:
		if not cards.is_empty() and cards.all(func(card: Control) -> bool: return card.waiting_for_press):
			return
		var previous: float = clock
		seek(clock+minf(delta,0.08))
		if not silent:
			for i: int in range(cards.size()):
				if cards[i].waiting_for_press:
					continue
				var at: float = cards[i].lightning_at()
				if previous < at and clock >= at and not sound_played.has(i):
					sound_played[i] = true
					set_meta("source_card_impact_audio",{"status":"original_audio_not_supplied","legacy_audio_excluded":true})
			var promoted_card: Control = _first_upgraded_card()
			if fusion and promoted_card != null:
				var promotion_at: float = promoted_card.promotion_at()
				if previous < promotion_at and clock >= promotion_at and not sound_played.has("promotion"):
					sound_played["promotion"] = true
					set_meta("source_card_upgrade_audio",{"status":"original_audio_not_supplied","legacy_audio_excluded":true})

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("060b13"))
	var original_background: Dictionary=SourceSurfaces.resolve("reveal_background")
	var background: Texture2D=original_background.get("texture") as Texture2D
	var evidence: Dictionary=original_background.duplicate();evidence.erase("texture")
	set_meta("original_card_background",evidence)
	if background!=null:draw_texture_rect(background,Rect2(Vector2.ZERO,size),false)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.01,0.025,0.05,0.4))
	# Illumination is separate from smoke, card movement and surface discharges.
	if not reduced_motion:
		for card: Control in cards:
			var light: Color = card.light_color(fusion and _card_upgraded(card))
			if light.a > 0.0:
				draw_rect(Rect2(Vector2.ZERO,size),light)

func _refresh_transport() -> void:
	for card: Control in cards:
		card.set_sequence_playing(playing or clock>=duration)
	if pause_button != null:
		pause_button.text = "일시정지" if playing else "재생"
		pause_button.disabled = clock >= duration or cards.all(func(card: Control) -> bool: return card.waiting_for_press)

# A batch fusion carries a per-card result; a single fusion uses `upgrade`.
func _card_upgraded(card: Control) -> bool:
	var value: Variant = card.get("record")
	if value is Dictionary and (value as Dictionary).has("fusion_success"):
		return bool((value as Dictionary).get("fusion_success", false))
	return upgrade

func _first_upgraded_card() -> Control:
	for card: Control in cards:
		if _card_upgraded(card):
			return card
	return null

func _all_revealed() -> bool:
	return not cards.is_empty() and cards.all(func(card: Control) -> bool: return not card.waiting_for_press and clock >= card.reveal_at())

func _reveal_card(index: int) -> void:
	if closing or index < 0 or index >= cards.size():
		return
	var card: Control = cards[index]
	if not card.start_reveal(clock+0.05):
		return
	duration = maxf(duration,card.reveal_at()+2.5)
	playing = true
	seek(clock)

func _reveal_all_or_skip() -> void:
	if not manual_reveal:
		skip_to_result()
		return
	for i: int in range(cards.size()):
		_reveal_card(i)

func skip_to_result() -> void:
	# Only an explicit action reveals pending cards; advancing time never does.
	for card: Control in cards:
		if card.start_reveal(clock):
			duration = maxf(duration,card.reveal_at()+2.5)
	playing = false
	sound_player.stop()
	seek(duration)

func close_reveal() -> void:
	if closing:
		return
	closing = true
	hide()
	playing = false
	sound_player.stop()
	if not emitted:
		emitted = true
		finished.emit()
	queue_free()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_reveal()
		accept_event()
	elif event is InputEventScreenTouch or event is InputEventMouseButton:
		accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	# A transport Button may own keyboard focus after it is clicked.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_reveal()
		get_viewport().set_input_as_handled()
