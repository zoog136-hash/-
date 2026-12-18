extends SceneTree
const BAG=preload("res://scripts/ui/renewal_inventory.gd")
const ITEM="동일 표시 이름"
var checks: int=0
var failures: Array[String]=[]

func _initialize() -> void: run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok: failures.append(label)

func row(class_id: int) -> Dictionary:
	return {"name":ITEM,"record":{"source_item_class_id":class_id,"name":ITEM}}

func publish(bag: Control, count: int, instances: Dictionary) -> void:
	bag.character_state={"item_instances":instances}
	# The isolated fixture supplies the displayed counts alongside the ownership snapshot.
	bag.inventory={ITEM:count} if count>0 else {}
	bag.set_inventory({ITEM:count} if count>0 else {})
	bag._item_notice_pending_update=true
	bag._update_item_notices()

func stack_row(class_id: int, quantity: int) -> Dictionary:
	return {"name":ITEM,"source_native_stack_quantity":quantity,"record":{"source_item_class_id":class_id,"name":ITEM}}

func counted(bag: Control, name: String, count: int) -> void:
	bag.character_state={"item_instances":{}}
	var value: Dictionary={name:count} if count>0 else {}
	bag.inventory=value
	bag.set_inventory(value.duplicate())
	bag._item_notice_pending_update=true
	bag._update_item_notices()

## User rule 2026-12-08: only a stack the bag did not hold is new; more of a
## held stack (pickup, purchase, craft, reward) marks neither the slot nor
## the bag button. A stack used up and acquired again is new again.
func new_stacks_only() -> void:
	const COUNTED="세는 아이템"
	var bag: Control=BAG.new()
	counted(bag,COUNTED,0)
	counted(bag,COUNTED,2)
	check(bag.new_items_pending and bag.is_bag_item_new(COUNTED),"a counted stack the bag did not hold is new")
	bag.acknowledge_new_items()
	bag._acknowledge_item_notice(COUNTED)
	counted(bag,COUNTED,5)
	check(not bag.new_items_pending and not bag.is_bag_item_new(COUNTED),"more of a held counted stack is not new")
	counted(bag,COUNTED,0)
	counted(bag,COUNTED,1)
	check(bag.new_items_pending and bag.is_bag_item_new(COUNTED),"a counted stack used up and acquired again is new")
	bag.free()
	bag=BAG.new()
	publish(bag,2,{"stack":stack_row(700,2)})
	bag.note_bag_acquisition(ITEM,700)
	publish(bag,5,{"stack":stack_row(700,5)})
	check(not bag.new_items_pending and not bag.is_bag_item_new(ITEM+"@@@stack"),"more on a held physical stack is not new, even for an exact acquisition")
	bag.note_bag_acquisition(ITEM,700)
	publish(bag,6,{"stack":stack_row(700,5),"second":row(700)})
	check(bag.new_items_pending and bag.is_bag_item_new(ITEM+"@@@second") and not bag.is_bag_item_new(ITEM+"@@@stack"),"a new physical record shown as its own slot is a new stack")
	bag.acknowledge_new_items()
	publish(bag,1,{"second":row(700)})
	publish(bag,0,{})
	bag.note_bag_acquisition(ITEM,700)
	publish(bag,3,{"stack":stack_row(700,3)})
	check(bag.new_items_pending and bag.is_bag_item_new(ITEM+"@@@stack"),"a physical stack used up and acquired again is new")
	await process_frame
	bag.free()

func run() -> void:
	var bag: Control=BAG.new()
	var received: Array = []
	bag.received_items.connect(func(rows: Array[Dictionary]) -> void:
		for item: Dictionary in rows: received.append([item.id,item.amount]))
	publish(bag,1,{"old":row(123)})
	check(not bag.new_items_pending, "an existing original item is not an acquisition on initial load")
	publish(bag,1,{"repaired":row(321)})
	check(not bag.new_items_pending, "changing the instance at the same count in an ordinary publish does not create a notice")
	check(received.is_empty(), "load and UID repair emit no acquisition")
	bag.note_bag_acquisition(ITEM,456)
	publish(bag,1,{"received":row(456)})
	check(received == [[456,1]], "exact committed replacement is published once")
	check(bag.new_items_pending and bag.is_bag_item_new(ITEM+"@@@received") and not bag.is_bag_item_new(ITEM+"@@@repaired"),
		"the committed new original ItemClass is visible even at the same aggregate count")
	bag.acknowledge_new_items()
	bag._acknowledge_item_notice(ITEM+"@@@received")
	publish(bag,0,{})
	bag.note_bag_return(ITEM,1,"returned")
	publish(bag,1,{"returned":row(456)})
	check(received == [[456,1]], "no system notice for returned ownership")
	check(not bag.new_items_pending and not bag.is_bag_item_new(ITEM+"@@@returned"), "warehouse or own-floor return does not flag the old item")
	bag.note_bag_acquisition(ITEM,789)
	publish(bag,2,{"unrelated":row(123),"new":row(789)})
	check(received == [[456,1],[789,1]], "same display name cannot take a credit")
	check(bag.new_items_pending and bag.is_bag_item_new(ITEM+"@@@new") and not bag.is_bag_item_new(ITEM+"@@@unrelated"),
		"same displayed name is insufficient to mark another ItemClass")
	bag.reset_new_items_notice()
	publish(bag,2,{"unrelated":row(123),"new":row(789)})
	check(not bag.new_items_pending and not bag.is_bag_item_new(ITEM+"@@@new"), "reload clears unread state and seeds the current records")
	publish(bag,2,{"new":row(789),"unrelated":row(123)})
	check(not bag.new_items_pending, "sorting identical ownership does not set a notice")
	# The owner may publish bag counts a frame after the save is accepted.
	# Holding an exact ID until that publish prevents an old count from
	# swallowing it, including when the successful grant keeps the same sum.
	bag._item_notice_pending_update=true
	bag.note_bag_acquisition(ITEM,900)
	bag.character_state = {"item_instances":{"unrelated":row(123),"queued":row(900)}}
	bag._update_item_notices()
	check(not bag.new_items_pending and bag._pending_bag_acquisitions.has(ITEM),
		"a previous deferred redraw cannot consume the pending exact acquisition")
	check(not bag._observed_physical_amounts.has(ITEM+"@@@queued"),
		"a previous redraw cannot record the later ownership with stale counts")
	bag.set_inventory({ITEM:2})
	check(bag._item_notice_pending_update, "identical aggregate counts can still publish an exact acquisition")
	bag._update_item_notices()
	check(bag.is_bag_item_new(ITEM+"@@@queued") and not bag.is_bag_item_new(ITEM+"@@@unrelated"),
		"the deferred publish marks only the exact granted row")
	await process_frame
	bag.free()
	await new_stacks_only()
	print("INVENTORY_ACQUISITION_NOTICE_IDENTITY_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
