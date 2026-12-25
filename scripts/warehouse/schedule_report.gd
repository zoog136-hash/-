extends RefCounted
## A bounded local session journal, never part of a save or an input to
## schedule_return. Store event keys only. Resolve labels on report open.
const ROUTE = preload("res://scripts/warehouse/schedule_return.gd")
const MAX_EVENTS := 128 # local UI memory bound, not a server retention rule
var events: Array[Dictionary] = []
var active := false
var ground := ""

func reset() -> void:
	events.clear()
	active = false
	ground = ""

func record(at: int, kind: String, place: String, adena: int = 0) -> void:
	events.push_front({"at":at,"kind":kind,"place":place,"adena":adena})
	if events.size() > MAX_EVENTS: events.pop_back()

func arrived(at: int, departure: String, name: String, moved: Dictionary, debit: int) -> void:
	if not moved.get("ok",false) or moved.get("code") != "MOVED" or not moved.get("saved",true): return
	active = true
	ground = name
	record(at,"Start",departure)
	entered(at,name,moved,debit)

## One paid teleport to `name`: the start, or the next ground of the list.
func entered(at: int, name: String, moved: Dictionary, debit: int) -> void:
	if not active: return
	ground = name
	# Never treat a quote as a payment. Diamonds and unrelated wallet
	# changes must not appear in the Adena column.
	var paid := int(moved.get("currency_id",0)) == 1 and debit > 0 and debit == int(moved.get("price",0))
	record(at,"JoinHunting",name,-debit if paid else 0)

## Read only the successful merchant transaction's receipt. Source shop
## binding 4:26 is Adena. Never infer spend from the session's wallet delta.
func purchase(at: int, place: String, order: Dictionary, offer: int) -> void:
	if not active or order.get("kind") != "merchant" or order.get("status") != "claimed" or order.get("offer_id") != offer: return
	var payment: Dictionary = order.get("payment",{})
	if payment.get("unit_id") == 4 and payment.get("class_id") == 26 and int(payment.get("amount",0)) > 0:
		record(at,ROUTE.BUY_MERCHANT,place,-int(payment.amount))

func step(at: int, action: String, detail: Dictionary, place: String = "") -> void:
	if not active: return
	var kind := str(detail.get("report",""))
	match action:
		"cancel","time_expired_end":
			record(at,kind if action == "cancel" and not kind.is_empty() else "Stop",place if action == "time_expired_end" else ground)
			active = false
			ground = ""
		"return","resurrect":
			# Only after the return owner succeeded. The separate
			# time_expired_end is a stop, not another paid trip.
			record(at,kind,ground)
		"reenter":
			record(at,"JoinHunting",ground)
		"deposit","sell":
			if not detail.get("items",[]).is_empty():
				record(at,"Storage" if action == "deposit" else "Sell",place,int(detail.get("payment",0)))
		"restore_exp","restore_item":
			if not detail.get("restored",[]).is_empty(): record(at,kind,place)

func labels() -> Dictionary:
	if ROUTE.SOURCE.not_installed(): return {}
	var names: Dictionary = {}
	for event: Dictionary in events: names[event.kind] = ""
	# The popup uses short DescID titles. MessageDescID is the longer
	# announcement (including punctuation) used by the running route.
	for row: Dictionary in ROUTE.SOURCE.rows(ROUTE.REPORT_TABLE):
		var key := str(row.get("Name",""))
		if not names.has(key): continue
		var id := int(row.get("DescID",0))
		if id > 0: names[key] = str(ROUTE.SOURCE.row(ROUTE.DESC_TABLE,id).get("Description","")).strip_edges()
	return names
