extends CanvasLayer
## The layer of the 절전 모드 screen: it hands every event to the mode and ends
## it there, before the field, the HUD or an open window can see it.
var mode: WeakRef

func _input(event: InputEvent) -> void:
	var owner: Object=mode.get_ref() if mode!=null else null
	get_viewport().set_input_as_handled()
	if owner!=null and owner.is_open():owner.take(event)
