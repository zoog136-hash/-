extends SceneTree
## No-pack unit contract with synthetic fixtures (not original-resource
## evidence): (a) the warehouse gate reads an original wallet record's
## ItemClass.IsStorable; (b) the boot relic unlock row is accepted by the
## awakening supply only when its source_item equals the original row.
const GATE=preload("res://scripts/warehouse/original_storable_gate.gd")
const CURRENCY=preload("res://scripts/loot/currency_drops.gd")
const SUPPLY=preload("res://scripts/cards/native_awakening_supply.gd")
var checks: int=0
var failures: Array[String]=[]

func check(ok: bool,label: String) -> void:
	checks+=1
	print("ORIGINAL_STORABLE_RELIC_UNLOCK_CHECK ",checks," ",label," ",ok)
	if not ok:failures.append(label)

func _initialize() -> void:
	# (a) Synthetic ItemClass rows: 3252 not storable, 3631 storable.
	var rows: Dictionary={3252:{"ID":3252,"IsStorable":false},3631:{"ID":3631,"IsStorable":true}}
	var fixture: Callable=func(id: int) -> Dictionary: return rows.get(id,{})
	var absent: Callable=func(_id: int) -> Dictionary: return {}
	var blocked_wallet: Dictionary=CURRENCY.wallet_record("마법인형 제작 코인")
	var storable_wallet: Dictionary=CURRENCY.wallet_record("명예 코인")
	check(blocked_wallet.get("source_wallet_item_class_id")==3252 and blocked_wallet.get("source")=="original_wallet","wallet record names original 3252")
	check(GATE.deposit_blocked(blocked_wallet,fixture),"wallet with IsStorable=false is blocked")
	check(not GATE.deposit_blocked(storable_wallet,fixture),"wallet with IsStorable=true is not blocked")
	var legacy_wallet: Dictionary=blocked_wallet.duplicate();legacy_wallet.erase("source_wallet_item_class_id")
	check(GATE.item_class_id(legacy_wallet)==3252 and GATE.deposit_blocked(legacy_wallet,fixture),"original_wallet without the id field resolves through WALLET_ITEM_CLASS_IDS")
	check(not GATE.deposit_blocked(blocked_wallet,absent),"without original definitions no storage value is invented")
	check(not GATE.deposit_blocked(CURRENCY.wallet_record("다이아"),fixture),"intangible wallet has no ItemClass row to gate")
	check(not GATE.deposit_blocked({"name":"마법인형 제작 코인"},fixture) and not GATE.deposit_blocked(null,fixture),"a record without original wallet identity is not gated here")
	# (b) Synthetic relic unlock rows (same shape as native_relic_unlock_item.record()).
	var original: Dictionary={"ID":365748,"Name":"fixture","GradeID":4,"IsStorable":false,"IsDroppable":false,"MaxStackAmount":1}
	var unlock: Dictionary={"name":"fixture unlock","source":"lineagem_patch523","source_snapshot":"patch523","source_item_class_id":365748,"sourceId":"m523:item:365748","type":"소모품","slot":"consumable","grade":"영웅","source_grade_id":4,"weight":1,"stackable":true,"droppable":false,"storable":false,"sellable":false,"source_item":original.duplicate(true),"desc":"fixture","source_image_status":"original_icon_not_installed"}
	var current: Dictionary={"sourceId":"m523:item:365748","source_item":original.duplicate(true)}
	var same: Dictionary=SUPPLY.relic_unlock_source_diff(unlock.duplicate(true),unlock,current)
	check(same.accepted and same.diff.is_empty(),"identical source_item row is accepted")
	var other_original: Dictionary=unlock.duplicate(true);other_original.source_item.IsStorable=true;other_original.storable=true
	var refused: Dictionary=SUPPLY.relic_unlock_source_diff(other_original,other_original,current)
	print("RELIC_UNLOCK_SOURCE_DIFF ",JSON.stringify(refused.diff))
	check(not refused.accepted and refused.diff.has("source_item.IsStorable") and refused.diff.has("derived.storable"),"row whose source_item differs from the original is rejected with the field named")
	var edited: Dictionary=unlock.duplicate(true);edited.weight=0
	var edited_result: Dictionary=SUPPLY.relic_unlock_source_diff(edited,unlock,current)
	print("RELIC_UNLOCK_SOURCE_DIFF ",JSON.stringify(edited_result.diff))
	check(not edited_result.accepted and edited_result.diff.keys()==["record.weight"],"self-made row differing from native_relic_unlock_item.record() is rejected")
	var extra: Dictionary=unlock.duplicate(true);extra["storable_override"]=true
	check(not SUPPLY.relic_unlock_source_diff(extra,unlock,current).accepted,"extra self-made field is rejected")
	check(not SUPPLY.relic_unlock_source_diff(unlock,unlock,{"source_item":{}}).accepted and not SUPPLY.relic_unlock_source_diff(unlock,{},current).accepted,"missing original or unlock record never accepts")
	print("ORIGINAL_STORABLE_RELIC_UNLOCK_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"scope":"SYNTHETIC_FIXTURE_UNIT; not original-resource evidence"}))
	quit(0 if failures.is_empty() else 1)
