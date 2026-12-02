extends RefCounted
## Pinned 523 pairs: same visible base, item flags, class/equip conditions
## and ordered reward/skill pools. Only the retired source lifetime differs.
## Original rows still serve proof and retained holdings. Resolve at delivery,
## never while building or rolling an original selection pool.
const MAP := {
	155103: 171514, 160043: 171514, 162282: 171514, 163414: 171514, 167454: 171514,
	167993: 171524, 172973: 171544, 172983: 171534, 173384: 171524, 173414: 171514,
	178463: 171524, 178493: 171514, 179414: 171514, 179424: 171524, 181133: 198644,
	181143: 198654, 181153: 198664, 181163: 198674, 181173: 198684, 181183: 198694,
	181193: 198704, 181203: 198714, 181213: 198724, 181223: 198734, 182862: 198644,
	182872: 198654, 182882: 198664, 182892: 198674, 182902: 198684, 182912: 198694,
	182922: 198704, 182932: 198714, 182942: 198724, 182943: 171544, 182952: 198734,
	182963: 171534, 183821: 171514, 183841: 171524, 191064: 171514, 191084: 171524,
	192504: 171514, 192634: 171534, 192783: 198644, 192793: 198654, 192803: 198664,
	192813: 198674, 192823: 198684, 192833: 198694, 192843: 198704, 192853: 198714,
	192863: 198724, 192873: 198734, 193073: 190744, 193321: 190734, 195432: 190734,
	# 메티스의 push tickets share the permanent class-specific products and pools.
	197301: 198644, 197311: 198654, 197321: 198664, 197331: 198674, 197341: 198684,
	197351: 198694, 197361: 198704, 197371: 198714, 197381: 198724, 197391: 198734,
	201033: 190744, 201162: 190734, 207754: 190744, 207913: 190734, 251232: 231772,
	268602: 133593, 268682: 254078, 271878: 134633, 271948: 231772, 295394: 133593,
	295672: 134633, 297914: 231772, 302141: 302121, 308071: 302121, 313084: 133593,
	313184: 302121, 314598: 231772, 321841: 134633, 329158: 133593, 329178: 302121,
	333061: 231772, 346431: 231772, 346641: 133593, 346661: 302121, 356694: 134633,
	356714: 254078, 356794: 282963, 361152: 133593, 361172: 302121, 364254: 134633,
	364274: 254078, 364424: 231772,
	# 속성 세공: identical per-element binding, icon and smith rules. Only the
	# referenced DeleteTime bonus differs from the permanent bound scroll.
	326253: 223792, 326263: 223782, 326273: 223772, 326283: 223762,
	338123: 223792, 338133: 223782, 338143: 223772, 338153: 223762,
	349633: 223792, 349643: 223782, 349653: 223772, 349663: 223762,
	365311: 223762, 365321: 223772, 365331: 223782, 365341: 223792,
}
const TARGETS := {
	133593: true, 134633: true, 171514: true, 171524: true, 171534: true, 171544: true,
	190734: true, 190744: true, 198644: true, 198654: true, 198664: true, 198674: true,
	198684: true, 198694: true, 198704: true, 198714: true, 198724: true, 198734: true,
	231772: true, 254078: true, 282963: true, 302121: true,
	223762: true, 223772: true, 223782: true, 223792: true,
}

static func canonical(id: int) -> int:
	return int(MAP.get(id, id))

static func source_ids(id: int) -> Dictionary:
	var owner: int = canonical(id)
	var ids: Dictionary = {owner:true}
	if TARGETS.has(owner):
		for alias: int in MAP:
			if MAP[alias]==owner:ids[alias]=true
	return ids

static func held_id(value: Variant) -> int:
	if value is int: return value
	if value is float and is_finite(value) and value >= 1 and value <= 2147483647 and value == floorf(value): return int(value)
	return 0

static func record_alias(record: Dictionary) -> bool:
	return MAP.has(held_id(record.get("source_item_class_id")))

static func old_reference(value: String) -> int:
	var key: String = value.get_slice("@@@",0).trim_suffix(" · 축복").trim_suffix(" · 저주")
	var marker: int = key.rfind(" · 원본#")
	if marker < 0: marker = key.rfind(" · 상점#")
	if marker < 0: return 0
	var digits: String = key.substr(marker+6)
	if not digits.is_valid_int() or str(int(digits)) != digits: return 0
	var id: int = int(digits)
	return id if MAP.has(id) else 0

static func catalog(rows: Array) -> Array:
	var active: Array = []
	var changed: bool = false
	for i: int in rows.size():
		var row: Variant = rows[i]
		if row is Dictionary and record_alias(row):
			if not changed: active=rows.slice(0,i); changed=true
		elif changed: active.append(row)
	return active if changed else rows
