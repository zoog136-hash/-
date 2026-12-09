## Card ownership changes between two card_draw_fusion.export_state()
## snapshots. Non-quest card grants keep no receipt row (user decision
## 2026-12-08), so tests prove a grant by what the collection now holds.
extends RefCounted

## [category, identity, change] for every card whose owned+spare total moved.
static func between(before:Dictionary,after:Dictionary)->Array:
	var out:Array=[]
	for category:Variant in after.get("owned",{}):
		var ids:Dictionary={}
		for state:Dictionary in [before,after]:
			for key:Variant in state.get("owned",{}).get(category,{}):ids[key]=true
			for key:Variant in state.get("spare",{}).get(category,{}):ids[key]=true
		for identity:Variant in ids:
			var delta:int=total(after,category,identity)-total(before,category,identity)
			if delta!=0:out.append([category,identity,delta])
	return out

static func total(state:Dictionary,category:Variant,identity:Variant)->int:
	return (1 if state.get("owned",{}).get(category,{}).get(identity,false)==true else 0)+int(state.get("spare",{}).get(category,{}).get(identity,0))

## The original BuffCard ID at the end of a source identity
## ("source:m508:2:12345"), or 0.
static func source_card_id(identity:Variant)->int:
	var text:String=str(identity)
	return int(text.get_slice(":",text.get_slice_count(":")-1)) if text.begins_with("source:") else 0

## Copies added in total between the two snapshots (removals not counted).
static func added(before:Dictionary,after:Dictionary)->int:
	var count:int=0
	for row:Array in between(before,after):count+=maxi(0,int(row[2]))
	return count
