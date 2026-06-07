# ============================================================
# log-watch.ps1
#
# AI / Claude / Docker / WSL から吐かれるログを監視して
# ルールに応じて Windows Toast + サウンド通知を行う常駐スクリプト
#
# 特徴:
# - Mutex による多重起動防止
# - rules.json によるルールエンジン
# - クールダウン付き（通知連打防止）
# - 起動時 Toast 通知あり（生存確認）
# - vbs から起動される前提（自己死活監視）
# ============================================================


# ============================================================
# ★ 多重起動防止（Mutex）
# ============================================================
$mutexName = "Global\AI_NOTIFY_LOG_WATCHER"
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, $mutexName, [ref]$createdNew)

if (-not $createdNew) {
    # すでに起動中の Watcher がいる場合は即終了
    exit
}


# ============================================================
# 実行中の ps1 が置かれているディレクトリ
# （相対パス解決の基準）
# ============================================================
$BaseDir = Split-Path -Parent $MyInvocation.MyCommand.Path


# ============================================================
# 設定ファイル読み込み
# ============================================================
$configPath = Join-Path $BaseDir "config.json"

if (-not (Test-Path $configPath)) {
    Write-Host "❌ config.json が見つかりません: $configPath"
    exit 1
}

$config = Get-Content $configPath -Raw | ConvertFrom-Json


# ============================================================
# 各種パス（相対 → 絶対）
# ============================================================
$logPath   = Join-Path $BaseDir $config.logPath
$rulesPath = Join-Path $BaseDir $config.rulesPath


# ============================================================
# ログファイルがなければ作成
# ============================================================
if (-not (Test-Path $logPath)) {
    New-Item -ItemType File -Path $logPath -Force | Out-Null
}


# ============================================================
# ルール読み込み
# ============================================================
if (-not (Test-Path $rulesPath)) {
    Write-Host "❌ rules.json が見つかりません: $rulesPath"
    exit 1
}

$Rules = Get-Content $rulesPath -Raw | ConvertFrom-Json


# ============================================================
# Toast 通知用関数
# ============================================================
function Show-Toast {
    param (
        [string]$Title,
        [string]$Message
    )

    [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] > $null

    $template = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent(2)
    $text = $template.GetElementsByTagName("text")

    $text.Item(0).AppendChild($template.CreateTextNode($Title)) > $null
    $text.Item(1).AppendChild($template.CreateTextNode($Message)) > $null

    $toast = [Windows.UI.Notifications.ToastNotification]::new($template)
    [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier("AI Notify").Show($toast)
}


# ============================================================
# サウンドプレイヤー初期化（キャッシュ）
# ============================================================
$Players = @{}

foreach ($key in $config.sounds.PSObject.Properties.Name) {
    $soundPath = Join-Path $BaseDir $config.sounds.$key

    if (Test-Path $soundPath) {
        $player = New-Object System.Media.SoundPlayer $soundPath
        $player.Load()
        $Players[$key] = $player
    }
    else {
        Write-Host "⚠️ サウンドファイルが見つかりません: $soundPath"
    }
}


# ============================================================
# クールダウン管理用
# ============================================================
$LastFired = @{}


# ============================================================
# ★ 起動通知（Watcher 生存確認）
# ============================================================
Show-Toast "AI Notify Watcher" "起動しました 🚀"
Write-Host "🚀 AI Notify Watcher started"
Write-Host "📄 Watching log: $logPath"


# ============================================================
# ログ監視開始
# ============================================================
Get-Content -Path $logPath -Wait -Tail 0 | ForEach-Object {

    $line = $_

    foreach ($rule in $Rules) {

        # 正規表現マッチ判定
        if ($line -match $rule.match) {

            $now = Get-Date

            # クールダウン判定
            if ($LastFired.ContainsKey($rule.name)) {
                $elapsed = ($now - $LastFired[$rule.name]).TotalSeconds
                if ($elapsed -lt $rule.cooldown) {
                    break
                }
            }

            # デバッグ用ログ
            Write-Host "[$($rule.level)] $($rule.name)"

            # サウンド通知
            if ($rule.sound -and $Players.ContainsKey($rule.sound)) {
                $Players[$rule.sound].Play()
            }

            # Toast 通知
            if ($rule.toast -eq $true) {
                Show-Toast "$($rule.level): $($rule.name)" $line
            }

            # 発火時刻記録
            $LastFired[$rule.name] = $now

            break
        }
    }
}
