extends RefCounted
## User decision 2026-12-08 (relayed by the coordinator): cash box entries
## that no 523 supplier can issue under their "<name> · 원본#<id>" key are
## taken out of the boxes (they were issued as a bare Inven name row or as a
## plain "cash523:<id>" record with no original use). The system wallets and
## existing owners (아데나, 제작 코인, 명예 코인, [화폐] 마법인형 제작 코인,
## 드래곤의 루비/사파이어, 희귀 제작 비법서) stay.
## Survey: every entry of the 4,393 cash box entries reachable from the
## installed offers on main 2026-12-08 (no_twilight_only_grants probe).
## Items already owned are not touched (they stay deletable, #1370).

## B: an Inven name row without a 523 supply route (12).
const INVEN_ONLY: Dictionary = {
	619:true, # 염령의 장갑
	6131:true, # 염령의 장갑 (각인)
	19583:true, # 조각난 체력의 룬
	19593:true, # 조각난 민첩의 룬
	19603:true, # 조각난 지식의 룬
	19613:true, # 조각난 지혜의 룬
	30242:true, # 조각난 힘의 룬
	226368:true, # 상급 룬 변환석
	226378:true, # 최상급 룬 변환석
	289062:true, # 힘의 카탈리스트
	289072:true, # 민첩의 카탈리스트
	289322:true, # 지식의 카탈리스트
}
## C: no 523 owner at all, issued as "cash523:<id>" (74). 수호석 #147672 and
## 숙련 옵션 변경 티켓 #184652 are not here (2026-12-23, boxes as the original):
## the first has been the 수호석 wallet of the guardian growth since 2026-12-10
## (patch523_item_inventory COIN_WALLETS), the second is the mastery runtime's
## own ticket (mastery_reset_ticket). 빛나는 장비 강화
## 주문서 #320802 is not here (user decision 2026-12-20): since 08985dffc its
## original stack has a 523 supply route (source523_cash_packages
## _native_supply_matches, the enchant-scroll branch), so the diamond
## accessory boxes give it as the original does (e.g. 수호의 인장 상자 #30701:
## 수호의 인장 ×1 + #320802 ×8). 드래곤의 다이아몬드
## (각인) #113892 and 드래곤의 고급 다이아몬드 (각인) #113902 are not here: the
## user's 2026-12-08 decision ("다이아는 유지", #1414) keeps them through the
## substitutes below (원본#549 and 원본#124342), which the boxes now give
## (substitute grant, user decision).
const NO_OWNER: Dictionary = {
	137:true, # 무기 마법 주문서
	138:true, # 갑옷 마법 주문서
	421:true, # 변신 주문서 (각인)
	844:true, # 마법인형 소환 주문서 (각인)
	895:true, # 구호 증서
	4471:true, # 지령의 무기 강화 주문서 (혈맹상점)
	4481:true, # 수령의 무기 강화 주문서 (혈맹상점)
	4491:true, # 화령의 무기 강화 주문서 (혈맹상점)
	4501:true, # 풍령의 무기 강화 주문서 (혈맹상점)
	29533:true, # 국왕의 코인
	111242:true, # 그랑카인의 심안
	113872:true, # 드래곤의 루비 (각인)
	113882:true, # 드래곤의 사파이어 (각인)
	126363:true, # [미스터리 변신 카드] 희귀
	126414:true, # [미스터리 마법인형 카드] 희귀
	134862:true, # 장인의 무기 마법 주문서
	168713:true, # 무기 수련의 서 한손검(각인)
	168723:true, # 무기 수련의 서 양손검(각인)
	168733:true, # 무기 수련의 서 도끼(각인)
	168743:true, # 무기 수련의 서 활(각인)
	168753:true, # 무기 수련의 서 창(각인)
	168763:true, # 무기 수련의 서 지팡이(각인)
	168773:true, # 무기 수련의 서 단검(각인)
	168783:true, # 무기 수련의 서 이도류(각인)
	168793:true, # 무기 수련의 서 크로우(각인)
	168803:true, # 무기 수련의 서 건틀렛(각인)
	168813:true, # 무기 수련의 서 체인소드(각인)
	168823:true, # 무기 수련의 서 라이플(각인)
	168833:true, # 무기 수련의 서 핸드 캐넌(각인)
	171723:true, # 최상급 수련의 서 한손검(각인)
	171733:true, # 최상급 수련의 서 양손검(각인)
	171743:true, # 최상급 수련의 서 도끼(각인)
	171753:true, # 최상급 수련의 서 활(각인)
	171763:true, # 최상급 수련의 서 창(각인)
	171773:true, # 최상급 수련의 서 지팡이(각인)
	171783:true, # 최상급 수련의 서 단검(각인)
	171793:true, # 최상급 수련의 서 이도류(각인)
	171803:true, # 최상급 수련의 서 크로우(각인)
	171813:true, # 최상급 수련의 서 건틀렛(각인)
	171823:true, # 최상급 수련의 서 체인소드(각인)
	171833:true, # 최상급 수련의 서 라이플(각인)
	171843:true, # 최상급 수련의 서 핸드 캐넌(각인)
	171883:true, # 상급 무기 수련의 서 핸드 캐넌(각인)
	171893:true, # 상급 무기 수련의 서 한손검(각인)
	171903:true, # 상급 무기 수련의 서 양손검(각인)
	171913:true, # 상급 무기 수련의 서 도끼(각인)
	171923:true, # 상급 무기 수련의 서 활(각인)
	171933:true, # 상급 무기 수련의 서 창(각인)
	171943:true, # 상급 무기 수련의 서 지팡이(각인)
	171953:true, # 상급 무기 수련의 서 단검(각인)
	171963:true, # 상급 무기 수련의 서 이도류(각인)
	171973:true, # 상급 무기 수련의 서 크로우(각인)
	171983:true, # 상급 무기 수련의 서 건틀렛(각인)
	171993:true, # 상급 무기 수련의 서 체인소드(각인)
	172003:true, # 상급 무기 수련의 서 라이플(각인)
	175582:true, # 지령의 무기 강화 주문서 (각인)
	175592:true, # 수령의 무기 강화 주문서 (각인)
	175602:true, # 화령의 무기 강화 주문서 (각인)
	175612:true, # 풍령의 무기 강화 주문서 (각인)
	189054:true, # 무기 수련의 서 사이드(각인)
	189084:true, # 최상급 수련의 서 사이드(각인)
	189264:true, # 상급 무기 수련의 서 사이드(각인)
	215394:true, # 기사단의 증표
	234774:true, # 쿠작의 두건
	234784:true, # 쿠작의 어깨 보호대
	234794:true, # 쿠작의 손목 보호대
	234824:true, # 쿠작의 발목 보호대
	243711:true, # 속죄의 성서 (각인)
	262498:true, # 라우풀 회복 주문서 (각인)
	293102:true, # 무기 수련의 서 룬소드(각인)
	293122:true, # 최상급 수련의 서 룬소드(각인)
	293132:true, # 상급 무기 수련의 서 룬소드(각인)
	352344:true, # 그랑카인의 신탁서
	374678:true, # 할로윈 영웅 카드 선택 상자
}

