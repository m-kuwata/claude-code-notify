#!/usr/bin/env python3
"""
AI Notify Logger - Claude Code Hooks Integration
PowerShell監視システム用のログ書き込みスクリプト

使い方: python3 /ai-notify/ai-notify-logger.py
Stop / SubagentStop / Notification フックから stdin 経由で呼ばれる

カスタマイズポイント:
  環境変数 AI_NOTIFY_PROJECT  プロジェクト名を上書き（Dockerのdocker-composeで設定推奨）
  LOG_PATH                    ログ出力先（デフォルト: /ai-notify/claude.log）
  event_configs               イベントごとのログレベル・メッセージ形式
"""
import json
import sys
import datetime
import os
import subprocess
from pathlib import Path

LOG_PATH = "/ai-notify/claude.log"


def get_project_label() -> str:
    """
    表示名を返す。形式: "repo [branch]"
    - AI_NOTIFY_PROJECT 環境変数で repo 名を上書き可能
    - git worktree 内でも正しくメインリポジトリ名を取得
    - git リポジトリでない場合はディレクトリ名にフォールバック
    """
    cwd = os.getcwd()
    env_project = os.environ.get("AI_NOTIFY_PROJECT", "").strip()

    repo_name = None
    branch = ""

    try:
        # worktree list の先頭エントリ = メインリポジトリ（worktree内でも正しく取れる）
        wt = subprocess.run(
            ["git", "worktree", "list", "--porcelain"],
            capture_output=True, text=True, cwd=cwd
        )
        if wt.returncode == 0:
            for line in wt.stdout.splitlines():
                if line.startswith("worktree "):
                    repo_name = Path(line.split(" ", 1)[1].strip()).name
                    break  # 最初のエントリのみ

        # 現在のブランチ
        br = subprocess.run(
            ["git", "branch", "--show-current"],
            capture_output=True, text=True, cwd=cwd
        )
        if br.returncode == 0:
            branch = br.stdout.strip()

    except Exception:
        pass

    name = env_project or repo_name or Path(cwd).name
    return f"{name} [{branch}]" if branch else name


def append_log(level: str, event_name: str, description: str = ""):
    log_dir = Path(LOG_PATH).parent
    try:
        log_dir.mkdir(parents=True, exist_ok=True)
    except Exception as e:
        print(f"Failed to create log directory: {e}", file=sys.stderr)
        return

    timestamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    if description:
        line = f"[{timestamp}] [{level}] {event_name}: {description}\n"
    else:
        line = f"[{timestamp}] [{level}] {event_name}\n"

    try:
        with open(LOG_PATH, "a", encoding="utf-8") as f:
            f.write(line)
    except Exception as e:
        print(f"Error writing log: {e}", file=sys.stderr)
        sys.exit(1)


def main():
    try:
        input_data = json.load(sys.stdin)
    except json.JSONDecodeError:
        sys.exit(0)
    except Exception as e:
        print(f"Error reading input: {e}", file=sys.stderr)
        sys.exit(1)

    event_name = input_data.get("hook_event_name", "UnknownEvent")
    session_id = input_data.get("session_id", "")[:8]
    project = get_project_label()

    # ── カスタマイズポイント: イベントごとのログ内容 ──────────────────────────
    event_configs = {
        "Stop": {
            "level": "INFO",
            "name": "Task completed",
            "description": f"{project} | session: {session_id}",
        },
        "SubagentStop": {
            "level": "INFO",
            "name": "Subagent completed",
            "description": f"{project} | session: {session_id}",
        },
        "Notification": {
            "level": "WARN",
            "name": "Waiting for user input",
            "description": f"Claude is idle (60+ seconds) | {project}",
        },
    }
    # ─────────────────────────────────────────────────────────────────────────

    config = event_configs.get(event_name)
    if config:
        append_log(config["level"], config["name"], config["description"])
    else:
        append_log("INFO", f"{event_name} event occurred", project)

    sys.exit(0)


if __name__ == "__main__":
    main()
