# claude-code-notify

Claude Code の作業完了・待機状態を Windows トースト通知 + サウンドで知らせるシステム。

## 構成

```
claude-code-notify/
├── ai-notify-logger.py   # Claude Code フック → claude.log に書き込む
├── install.sh            # ホストPCへのセットアップ（1回だけ実行）
├── log-watch.ps1         # Windows 側で常駐監視 → トースト＋サウンド通知
├── log-watch.vbs         # log-watch.ps1 をバックグラウンド常駐させる起動スクリプト
├── config.json           # ログパス・サウンドの設定
├── rules.json            # 通知ルール（マッチパターン・サウンド・クールダウン）
└── sounds/               # 通知サウンドファイル（git管理外・手動配置）
    ├── notify.wav
    ├── warn.wav
    └── error.wav
```

## しくみ

```
Claude Code (Stop/SubagentStop/Notification)
    │
    │ フック (stdin に JSON が渡される)
    ▼
ai-notify-logger.py
    │ リポジトリ名・ブランチ名・セッションIDを付与して追記
    ▼
/ai-notify/claude.log
    │
    │ ファイル監視 (Get-Content -Wait)
    ▼
log-watch.ps1 (Windows 常駐)
    │ rules.json のパターンにマッチしたら
    ├── Windows トースト通知
    └── サウンド再生
```

ログ例:
```
[2026-06-07 14:30:00] [INFO] Task completed: booktalk-ai [main] | session: 3e124f8a
[2026-06-07 14:35:10] [WARN] Waiting for user input: Claude is idle (60+ seconds) | booktalk-ai [feature/auth]
```

git worktree で複数の Claude を同時起動している場合もブランチ名で区別されます。

## セットアップ

### 前提

- WSL2 環境
- Windows 側で `log-watch.vbs` を実行済み（スタートアップ登録推奨）

### 1. クローンとサウンドファイルの配置

```bash
git clone https://github.com/m-kuwata/claude-code-notify.git
cd claude-code-notify
```

`sounds/` ディレクトリは git 管理外のため、手動で wav ファイルを配置してください:

```
sounds/notify.wav   # タスク完了時
sounds/warn.wav     # アイドル警告時
sounds/error.wav    # エラー時
```

サウンドが不要な場合は `rules.json` の各ルールで `"sound": null` に設定してください。

### 2. インストール

```bash
./install.sh
```

`install.sh` は以下を行います:

1. `/ai-notify` → このディレクトリへのシンボリックリンクを作成
2. `~/.claude/settings.json` に Stop / SubagentStop / Notification フックを追加

グローバル設定（`~/.claude/settings.json`）への登録なので、**以降は全プロジェクトで自動的に通知が発火します**。プロジェクトごとの設定は不要です。

### Docker コンテナ内の Claude への適用

コンテナ起動時にボリュームマウントを追加するだけです:

```bash
docker run -v /path/to/claude-code-notify:/ai-notify ...
```

docker-compose の場合:

```yaml
volumes:
  - /path/to/claude-code-notify:/ai-notify
```

コンテナ内の Claude がホストの `~/.claude/settings.json` を参照しない場合は、プロジェクトの `.claude/settings.json` に以下を追加してください:

```json
{
  "hooks": {
    "Stop": [
      {"matcher": "", "hooks": [{"type": "command", "command": "python3 /ai-notify/ai-notify-logger.py"}]}
    ],
    "SubagentStop": [
      {"matcher": "", "hooks": [{"type": "command", "command": "python3 /ai-notify/ai-notify-logger.py"}]}
    ],
    "Notification": [
      {"matcher": "idle_prompt", "hooks": [{"type": "command", "command": "python3 /ai-notify/ai-notify-logger.py"}]}
    ]
  }
}
```

## 注意: フックの二重登録

グローバル（`~/.claude/settings.json`）とプロジェクト（`.claude/settings.json`）の両方に同じフックを登録すると **2回発火します**。

`install.sh` 実行後は、各プロジェクトの設定から `ai-notify-logger.py` の登録を削除してください。

## 別PCへの移行

```bash
git clone https://github.com/m-kuwata/claude-code-notify.git
cd claude-code-notify
# sounds/ に wav ファイルを手動配置
./install.sh
```

Windows 側では `log-watch.vbs` の起動（スタートアップ登録）だけ別途行ってください。
