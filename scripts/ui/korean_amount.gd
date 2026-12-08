extends RefCounted
## 만/억 amount text for adena, diamonds and coin currencies.
## The original 523 UI writes these amounts as "999만9999" (UIStaticTextData
## TRADE_*/SIEGE_*/CLAN_* TEXT_VOLUME placeholders): no comma and no space
## between the units. Above 억 the same rule continues ("1억2345만6789").
## Item counts and typed inputs keep their exact digits; only display uses this.

const MAN: int = 10000
const EOK: int = 100000000

## Exact value in 억/만 units: 1234567 -> "123만4567", 500000 -> "50만",
## 123456789 -> "1억2345만6789". Below 1만 the plain grouped number: "9,999".
@warning_ignore("integer_division")
static func full(value: int) -> String:
	var prefix: String = "-" if value < 0 else ""
	var rest: int = absi(value)
	if rest < MAN:
		return prefix + grouped(rest)
	var out: String = ""
	var eok: int = rest / EOK
	var man: int = (rest % EOK) / MAN
	var low: int = rest % MAN
	if eok > 0:
		out += "%d억" % eok
	if man > 0:
		out += "%d만" % man
	if low > 0:
		out += str(low)
	return prefix + out

## Thousands grouping of a non-negative value below 1만 ("9,999").
static func grouped(value: int) -> String:
	var digits: String = str(value)
	return digits if digits.length() <= 3 else digits.left(digits.length() - 3) + "," + digits.right(3)

## Truncated to the largest unit for small slot badges (the original bag's
## quantity rule): 1234567 -> "123만", 123456789 -> "1억", 9999 -> "9999".
@warning_ignore("integer_division")
static func compact(value: int) -> String:
	var prefix: String = "-" if value < 0 else ""
	var rest: int = absi(value)
	if rest >= EOK:
		return prefix + "%d억" % (rest / EOK)
	if rest >= MAN:
		return prefix + "%d만" % (rest / MAN)
	return prefix + str(rest)

## Adena, diamonds and the coin currencies (명예 코인, 제작 코인, ...).
static func is_currency_name(item_name: String) -> bool:
	var name: String = item_name.strip_edges()
	return name == "아데나" or name == "다이아" or name.contains("코인")
