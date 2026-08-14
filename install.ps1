<#
.SYNOPSIS
    安裝 Claude Code (Windows) 桌面通知 hook。

.DESCRIPTION
    當 Claude Code 需要你授權或向你提問時，跳出 Windows 右下角桌面通知，
    不必一直切回終端機盯著看。

    本腳本會：
      1. 安裝 BurntToast PowerShell 模組（若尚未安裝）
      2. 複製 notify.ps1 到 %USERPROFILE%\.claude\notify.ps1
      3. 把 Notification hook 合併進 %USERPROFILE%\.claude\settings.json
         （保留既有設定，且不重複加入）

.NOTES
    在「Windows PowerShell 5.1」或「PowerShell 7」下執行皆可。
    毋須系統管理員權限（模組以 -Scope CurrentUser 安裝）。

    用法：
        cd "P:\03ClaudeCode\10.PS ToastNotificationOnWin"
        powershell -ExecutionPolicy Bypass -File .\install.ps1
#>

$ErrorActionPreference = 'Stop'

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    [OK] $msg" -ForegroundColor Green }
function Write-Warn2($msg){ Write-Host "    [!] $msg" -ForegroundColor Yellow }

$scriptDir  = Split-Path -Parent $MyInvocation.MyCommand.Path
$notifySrc  = Join-Path $scriptDir 'notify.ps1'
$claudeDir  = Join-Path $env:USERPROFILE '.claude'
$notifyDst  = Join-Path $claudeDir 'notify.ps1'
$settings   = Join-Path $claudeDir 'settings.json'

Write-Host ""
Write-Host "Claude Code 桌面通知安裝程式" -ForegroundColor White
Write-Host "--------------------------------------------------"

# --- 1. 安裝 BurntToast ---------------------------------------------------
Write-Step "檢查 BurntToast 模組"
if (Get-Module -ListAvailable -Name BurntToast) {
    Write-Ok "已安裝"
} else {
    Write-Warn2 "未安裝，開始下載安裝…"
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
    try {
        Get-PackageProvider -Name NuGet -ErrorAction Stop | Out-Null
    } catch {
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force | Out-Null
    }
    Install-Module BurntToast -Scope CurrentUser -Force -AllowClobber
    Write-Ok "BurntToast 安裝完成"
}

# --- 2. 複製 notify.ps1 ---------------------------------------------------
Write-Step "部署通知腳本"
if (-not (Test-Path $claudeDir)) { New-Item -ItemType Directory -Path $claudeDir -Force | Out-Null }
if (-not (Test-Path $notifySrc)) { throw "找不到來源檔：$notifySrc" }
Copy-Item -Path $notifySrc -Destination $notifyDst -Force
Write-Ok "已複製到 $notifyDst"

# --- 3. 合併 Notification hook 進 settings.json --------------------------
Write-Step "設定 Notification hook（settings.json）"

$hookCommand = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$notifyDst`""

# 讀取或建立 settings 物件
if ((Test-Path $settings) -and ((Get-Content $settings -Raw).Trim().Length -gt 0)) {
    $root = Get-Content $settings -Raw | ConvertFrom-Json
    # 先備份
    Copy-Item $settings "$settings.bak" -Force
    Write-Ok "已備份原設定至 settings.json.bak"
} else {
    $root = [pscustomobject]@{}
}

# 確保 hooks 節點
if (-not $root.PSObject.Properties['hooks']) {
    $root | Add-Member -NotePropertyName hooks -NotePropertyValue ([pscustomobject]@{})
}
$hooks = $root.hooks
if (-not $hooks.PSObject.Properties['Notification']) {
    $hooks | Add-Member -NotePropertyName Notification -NotePropertyValue @()
}

# 是否已存在指向 notify.ps1 的 hook
$existing = @($hooks.Notification)
$already = $false
foreach ($entry in $existing) {
    foreach ($h in @($entry.hooks)) {
        if ($h.command -like '*notify.ps1*') { $already = $true }
    }
}

if ($already) {
    Write-Ok "hook 已存在，略過（未重複加入）"
} else {
    $newEntry = [pscustomobject]@{
        matcher = ''
        hooks   = @([pscustomobject]@{ type = 'command'; command = $hookCommand })
    }
    $hooks.Notification = @($existing + $newEntry)
    # 以「無 BOM 的 UTF-8」寫入：JSON 不應含 BOM，且 PS 5.1 的
    # Set-Content -Encoding UTF8 會加 BOM，故改用 .NET 寫檔（跨版本一致）。
    $json = $root | ConvertTo-Json -Depth 20
    [System.IO.File]::WriteAllText($settings, $json, (New-Object System.Text.UTF8Encoding($false)))
    Write-Ok "hook 已寫入 settings.json"
}

# --- 4. 測試通知 ----------------------------------------------------------
Write-Step "送出一則測試通知"
'{"message":"安裝完成 — 這是測試通知，你看到我了嗎？"}' |
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File $notifyDst
Write-Ok "已送出（請看畫面右下角）"

Write-Host ""
Write-Host "安裝完成！" -ForegroundColor Green
Write-Host "若通知未來沒有自動觸發，請在 Claude Code 內打一次 /hooks（重載設定）或重開 session。"
Write-Host ""
