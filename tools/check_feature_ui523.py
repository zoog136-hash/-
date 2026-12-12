#!/usr/bin/env python3
"""Replay the outstanding UI cases on a Linux worker with an existing pack.

    python3 tools/check_feature_ui523.py --list
    python3 tools/check_feature_ui523.py --scan
    python3 tools/check_feature_ui523.py --godot "$GODOT" --pack "$SOURCE523" \
        --map-pack "$TWILIGHT_SOURCE_MAP_PACK"
    # Append --only original_ui_post_window_main_test to run a single case.

Requires the same prepared core source-map directory as ci_core.py and an
extracted --source523-pack root with ui/receipt.json. No network installs,
no changes to the pack. Use a clean checkout and the pinned Godot 4.7.2.
Both crafting pixel checks use the local display or xvfb-run. The helper
never treats a skipped pack or missing GL comparison as completion.
"""
from __future__ import annotations

import argparse
import contextlib
import csv
import re
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

import ci_core

CASES = {
    "warehouse_item_forms_main_test": ("WAREHOUSE_ITEM_FORMS_RESULT", "Storage_All + 창고 NPC", "보관·찾기 취소, 실물 ID와 스택 저장 후 재로드"),
    "original_ui_attendance_window_main_test": ("ATTENDANCE_WINDOW_RESULT", "AttendanceScene + 출석 표", "당일·연속 보상 표시와 순차 수령"),
    "original_ui_post_window_main_test": ("POST_WINDOW_RESULT", "PostScene + 우편 보상 아이콘", "창 닫기·개별·일괄 수령, 사진 3개와 재열기"),
    "original_ui_pass_window_main_test": ("PASS_WINDOW_RESULT", "Pass_All + 패스 표", "무료·프리미엄 보상 수령 전후와 재열기"),
    "enchant_direct_result_test": ("ENCHANT_DIRECT_RESULT", "EnchantScene + 장비·주문서", "실제 강화 후 즉시 결과 표시와 실물 상태"),
    "original_ui_storage_window_test": ("ORIGINAL_UI_STORAGE_WINDOW_RESULT", "ItemClass·창고 스택 표", "잠금·각인·장비 스택을 나눠 표시"),
    "store_bag_line_reuse_main_test": ("STORE_LINE_REUSE_RESULT", "Store_All + 마을 상인", "구매 탭의 가방 조회 수, 매입 변경 후 해당 행 갱신"),
    "store_sell523_test": ("STORE_SELL523_RESULT", "Store_All + BuyList", "매입가·수량과 판매 전후 잔액 검증"),
    "shop_purchase523_test": ("SHOP_PURCHASE523_RESULT", "Store_All + MerchantGoods", "상인 결제·지급·가방 변경 확인"),
    "original_ui_trade_window_test": ("ORIGINAL_UI_TRADE_WINDOW_RESULT", "Trade_All + 마을 거래소 (--main)", "실제 매물 조회·거래와 변경 시 검증"),
    "craft_substitute_autoselect_test": ("CRAFT_SUBSTITUTE_AUTOSELECT_RESULT", "Production_All + 대체 재료", "수량 충족 시 후보, 동시 충족 시 기본, 유효 직접 선택 유지"),
    "craft_substitute_touch_main_test": ("CRAFT_SUBSTITUTE_TOUCH_RESULT", "Production_All + 대체 슬롯", "재료 후보를 손으로 선택해 실제 선택 상태 확인"),
    "shop_original_rules523_main_test": ("SHOP_ORIGINAL_RULES523_RESULT", "MerchantGoods + NPC 정의", "원본 상품·묶음·지급 조건 검증"),
    "craft_result_stamp_position_main_test": ("CRAFT_STAMP_RESULT", "ProductionResultScene", "결과 도장 위치와 표시 확인"),
    "craft_progress_presentation_main_test": ("CRAFT_PROGRESS_RESULT", "Production_All + GL 화면", "제작 진행 표시 유무와 픽셀 차이 검증"),
    "original_character_lobby_test": ("ORIGINAL_CHARACTER_LOBBY_RESULT", "원본 로비 선택·생성 UI", "생성, 선택, 이전으로 돌아와 선택 캐릭터 확인"),
    "reward_select_outside_close_main_test": ("REWARD_SELECT_POINTER_RESULT", "RewardSelectBoxScene + 원본 인벤토리", "외부 닫기 후 실제 퀵슬롯 드래그와 미지급 확인"),
    "stat_detail_bookmark_test": ("STAT_DETAIL_BOOKMARK_RESULT", "CharacterInfo_StatInfo_Detail", "즐겨찾기 후 창을 다시 열어 상태 확인"),
    "clan523_test": ("CLAN523_RESULT", "ClanPolicies·혈맹 원본 정의", "가입 요건과 기부·주간 보상 검증"),
    "clan523_society_test": ("CLAN523_SOCIETY_RESULT", "ClanMemberRank·혈맹 레이드 정의", "신청 승인·승급·외교·레이드 입장과 열쇠 차감"),
    "schedule_option_tab_main_test": ("SCHEDULE_OPTION_TAB_MAIN_RESULT", "Schedule_Tap_Option", "옵션 변경 및 저장 반영 확인"),
}
GL_CASES = {"craft_progress_presentation_main_test", "craft_result_stamp_position_main_test"}


