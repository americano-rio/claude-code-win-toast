<#
.SYNOPSIS
    移除 Claude Code 桌面通知 hook。

.DESCRIPTION
    從 %USERPROFILE%\.claude\settings.json 移除指向 notify.ps1 的 Notification hook，
    並刪除 notify.ps1。不會反安裝 BurntToast 模組（其他程式可能仍在用）。

    用法：
        powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
#>

$ErrorActionPreference = 'Stop'
function Write-Ok($msg) { Write-Host "[OK] $msg" -ForegroundColor Green }

$claudeDir = Join-Path $env:USERPROFILE '.claude'
$notifyDst = Join-Path $claudeDir 'notify.ps1'
$settings  = Join-Path $claudeDir 'settings.json'

if ((Test-Path $settings) -and ((Get-Content $settings -Raw).Trim().Length -gt 0)) {
    $root = Get-Content $settings -Raw | ConvertFrom-Json
    if ($root.PSObject.Properties['hooks'] -and $root.hooks.PSObject.Properties['Notification']) {
        Copy-Item $settings "$settings.bak" -Force
        $kept = @()
        foreach ($entry in @($root.hooks.Notification)) {
            $isOurs = $false
            foreach ($h in @($entry.hooks)) { if ($h.command -like '*notify.ps1*') { $isOurs = $true } }
            if (-not $isOurs) { $kept += $entry }
        }
        $root.hooks.Notification = $kept
        # 無 BOM 的 UTF-8 寫入（PS 5.1 的 Set-Content -Encoding UTF8 會加 BOM）
        $json = $root | ConvertTo-Json -Depth 20
        [System.IO.File]::WriteAllText($settings, $json, (New-Object System.Text.UTF8Encoding($false)))
        Write-Ok "已從 settings.json 移除通知 hook（原檔備份為 settings.json.bak）"
    } else {
        Write-Ok "settings.json 內沒有 Notification hook，略過"
    }
} else {
    Write-Ok "找不到 settings.json，略過"
}

if (Test-Path $notifyDst) {
    Remove-Item $notifyDst -Force
    Write-Ok "已刪除 $notifyDst"
}

Write-Host "移除完成。BurntToast 模組保留未動；如需完全移除可執行：Uninstall-Module BurntToast" -ForegroundColor Cyan
