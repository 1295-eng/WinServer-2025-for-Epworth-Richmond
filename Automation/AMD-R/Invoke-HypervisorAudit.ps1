<#
.SYNOPSIS
    Read-only audit wrapper for AMD-V/SVM hardware virtualization, Hyper-V, VBS/HVCI, and host network state.
.DESCRIPTION
    Captures a non-mutating JSON telemetry snapshot before or after maintenance windows and optionally
    diffs against a baseline JSON file to detect configuration drift.
.PARAMETER Phase
    Identifies whether the snapshot is PreChange, PostChange, or a standalone Audit.
.PARAMETER BaselinePath
    Optional path to a prior JSON snapshot to compare against the current run.
.PARAMETER OutputDir
    Directory where JSON audit snapshots are stored.
#>
[CmdletBinding()]
param(
    [ValidateSet('Audit', 'PreChange', 'PostChange')]
    [string]$Phase = 'Audit',

    [string]$BaselinePath,

    [string]$OutputDir = "$env:LOCALAPPDATA\HypervisorAuditBaselines"
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path -Path $OutputDir)) {
    New-Item -Path $OutputDir -ItemType Directory -Force | Out-Null
}

# 1. CPU & Firmware Virtualization Extensions (Ring -1 AMD-V / SVM)
$CpuInfo = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1 -Property `
    Name, Manufacturer, VirtualizationFirmwareEnabled, SecondLevelAddressTranslationExtensions

# 2. Device Guard / VBS / HVCI Execution State
$DeviceGuard = Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' `
    -ClassName Win32_DeviceGuard -ErrorAction SilentlyContinue

$VbsStatus = switch ($DeviceGuard.VirtualizationBasedSecurityStatus) {
    0 { 'NotEnabled' }
    1 { 'EnabledNotRunning' }
    2 { 'Running' }
    default { 'Unknown' }
}

$HvciRunning = ($DeviceGuard.SecurityServicesRunning -contains 2)

# 3. BCD Hypervisor Launch Type (Requires Admin if querying active store; degrades gracefully if User scope)
$HypervisorLaunchType = 'RequiresElevation'
try {
    $BcdOutput = bcdedit.exe /enum '{current}' 2>$null
    if ($LASTEXITCODE -eq 0 -and $BcdOutput) {
        $LaunchLine = $BcdOutput | Where-Object { $_ -match '^\s*hypervisorlaunchtype\s+' }
        if ($LaunchLine) {
            $HypervisorLaunchType = ($LaunchLine -split '\s+')[-1].Trim()
        } else {
            $HypervisorLaunchType = 'Default (Auto)'
        }
    }
} catch {
    $HypervisorLaunchType = 'Unavailable'
}

# 4. Hyper-V Management Service & Host Network State (Read-Only)
$VmmsService = Get-Service -Name 'vmms' -ErrorAction SilentlyContinue
$ActiveNics  = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' } |
               Select-Object Name, InterfaceDescription, LinkSpeed, MacAddress, VlanID

# 5. Construct Structured Telemetry Object
$AuditSnapshot = [PSCustomObject]@{
    Timestamp            = (Get-Date).ToString('o')
    Hostname             = $env:COMPUTERNAME
    Phase                = $Phase
    ExecutionContext     = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
                               [Security.Principal.WindowsBuiltInRole]::Administrator) ? 'Administrator' : 'User'
    CpuName              = $CpuInfo.Name.Trim()
    FirmwareVirtEnabled  = [bool]$CpuInfo.VirtualizationFirmwareEnabled
    SlatRviEnabled       = [bool]$CpuInfo.SecondLevelAddressTranslationExtensions
    VbsStatus            = $VbsStatus
    HvciRunning          = $HvciRunning
    HypervisorLaunchType = $HypervisorLaunchType
    VmmsServiceStatus    = if ($VmmsService) { $VmmsService.Status.ToString() } else { 'NotInstalled' }
    ActiveAdapters       = $ActiveNics
}

$OutFile = Join-Path -Path $OutputDir -ChildPath "$($env:COMPUTERNAME)_$($Phase)_$(Get-Date -Format 'yyyyMMdd_HHmmss').json"
$AuditSnapshot | ConvertTo-Json -Depth 4 | Set-Content -Path $OutFile -Encoding UTF8

Write-Host "[OK] Snapshot written to: $OutFile" -ForegroundColor Cyan
$AuditSnapshot | Format-List Timestamp, Hostname, Phase, ExecutionContext, FirmwareVirtEnabled, SlatRviEnabled, VbsStatus, HvciRunning, HypervisorLaunchType, VmmsServiceStatus

# 6. Optional Drift Comparison Against Prior Baseline
if ($BaselinePath) {
    if (-not (Test-Path -Path $BaselinePath)) {
        Write-Warning "Baseline file not found at: $BaselinePath"
    } else {
        $Baseline = Get-Content -Path $BaselinePath -Raw | ConvertFrom-Json
        $TrackedKeys = @(
            'FirmwareVirtEnabled',
            'SlatRviEnabled',
            'VbsStatus',
            'HvciRunning',
            'HypervisorLaunchType',
            'VmmsServiceStatus'
        )

        $DriftDetected = $false
        Write-Host "`n--- Baseline Drift Comparison ---" -ForegroundColor Yellow
        foreach ($Key in $TrackedKeys) {
            $Before = "$($Baseline.$Key)"
            $After  = "$($AuditSnapshot.$Key)"
            if ($Before -ne $After) {
                $DriftDetected = $true
                Write-Warning "DRIFT [$Key]: '$Before' -> '$After'"
            }
        }

        if (-not $DriftDetected) {
            Write-Host "[PASS] Zero virtualization or security baseline drift detected." -ForegroundColor Green
        }
    }
}
