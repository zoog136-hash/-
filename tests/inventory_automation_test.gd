extends SceneTree
const AUTO = preload("res://scripts/warehouse/inventory_automation.gd")
const STORAGE = preload("res://scripts/warehouse/local_warehouse.gd")
var failures: Array[String] = []
var checks: int = 0
class FakeHud extends Node:
	func refresh_inventory(_v: Dictionary) -> void: pass
	func append_log(_v: String) -> void: pass
	func show_message(_v: String) -> void: pass
class Host extends Node:
	var inventory: Dictionary = {"HP 물약":250,"수정 단검":3,"귀속품":2,"퀘스트":1}
	var item_instances: Dictionary = {"a":{"name":"수정 단검","level":5,"element":"water"},"b":{"name":"수정 단검","level":9,"element":"fire"},"c":{"name":"수정 단검","level":0}}
	var equipped_items: Dictionary = {"weapon":{"instance_id":"a"}}
	var ui_preferences: Dictionary = {"item_locks":{}}
	var loot_catalog: Dictionary = {"by_name":{"HP 물약":{"name":"HP 물약","slot":"consumable","grade":"일반","source_item_class_id":9001},"수정 단검":{"name":"수정 단검","slot":"weapon","grade":"고급","source_item_class_id":9002},"귀속품":{"name":"귀속품","slot":"consumable","grade":"일반","bound":true,"source_item_class_id":9003},"퀘스트":{"name":"퀘스트","slot":"consumable","grade":"일반","quest_item":true,"source_item_class_id":9004}}}
	# Sales are priced by the original BuyList only (audit #1539:
	# MerchantGoods DialogActionTypeID 2 × ItemClass.Cost × Percentage); the
	# fixture rows keep the earlier unit amounts (40 / 200).
	var source_shop = preload("res://tests/buy_list_fixture523.gd").new({9001:40,9002:200,9003:40,9004:40,9005:200,9006:40,9007:200})
	var gold: int = 10000
	var warehouse = STORAGE.new()
	var hud = FakeHud.new()
	var fail_write: bool = false
	var writes: int = 0
	var saved: Dictionary = {}
	var automation
	var reenter: bool = false
	func _find_catalog_item_record(item: String) -> Dictionary: return loot_catalog.by_name.get(item,{})
	func _enhancement_kind_for_record(record: Dictionary) -> String: return "weapon" if record.get("slot","") == "weapon" else ""
	func _item_locked(item: String, id: String) -> bool: return ui_preferences.item_locks.get(item+("@@@"+id if id != "" else ""),false)
	func _update_hud(_by: String = "outside") -> void: pass
	func publish_bag_change_hud(by: String = "outside") -> void: _update_hud(by)
	func _save_game(_quiet: bool, staged: Dictionary = {}) -> Error:
		writes += 1
		if fail_write: return ERR_CANT_CREATE
		if reenter:
			reenter = false
			assert(not automation.execute("sell","wrong").get("ok",false))
		saved = staged.duplicate(true)
		return OK
	func snapshot() -> String: return JSON.stringify([inventory,item_instances,warehouse.snapshot(),gold,automation.state])
