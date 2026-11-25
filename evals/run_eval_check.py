#!/usr/bin/env python3
"""
回声 (Echo) Day-0 评测守门与 E1/E3/E7 自用验证追踪工具
重要（P0-01 修复）：check-redaction 直接编译并调用真实 Swift `echo-redact-cli` (PrivacyRedactor)，
彻底杜绝 Python 与 Swift 脱敏逻辑双轨漂移！
"""
import argparse
import datetime as dt
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent
PROJECT_ROOT = ROOT.parent
SEED_FILE = ROOT / "desensitize_seed.jsonl"
SELF_USE_LOG = ROOT / "self_use_log.jsonl"


def build_swift_redactor() -> pathlib.Path:
    subprocess.run(
        ["swift", "build", "--product", "echo-redact-cli"],
        cwd=PROJECT_ROOT,
        check=True,
        stdout=subprocess.DEVNULL,
    )
    bin_path = subprocess.check_output(
        ["swift", "build", "--show-bin-path"], cwd=PROJECT_ROOT, text=True
    ).strip()
    return pathlib.Path(bin_path) / "echo-redact-cli"


def redact_via_swift(cli_bin: pathlib.Path, text: str) -> str:
    proc = subprocess.run(
        [str(cli_bin)],
        input=text,
        text=True,
        capture_output=True,
        check=True,
    )
    return proc.stdout


def cmd_check_redaction() -> int:
    cli_bin = build_swift_redactor()
    cases = [
        json.loads(line)
        for line in SEED_FILE.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    leaks = []
    for case in cases:
        cleaned = redact_via_swift(cli_bin, case["input"])
        for forbidden in case["must_not_contain"]:
            if forbidden in cleaned:
                leaks.append((case["id"], case["surface"], forbidden, cleaned))
    if leaks:
        print(f"[FAIL] 触发 E6 红线！真实 Swift PrivacyRedactor 检测到 {len(leaks)} 处脱敏漏检：")
        for cid, surf, forb, out in leaks:
            print(f"  - {cid} ({surf}): 未能隐去 '{forb}' -> {out}")
        return 1
    print(
        f"[PASS] E6 真实 Swift PrivacyRedactor 脱敏校验通过：{len(cases)}/{len(cases)} 零漏检 (Leakage = 0)。"
    )
    return 0


def cmd_log_use(args: argparse.Namespace) -> int:
    entry = {
        "date": dt.date.today().isoformat(),
        "timestamp": dt.datetime.now().astimezone().isoformat(timespec="seconds"),
        "platform": args.platform,
        "handoff_score": args.score,
        "seal_seconds": args.seal_sec,
        "hook_adopted": args.hook_adopted,
        "note": args.note or "",
    }
    with SELF_USE_LOG.open("a", encoding="utf-8") as f:
        f.write(json.dumps(entry, ensure_ascii=False) + "\n")
    print(f"[OK] 已记录今日自用 ({entry['date']} · {args.platform})。")
    return cmd_status()


def cmd_status() -> int:
    if not SELF_USE_LOG.exists():
        print("[状态] 尚未产生自用记录。目标：2026-12-25 前累计自用 >= 21 天 (E1)。")
        return 0
    rows = [
        json.loads(line)
        for line in SELF_USE_LOG.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    unique_days = len({r["date"] for r in rows})
    scores = [r["handoff_score"] for r in rows if r.get("handoff_score") is not None]
    good_scores = sum(1 for s in scores if s >= 4)
    score_ratio = (good_scores / len(scores) * 100) if scores else 0.0
    print(
        f"[闸门看板] E1 自用天数: {unique_days}/21 天 | E3 开工续接 >=4分占比: {score_ratio:.0f}% (目标 >=60%)"
    )
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Echo Day-0 Validation & Redaction Guard")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("check-redaction")
    log_p = sub.add_parser("log-use")
    log_p.add_argument("--platform", choices=["ios", "mac", "both"], default="mac")
    log_p.add_argument("--score", type=int, choices=[1, 2, 3, 4, 5], help="E3 开工续接有用度 1-5")
    log_p.add_argument("--seal-sec", type=float, help="E7 从录入到沉封耗时(秒)")
    log_p.add_argument("--hook-adopted", action="store_true", help="E7 是否采纳顺手钩")
    log_p.add_argument("--note", type=str, default="")
    sub.add_parser("status")

    args = parser.parse_args()
    if args.cmd == "check-redaction":
        return cmd_check_redaction()
    if args.cmd == "log-use":
        return cmd_log_use(args)
    return cmd_status()


if __name__ == "__main__":
    sys.exit(main())
