extends SceneTree
## The HUD wallet (UI/Main/Hud_PayLayout.csb: Text_Money 110x20 and
## Text_Jewel 85x20, font_B 17, left aligned, one line; the Btn_Info arrow
## icon to their right) with short, medium and long balances on actual Main
## with the private UI pack (--source523-pack), at the window size the test
## runs in (2000x897 under xvfb-run for the screenshots).
## For each adena and diamond amount it records the drawn text, its width
## against the authored box, and whether the text reaches the arrow icon.
## From 1억 up the wallet uses its short form (WALLET.hud_amount, the user's
## decision 2026-12-22, not from the original): "29억9999만9000" reached 20.4
## canvas px into the arrow and diamond "9억9999만9999" ran 18.1 px over its
## box before. Every amount must now draw in one line, whole, inside its box
## and clear of the arrow; the bag keeps the full amount.
## `-- --wallet-capture-dir=<dir>` writes the wallet strip as PNG (original
## pack pixels: keep them out of the repository).
const QA=preload("res://tests/qa_class_selection.gd")
const PRESENCE=preload("res://tests/pack_presence.gd")
const WALLET=preload("res://scripts/ui/original_ui/source_main_wallet_bindings.gd")
const METRICS=preload("res://scripts/ui/original_ui/source_font_metrics.gd")
const AMOUNT=preload("res://scripts/ui/korean_amount.gd")
const GOLD_AMOUNTS: Array[int]=[0,999,12345,1234567,99999999,100000000,100010000,2999999000,3000000000,9999999999]
const DIAMOND_AMOUNTS: Array[int]=[0,120,99999,99999999,999999999]
## The short form (pack-free): below 1억 exact, from 1억 up rounded down to 만,
## a zero 만 part dropped and the 만 part never padded.
const SHORT: Dictionary={0:"0",9999:"9,999",99999999:"9999만9999",100000000:"1억",100009999:"1억",100010000:"1억1만",
	2999999000:"29억9999만",3000000000:"30억",3000009999:"30억",3001230000:"30억123만",9999999999:"99억9999만",999999999:"9억9999만"}
## Btn_Info's Normal/Icon (the arrow) in Hud_PayLayout.
const ARROW_ICON: int=1700
var checks: int=0
var failures: Array[String]=[]
var evidence: Dictionary={}
var world: Node
var capture_dir: String=""

func check(ok: bool, label: String) -> bool:
	checks+=1
	if not ok:
		failures.append(label)
		printerr("HUD_WALLET_LONG_AMOUNT_FAIL: ",label)
	return ok

func _initialize() -> void: call_deferred("run")

func frames(count: int) -> void:
	for i: int in range(count):await process_frame

func label_of(scene: Node2D, offset: int) -> Node2D:
	var node: Node=scene.source_nodes.get(offset)
	if node==null:return null
	if node.has_meta("source_text"):return node.get_meta("source_text")
	return node as Node2D

## The drawn text's rectangle on the canvas (first line, whole-pixel advances).
static func text_rect(label: Node2D) -> Rect2:
	var placements: Array=label.line_placements()
	var block: Rect2=label.source_block()
	if placements.is_empty():return Rect2()
	var width: float=METRICS.width(label.original_font,str(placements[0].text),int(label.original_options.fontSize))
	var local:=Rect2(float(placements[0].x),block.position.y,width,block.size.y)
	return label.get_global_transform_with_canvas()*local

static func box_rect(label: Node2D) -> Rect2:
	return label.get_global_transform_with_canvas()*label.source_block()

## The arrow's drawn rectangle: the Sprite2D under Btn_Info/Normal/Icon.
static func node_rect(node: Node) -> Rect2:
	if node==null:return Rect2()
	var sprites: Array=[node] if node is Sprite2D else node.find_children("*","Sprite2D",true,false)
	for sprite: Variant in sprites:
		if sprite is Sprite2D and (sprite as Sprite2D).texture!=null:return (sprite as Sprite2D).get_global_transform_with_canvas()*(sprite as Sprite2D).get_rect()
	return Rect2()

func capture(name: String, area: Rect2) -> void:
	# frame_post_draw is never emitted under --headless: check first, then wait.
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	# Canvas units to the viewport texture's pixels.
	var scale: Vector2=Vector2(image.get_size())/root.get_visible_rect().size
	var grown: Rect2=area.grow(24.0)
	var crop:=Rect2i(Rect2(grown.position*scale,grown.size*scale)).intersection(Rect2i(Vector2i.ZERO,image.get_size()))
	DirAccess.make_dir_recursive_absolute(capture_dir)
	image.get_region(crop).save_png(capture_dir.path_join(name+".png"))

