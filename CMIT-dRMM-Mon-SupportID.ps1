<#
CMIT-dRMM-Mon-SupportID.ps1
pellis@cmitsolutions.com
2026.02.05.001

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

function Write-DRMMDiag {
    param([string[]]$Messages)

    Write-Output '<-Start Diagnostic->'
    foreach ($m in $Messages) { Write-Output $m }
    Write-Output '<-End Diagnostic->'
}

function Write-DRMMResult {
    param(
        [int]$ExitCode,
        [string]$Message,
        [string[]]$Diag = @()
    )

    if ($Diag.Count -gt 0) {
        Write-DRMMDiag -Messages $Diag
    }

    Write-Output '<-Start Result->'
    if ($ExitCode -eq 0) {
        Write-Output "OK=$Message"
    } else {
        Write-Output "Alert=$Message"
    }
    Write-Output '<-End Result->'

    exit $ExitCode
}

# Initialize final status and messages
$exitCode = 0
$resultMessage = 'COMPLIANT'
$diag = New-Object System.Collections.Generic.List[string]

try {
    # Optional OS gate (if you want it in this monitor)
    $osVersion = [version](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentVersion
    if ($osVersion -lt [version]'6.3') {
        $exitCode = 1
        $resultMessage = 'Unsupported OS. Only Server 2012R2 and up are supported.'
        $diag.Add("Detected OS version: $osVersion")
        throw "Unsupported OS"
    }

    $ExpectedVersion = '2026.01.29.001'

    $ScriptPath = 'C:\CMIT\Send-DeviceVerification.ps1'
    $DesktopShortcutPath = Join-Path $env:PUBLIC 'Desktop\Support ID.lnk'
    $StartMenuShortcutPath = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\CMIT\Support ID.lnk'

    # 1) Ensure script exists
    if (-not (Test-Path -Path $ScriptPath)) {
        $exitCode = 1
        $resultMessage = "NON-COMPLIANT: Missing script: $ScriptPath"
        $diag.Add("Path check failed: $ScriptPath")
        throw "Missing script"
    }

    # 2) Extract version from script content
    $content = Get-Content -Path $ScriptPath -Raw

    $match = [regex]::Match(
        $content,
        "^\s*\`$ScriptVersionSub\s*=\s*'([^']+)'\s*$",
        [System.Text.RegularExpressions.RegexOptions]::Multiline
    )

    if (-not $match.Success) {
        $exitCode = 1
        $resultMessage = "NON-COMPLIANT: ScriptVersion marker not found in $ScriptPath"
        $diag.Add("Regex did not match ScriptVersionSub in file.")
        throw "Version marker not found"
    }

    $installedVersion = $match.Groups[1].Value.Trim()
    $diag.Add("InstalledVersion: $installedVersion")
    $diag.Add("ExpectedVersion:  $ExpectedVersion")

    if ($installedVersion -ne $ExpectedVersion) {
        $exitCode = 1
        $resultMessage = "NON-COMPLIANT: Version mismatch. Installed=$installedVersion Expected=$ExpectedVersion"
        throw "Version mismatch"
    }

    # 3) Shortcut presence checks only
    $missing = @()
    if (-not (Test-Path -Path $DesktopShortcutPath)) { $missing += "Desktop shortcut missing" }
    if (-not (Test-Path -Path $StartMenuShortcutPath)) { $missing += "Start Menu shortcut missing" }

    if ($missing.Count -gt 0) {
        $exitCode = 1
        $resultMessage = "NON-COMPLIANT: $($missing -join '; ')"
        $diag.Add("Desktop shortcut path: $DesktopShortcutPath")
        $diag.Add("Start Menu shortcut path: $StartMenuShortcutPath")
        throw "Shortcut(s) missing"
    }

    # If we got here, compliant
    $exitCode = 0
    $resultMessage = "COMPLIANT: Version ok ($installedVersion) and shortcuts present."
}
catch {
    # Only add exception detail if we did not already set a useful message
    $diag.Add("Exception: $($_.Exception.Message)")
    $diag.Add("Category:  $($_.CategoryInfo.Category)")
} finally {
    Write-DRMMResult -ExitCode $exitCode -Message $resultMessage -Diag $diag.ToArray()
}