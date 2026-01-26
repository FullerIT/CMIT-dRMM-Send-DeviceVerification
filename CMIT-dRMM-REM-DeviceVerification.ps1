<#
CMIT-dRMM-REM-DeviceVerification.ps1
pellis@cmitsolutions.com
2026.01.02.003

Description:
This is a way for windows endpoint devices to send their basic details in to a Teams Channel that your helpdesk has access to.
This helps when the end user can't be easily directed through the menu options, this might not help uses that have chaos for a desktop.

Changelog: Added icon

Required setup steps:
Make a new Channel to receive this data from your endpoint devices.
On the channel

#>

$ErrorActionPreference = 'Stop'

$BaseDir      = 'C:\CMIT'
$ScriptPath   = Join-Path $BaseDir 'Send-DeviceVerification.ps1'
$ShortcutPath = Join-Path $env:PUBLIC 'Desktop\Support ID.lnk'

$WebhookUrl = [Environment]::GetEnvironmentVariable('WebHookURL', 'Process')
if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    throw "Missing required env var '$WebhookUrl'. Provide it via RMM at install time."
}
$SiteVar = [Environment]::GetEnvironmentVariable('CS_PROFILE_NAME', 'Process')

if (-not (Test-Path $BaseDir)) {
    New-Item -Path $BaseDir -ItemType Directory -Force | Out-Null
}

# Build the deployed script content (webhook injected here)
$ScriptContent = @"
`$ErrorActionPreference = 'Stop'

`$WebhookURL = '$WebhookUrl'

`$device = `$env:COMPUTERNAME
`$user   = `$env:USERNAME
`$site = '$SiteVar'
`$ts     = (Get-Date -Format s)
`$os     = [System.Environment]::OSVersion.VersionString

`$makeModel = Get-CimInstance Win32_ComputerSystem | ForEach-Object { "`$(`$_.Manufacturer) `$(`$_.Model)" }

`$ip = Get-NetIPAddress |
    Where-Object { `$_.AddressFamily -eq 'IPv4' -and `$_.PrefixOrigin -eq 'Dhcp' } |
    Select-Object -First 1 -ExpandProperty IPAddress

`$body = @{
    type = "Alert"
    attachments = @(
        @{
            contentType = "application/vnd.microsoft.card.adaptive"
            content = @{
                '`$schema' = "http://adaptivecards.io/schemas/adaptive-card.json"
                type = "AdaptiveCard"
                version = "1.2"
                body = @(
                    @{ type = "TextBlock"; text = "Device: `$device" }
                    @{ type = "TextBlock"; text = "User: `$user" }
                    @{ type = "TextBlock"; text = "Site: `$site" }
                    @{ type = "TextBlock"; text = "Timestamp: `$ts" }
                    @{ type = "TextBlock"; text = "Operating System: `$os" }
                    @{ type = "TextBlock"; text = "Make & Model: `$makeModel" }
                    @{ type = "TextBlock"; text = "IP Address: `$ip" }
                )
            }
        }
    )
}

Invoke-RestMethod -Method POST -Uri `$WebhookURL -ContentType "application/json" -Body (`$body | ConvertTo-Json -Depth 6)
"@

# Write script (use .NET to control encoding consistently)
[System.IO.File]::WriteAllText($ScriptPath, $ScriptContent, [System.Text.Encoding]::UTF8)

# Recreate shortcut to ensure arguments are applied
if (Test-Path $ShortcutPath) { Remove-Item $ShortcutPath -Force }

$PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptPath`""

$wsh = New-Object -ComObject WScript.Shell
$lnk = $wsh.CreateShortcut($ShortcutPath)
$lnk.TargetPath = $PowerShellExe
$lnk.Arguments  = $Arguments
$lnk.WorkingDirectory = $BaseDir
$lnk.IconLocation = "$env:WINDIR\System32\imageres.dll,76"
$lnk.Description = "Send Support ID to CMIT"
$lnk.Save()

Write-Output "INSTALLED: $ScriptPath and shortcut with args"
exit 0
