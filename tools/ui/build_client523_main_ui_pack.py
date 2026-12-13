#!/usr/bin/env python3
"""Build the original main HUD pack from the complete 523 client UI index.

The scenes are the ones the game's main HUD code names
(scripts/ui/original_ui/source_main_*.gd): every one whose whole closure
resolves in the 523 client is packed whole. Parents the code reads only as
geometry are layout sources. Scenes whose closure names members absent from
the 523 client are packed as the explicit node scopes the code mounts.
Nothing is substituted; the pack must have zero blockers.

    python3 tools/ui/client523_ui_inputs.py --files-info files_info.json.523 \\
        --dat-dir <client>/Client/Data --output <private>/ui523/inputs
    python3 tools/ui/build_client523_main_ui_pack.py \\
        --source-index <private>/ui523/inputs/source-index.json \\
        --output <private>/ui523/main_pack
    python3 tools/android/build_client523_addon.py \\
        --ui <private>/ui523/main_pack --output <private>/addon-ui

The output holds original client files: keep it private.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
sys.path.insert(0, str(HERE))
from build_original_ui_pack import Builder  # noqa: E402

CODE = ["scripts/ui/original_ui/source_main_*.gd", "scripts/ui/original_ui/source_awakening_result_pack.gd", "scripts/ui/original_ui/sprite_scene.gd",
        "scripts/ui/original_ui/source_button_router.gd", "scripts/ui/original_ui/source_node_scope.gd",
        "scripts/ui/original_ui/source_pack.gd",
        # The original world loading screen (UI/LoadingScene.csb and its
        # UI/Intro/LoadSceneLayout.csb) is read from this pack by the startup
        # loading-scope producer.
        "scripts/ui/original_ui/source_loading_scope_producer.gd"]
# Scenes the published ui49 add-on (manifest d8a5d843) carried as extra members
# and that no main code names yet. Kept in every rebuild so a new add-on never
# drops a member an installed one had (their closures also hold
# Atlas_Loading and Atlas_Z_Fx_Seet_FusionRare, read by source_main_card_grade_fx).
UI49_RETAINED = ["UI/CsbFile/MainMenu/MainMenu_Totem.csb",
                 "UI/FloatingUi/FailHistory_All.csb", "UI/FloatingUi/FailHistory_ButtonSet.csb",
                 "UI/FloatingUi/FailHistory_List_Text_Info.csb", "UI/FloatingUi/FailHistory_List_Text_Title.csb",
                 "UI/Recovery/Fx_Awaken_Retry.csb", "UI/Recovery/Recovery_All_Awaken.csb",
                 "UI/Recovery/Recovery_All_Compose.csb", "UI/Recovery/Recovery_All_Compose_Skill.csb",
                 "UI/Recovery/Recovery_List_Card.csb", "UI/Recovery/Recovery_List_CardName.csb",
                 "UI/Recovery/Recovery_Popup_Awaken_CardList.csb", "UI/Recovery/Recovery_Popup_CardList.csb",
                 "UI/Trade/Trade_Popup_Register.csb"]
# Scenes added for ui51 (user decision 2026-12-10) before code names them:
# every whole closure resolves in the 523 client (Builder.closure, 0 blockers).
UI51_ADDED = [
    # Original character select / create lobby.
    "UI/CharacterSelectScene.csb",
    "UI/CharacterSelect/CharacterCGraph.csb",
    "UI/CharacterSelect/CharacterCreateLayout.csb",
    "UI/CharacterSelect/CharacterLayout.csb",
    "UI/CharacterSelect/CharacterSelect_List_Slot.csb",
    "UI/CharacterSelect/Character_Popup_Delete.csb",
    "UI/CharacterSelect/Character_Spine.csb",
    "UI/CharacterSelect/ChracterAppear.csb",
    "UI/CharacterSelect/Fx_CharacterSlot_Warning.csb",
    "UI/CsbFile/FX_CharacterSelect_Darkelf_Female_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Darkelf_Female_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Darkelf_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Darkelf_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Elf_Female_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Elf_Female_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Elf_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Elf_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Gunner_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Gunner_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_HighElf_Female_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_HighElf_Female_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_HighElf_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_HighElf_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Knight_Female_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Knight_Female_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Knight_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Knight_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Magician_Female_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Magician_Female_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Magician_Male_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Magician_Male_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_SaintPaladin_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_SaintPaladin_Front.csb",
    "UI/CsbFile/FX_CharacterSelect_Warrior_Back.csb",
    "UI/CsbFile/FX_CharacterSelect_Warrior_Front.csb",
    # Post. UI/Post/Post_Slot.csb is left out: it names UI/Attendance/Attendance_Slot_Btn.csb,
    # which the 523 client does not have.
    "UI/PostScene.csb",
    "UI/CsbFile/MainMenu/MainMenu_Post.csb",
    "UI/Post/Fx_Post_Select.csb",
    "UI/Post/Post_All.csb",
    "UI/Post/Post_List_Item.csb",
    "UI/Post/Post_List_Manage.csb",
    "UI/Post/Post_List_Note.csb",
    "UI/Post/Post_List_Select.csb",
    "UI/Post/Post_Popup_Select.csb",
    "UI/Post/Post_Tab_Note.csb",
    "UI/Post/Post_Tab_Post.csb",
    "UI/Post/Post_Tab_Send.csb",
    # PvP book.
    "UI/PVPBookScene.csb",
    "UI/CsbFile/MainMenu/MainMenu_PvpBook.csb",
    "UI/PVPBook/Btn_EmoticonSelect.csb",
    "UI/PVPBook/Fx_Select_RankingList.csb",
    "UI/PVPBook/Fx_Select_RecordList.csb",
    "UI/PVPBook/PVPBook_All.csb",
    "UI/PVPBook/PVPBook_Hud_Message.csb",
    "UI/PVPBook/PVPBook_List_Ranking.csb",
    "UI/PVPBook/PVPBook_List_Ranking_Oneself.csb",
    "UI/PVPBook/PVPBook_List_Record.csb",
    "UI/PVPBook/PVPBook_List_Revenge.csb",
    "UI/PVPBook/PVPBook_Popup_HelpBox.csb",
    "UI/PVPBook/PVPBook_Popup_HelpBoxTextSet.csb",
    "UI/PVPBook/PVPBook_Popup_MessageOption.csb",
    "UI/PVPBook/PVPBook_Popup_Messagebox.csb",
    "UI/PVPBook/PVPBook_Popup_Mockery.csb",
    "UI/PVPBook/PVPBook_Popup_OpponentInfo.csb",
    "UI/PVPBook/PVPBook_Popup_OpponentTextSet.csb",
    "UI/PVPBook/PVPBook_Popup_Ranking.csb",
    "UI/PVPBook/PVPBook_Tab_Record.csb",
    "UI/PVPBook/PVPBook_Tab_Revenge.csb",
    # Pass (Pass_All d17e0c93...).
    "UI/CsbFile/MainMenu/MainMenu_Pass.csb",
    "UI/Pass/Fx_Pass_Common.csb",
    "UI/Pass/Fx_Pass_NewTag.csb",
    "UI/Pass/Fx_Pass_Premium.csb",
    "UI/Pass/Pass_All.csb",
    "UI/Pass/Pass_List_Button.csb",
    "UI/Pass/Pass_List_Mission_All.csb",
    "UI/Pass/Pass_List_Pass_Info.csb",
    "UI/Pass/Pass_List_SlotSet_Daily.csb",
    "UI/Pass/Pass_List_SlotSet_Final.csb",
    "UI/Pass/Pass_List_SlotSet_Start.csb",
    "UI/Pass/Pass_Popup_Receive_All.csb",
    "UI/Pass/Pass_Slot_Common.csb",
    "UI/Pass/Pass_Slot_Level.csb",
    "UI/Pass/Pass_Slot_Premium.csb",
    "UI/Pass/Pass_Tab_GrowthPass.csb",
    "UI/Pass/Pass_Tab_SeasonPass.csb",
    # Attendance (Attendance_All 14bd5519...).
    "UI/AttendanceScene.csb",
    "UI/CsbFile/MainMenu/MainMenu_Attendance.csb",
    "UI/Effect/Effect_Csd/Fx_Attendance_Stamp.csb",
    "UI/Effect/Effect_Source/Fx_Attendance_Stamp.csb",
    "UI/Attendance/Attendance_All.csb",
    "UI/Attendance/Attendance_List_PromoMission_All.csb",
    "UI/Attendance/Attendance_List_Promo_Item.csb",
    "UI/Attendance/Attendance_List_Promo_ItemCore.csb",
    "UI/Attendance/Attendance_List_SlotBig.csb",
    "UI/Attendance/Attendance_Slot.csb",
    "UI/Attendance/Attendance_SlotBig.csb",
    "UI/Attendance/Attendance_SlotBonus.csb",
    "UI/Attendance/Attendance_SlotSet.csb",
    "UI/Attendance/Attendance_SlotSet_Bonus.csb",
    "UI/Attendance/Attendance_Tab_Daily.csb",
    "UI/Attendance/Attendance_Tab_Promotion.csb",
    "UI/Attendance/Fx_Promotion_Title.csb",
]
# Parents read through pack.layout_source() (geometry for configure_project).
LAYOUT_SOURCES = ["UI/MainScene.csb", "UI/HUDScene.csb", "UI/MissionScene.csb", "UI/StorageScene.csb",
                  "UI/ProductionScene.csb", "UI/ShopScene.csb", "UI/StoreScene.csb", "UI/SystemMessageScene.csb",
                  "UI/MapScene.csb", "UI/FloatingUiScene.csb", "UI/QuickSlotScene.csb", "UI/NpcDialogueScene.csb",
                  "UI/QuestScene.csb", "UI/EnchantScene.csb"]
# Parents used only as geometry: not packed as whole scenes.
LAYOUT_ONLY = {"UI/MainScene.csb", "UI/HUDScene.csb", "UI/MissionScene.csb", "UI/StorageScene.csb",
               "UI/ProductionScene.csb", "UI/ShopScene.csb", "UI/StoreScene.csb"}
# Explicit node scopes, nested members first (a parent's ProjectNode then
# reuses the scoped child). Offsets are the ones the HUD code mounts:
# ToolTipScene: the bag tooltip's parent ProjectNode 1012.
# Hud_CharInfo: vitals (CHAR_NODE_OFFSETS, POISON_BAR, CLASS_PROJECT) + primary stats.
NODE_SCOPES = [
    ("UI/ToolTipScene.csb", [1012]),
    ("UI/Main/Hud_CharInfo.csb", [46576, 40620, 37172, 35464, 35528, 20552, 20060, 39796, 34940, 18508, 18556, 17828, 17876, 15324, 15372]),
    # World map (source_main_map_bindings.build_map_scene): MapScene. The
    # area tab itself is a whole scope (WHOLE_SCOPES).
    ("UI/MapScene.csb", [132]),
]
# Clan_Slot_Join_Donate_Item Sp_IconSample 4788: the weekly donation reward's
# item picture comes from the image owner (source_main_clan_window).
# Map_Tab_Teleport Payment/Icon 7356: the 지역 이동 fee is Adena, so the
# teleport window (source_main_teleport_window) shows Atlas_Common's
# Com_Icn_Adena there instead of the authored diamond.
# Compose_Roulette Item_0..Item_5 Sp_IconSample (Icon_Dummy): the 비법서 제작
# result roulette (source_main_gacha_craft_result_window) shows the listed and
# crafted items' own icons there.
EXTERNAL_TEXTURE_NODES = {"UI/Map/Map_Tab_Area.csb": [44440], "UI/Map/Map_Tab_Teleport.csb": [7356], "UI/Clan/Clan_Slot_Join_Donate_Item.csb": [4788], "UI/Mastery/Mastery_List_Weapon.csb": [3640],
                          "UI/Compose/Compose_Roulette.csb": [11536, 9484, 7604, 5724, 3844, 1964]}
# Plain original pictures the code loads by path from the pack (not named by a
# scene): the clan emblem PNGs of AssetType 111 "Emblem" (Path UI/Emblem/),
# shown by source_main_emblem_window through Emblem.EmblemLargeID/AssetView.
PICTURE_PREFIXES = [("UI/Emblem/", ".png")]
# Whole original scenes minus the subtrees whose closure names a member the
# 523 client lacks (or that the code does not mount), nested members first:
# DominationStone_Inventory references QuickSlotEdit_SlotSet.csb, absent from
# the client: the domination window (source_main_domination_stone_window)
# mounts the inventory without that SlotSet (Inventory_Slot_Set lines at its
# position instead, A안) and without the sort popup, back button and tooltip
# it does not connect; the dismantle tab and probability popup stay out.
# Every other node is kept.
# Whole scopes resolved before NODE_SCOPES, because a node scope above mounts
# them through a ProjectNode (ToolTipScene 1012 -> ToolTip_HudType_Right).
# The bag item detail (source_main_item_detail) plus the lock view and name
# header: every node except ToolTip_Popup_Info 688, whose
# ToolTip_Popup_Info.csb is absent from the 523 client.
EARLY_WHOLE_SCOPES = [
    ("UI/ToolTip/ToolTip_HudType_Right.csb", [688]),
]
WHOLE_SCOPES = [
    # Skill_ToolTip_Layout's original frame and readout only: no help,
    # target/lock controls, set preview or authored placeholder text.
    ("UI/ToolTip/ToolTip_HudType_Skill.csb", [17476, 14072, 12972, 12264, 3152, 1080, 15284]),
    # The NPC store window (source_main_store_window): Store_All without the
    # cart, sale / auto modes, SET buttons, batch counts, clan coin, tax, help,
    # message, particle and spine; Store_Inventory without its SlotSet
    # (QuickSlotEdit_SlotSet, absent: Inventory_Slot_Set lines instead, A안).
    ("UI/Store/Store_Inventory.csb", [13712, 1348]),
    ("UI/Store/Store_PurchaseAuto.csb", [2520]),
    ("UI/Store/Store_PurchaseAutoList.csb", [1608, 248]),
    ("UI/Store/Store_All.csb", [66852, 66540, 66288, 66028, 65512, 55996, 48736, 43088, 37272, 30584, 21984, 7652, 6288, 5364, 3988, 2656, 1216, 1020, 760, 70792, 70108]),
    # The storage window (source_main_storage_window): Storage_All without the
    # cart, 자동 보관, list mode, the 모두 찾기/맡기기 activation effects, batch count buttons, help,
    # dungeon message, particle and spine it leaves out. Storage_Inventory's
    # SlotSet names QuickSlotEdit_SlotSet, absent from the 523 client: the
    # window shows Inventory_Slot_Set lines there instead (user decision A안).
    ("UI/Storage/Storage_Inventory.csb", [13764, 396]),
    ("UI/Storage/Storage_AccountInvGridMode.csb", [6672, 412]),
    ("UI/Storage/Storage_All.csb", [46564, 46252, 45968, 45420, 44044, 42700, 34968, 16280, 2384, 900, 640, 51812, 50252]),
    # The weapon rows of the mastery window (source_main_mastery_window):
    # Icn_Type 3640 (Mastery/Sample.png, absent) is external, the weapon's
    # own MasteryWeaponType.AssetID picture; Btn_Disabled is not mounted.
    ("UI/Mastery/Mastery_List_Weapon.csb", [1072]),
    # Clan_Slot_Join_Donate_Item whole; its Sp_IconSample is external (above).
    ("UI/Clan/Clan_Slot_Join_Donate_Item.csb", []),
    # The clan window (source_main_clan_window) mounts the 창설 / 혈맹 정보
    # tabs and the 기부 popup only: the online-only relation lists, attendance,
    # notice input, donation ranking and shop detail are left out.
    ("UI/Clan/Clan_Tab_Join_Info.csb", [23488, 23204, 22940, 848, 588]),
    ("UI/Clan/Clan_Popup_Join_Donate.csb", [840, 572]),
    ("UI/Clan/Clan_All.csb", [6780, 6260, 6020, 5720, 5464, 5216, 4960, 4456, 4200, 3956, 3700, 3460, 3208, 2912, 2396, 2152, 1880, 1636, 1372, 1116, 868, 600, 336]),
    # Map_Tab_Teleport (source_main_teleport_window) without the destination
    # preview, open effect, particle, spine, list filters and tax it leaves out;
    # Payment/Icon 7356 is an external texture node (see above).
    ("UI/Map/Map_Tab_Teleport.csb", [14968, 14368, 17432, 11104, 1560, 664]),
    # Map_List_Button rows (world map and teleport list) without the bookmark
    # star (Btn_CheckBox) neither window connects; the world map's
    # 7440/4508/7492/4560 scope stays covered (Android world-map contract).
    ("UI/Map/Map_List_Button.csb", [1784]),
    # Map_Tab_Area whole (source_main_map_bindings + source_main_map_area_tab):
    # the World image slot 44440 (pixels from the 523 image pack), the area
    # list ListView_Button with its Map_List_Button rows, the 필드/던전/마을/
    # 거점 filters, the 텔레포트 비용 / 이동하기 panel and the area title. The
    # bookmark list toggles, the NPC filters and zoom are mounted inert.
    ("UI/Map/Map_Tab_Area.csb", []),
    # 지역 정보 (Map_All Btn_AreaInfo -> MapInfoScene, source_main_map_area_info):
    # Map_Popup_AreaInfo without its two ProjectNodes whose fileName is empty
    # in the 523 client (504, 268); its monster / info / drop rows whole.
    ("UI/Map/Map_Popup_AreaInfo_List_Button.csb", []),
    ("UI/Map/Map_Popup_AreaInfo_List_MonterInfo.csb", []),
    ("UI/Map/Map_Popup_AreaInfo_List_DropItem.csb", []),
    ("UI/Map/Map_Popup_AreaInfo.csb", [504, 268]),
    ("UI/MapInfoScene.csb", []),
    # Map_All: the world map (source_main_map_bindings, Map_Tab_Area) and the
    # teleport tab (source_main_teleport_window, Map_Tab_Teleport) with the
    # frame and tab bar; the world / dungeon / siege tabs and the skill slots
    # are not mounted. It keeps the world map's 35332/34904/30312/29552/29228/
    # 31656 scope (Android world-map contract).
    ("UI/Map/Map_All.csb", [31940, 31372, 30868, 512, 7648]),
    ("UI/DominationStone/DominationStone_Power_Effect.csb", [176]),
    ("UI/DominationStone/DominationStone_Tab_Power.csb", []),
    # DominationStone_Inventory: SlotSet 26168, Btn_Back 12168, ToolTip 11868,
    # Menu_Button 9712 and Nd_Option 428 left out.
    ("UI/DominationStone/DominationStone_Inventory.csb", [26168, 12168, 11868, 9712, 428]),
    ("UI/DominationStone/DominationStone_Tab_Fusion.csb", []),
    # Resolve the original six-input dismantle box and the already scoped
    # stone inventory before its parent. 332 is still the probability popup.
    ("UI/DominationStone/DominationStone_Tab_Dismantle.csb", []),
    ("UI/DominationStone/DominationStone_All.csb", [332]),
    ("UI/DominationStoneScene.csb", []),
    # Change_Awaken_Skill names the same absent QuickSlotEdit_SlotSet for its
    # 각성서 inventory; the card awakening window
    # (source_main_card_awakening_window) leaves that ProjectNode out.
    ("UI/Change/Change_Awaken_Skill.csb", [23400]),
    ("UI/Change/Change_Awaken_All.csb", []),
    # ItemBook_All's trade purchase popup (Trade_Popup_Purchase_Batch) names
    # an Atlas_Hud frame absent from the 523 client; the item book window
    # (source_main_item_book_window) leaves that ProjectNode out.
    ("UI/ItemBook/ItemBook_All.csb", [1784]),
    # Trade_All (source_main_trade_window): the same Trade_Popup_Purchase_Batch
    # (Atlas_Hud frame absent from the 523 client) left out; 일괄 구매 is not
    # connected. Every other node of the 서버 / 월드 거래소 is kept.
    ("UI/Trade/Trade_All.csb", [1624]),
    # 비법서 제작 (source_main_gacha_craft_window): Compose_Inventory's SlotSet
    # 7656 names QuickSlotEdit_SlotSet, absent from the 523 client, and its
    # ToolTip 300 is not connected; both left out. Its parents
    # (Compose_Production, Compose_All, ComposeScene) are otherwise whole.
    ("UI/Compose/Compose_Roulette.csb", []),
    ("UI/Compose/Compose_Inventory.csb", [7656, 300]),
    ("UI/Compose/Compose_Production.csb", []),
    ("UI/Compose/Compose_All.csb", []),
    ("UI/ComposeScene.csb", []),
]


def whole_scope_offsets(builder: Builder, member: str, excluded: list[int]) -> list[int]:
    """Every node offset of the original scene except the excluded subtrees."""
    builder.layout_source(member)
    tree = builder.layout_sources.get(member)
    if tree is None:
        raise ValueError('Whole scope source missing: ' + member)
    found, offsets = set(), []

    def walk(node):
        if node['_offset'] in excluded:
            found.add(node['_offset'])
            return
        offsets.append(node['_offset'])
        if node.get('classname') == 'ProjectNode':
            return
        for child in node.get('children', []):
            walk(child)
    walk(tree['nodeTree'])
    if found != set(excluded):
        raise ValueError('Excluded offset not present: ' + member)
    return offsets


def code_members(repo: Path) -> list[str]:
    found = set()
    for pattern in CODE:
        for path in sorted(repo.glob(pattern)):
            found.update(re.findall(r'"(UI/[A-Za-z0-9_/]+\.csb)"', path.read_text(encoding="utf-8")))
    return sorted(found)


def build(source_index: Path, output: Path, repo: Path = REPO, extra_members: list[str] | None = None) -> dict:
    index = json.loads(source_index.read_text())
    files = index.get("source_files", index)
    # Completeness probes share read caches with each other, not with the
    # pack: an incomplete scene's files never reach the output.
    prober = Builder(files, link_originals=True)
    for member, excluded in EARLY_WHOLE_SCOPES:
        prober.node_scene(member, whole_scope_offsets(prober, member, excluded))
    # Parents of a whole scope resolve their scoped children in the probe too.
    for member, excluded in WHOLE_SCOPES:
        prober.node_scene(member, whole_scope_offsets(prober, member, excluded))
    scoped = {member for member, _ in NODE_SCOPES} | {member for member, _ in WHOLE_SCOPES} | {member for member, _ in EARLY_WHOLE_SCOPES}
    entries, skipped = [], {}
    # Scenes named by code not yet on this checkout (open PRs), so one pack
    # serves every pending change; packed by the same closure rule.
    for member in sorted(set(code_members(repo)) | set(UI49_RETAINED) | set(UI51_ADDED) | set(extra_members or [])):
        if member in scoped or member in LAYOUT_ONLY:
            continue
        if member not in files:
            skipped[member] = "absent_from_client"
            continue
        probe = prober.closure(member)
        if probe.blockers:
            skipped[member] = "closure_incomplete"
            continue
        entries.append(member)
    builder = Builder(files, link_originals=True)
    for member, offsets in EXTERNAL_TEXTURE_NODES.items():
        builder.external_texture_nodes[member] = list(offsets)
    for member in LAYOUT_SOURCES:
        builder.layout_source(member)
    for member, excluded in EARLY_WHOLE_SCOPES:
        builder.node_scene(member, whole_scope_offsets(builder, member, excluded))
    for member, offsets in NODE_SCOPES:
        builder.node_scene(member, offsets)
    for member, excluded in WHOLE_SCOPES:
        builder.node_scene(member, whole_scope_offsets(builder, member, excluded))
    pictures = sorted(m for m in files for prefix, suffix in PICTURE_PREFIXES
                      if m.startswith(prefix) and m.endswith(suffix))
    for member in pictures:
        builder.read(member)
    receipt = builder.build(entries, output)
    receipt["pictures"] = len(pictures)
    receipt["entries"] = len(entries)
    receipt["skipped_code_scenes"] = skipped
    (output / "receipt.json").write_text(json.dumps(receipt, indent=2) + "\n")
    return receipt


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--source-index", type=Path, required=True, help="client523_ui_inputs.py source-index.json")
    parser.add_argument("--output", type=Path, required=True, help="new private directory")
    parser.add_argument("--extra-members", type=Path, help="text file: one UI/...csb per line named by code not yet on this checkout")
    args = parser.parse_args(argv)
    if args.output.resolve().is_relative_to(REPO):
        parser.error("Original UI packs must stay outside the public checkout")
    extra = [line.strip() for line in args.extra_members.read_text().splitlines() if line.strip()] if args.extra_members else []
    receipt = build(args.source_index, args.output, extra_members=extra)
    print(json.dumps(receipt, ensure_ascii=False))
    return 0 if receipt["blockers"] == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
