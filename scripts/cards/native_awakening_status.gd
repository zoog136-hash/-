extends RefCounted
## Bounded card-awakening status reference. Not a general attr48 interpreter.
const DATA_PATH := "res://data/cards/base508_option_extensions.json"
## The three small sections read at run time (about 35 KB of the 2.4 MB file).
## The whole file used to be preloaded with Main and stayed resident as a
## parsed Dictionary (~32 MB of static memory on the phone's boot path); it is
## now parsed once on first use and only these sections are kept.
const SECTIONS: Array[String] = ["awaken_effects", "status_effect_attrs", "subslot_npc_bindings"]
static var _sections: Dictionary = {}

static func sections() -> Dictionary:
	if _sections.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		var data: Dictionary = parsed if parsed is Dictionary else {}
		var kept: Dictionary = {}
		for name: String in SECTIONS:
			kept[name] = data.get(name, {} if name == "subslot_npc_bindings" else [])
		_sections = kept
	return _sections

static func binding(definition: Dictionary) -> Dictionary:
	if not definition.has("native_source"):return {"ok":false,"status":"not_native"}
	var card: Dictionary=definition.native_source.card
	var matches: Array=[]
	for row: Dictionary in sections().awaken_effects:
		if int(row.BuffCardDeckID)==int(card.BuffCardDeckID) and int(row.GradeID)==int(card.GradeID):matches.append(row)
	if matches.size()!=1:return {"ok":false,"status":"source_effect_ambiguous"}
	var effect: Dictionary=matches[0];var status: int=int(effect.StatusEffectID);var linked: bool=false
	for option: Dictionary in definition.native_source.effects:
		if option.type.Name=="StatusEffectID" and int(option.link.Level)==1 and int(option.bonus.Value)==status and int(option.bonus.BonusApplicationTypeID)==0 and int(option.bonus.BonusApplicationTargetID)==0:linked=true
	if not linked:return {"ok":false,"status":"source_option_status_not_linked"}
	var sprites: Array=[];var raw: Array=[];var pending: Array=[]
	for attr: Dictionary in sections().status_effect_attrs:
		if int(attr.StatusEffectID)!=status:continue
		raw.append(attr.duplicate(true))
		if int(attr.StatusEffectAttrType)==48 and int(attr.GenderID)==0:sprites.append(int(attr.Value))
		else:pending.append(attr.duplicate(true))
	if sprites.size()!=1:return {"ok":false,"status":"source_sprite_reference_ambiguous"}
	return {"ok":true,"source_awaken_effect_id":int(effect.ID),"status_effect_id":status,"sprite_id":sprites[0],"raw_attrs":raw,"uninterpreted_attrs":pending,"scope":"only_BuffCardAwakenEffect_plus_explicit_option_StatusEffectID","runtime_visual_status":"sprite_reference_verified_lifecycle_attributes_pending"}
