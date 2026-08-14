# Claude Code 桌面通知 (Windows Toast Notification)

當你在**終端機**使用 Claude Code 時，若 Claude 需要你授權、或向你提問，
Windows 右下角會自動跳出桌面通知 —— 不必一直切回終端機盯著看。

底層原理：Claude Code 的 **Notification hook** 觸發一支 PowerShell 腳本，
用 [BurntToast](https://github.com/Windos/BurntToast) 模組跳出系統通知。

---

## 內容物

| 檔案 | 用途 |
|------|------|
| `notify.ps1` | 通知腳本。讀取 hook 傳來的 JSON（stdin），跳出 toast |
| `install.ps1` | 自動安裝：裝 BurntToast、部署腳本、合併 hook |
| `uninstall.ps1` | 移除 hook 與腳本 |
| `README.md` | 本說明（含給 AI 的安裝指引） |

---

## 需求

- Windows 10 / 11
- Windows PowerShell 5.1（系統內建）或 PowerShell 7
- 已安裝 Claude Code（終端機版）
- 網路（第一次安裝 BurntToast 需要）

---

## 快速安裝（給人）

在 PowerShell 執行：

```powershell
cd "P:\03ClaudeCode\10.PS ToastNotificationOnWin"
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

安裝完會自動跳一則測試通知。若之後 hook 沒有自動觸發，
在 Claude Code 內打一次 `/hooks`（會重載設定）或重開 session 即可。

**移除：**

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

---

## 給 AI 助手的安裝指引

> 如果你是別人的 AI 助手，使用者要你「照這份方法把桌面通知裝好」，
> 請依序執行下列步驟。所有指令都在 Windows PowerShell 下執行。

### 前置說明
- 目標檔案：`%USERPROFILE%\.claude\notify.ps1` 與 `%USERPROFILE%\.claude\settings.json`
- 不需要系統管理員權限。
- **務必先讀取現有 `settings.json` 再合併，不可整檔覆蓋**（會清掉使用者其他設定）。

### 步驟 1 — 安裝 BurntToast 模組
```powershell
if (-not (Get-Module -ListAvailable -Name BurntToast)) {
    Install-Module BurntToast -Scope CurrentUser -Force -AllowClobber
}
```
若 `Install-Module` 失敗，通常是缺 NuGet provider 或 TLS：
```powershell
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force
Install-Module BurntToast -Scope CurrentUser -Force -AllowClobber
```

### 步驟 2 — 建立 notify.ps1
把本資料夾的 `notify.ps1` 複製到 `%USERPROFILE%\.claude\notify.ps1`。
（若沒有本資料夾，可直接照下方「notify.ps1 完整內容」新建一份。）

```powershell
$claudeDir = Join-Path $env:USERPROFILE '.claude'
New-Item -ItemType Directory -Path $claudeDir -Force | Out-Null
# 把 notify.ps1 寫入 $claudeDir\notify.ps1（內容見文末）
```

### 步驟 3 — 合併 Notification hook 進 settings.json
hook 指令（`<PATH>` 換成實際的 `notify.ps1` 絕對路徑）：
```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "<PATH>"
```

要加入的 JSON 結構：
```json
{
  "hooks": {
    "Notification": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"C:\\Users\\<你>\\.claude\\notify.ps1\""
          }
        ]
      }
    ]
  }
}
```

**合併規則（重要）：**
- 若 `settings.json` 不存在 → 建立一份只含上面 `hooks` 的檔案。
- 若已存在 → 讀進來，只在 `hooks.Notification` 陣列**附加**這個項目，其餘設定原封不動。
- 若 `hooks.Notification` 內已有指令含 `notify.ps1` → 視為已安裝，不要重複加。

可用這段 PowerShell 安全合併：
```powershell
$settings = Join-Path $env:USERPROFILE '.claude\settings.json'
$notify   = Join-Path $env:USERPROFILE '.claude\notify.ps1'
$cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$notify`""

if ((Test-Path $settings) -and ((Get-Content $settings -Raw).Trim().Length -gt 0)) {
    $root = Get-Content $settings -Raw | ConvertFrom-Json
} else {
    $root = [pscustomobject]@{}
}
if (-not $root.PSObject.Properties['hooks']) { $root | Add-Member hooks ([pscustomobject]@{}) }
if (-not $root.hooks.PSObject.Properties['Notification']) { $root.hooks | Add-Member Notification @() }

$already = $false
foreach ($e in @($root.hooks.Notification)) { foreach ($h in @($e.hooks)) { if ($h.command -like '*notify.ps1*') { $already = $true } } }
if (-not $already) {
    $entry = [pscustomobject]@{ matcher=''; hooks=@([pscustomobject]@{ type='command'; command=$cmd }) }
    $root.hooks.Notification = @(@($root.hooks.Notification) + $entry)
    $root | ConvertTo-Json -Depth 20 | Set-Content $settings -Encoding UTF8
}
```