## Items that left the lists above. A box now gives them as their original
## 523 stack; the "cash523:<id>" record they were issued under before stays
## registered (source523_cash_packages.install), so a held stack still loads,
## and the load migrates it to that original stack with the same quantity
## (source523_cash_packages.reconcile_package_stock).
const RETURNED: Dictionary = {
	320802:true, # 빛나는 장비 강화 주문서 (user decision 2026-12-20)
	184652:true, # 숙련 옵션 변경 티켓 (2026-12-23)
	197541:true, # 수호석 상자 (특수던전), a box again (2026-12-23); no offer sells it
}

## Substitute grant (user decision 2026-12-08 "다이아는 유지"): a box row of a
## TestItem 드래곤의 (고급) 다이아몬드 (각인) gives the kept 523 item, in the
## row's own amount. The same pairs are held in
## scripts/crafting/patch523_craft_approx.gd USER_KEPT_SUBSTITUTES for crafting.
## They are kept apart on purpose: that file is a bake producer input, so the
## cash boxes reading it would add a bake-key dependency. The cash-box test
## checks that every pair here matches the craft list.
const KEPT_SUBSTITUTES: Dictionary = {
	113892: 549,     # 드래곤의 다이아몬드 (각인) → 드래곤의 다이아몬드 · 원본#549
	113902: 124342,  # 드래곤의 고급 다이아몬드 (각인) → 원본#124342
}

static func item(item_class_id: int) -> bool:
	return INVEN_ONLY.has(item_class_id) or NO_OWNER.has(item_class_id)

## The original boxes the removal leaves without any entry. Fixed by the
## pinned definitions and the lists above; cash_box_removed_items_main_test
## recomputes it from every box definition. They are not sold or given by
## other boxes; a box a player already holds is kept, refused on use and
## deletable. 지식/민첩/힘의 카탈리스트 상자 (#292882, #292892, #292902) and
## the 카탈리스트 선택 상자 that hold them (#292662, #328068, #367202) are not
## here since #320802 left NO_OWNER (user decision 2026-12-20, option (a)):
## they give their remaining original rows (#320802 ×8; the catalyst stays
## removed) and are sold only where an original MarketDisplay row lists them.
const EMPTIED_BOXES: Dictionary = {
	168703:true, # 수련의 서 선택 상자(각인)
	175632:true, # 속성 무기 강화 주문서 선택 상자(2개입)
	196031:true, # 국왕의 코인 상자
	198958:true, # [미스터리 변신 카드 상자] 희귀(각인)
	198968:true, # [미스터리 마법인형 카드 상자] 희귀(각인)
	231222:true, # 수련의 서 선택 상자 (이벤트)
	261688:true, # 기란 성의 전리품(전투)
	261718:true, # 아덴 성의 전리품(전투)
	267844:true, # 상급 수련의 서 선택 상자(각인)
	267854:true, # 최상급 수련의 서 선택 상자(각인)
	327918:true, # 수련의 서 선택 상자 (이벤트)
	365071:true, # 기사단의 증표 행운 상자
}
