# Claude Code Notification hook -> Windows toast via BurntToast
# 由 Claude Code 的 Notification hook 觸發：讀取 hook 傳來的 JSON（stdin），
# 取出 message 與 cwd，跳出 Windows 右下角桌面通知。
# 標題會帶上工作目錄名稱，方便同時開多個 session 時分辨是哪一個。
#
# 通知採用 "Reminder" scenario：通知會停在畫面上直到你手動關閉，
# 較不容易被錯過；在 Win11「請勿打擾」的優先清單允許提醒時，也較能穿透。
# 若要更可靠地穿透勿擾，請見 README 的「勿擾模式」章節（關閉自動規則 /
# 將 Windows PowerShell 加入優先通知清單）。
#
# 手動測試：
#   printf '{"message":"測試通知","cwd":"C:\\Users\\USER\\Jotty"}' | powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\notify.ps1"

$ErrorActionPreference = 'SilentlyContinue'

# 以 UTF-8 讀取 stdin，避免中文亂碼
try { [Console]::InputEncoding = [System.Text.Encoding]::UTF8 } catch {}
$raw = [Console]::In.ReadToEnd()

$message = ''
$folder  = ''
try {
    $data = $raw | ConvertFrom-Json
    $message = $data.message
    if ($data.cwd) { $folder = Split-Path -Leaf $data.cwd }
} catch {}

if ([string]::IsNullOrWhiteSpace($message)) { $message = '需要你回覆' }

# 標題：有資料夾名就帶上，方便分辨不同 session
$title = 'Claude Code'
if (-not [string]::IsNullOrWhiteSpace($folder)) { $title = "Claude Code · $folder" }

Import-Module BurntToast -ErrorAction SilentlyContinue

# 優先用 BT 管線發持久型（Reminder scenario）通知；失敗則退回最簡單的 toast。
$sent = $false
try {
    $t1      = New-BTText -Content $title
    $t2      = New-BTText -Content $message
    $binding = New-BTBinding -Children $t1, $t2
    $visual  = New-BTVisual -BindingGeneric $binding
    $audio   = New-BTAudio -Source 'ms-winsoundevent:Notification.Reminder'
    $content = New-BTContent -Visual $visual -Audio $audio -Scenario Reminder
    Submit-BTNotification -Content $content -ErrorAction Stop
    $sent = $true
} catch {}

if (-not $sent) {
    # 退回：BurntToast 舊版或管線不可用時，至少發一個一般 toast
    New-BurntToastNotification -Text $title, $message
}
