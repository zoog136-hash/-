extends SceneTree
## Receipt boundaries. Real touch/settlement coverage: schedule_report_main_test.
const REPORT = preload("res://scripts/warehouse/schedule_report.gd")
var failures: Array[String] = []
var count := 0
func check(ok: bool, label: String) -> void:
	count += 1
	if not ok: failures.append(label)

func _initialize() -> void:
	var journal := REPORT.new()
	var moved := {"ok":true,"code":"READY","currency_id":1,"price":11000}
	journal.arrived(1,"a","b",moved,11000)
	moved.code="MOVED"
	moved.saved=false
	journal.arrived(2,"a","b",moved,11000)
	journal.step(3,"cancel",{"report":"CancelByUserInput"})
	check(journal.events.is_empty() and not journal.active,"no quote, uncommitted trip or ordinary AUTO")
	moved.saved=true
	journal.arrived(4,"a","b",moved,10000)
	check(journal.events[0].adena==0,"do not convert an unrelated wallet delta to a fee")
	journal.reset()
	moved.currency_id=4
	journal.arrived(5,"a","b",moved,11000)
	check(journal.events[0].adena==0,"no false Adena charge for other currencies")
	journal.reset()
	moved.currency_id=1
	journal.arrived(6,"a","b",moved,11000)
	check(journal.events.size()==2 and journal.events[0].adena==-11000 and journal.events[1].adena==0,"exact posted entry")
	var order := {"kind":"merchant","status":"pending","offer_id":7,"payment":{"unit_id":4,"class_id":26,"amount":38}}
	journal.purchase(7,"",order,7)
	order.status="claimed"
	journal.purchase(8,"",order,8)
	order.payment.class_id=1
	journal.purchase(9,"",order,7)
	check(journal.events.size()==2,"unclaimed, other offer or wrong currency")
	order.payment.class_id=26
	journal.purchase(10,"",order,7)
	check(journal.events.size()==3 and journal.events[0].adena==-38,"registered merchant receipt")
	journal.step(11,"wait",{"report":"ReturnByTimeExpired"})
	journal.step(12,"cancel",{"report":"CancelByLackCost"})
	journal.step(13,"time_expired_end",{"report":"ReturnByTimeExpired"})
	check(journal.events.size()==4 and journal.events[0].kind=="CancelByLackCost" and not journal.active,"no uncommitted return or duplicate stop")
	for i in 140:journal.record(i,"Stop","")
	check(journal.events.size()==REPORT.MAX_EVENTS and journal.events.front().at==139,"bounded newest first")
	print("SCHEDULE_REPORT_RESULT ",JSON.stringify({"checks":count,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