## Rules of an earlier version sell what they sold and wait for the player's
## answer with the rest; a list started from empty needs none.
func _consent() -> void:
	var host := Host.new()
	var service = AUTO.new()
	host.automation = service
	service.configure(host)
	check(not AUTO.valid({"sell_confirmed":1}) and AUTO.valid({"sell_confirmed":true}),"the answer is a boolean")
	check(service.sale_confirmed() and service.set_target("deposit","HP 물약","",true).ok and not service.state.has("sell_confirmed"),"a deposit rule asks and answers nothing")
	check(service.set_target("sell","HP 물약","",true,50).ok and service.state.sell_confirmed == true,"the first sale rule is the answer")
	var older: Dictionary = service.state.duplicate(true)
	older.erase("sell_confirmed")
	service.restore(JSON.parse_string(JSON.stringify(older)))
	check(not service.sale_confirmed() and not service.state.has("sell_confirmed"),"older rules have none")
	check(service.set_target("sell","수정 단검","c",true).ok and not service.sale_confirmed(),"and a new rule beside them gives none")
	var question: Dictionary = service.sale_question()
	check(question.ok and question.rows.size() == 2 and question.rows[0].held == 250 and question.rows[0].quantity == 200 and question.payment == question.rows[0].payment+question.rows[1].payment and question.payment > 0,"the question carries the real plan: %s" % [question])
	var plan: Dictionary = service.preview("sell")
	check(plan.ok and plan.payment == question.payment and plan.skipped.is_empty(),"items it already sold keep selling")
	check(not service.confirm_sale([]).ok and not service.sale_confirmed(),"another list than the one shown is refused")
	host.fail_write = true
	check(not service.confirm_sale(question.rules).ok and not service.sale_confirmed(),"a failed save is no answer")
	host.fail_write = false
	check(service.confirm_sale(question.rules).ok and service.sale_confirmed() and host.saved.inventory_automation.sell_confirmed == true,"판매 시작 is saved")
	service.restore(older)
	check(service.clear("sell").ok and not service.state.has("sell_confirmed") and service.set_target("sell","HP 물약","",true).ok and service.sale_confirmed(),"a list cleared and filled again counts as new")
	host.hud.free()
	host.free()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: failures.append(label); printerr("AUTO_FAIL: "+label)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	var host := Host.new()
	var service = AUTO.new()
	host.automation = service
	service.configure(host)
	_consent()
	check(AUTO.valid({}),"legacy missing state defaults empty")
	for malformed: Variant in [null,{"version":2},{"sell":"all"},{"sell":[{"name":"HP 물약","identity":"x","keep":-1}]},{"sell":[{"name":"HP 물약","identity":"x","keep":1.5}]}]: check(not AUTO.valid(malformed),"malformed state rejected")
	check(not service.set_target("sell","귀속품","",true).ok,"bound sale denied")
	check(not service.set_target("sell","퀘스트","",true).ok,"quest sale denied")
	check(not service.set_target("deposit","수정 단검","a",true).ok,"equipped storage denied")
	check(not service.set_target("sell","수정 단검","",true).ok,"physical selection needs exact ID")
	check(service.set_target("deposit","수정 단검","b",true).ok,"select exact enchanted equipment")
	check(service.set_target("deposit","HP 물약","",true,7).ok,"select stack and retention")
	service.restore(JSON.parse_string(JSON.stringify(service.state)))
	host.item_instances = JSON.parse_string(JSON.stringify(host.item_instances))
	host.warehouse.stacks["HP 물약"] = STORAGE.MAX_STORED - 1
	check(not service.preview("deposit").ok,"warehouse save quantity ceiling rejects without loss")
	host.warehouse.stacks.clear()
	var before: String = host.snapshot()
	var plan: Dictionary = service.preview("deposit")
	check(plan.ok and plan.cart.size() == 2 and plan.cart[1].quantity == 243,"cart takes a stack above 99 at once")
	check(host.snapshot() == before,"preview and cancellation never mutate")
	host.fail_write = true
	check(not service.execute("deposit",plan.stamp).ok and host.snapshot() == before,"disk failure preserves inventory storage gold settings")
	host.fail_write = false
	var result: Dictionary = service.execute("deposit",plan.stamp)
	check(result.ok and host.inventory["HP 물약"] == 7 and host.warehouse.stacks["HP 물약"] == 243,"atomic storage after successful write")
	check(host.warehouse.instances.b.level == 9 and host.warehouse.instances.b.element == "fire" and not host.item_instances.has("b") and host.item_instances.has("a"),"exact ID enchant element retained")
	check(host.saved.inventory == host.inventory and host.saved.warehouse == host.warehouse.snapshot() and host.saved.gold == host.gold,"one persisted override matches published state")
	check(not service.execute("deposit",plan.stamp).ok,"repeated old confirmation cannot duplicate")
	check(not service.contains("deposit","수정 단검","b"),"consumed equipment target removed")
	check(service.contains("deposit","HP 물약",""),"stack target retained")
	check(service.set_target("sell","HP 물약","",true,2).ok,"select sale")
	plan = service.preview("sell")
	host.ui_preferences.item_locks["HP 물약"] = true
	check(not service.execute("sell",plan.stamp).ok,"lock after confirmation invalidates cart")
	check(service.preview("sell").cart.is_empty(),"locked target is skipped")
	host.ui_preferences.item_locks.clear()
	plan = service.preview("sell")
	host.gold += 1
	check(not service.execute("sell",plan.stamp).ok,"wallet change invalidates quote")
	plan = service.preview("sell")
	var wallet_before: int = host.gold
	host.reenter = true
	check(service.execute("sell",plan.stamp).ok and host.inventory["HP 물약"] == 2 and host.gold == wallet_before+int(plan.payment),"sale uses authoritative current price and respects retention")
	host.inventory["HP 물약"] = 2000002
	wallet_before = host.gold
	var sales: int = host.writes
	plan = service.preview("sell")
	check(plan.ok and int(plan.payment) == 2000000*40 and service.execute("sell",plan.stamp).ok and host.inventory["HP 물약"] == 2 and host.gold == wallet_before+2000000*40 and host.writes == sales+1,"automatic selling takes 2,000,000 at once in one save")
	host.inventory["HP 물약"] = 99999999
	check(service.set_target("sell","HP 물약","",true,5000000).ok,"keeping 5,000,000 is accepted")
	service.restore(JSON.parse_string(JSON.stringify(host.saved[AUTO.KEY])))
	check(service.state.sell.any(func(rule: Dictionary) -> bool: return rule.name == "HP 물약" and rule.keep == 5000000),"keeping 5,000,000 survives the save")
	plan = service.preview("sell")
	check(plan.ok and service.execute("sell",plan.stamp).ok and host.inventory["HP 물약"] == 5000000,"automatic selling keeps 5,000,000 of 99,999,999")
	check(not service.set_target("sell","HP 물약","",true,STORAGE.MAX_STORED+1).ok and service.set_target("sell","HP 물약","",true,2).ok,"a keep count the save cannot hold exactly is refused")
	host.inventory["HP 물약"] = 2
	check(service.set_target("sell","수정 단검","c",true).ok,"exact sale gear target")
	host.item_instances.c.level = 1
	check(service.preview("sell").cart.is_empty(),"changed equipment metadata requires re-selection")
	# The original BuyList rows are Enchant 0: a +1 item is not bought.
	check(not service.set_target("sell","수정 단검","c",true).ok,"enchanted gear is not an original sale target")
	host.item_instances.c.level = 0
	check(service.set_target("sell","수정 단검","c",true).ok,"review changed gear")
	plan = service.preview("sell")
	host.equipped_items["other"] = {"instance_id":"c"}
	check(not service.execute("sell",plan.stamp).ok and service.preview("sell").cart.is_empty(),"newly equipped gear cannot be sold")
	host.equipped_items.erase("other")
	host.ui_preferences.item_locks["수정 단검"] = true
	check(service.preview("sell").cart.is_empty(),"name-level gear lock protects exact target")
	host.ui_preferences.item_locks.clear()
	host.gold = 9000000000000000000
	before = host.snapshot()
	check(not service.preview("sell").ok and host.snapshot() == before,"wallet overflow fails entire cart without mutation")
	host.gold = 100
	plan = service.preview("sell")
	check(service.execute("sell",plan.stamp).ok and not host.item_instances.has("c") and host.item_instances.has("a"),"only chosen physical item sold")
	var roundtrip = AUTO.new()
	roundtrip.restore(JSON.parse_string(JSON.stringify(service.state)))
	check(JSON.stringify(roundtrip.state) == JSON.stringify(service.state),"JSON roundtrip preserves selected targets")
	var preserved: String = JSON.stringify(service.state)
	host.fail_write = true
	check(not service.clear("deposit").ok and JSON.stringify(service.state) == preserved,"setting clear failure preserves targets")
	check(not service.set_target("sell","HP 물약","",true).ok and JSON.stringify(service.state) == preserved,"setting write failure preserves previous state")
	host.hud.free()
	host.free()
	print("INVENTORY_AUTOMATION: %d checks, %d failures" % [checks,failures.size()])
	quit(0 if failures.is_empty() else 1)