### 步驟 4 — 驗證
```powershell
'{"message":"測試通知"}' | powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\notify.ps1"
```
畫面右下角應跳出「Claude Code / 測試通知」。若沒有，檢查 Windows「設定 → 系統 → 通知」與「專注模式(勿擾)」是否擋掉。

### 步驟 5 — 收尾提醒使用者
告訴使用者：settings.json 剛改，若 hook 沒馬上生效，在 Claude Code 內打一次 `/hooks` 或重開 session 即可。

---

## 運作方式

- **觸發時機**：Claude Code 需要權限、或閒置等你回覆時，會發出 Notification 事件。
- **傳入資料**：hook 從 stdin 收到 JSON，內含 `message`（Claude 的提示文字）與 `cwd`
  （工作目錄）等欄位。`notify.ps1` 取出 `message` 當內文，並用 `cwd` 的資料夾名稱當標題
  （`Claude Code · 資料夾名`），方便同時開多個 session 時分辨是哪一個在等你。
- **走哪個 PowerShell**：hook 指令明確呼叫 `powershell.exe`（Windows PowerShell 5.1），
  即 BurntToast 安裝所在的環境，避免 pwsh 7 找不到模組。

---

## 客製化

- **通知不要一直停在畫面上**：把 `notify.ps1` 的 `-Scenario Reminder` 改成
  `-Scenario Default`（會像一般通知幾秒後自動收起，但較容易錯過）。
- **換提示音**：改 `New-BTAudio -Source` 的值，例如
  `ms-winsoundevent:Notification.Default`、`Notification.IM`、`Notification.Looping.Alarm`。
- **改標題文字**：把 `'Claude Code'` 換成你要的標題。
- **關閉**：在 Claude Code 內打 `/hooks` 停用，或執行 `uninstall.ps1`。

---

## 看不到通知？Win11 勿擾模式（Do Not Disturb）

Windows 11 會在某些情況**自動開啟「請勿打擾」**，此時通知被靜靜收進通知中心、
不會跳橫幅。最常見的觸發是**在全螢幕應用程式時**——你把終端機開全螢幕跑
Claude Code，剛好命中這條規則。

本包的 `notify.ps1` 已改用 **Reminder scenario**（通知停在畫面上不自動消失，
較不易錯過；勿擾優先清單允許提醒時也較能穿透）。但要**真正保證**在自動勿擾時
仍看得到，請擇一做機器層設定：

**做法 A — 關掉自動勿擾規則（治本，推薦）**
`設定 → 系統 → 通知 → 自動開啟「請勿打擾」`，取消勾選：
- ☐ 僅在使用全螢幕模式的應用程式時
- ☐ 複製顯示器時（投影/會議常見）

**做法 B — 保留勿擾，但放行 Claude Code 通知**
`設定 → 系統 → 通知 → 設定優先通知 → 應用程式 → 新增應用程式`，
加入 **Windows PowerShell**（本工具的 toast 就是掛在這個 App 身分下，
AppUserModelID：`{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe`）。
這樣即使在勿擾中，Claude Code 的通知仍會跳出，其他 App 照樣被靜音。

---

## 疑難排解

| 症狀 | 處理 |
|------|------|
| 中文變亂碼 | 確認用的是本包的 `notify.ps1`（已設定 UTF-8 讀取 stdin） |
| 沒跳通知 | 先看上方「Win11 勿擾模式」；再確認 Windows 通知已開、BurntToast 已安裝 |
| hook 沒觸發 | 在 Claude Code 打 `/hooks` 重載，或重開 session |
| `Install-Module` 失敗 | 見上方步驟 1 的 NuGet / TLS 補救指令 |

---

## notify.ps1 完整內容（供無檔可複製時新建）

> 存檔請用 **UTF-8 with BOM**，否則 Windows PowerShell 5.1 會用系統碼頁誤判中文。

```powershell
$ErrorActionPreference = 'SilentlyContinue'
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
$title = 'Claude Code'
if (-not [string]::IsNullOrWhiteSpace($folder)) { $title = "Claude Code · $folder" }
Import-Module BurntToast -ErrorAction SilentlyContinue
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
if (-not $sent) { New-BurntToastNotification -Text $title, $message }
```
