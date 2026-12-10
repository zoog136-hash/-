extends RefCounted
## NpcClass.Tendency (enum NpcTendencyEnum; its names are not in the 523
## tables). What each value does is read from the original rows themselves:
## - every NpcClass whose name carries the original "[선공]"/"(선공)"/"- 선공"
##   label (11 classes, e.g. 75488 [고대 거인의 무덤][신섭][선공] 무덤 가디언)
##   has Tendency 2;
## - the same monster in the same field has 3 as an ordinary spawn and 2 as
##   its burst variant "[폭젠]" (오크, 오크 궁수, 라이칸스로프 in 과거의 말하는
##   섬) or as a party-dungeon/challenge add that must engage (해골, 좀비, 구울
##   [파티던전 데스나이트]); beginner-zone "[초보존]" monsters are 3;
## - 1 is the peaceful animals and props (슬라임, 사슴, 보물 상자, 문지기).
## So only Tendency 2 attacks first (선공). 3 fights back when hit; the other
## values (1, 4, 5, 21, 31) never attack first.
const AGGRESSIVE := 2

static func aggressive(tendency: Variant) -> bool:
	return (tendency is int or tendency is float) and int(tendency) == AGGRESSIVE

## Of an NpcClass row ({} when unknown: not aggressive).
static func npc_aggressive(npc: Dictionary) -> bool:
	return aggressive(npc.get("Tendency"))
