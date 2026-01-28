<#
CMIT-dRMM-Rem-SupportID.ps1
pellis@cmitsolutions.com
2026.01.28.001

Description:
This is a way for windows endpoint devices to send their basic details in to a Teams Channel that your helpdesk has access to.
This helps when the end user can't be easily directed through the menu options, this might not help users that have chaos for a desktop.

Changelog: Added icon + Start Menu Program Group shortcut

Required setup steps:
Make a new Channel to receive this data from your endpoint devices.
Go to Workflows in Teams and search for "Webhook" and select "Send webhook alerts to a channel"
Choose the channel, I recommend dedicating it to this task, but that's up to you.

Once created, copy the URL and set that in the dRMM Variable

Install the monitor script and then use this script as the remediation script.
This is designed for Datto RMM, but aside from the $Site variable, it should work as any other monitor/remediation setup, like Intune.
#>
$ErrorActionPreference = 'Stop'
$ScriptVersion = "2026.01.02.007"
$BaseDir        = 'C:\CMIT'
$ScriptPath     = Join-Path $BaseDir 'Send-DeviceVerification.ps1'

# Public Desktop shortcut (all users)
$DesktopShortcutPath = Join-Path $env:PUBLIC 'Desktop\Support ID.lnk'

# Start Menu Program Group (all users)
$ProgramGroupDir     = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\CMIT'
$StartMenuShortcutPath = Join-Path $ProgramGroupDir 'Support ID.lnk'

# Read required vars from RMM process environment
$WebhookUrl = [Environment]::GetEnvironmentVariable('WebHookURL', 'Process')
if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    throw "Missing required env var 'WebHookURL'. Provide it via RMM at install time."
}
$SiteVar = [Environment]::GetEnvironmentVariable('CS_PROFILE_NAME', 'Process')

# Ensure base folder exists
if (-not (Test-Path $BaseDir)) {
    New-Item -Path $BaseDir -ItemType Directory -Force | Out-Null
}

# Build the deployed script content (webhook injected here)
$ScriptContent = @"
`$ErrorActionPreference = 'Stop'
`$ScriptVersionSub = '$ScriptVersion'
`$WebhookURL = '$WebhookUrl'

`$device = `$env:COMPUTERNAME
`$user   = `$env:USERNAME
`$site   = '$SiteVar'
`$ts     = (Get-Date -Format s)
`$os     = [System.Environment]::OSVersion.VersionString
`$udf1   = '$env:UDF_1'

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
                    @{ type = "TextBlock"; text = "SC Remote: `$udf1" }
                )
            }
        }
    )
}

Invoke-RestMethod -Method POST -Uri `$WebhookURL -ContentType "application/json" -Body (`$body | ConvertTo-Json -Depth 6)
"@

# Write script (use .NET to control encoding consistently)
[System.IO.File]::WriteAllText($ScriptPath, $ScriptContent, [System.Text.Encoding]::UTF8)

# Shortcut settings
$PowerShellExe = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$Arguments     = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptPath`""
$IconLocation  = "$env:WINDIR\System32\imageres.dll,76"
$Description   = "Send Support ID to CMIT"

function New-OrReplaceShortcut {
    param(
        [Parameter(Mandatory)] [string] $Path
    )

    if (Test-Path $Path) { Remove-Item $Path -Force }

    $wsh = New-Object -ComObject WScript.Shell
    $lnk = $wsh.CreateShortcut($Path)
    $lnk.TargetPath = $PowerShellExe
    $lnk.Arguments  = $Arguments
    $lnk.WorkingDirectory = $BaseDir
    $lnk.IconLocation = $IconLocation
    $lnk.Description = $Description
    $lnk.Save()
}

# Create Desktop shortcut
New-OrReplaceShortcut -Path $DesktopShortcutPath

# Ensure Start Menu program group folder exists, then create shortcut in it
if (-not (Test-Path $ProgramGroupDir)) {
    New-Item -Path $ProgramGroupDir -ItemType Directory -Force | Out-Null
}
New-OrReplaceShortcut -Path $StartMenuShortcutPath

Write-Output "INSTALLED: $ScriptPath; Desktop shortcut: $DesktopShortcutPath; Start Menu shortcut: $StartMenuShortcutPath"
exit 0
