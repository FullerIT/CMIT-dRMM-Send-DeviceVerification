<#
CMIT-dRMM-Mon-SupportID.ps1
pellis@cmitsolutions.com
2026.01.28.001

Exit 0 = OK
Exit 1 = Needs remediation

When script needs updating make sure the monitor and remediation reflect the same version and then mark $ExpectedVersion here with the latest version
and in the remediation script make sure it is also showing the same version in $ScriptVersion (I'll try to keep them up to date together, so when you need a new one pushed,
just update both and it will happen on next monitor kick off.

#>


# CMIT-MON-DeviceVerification.ps1
# Exit 0 = compliant
# Exit 1 = non-compliant (trigger remediation)

$ErrorActionPreference = 'Stop'

# What version you expect to be installed
$ExpectedVersion = '2026.01.02.007'

# Paths
$ScriptPath = 'C:\CMIT\Send-DeviceVerification.ps1'
$DesktopShortcutPath = Join-Path $env:PUBLIC 'Desktop\Support ID.lnk'
$StartMenuShortcutPath = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\CMIT\Support ID.lnk'

# 1) Ensure script exists
if (-not (Test-Path -Path $ScriptPath)) {
    Write-Host "<-Start Result->"
    Write-Output "NON-COMPLIANT: Missing script: $ScriptPath"
    Write-Host "<-End Result->"
    exit 1
}

# 2) Extract version from script content
$content = Get-Content -Path $ScriptPath -Raw

# Looks for a line like: $ScriptVersionSub = '2026.01.02.006'
$match = [regex]::Match(
    $content,
    "^\s*\`$ScriptVersionSub\s*=\s*'([^']+)'\s*$",
    [System.Text.RegularExpressions.RegexOptions]::Multiline
)

if (-not $match.Success) {
    Write-Host "<-Start Result->"
    Write-Output "NON-COMPLIANT: ScriptVersion marker not found in $ScriptPath"
    Write-Host "<-End Result->"
    exit 1
}

$installedVersion = $match.Groups[1].Value.Trim()

if ($installedVersion -ne $ExpectedVersion) {
    Write-Host "<-Start Result->"
    Write-Output "NON-COMPLIANT: Version mismatch. Installed=$installedVersion Expected=$ExpectedVersion"
    Write-Host "<-End Result->"
    exit 1
}

# 3) Shortcut presence checks only
$missing = @()
if (-not (Test-Path -Path $DesktopShortcutPath)) { $missing += "Desktop shortcut missing" }
if (-not (Test-Path -Path $StartMenuShortcutPath)) { $missing += "Start Menu shortcut missing" }

if ($missing.Count -gt 0) {
    Write-Host "<-Start Result->"
    Write-Output "NON-COMPLIANT: $($missing -join '; ')"
    Write-Host "<-End Result->"
    exit 1
    
}
Write-Host "<-Start Result->"
Write-Output "COMPLIANT: Version ok ($installedVersion) and shortcuts present."
Write-Host "<-End Result->"
exit 0
