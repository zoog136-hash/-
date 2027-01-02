extends RefCounted
## What a window binder asks of a pack scene's node tree: the nodes below a
## node, which nodes take a touch or show a text, and single node records.
## A binder asked the whole record for them at every open and every restage of
## the window, and decoding the card window's records took longer than using
## them. A pinned pack's scenes do not change, so the answers are kept as
## numbers; any other pack is read again each time. The record is not kept, and
## a read that gave no tree (a storage error) is no answer: the next one reads.
const StageReads=preload("res://scripts/ui/original_ui/source_stage_tree_reads.gd")
const TOUCH=1
const TEXT=2
## Members kept, the oldest dropped first (about 20 KB each).
const MAX_MEMBERS: int=16
static var _members: Dictionary={}

## {pack, kinds: {offset: TOUCH|TEXT}, below: {offset: offsets}, nodes: {offset: node}}
static func _facts(pack: RefCounted, member: String) -> Dictionary:
	var sha: Variant=pack.get("manifest_sha256")
	if not sha is String or (sha as String).length()!=64:return {"below":{},"nodes":{}}
	var key: String=str(pack.get_instance_id())+"|"+str(sha)+"|"+member
	var kept: Variant=_members.get(key)
	if kept is Dictionary and (kept.pack as WeakRef).get_ref()==pack:return kept
	kept={"pack":weakref(pack),"below":{},"nodes":{}}
	_members.erase(key)
	_members[key]=kept
	while _members.size()>MAX_MEMBERS:_members.erase(_members.keys()[0])
	return kept

## The offsets of each root and of everything below it, in the tree's order. A
## nested ProjectNode is listed and keeps its own children to itself.
static func subtree(pack: RefCounted, member: String, roots: Array[int], reads: Dictionary={}) -> Array[int]:
	var below: Dictionary=_facts(pack,member).below
	var result: Array[int]=[]
	for root: int in roots:
		if not below.has(root):
			var tree: Dictionary=StageReads.node_tree(pack,member,reads,true)
			if tree.is_empty():continue
			var found: PackedInt32Array=[]
			_collect(_at(tree,root),found)
			below[root]=found
		for offset: int in below[root]:
			if offset not in result:result.append(offset)
	return result

static func _collect(node: Dictionary, result: PackedInt32Array) -> void:
	if node.is_empty():return
	result.append(int(node.get("_offset",-1)))
	if node.get("classname")=="ProjectNode":return
	for child: Dictionary in node.get("children",[]):_collect(child,result)

## Nodes of `scope` that take a touch but have no action of their own swallow
## it; texts the caller does not drive keep their authored words.
static func complete_bindings(pack: RefCounted, member: String, scope: Array[int], bindings: Dictionary, reads: Dictionary={}) -> void:
	var facts: Dictionary=_facts(pack,member)
	if not facts.has("kinds"):
		var tree: Dictionary=StageReads.node_tree(pack,member,reads,true)
		if tree.is_empty():return
		var all: Dictionary={}
		_read_kinds(tree,all)
		facts["kinds"]=all
	var kinds: Dictionary=facts.kinds
	for offset: int in scope:
		var kind: int=kinds.get(offset,0)
		if kind==0:continue
		var binding: Dictionary=bindings.get(offset,{})
		if binding.has("role"):continue
		if kind&TOUCH and not binding.has("input"):binding["role"]="consume"
		elif kind&TEXT:binding["role"]="static_source_text"
		else:continue
		bindings[offset]=binding

static func _read_kinds(node: Dictionary, kinds: Dictionary) -> void:
	var options: Dictionary=node.get("options",{})
	var widget: Dictionary=options.get("widgetOptions",options.get("nodeOptions",options))
	var kind: int=TEXT if node.get("classname") in ["Text","TextBMFont"] else 0
	if bool(widget.get("touchEnabled",false)) and node.get("classname")!="ProjectNode":kind|=TOUCH
	var offset: int=int(node.get("_offset",-1))
	if kind!=0 and not kinds.has(offset):kinds[offset]=kind
	for child: Dictionary in node.get("children",[]):_read_kinds(child,kinds)

## One node's own record without its children; {} when it is absent. Read only.
static func node(pack: RefCounted, member: String, offset: int, reads: Dictionary={}) -> Dictionary:
	var nodes: Dictionary=_facts(pack,member).nodes
	if not nodes.has(offset):
		var tree: Dictionary=StageReads.node_tree(pack,member,reads,true)
		if tree.is_empty():return {}
		var found: Dictionary=_at(tree,offset).duplicate()
		found.erase("children")
		nodes[offset]=found.duplicate(true)
	return nodes[offset]

static func _at(node_value: Dictionary, offset: int) -> Dictionary:
	if int(node_value.get("_offset",-1))==offset:return node_value
	for child: Dictionary in node_value.get("children",[]):
		var found: Dictionary=_at(child,offset)
		if not found.is_empty():return found
	return {}
