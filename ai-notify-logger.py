#!/usr/bin/env python3
"""
AI Notify Logger - Claude Code Hooks Integration
PowerShell監視システム用のログ書き込みスクリプト

使い方: python3 /ai-notify/ai-notify-logger.py
Stop / SubagentStop / Notification フックから stdin 経由で呼ばれる
"""
import json
import sys
import datetime
import os
from pathlib import Path

LOG_PATH = "/ai-notify/claude.log"


def get_project_name() -> str:
    cwd = os.getcwd()
    # git リポジトリのルート名を優先
    try:
        import subprocess
        result = subprocess.run(
            ["git", "rev-parse", "--show-toplevel"],
            capture_output=True, text=True, cwd=cwd
        )
        if result.returncode == 0:
            return Path(result.stdout.strip()).name
    except Exception:
        pass
    return Path(cwd).name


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
    project = get_project_name()

    event_configs = {
        "Stop": {
            "level": "INFO",
            "name": "Task completed",
            "description": f"project: {project} | session: {session_id}"
        },
        "SubagentStop": {
            "level": "INFO",
            "name": "Subagent completed",
            "description": f"project: {project} | session: {session_id}"
        },
        "Notification": {
            "level": "WARN",
            "name": "Waiting for user input",
            "description": f"Claude is idle (60+ seconds) | project: {project}"
        }
    }

    config = event_configs.get(event_name)
    if config:
        append_log(config["level"], config["name"], config["description"])
    else:
        append_log("INFO", f"{event_name} event occurred", f"project: {project}")

    sys.exit(0)


if __name__ == "__main__":
    main()
