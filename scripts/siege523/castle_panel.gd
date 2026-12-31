extends "res://scripts/ai_users/ai_user_panel.gd"
## 성 관리: what a castle gives its holder. The client's own screens for
## it (SiegeManage_*) are not in the 523 UI pack, so this page uses plain
## controls; pictures, rows, prices and places are the original ones.
const SHOP = preload("res://scripts/siege523/castle_shop.gd")
const IMAGES = preload("res://scripts/ui/source523_image_assets.gd")
var castle: int = 3

func configure(owner: Node, host: ScrollContainer = null) -> void:
	super.configure(owner,host)
	name = "KentCastlePanel"

func refresh() -> void:
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()
	var war: Object = service().castle_war(castle) if service() != null else null
	var now: Dictionary = war.status() if war != null else {"ok":false,"reason":"AI 유저 기능을 불러오지 못했습니다"}
	if not now.ok:
		_label(str(now.reason),body,14,UI.GOLD)
		return
	var mine: bool = war.owned()
	var head := HBoxContainer.new()
	body.add_child(head)
	_picture(int(war.plan.mark),Vector2(40,40),head)
	_label("%s · 소유 %s 혈맹" % [war.title() if mine else now.name,now.owner],head,17,UI.GOLD)
	if mine: _label("연속 수성 %d회 · 다음 공성 %s" % [now.defended,"진행 중" if now.running else war.RULES.clock(now.next)+" 뒤"],body)
	else: _label("%s을 차지하면 아래 혜택을 쓸 수 있습니다." % now.name,body,14,UI.MUTED)
	var lord: Dictionary = war.rules().get("lord",{})
	if lord.size() == 2:
		_label("성주의 위엄",body,15,UI.GOLD)
		_label("PvP 대미지 리덕션 +%d · PvP 근거리 대미지 +%d · %s을 가진 동안 (AI 유저와 싸울 때 적용 · 성이 여럿이어도 한 번)" % [lord.pvp_damage_reduction,lord.pvp_melee_damage,now.name],body,13,UI.MUTED)
	_label("내성",body,15,UI.GOLD)
	_label("창고지기, 상인, 복구의 신녀가 있습니다. "+{3:"성 던전 텔레포터 콜슨에게서 켄트 성 던전으로 갈 수 있습니다(70레벨, 100,000 아데나).",54:"근위병 핸슨에게서 기란 성 던전으로 갈 수 있습니다.",68:"근위병 제이엠에게서 아덴 성 던전으로 갈 수 있습니다."}[castle],body,13,UI.MUTED)
	if mine:
		_button("내성으로 이동 (무료)","CastleInner",body,func() -> void:
			var problem: String = war.inner_problem()
			if not problem.is_empty():
				hud.show_message(problem)
				return
			var owner: Node = hud
			hud._close_workspace()
			var moved: Dictionary = await war.enter_inner()
			if is_instance_valid(owner): owner.show_message(str(moved.reason)))
	_label("%s의 전리품 · 하루 1회씩(자정 초기화)" % now.name,body,15,UI.GOLD)
	for offer: int in SHOP.CASTLES[castle]: _offer(offer,mine)
	_label("전쟁 수입: 공성에서 이기면 이번 공성에 낸 아데나(선포·이동 비용)를 돌려받습니다. 명예 코인은 돌려받지 않습니다. 공성 중에는 전리품을 살 수 없고, 공성 지역에서는 일부 상점 품목도 살 수 없습니다.",body,12,UI.MUTED)

func _picture(asset: int, extent: Vector2, parent: Node) -> void:
	var found: Dictionary = IMAGES.resolve_asset(asset)
	if not found.get("texture") is Texture2D: return
	var picture := TextureRect.new()
	picture.texture = found.texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size = extent
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(picture)

func _offer(id: int, mine: bool) -> void:
	var shop: RefCounted = hud.get_parent().source_shop
	var offer: Dictionary = shop.catalog.market_offer(id) if shop.catalog != null and shop.catalog.available() else {}
	if offer.is_empty(): return
	var line := HBoxContainer.new()
	body.add_child(line)
	_picture(int(offer.purchase.get("AssetID",0)),Vector2(72,72),line)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(column)
	_label(str(offer.name),column)
	var price: Dictionary = shop.catalog.payment_quote(id,1)
	var cost: String = "%d 다이아" % int(price.get("total",0))
	if not mine:
		_label(cost,column,13,UI.MUTED)
		return
	var quote: Dictionary = shop.quote(id)
	if not quote.ok:
		_label("%s · %s" % [cost,"오늘은 이미 구매했습니다" if str(quote.reason).contains("한도") else quote.reason],column,13,UI.MUTED)
		return
	_button("구매 · "+cost,"CastleOffer_%d" % id,column,func() -> void:
		hud.confirm_source_action(str(offer.name),"%s\n차감: %s" % [offer.name,cost],"구매",func(_count: int) -> void:
			var result: Dictionary = shop.buy(id,1,shop.Delivery.BAG_OR_BOX)
			# The runtime's own words: they name the 보관함 when the bag is full.
			hud.show_message(str(result.get("reason","구매했습니다")))
			hud.get_parent()._update_hud("castle_panel._offer")
			hud.refresh_inventory(hud.get_parent().inventory)
			if is_inside_tree(): refresh()))
