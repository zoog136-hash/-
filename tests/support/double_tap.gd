extends RefCounted
## Two quick real taps on a playing result (scripts/ui/presentation_skip.gd),
## then one more at the same place while the guard holds.
## {playing: it played before; settled: nothing is left to play; open: the result
##  still stands; kept: save file, Adena, bag and random state are unchanged}.
## `living`: the World runs meanwhile and draws random numbers of its own, so
## only the save file, Adena and bag are compared.
static func skip(tree: SceneTree, world: Node, window: RefCounted, at: Vector2, living: bool=false) -> Dictionary:
	var before: Array=state(world,living)
	var playing: bool=window.skippable()
	tap(tree,at)
	tap(tree,at)
	# Far fewer frames than any of the clips lasts by itself.
	for i: int in 20:
		await tree.process_frame
		if not window.skippable():break
	var settled: bool=not window.skippable()
	tap(tree,at)
	await tree.process_frame
	await tree.process_frame
	return {"playing":playing,"settled":settled,"open":not window.has_method("is_open") or window.is_open(),"kept":state(world,living)==before}

static func good(shown: Dictionary) -> bool:
	return shown.values().all(func(value: Variant) -> bool:return value==true)

static func tap(tree: SceneTree, at: Vector2) -> void:
	for pressed: bool in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=0
		event.position=at
		event.pressed=pressed
		tree.root.push_input(event,true)

static func state(world: Node, living: bool) -> Array:
	return [FileAccess.get_sha256(world.save_path()),world.gold,hash(world.inventory)]+([] if living else [world.rng.state])
