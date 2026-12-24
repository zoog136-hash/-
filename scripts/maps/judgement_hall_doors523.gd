extends RefCounted
## 대법관의 심판장 (Land 47543) and the 군왕 offices: the original names where a
## player arrives in both directions ("[라던_언데드] 마수군왕 집무실 → 대법관의
## 심판장 도착 위치" 183893 and the seven like it), but no Portal row leads there.
## TWILIGHT approximation (user decision 2026-12-24): a free door each way, on
## the four rows of cells of that arrival box, at the outermost cell that can be
## walked on: where the original doors of the same dungeon lie. The arrival is a
## few cells further in, so that the first step does not lead back; two of the
## hall's own boxes lie inside the wall.
const HALL: int = 47543
## [office, door in the office, arrival in the office, door in the hall, arrival
## in the hall]; doors and arrivals are [x, y, width, height].
const PAIRS: Array = [
	[47503, [32871,32830,1,4], [32865,32830,2,4], [32745,32704,1,4], [32750,32704,2,4]],
	[47513, [32868,32772,1,4], [32862,32772,2,4], [32740,32743,1,4], [32745,32743,2,4]],
	[47523, [32796,32832,1,4], [32790,32832,2,4], [32738,32800,1,4], [32742,32800,2,4]],
	[47533, [32804,32841,1,4], [32798,32841,2,4], [32738,32855,1,4], [32742,32855,2,4]]]

## Door cells of a Land -> id (negative: no original Portal row).
static func cells(land: int) -> Dictionary:
	var out: Dictionary = {}
	for index: int in PAIRS.size():
		var pair: Array = PAIRS[index]
		if land != HALL and land != int(pair[0]): continue
		var door: Array = pair[3] if land == HALL else pair[1]
		for x: int in int(door[2]):
			for y: int in int(door[3]): out[Vector2i(int(door[0])+x,int(door[1])+y)] = -(index*2+(2 if land == HALL else 1))
	return out

## The arrival of a door in the shape of a Territories row ({} = no such door).
static func arrival(id: int) -> Dictionary:
	var index: int = (-id-1)/2
	if id >= 0 or index >= PAIRS.size(): return {}
	var out_of_hall: bool = -id%2 == 0
	var box: Array = PAIRS[index][2 if out_of_hall else 4]
	return {"LandID":int(PAIRS[index][0]) if out_of_hall else HALL,"StartX":int(box[0]),"StartY":int(box[1]),"EndX":int(box[0])+int(box[2])-1,"EndY":int(box[1])+int(box[3])-1}