func measure(kind: String, amount: int, scene: Node2D, offset: int) -> Dictionary:
	if kind=="gold":world.gold=amount
	else:world.inventory["다이아"]=amount
	world._update_hud()
	await frames(3)
	var label: Node2D=label_of(scene,offset)
	if not check(label!=null and label.original_font!=null,"%s text node" % kind):return {}
	var arrow: Rect2=node_rect(scene.source_nodes.get(ARROW_ICON))
	if arrow.size==Vector2.ZERO:arrow=node_rect(scene.source_nodes.get(1276))
	var text: Rect2=text_rect(label)
	var box: Rect2=box_rect(label)
	var lines: Array=[]
	for placement: Dictionary in label.line_placements():lines.append(str(placement.text))
	var row: Dictionary={"amount":amount,"expected":WALLET.hud_amount(amount),"drawn_lines":lines,"arrow_node":str(scene.source_nodes.get(ARROW_ICON)),"text":str(label.original_options.text),"text_px":[snappedf(text.position.x,0.1),snappedf(text.end.x,0.1)],
		"box_px":[snappedf(box.position.x,0.1),snappedf(box.end.x,0.1)],"arrow_left_px":snappedf(arrow.position.x,0.1) if arrow.size!=Vector2.ZERO else null,
		"over_box_px":snappedf(maxf(0.0,text.end.x-box.end.x),0.1),"over_arrow_px":snappedf(maxf(0.0,text.end.x-arrow.position.x),0.1) if arrow.size!=Vector2.ZERO and text.intersects(arrow) else 0.0}
	await capture("%s_%d" % [kind,amount],text.merge(arrow) if arrow.size!=Vector2.ZERO else text)
	return row

func finish(mounted: bool) -> void:
	var result: Dictionary={"checks":checks,"failures":failures,"mounted":mounted,"evidence":evidence}
	print("HUD_WALLET_LONG_AMOUNT_RESULT ",JSON.stringify(PRESENCE.partial(result,mounted,"the original HUD wallet on actual Main")))
	if is_instance_valid(world):world.queue_free()
	await frames(2)
	quit(0 if failures.is_empty() else 1)

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--wallet-capture-dir="):capture_dir=arg.trim_prefix("--wallet-capture-dir=")
	for value: int in SHORT:
		check(WALLET.hud_amount(value)==SHORT[value],"HUD short form %d -> %s (got %s)" % [value,SHORT[value],WALLET.hud_amount(value)])
	check(AMOUNT.full(2999999000)=="29억9999만9000","the shared formatter keeps the full amount for every other window")
	world=load("res://Main.tscn").instantiate()
	root.add_child(world)
	if not check(QA.enter_game(world),"actual Main entry"):
		await finish(false)
		return
	await QA.wait_for_aden_source(self,world)
	world.save_timer=-100000
	var controller: Object=world.hud.get("original_main_ui_controller")
	var scene: Node2D=controller.get("_wallet_scene") if is_instance_valid(controller) else null
	if not is_instance_valid(scene):
		await finish(false)
		return
	await frames(30)
	evidence["viewport"]=str(root.get_visible_rect().size)
	evidence["window"]=str(DisplayServer.window_get_size())
	var arrow_node: Node=scene.source_nodes.get(ARROW_ICON)
	evidence["arrow"]=str(arrow_node)+" "+(str(arrow_node.get_class()) if arrow_node!=null else "")
	var gold_rows: Array=[]
	for amount: int in GOLD_AMOUNTS:gold_rows.append(await measure("gold",amount,scene,WALLET.GOLD_TEXT))
	var diamond_rows: Array=[]
	for amount: int in DIAMOND_AMOUNTS:diamond_rows.append(await measure("diamond",amount,scene,WALLET.JEWEL_TEXT))
	evidence["gold"]=gold_rows
	evidence["diamond"]=diamond_rows
	for row: Dictionary in gold_rows+diamond_rows:
		if row.is_empty():continue
		check(str(row.text)==str(row.expected),"%d: the wallet shows the HUD form %s (%s)" % [int(row.amount),str(row.expected),str(row)])
		check(row.drawn_lines.size()==1 and str(row.drawn_lines[0])==str(row.text),"%s: drawn whole in one line (%s)" % [str(row.text),str(row)])
		check(float(row.over_box_px)==0.0,"%s: the amount stays inside its box (%s)" % [str(row.text),str(row)])
		check(float(row.over_arrow_px)==0.0,"%s: the amount does not reach the arrow (%s)" % [str(row.text),str(row)])
	# Only the HUD wallet is shortened: the bag header keeps the full amount.
	world.gold=2999999000
	world._update_hud()
	await frames(3)
	var bag: Object=world.hud.get("lineage_inventory_ui")
	if is_instance_valid(bag):check(bag.call("_format_number",world.gold)=="29억9999만9000","the bag keeps the full amount")
	check(int(world.gold)==2999999000,"the stored adena is unchanged")
	await finish(true)
