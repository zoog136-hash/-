extends RefCounted
## The bounded route search of a monster chase that also keeps where it came
## when it finds nothing. Same endpoints, navigator, node limit and waypoints as
## the field's own path(); the caller has already tried the straight line.

## {"path": waypoints, empty without a result;
##  "nearest": then the cells to the reached cell nearest the goal}.
static func search(field: OriginalPlayableField, from: Vector2, to: Vector2, max_nodes: int) -> Dictionary:
	var found: Dictionary = {"path":PackedVector2Array(),"nearest":[] as Array[Vector2i]}
	if not from.is_finite() or not to.is_finite() or not field.walkable(from) or not field.walkable(to): return found
	var navigator: OriginalSourceNavigation = field._new_path_navigator()
	navigator.loaded = true
	navigator.coordinates.configure(Vector2i(field.width,field.height),Vector2i.ZERO,Transform2D.IDENTITY)
	var work: OriginalSourceNavigation.PathSearch = navigator.begin_search(field.world_to_cell(from),field.world_to_cell(to),mini(max_nodes,field.navigation_search_limit()))
	navigator.advance_search(work)
	if work.result.is_empty(): found.nearest = nearest(work)
	else: found.path = field._finish_cell_path(from,to,work.result)
	return found

## Cells from the start to the reached cell nearest the goal (the start alone
## when no other is nearer), measured as the search measures it.
static func nearest(work: OriginalSourceNavigation.PathSearch) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	if not work.visited.has(work.start): return route
	var best: Vector2i = work.start
	var best_left: int = left(best,work.goal)
	var best_cost: int = 0
	for cell: Vector2i in work.visited:
		var ahead: int = left(cell,work.goal)
		if ahead > best_left: continue
		var cost: int = work.visited[cell].z
		if ahead < best_left or cost < best_cost:
			best = cell
			best_left = ahead
			best_cost = cost
	route.append(best)
	while best != work.start:
		var parent: Vector3i = work.visited[best]
		best = Vector2i(parent.x,parent.y)
		route.append(best)
	route.reverse()
	return route

static func left(cell: Vector2i, goal: Vector2i) -> int:
	return maxi(absi(cell.x-goal.x),absi(cell.y-goal.y))
