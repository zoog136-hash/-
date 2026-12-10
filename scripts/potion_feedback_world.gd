extends "res://scripts/world.gd"

## Kept for fixtures that subclass the old Main adapter. Main.tscn now uses
## world.gd directly with potion_feedback_enabled set; this only turns it on.
func _init() -> void:
	potion_feedback_enabled = true
