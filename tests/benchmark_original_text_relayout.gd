extends SceneTree
## Original Text relayout/draw cost (user 2026-12-08 alignment pass must not
## regress performance). 400 source_text labels (names, numbers, 3-line
## descriptions, outlined titles) with the original font from the pack
## (-- --font=<pack>/ui/originals/UI/Font/font_B.ttf); every frame each label
## gets a new value through set_source_text (the HUD/list update path), so it
## re-validates and redraws. Reports usec per frame for the update loop and the
## whole frame (update + canvas redraw) over 240 frames.
const SourceText = preload("res://scripts/ui/original_ui/source_text.gd")
var labels: Array = []
func _initialize() -> void: call_deferred("run")
func arg(key: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="): return a.get_slice("=", 1)
	return ""
func run() -> void:
	var font := FontFile.new()
	font.data = FileAccess.get_file_as_bytes(arg("font"))
	font.allow_system_fallback = false
	if font.get_supported_chars().is_empty():
		print("TEXT_RELAYOUT_BENCH_RESULT ", JSON.stringify({"result":"SKIPPED"})); quit(0); return
	root.size = Vector2i(1280, 720)
	var kinds := [
		{"text":"용사의 장검","size":Vector2(160,20),"custom":false,"h":0,"anchor":[0.5,0.5],"outline":false},
		{"text":"1,234,567","size":Vector2(90,18),"custom":false,"h":2,"anchor":[1.0,0.5],"outline":false},
		{"text":"공격력 +3\n명중 +2\n대미지 감소 +1","size":Vector2(220,60),"custom":true,"h":0,"anchor":[0.0,1.0],"outline":false},
		{"text":"강화","size":Vector2(80,24),"custom":true,"h":1,"anchor":[0.5,0.5],"outline":true}]
	for index: int in 400:
		var k: Dictionary = kinds[index % kinds.size()]
		var label := SourceText.new()
		var options := {"_type":"TextOptions","text":k.text,"fontSize":16,"isCustomSize":k.custom,"hAlignment":k.h,"vAlignment":1,
			"shadowEnabled":false,"shadowOffsetX":2.0,"shadowOffsetY":-2.0,"shadowColor":[255,0,0,0],
			"outlineEnabled":k.outline,"outlineSize":1,"outlineColor":[255,0,0,0],
			"widgetOptions":{"anchorPoint":k.anchor,"ignoreSize":false}}
		var configured: Dictionary = label.configure(font, options, k.size)
		if not configured.ok: print("configure failed ", configured); quit(1); return
		label.position = Vector2(40 + (index % 5) * 240, 40 + (index / 5) * 8)
		root.add_child(label)
		labels.append([label, k.text])
	for i: int in 30: await process_frame
	var update_total: int = 0
	var frame_total: int = 0
	var frames: int = 240
	var last: int = Time.get_ticks_usec()
	for frame: int in frames:
		var started: int = Time.get_ticks_usec()
		for entry: Array in labels:
			var label = entry[0]
			label.set_source_text(str(entry[1]).replace("1", str(frame % 10)) if frame % 2 == 0 else str(entry[1]))
		update_total += Time.get_ticks_usec() - started
		await process_frame
		var now: int = Time.get_ticks_usec()
		frame_total += now - last
		last = now
	print("TEXT_RELAYOUT_BENCH_RESULT ", JSON.stringify({"labels":labels.size(),"frames":frames,"update_usec_per_frame":update_total / frames,"frame_usec_per_frame":frame_total / frames}))
	quit(0)
