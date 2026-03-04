<#
CMIT-dRMM-Rem-SupportID.ps1
pellis@cmitsolutions.com
2026.02.05.001

Description:
This is a way for windows endpoint devices to send their basic details in to a Teams Channel that your helpdesk has access to.
This helps when the end user can't be easily directed through the menu options, this might not help users that have chaos for a desktop.

Changelog: Added icon + Start Menu Program Group shortcut; SC Remote as clickable link; shortcuts run via cmd /c start /min; UDF1 resolved only in primary script
#>
$ErrorActionPreference = 'Stop'
$ScriptVersion = "2026.02.05.001"
$BaseDir        = 'C:\CMIT'
$ScriptPath     = Join-Path $BaseDir 'Send-DeviceVerification.ps1'

# Public Desktop shortcut (all users)
$DesktopShortcutPath = Join-Path $env:PUBLIC 'Desktop\Support ID.lnk'

# Start Menu Program Group (all users)
$ProgramGroupDir       = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\CMIT'
$StartMenuShortcutPath = Join-Path $ProgramGroupDir 'Support ID.lnk'

# Read required vars from RMM process environment
$WebhookUrl = [Environment]::GetEnvironmentVariable('WebHookURL', 'Process')
if ([string]::IsNullOrWhiteSpace($WebhookUrl)) {
    throw "Missing required env var 'WebHookURL'. Provide it via RMM at install time."
}
$SiteVar = [Environment]::GetEnvironmentVariable('CS_PROFILE_NAME', 'Process')

# Resolve UDF1 ONLY here in the primary script
$Udf1Resolved = [Environment]::GetEnvironmentVariable('UDF_1', 'Process')

# Ensure base folder exists
if (-not (Test-Path $BaseDir)) {
    New-Item -Path $BaseDir -ItemType Directory -Force | Out-Null
}

# Escape backticks and embedded quotes properly for here-string injection
# If $Udf1Resolved can contain quotes, ensure safe embedding
if ($Udf1Resolved -eq $null) { $Udf1Resolved = '' }
$Udf1ForHereString = $Udf1Resolved.Replace('`', '``').Replace('"','`"')

# Build the deployed script content (webhook and resolved udf1 injected here)
$ScriptContent = @"
`$ErrorActionPreference = 'Stop'
`$ScriptVersionSub = '$ScriptVersion'
`$WebhookURL = '$WebhookUrl'

`$device = `$env:COMPUTERNAME
`$user   = `$env:USERNAME
`$site   = '$SiteVar'
`$ts     = (Get-Date -Format s)
`$os     = [System.Environment]::OSVersion.VersionString
# UDF1 is already resolved by the primary script and injected as a literal string
`$udf1   = "$Udf1ForHereString"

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
                    @{ type = "TextBlock"; text = "Device: `$device"; wrap = `$true }
                    @{ type = "TextBlock"; text = "User: `$user"; wrap = `$true }
                    @{ type = "TextBlock"; text = "Site: `$site"; wrap = `$true }
                    @{ type = "TextBlock"; text = "Timestamp: `$ts"; wrap = `$true }
                    @{ type = "TextBlock"; text = "Operating System: `$os"; wrap = `$true }
                    @{ type = "TextBlock"; text = "Make & Model: `$makeModel"; wrap = `$true }
                    @{ type = "TextBlock"; text = "IP Address: `$ip"; wrap = `$true }
                    # SC Remote: show as the URL text (clickable in Teams if Teams auto-linking is on)
                    @{ type = "TextBlock"; text = "SC Remote: `$udf1"; wrap = `$true }
                )
                # Add an OpenUrl action button to guarantee a clickable control
                actions = @(
                    @{ type = "Action.OpenUrl"; title = "Open SC Remote"; url = `$udf1 }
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
# Run via cmd.exe with start /min to ensure minimized launch
$CmdExe         = Join-Path $env:WINDIR 'System32\cmd.exe'
$PowerShellExe  = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
$CmdArguments   = "/c start /min """" `"$PowerShellExe`" -NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ScriptPath`""

$IconLocation  = "$env:WINDIR\System32\imageres.dll,76"
$Description   = "Send Support ID to CMIT"

function New-OrReplaceShortcut {
    param(
        [Parameter(Mandatory)] [string] $Path
    )

    if (Test-Path $Path) { Remove-Item $Path -Force }

    $wsh = New-Object -ComObject WScript.Shell
    $lnk = $wsh.CreateShortcut($Path)
    # Target cmd.exe with start /min
    $lnk.TargetPath     = $CmdExe
    $lnk.Arguments      = $CmdArguments
    $lnk.WorkingDirectory = $BaseDir
    $lnk.IconLocation   = $IconLocation
    $lnk.Description    = $Description
    # Minimized window style (7) as a belt-and-suspenders with start /min
    $lnk.WindowStyle    = 7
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