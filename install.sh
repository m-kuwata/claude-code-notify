#!/bin/bash
# Claude Code の Stop/SubagentStop/Notification フックを全プロジェクトに一括登録する
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
HOOK_CMD="python3 /ai-notify/ai-notify-logger.py"
SETTINGS="$HOME/.claude/settings.json"

echo "=== AI Notify インストール ==="
echo "インストール元: $SCRIPT_DIR"

# 1. /ai-notify シンボリックリンク
if [ -L /ai-notify ]; then
    sudo ln -sf "$SCRIPT_DIR" /ai-notify
    echo "✓ /ai-notify シンボリックリンクを更新"
elif [ -e /ai-notify ]; then
    echo "✗ /ai-notify が既に存在します（シンボリックリンクではない）"
    echo "  手動で削除してから再実行: sudo rm -rf /ai-notify"
    exit 1
else
    sudo ln -sf "$SCRIPT_DIR" /ai-notify
    echo "✓ /ai-notify シンボリックリンクを作成"
fi

# 2. ~/.claude/settings.json にグローバル hooks を追加
mkdir -p "$HOME/.claude"

python3 - "$SETTINGS" "$HOOK_CMD" << 'PYEOF'
import json, sys
from pathlib import Path

settings_path = Path(sys.argv[1])
hook_cmd = sys.argv[2]

settings = {}
if settings_path.exists():
    settings = json.loads(settings_path.read_text())

hooks = settings.setdefault("hooks", {})

def add_hook(event, matcher, cmd):
    entries = hooks.setdefault(event, [])
    for entry in entries:
        for h in entry.get("hooks", []):
            if h.get("command") == cmd:
                return False  # 既存
    entries.append({"matcher": matcher, "hooks": [{"type": "command", "command": cmd}]})
    return True

changed = False
changed |= add_hook("Stop",         "",            hook_cmd)
changed |= add_hook("SubagentStop", "",            hook_cmd)
changed |= add_hook("Notification", "idle_prompt", hook_cmd)

settings_path.write_text(json.dumps(settings, indent=2, ensure_ascii=False) + "\n")
print("✓ ~/.claude/settings.json を更新" if changed else "✓ hooks は既に登録済み")
PYEOF

echo ""
echo "=== 完了 ==="
echo "Docker で使う場合は以下をボリュームマウントに追加:"
echo "  -v $SCRIPT_DIR:/ai-notify"
