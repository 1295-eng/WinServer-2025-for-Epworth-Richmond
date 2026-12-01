<#
.SYNOPSIS
    Enables AMD-V/RVI (and Intel VT-x/EPT) coexistence with the Windows Hypervisor Control Plane (WHPX).
.DESCRIPTION
    Configures BCD hypervisorlaunchtype to auto, enables the Windows Hypervisor Platform (HypervisorPlatform)
    and Virtual Machine Platform optional features, and verifies firmware AMD-V/RVI or Intel VT-x/EPT readiness
    so Type-2 hypervisors (VMware Workstation 17.5+) can run alongside WSL2/VBS without Ring -1 lockout.
    Supports -WhatIf and -Confirm for Tier IV change control.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [switch]$IncludeVbsBaseline
)

$ErrorActionPreference = 'Stop'

# 1. Verify Hardware Firmware Extensions (AMD-V/RVI or Intel VT-x/EPT)
$Cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1 -Property `
    Name, Manufacturer, VirtualizationFirmwareEnabled, SecondLevelAddressTranslationExtensions

$ArchLabel = if ($Cpu.Manufacturer -match 'AMD') {
    'AMD-V (SVM) + RVI (NPT)'
} elseif ($Cpu.Manufacturer -match 'Intel') {
    'Intel VT-x (VMX) + EPT'
} else {
    'Hardware Virtualization + SLAT'
}

if (-not $Cpu.VirtualizationFirmwareEnabled) {
    throw "Firmware virtualization ($ArchLabel) is disabled in UEFI/BIOS. Enable SVM Mode / VT-x before proceeding."
}

Write-Host "[OK] Hardware verified: $($Cpu.Name.Trim()) [$ArchLabel | SLAT: $($Cpu.SecondLevelAddressTranslationExtensions)]" -ForegroundColor Cyan

# 2. Set BCD Hypervisor Launch Type to Auto (Activates Windows Hypervisor Control Plane)
if ($PSCmdlet.ShouldProcess("BCD Store ({current}) [$ArchLabel]", 'Set hypervisorlaunchtype to auto')) {
    bcdedit.exe /set '{current}' hypervisorlaunchtype auto | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "bcdedit failed with exit code $LASTEXITCODE."
    }
    Write-Host '[OK] BCD hypervisorlaunchtype set to auto.' -ForegroundColor Green
}

# 3. Enable Windows Hypervisor Platform (WHPX) & Virtual Machine Platform
$RequiredFeatures = @(
    'HypervisorPlatform',      # Exposes AMD-V/RVI & VT-x/EPT APIs to user-mode hypervisors (VMware, QEMU)
    'VirtualMachinePlatform'   # Lightweight hypervisor control plane for containers / WSL2
)

foreach ($Feature in $RequiredFeatures) {
    $State = (Get-WindowsOptionalFeature -Online -FeatureName $Feature).State
    if ($State -ne 'Enabled') {
        if ($PSCmdlet.ShouldProcess($Feature, 'Enable Windows Optional Feature')) {
            Enable-WindowsOptionalFeature -Online -FeatureName $Feature -NoRestart -WarningAction SilentlyContinue | Out-Null
            Write-Host "[OK] Enabled optional feature: $Feature" -ForegroundColor Green
        }
    } else {
        Write-Host "[SKIP] Optional feature already enabled: $Feature" -ForegroundColor DarkGray
    }
}

# 4. Optional: Enforce VBS / HVCI Security Baseline
if ($IncludeVbsBaseline) {
    $DeviceGuardPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
    $HvciPath        = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'

    if ($PSCmdlet.ShouldProcess($DeviceGuardPath, 'Enable VBS and HVCI security baselines')) {
        if (-not (Test-Path -Path $DeviceGuardPath)) { New-Item -Path $DeviceGuardPath -Force | Out-Null }
        New-ItemProperty -Path $DeviceGuardPath -Name 'EnableVirtualizationBasedSecurity' -Value 1 -PropertyType DWord -Force | Out-Null
        New-ItemProperty -Path $DeviceGuardPath -Name 'RequirePlatformSecurityFeatures' -Value 1 -PropertyType DWord -Force | Out-Null

        if (-not (Test-Path -Path $HvciPath)) { New-Item -Path $HvciPath -Force | Out-Null }
        New-ItemProperty -Path $HvciPath -Name 'Enabled' -Value 1 -PropertyType DWord -Force | Out-Null
        Write-Host '[OK] VBS and HVCI security baselines enforced.' -ForegroundColor Green
    }
}

Write-Warning 'Reboot required to initialize the shared hypervisor control plane (WHPX) and AMD-V/RVI / VT-x/EPT bindings.'