def scan(root):
    """Static review candidates. Visibility and ownership need a runtime check."""
    catalog = root / "docs/ui/523-feature-controls.tsv"
    sources = {}
    with catalog.open(encoding="utf-8") as stream:
        for row in csv.DictReader(stream, delimiter="\t"):
            action = row["callback_or_construction"]
            if not action.isidentifier():
                continue
            path = row["source"]
            if path not in sources:
                sources[path] = (root / path).read_text(encoding="utf-8")
            match = re.search(r"^func " + re.escape(action) + r"\(.*?\n((?:\t.*\n|\n)*)",
                              sources[path], re.MULTILINE)
            if not match:
                continue  # Methods on a different owner are not automatically broken.
            body = [part.strip() for part in match[1].splitlines()
                    if part.strip() and not part.lstrip().startswith("#")]
            kind = ""
            if body in (["pass"], ['return {"ok":true}']):
                kind = "inert"
            elif action in ("_say", "_notice", "_message_tap") or (
                len(body) <= 3 and any(part.startswith(("_message(", "return _say(")) for part in body)
            ):
                kind = "notice"
            if kind:
                print(row["control_id"], kind, action, row["control_pattern"], sep="\t")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("--scan", action="store_true")
    parser.add_argument("--only", action="append", choices=CASES)
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--pack", type=Path)
    parser.add_argument("--map-pack", type=Path, default=os.getenv("TWILIGHT_SOURCE_MAP_PACK"))
    args = parser.parse_args()
    if args.scan:
        scan(Path(__file__).resolve().parents[1])
        return 0
    selected = list(dict.fromkeys(args.only or CASES))
    if args.list:
        for name in selected:
            print(name, *CASES[name][1:], sep="\t")
        return 0
    if sys.platform != "linux":
        parser.error("use a Linux worker for XDG profile isolation")
    binary = shutil.which(args.godot)
    if not binary:
        parser.error("missing Godot executable")
    binary = str(Path(binary).resolve())
    if not args.map_pack or not args.map_pack.is_dir():
        parser.error("missing prepared --map-pack directory")
    if not args.pack or not (args.pack / "ui/receipt.json").is_file():
        parser.error("missing --source523-pack root or ui/receipt.json")
    root = Path(__file__).resolve().parents[1]
    user = ci_core.with_ui_pack_arg(["--source523-pack=" + str(args.pack.resolve())])
    _, extra = ci_core.load_pack_check_config(root / "tools/ci_source523_pack_checks.json")
    flags = dict(ci_core.CHECKS)
    env = dict(os.environ, TWILIGHT_SOURCE_MAP_PACK=str(args.map_pack.resolve()))
    counts = {"passed": 0, "skipped": 0, "failed": 0}
    with tempfile.TemporaryDirectory(prefix="twilight-ui523-") as directory:
        work = Path(directory)
        project = work / "project"
        env.update(XDG_DATA_HOME=str(work / "data"), XDG_CACHE_HOME=str(work / "cache"),
                   XDG_CONFIG_HOME=str(work / "config"))
        ci_core.stage(root, project)
        ci_core.run([binary, "--headless", "--path", str(project), "--editor", "--import", "--quit"],
                    project, work / "import.txt", env, 1800)
        ci_core.CHECK_TIMEOUT = 900
        ci_core.STALL_AFTER_ERROR = 60
        for name in selected:
            marker, needed, action = CASES[name]
            command = [binary, "--headless"]
            if name in GL_CASES:
                if env.get("DISPLAY") or env.get("WAYLAND_DISPLAY"):
                    command = [binary, "--rendering-method", "gl_compatibility"]
                elif shutil.which("xvfb-run"):
                    command = ["xvfb-run", "-a", binary, "--rendering-method", "gl_compatibility"]
                # Both tests compare authored frames. A software renderer can
                # otherwise finish the clip before the reference capture.
                command.extend(["--fixed-fps", "60", "--audio-driver", "Dummy"])
            command += ["--path", str(project), "--script", "res://tests/" + name + ".gd",
                        "--", *flags[name], *user, *extra.get(name, [])]
            log = work / (name + ".txt")
            status = "failed"
            try:
                # Keep raw output private, including identifiers and local paths.
                with (work / "diagnostics.txt").open("w") as sink, contextlib.redirect_stdout(sink):
                    result = ci_core.run_check(name, command, project, log, env, marker, isolate_profile=True)
                status = result["status"]
            except (RuntimeError, subprocess.SubprocessError, OSError, ValueError) as exc:
                print(name, type(exc).__name__, file=sys.stderr)
            counts[status] += 1
            detail = () if status == "passed" else (needed, action)
            print(status, name, *detail, sep="\t", flush=True)
    print("FEATURE_UI_PACK", json.dumps(counts))
    return int(counts["passed"] != len(selected))


if __name__ == "__main__":
    sys.exit(main())
