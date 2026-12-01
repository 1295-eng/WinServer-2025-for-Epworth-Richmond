<#
.SYNOPSIS
    Re-enables Hyper-V boot launch and Virtualization-Based Security (VBS/HVCI), locking Ring -1 AMD-V access.
.DESCRIPTION
    Restores Windows Hypervisor boot configuration (hypervisorlaunchtype auto) and VBS/HVCI security
    baselines after bare-metal Type-2 hypervisor lab work is complete. Supports -WhatIf for dry runs.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param()

$ErrorActionPreference = 'Stop'

# 1. Restore BCD Hypervisor Launch Type
if ($PSCmdlet.ShouldProcess('BCD Store ({current})', 'Set hypervisorlaunchtype to auto')) {
    bcdedit.exe /set '{current}' hypervisorlaunchtype auto | Out-Null
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to update BCD hypervisorlaunchtype (exit code $LASTEXITCODE)."
    }
    Write-Host '[OK] BCD hypervisorlaunchtype set to auto.' -ForegroundColor Green
}

# 2. Restore DeviceGuard / VBS Registry Baselines
$DeviceGuardPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard'
$HvciPath        = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity'

if ($PSCmdlet.ShouldProcess($DeviceGuardPath, 'Enable Virtualization-Based Security (VBS)')) {
    if (-not (Test-Path -Path $DeviceGuardPath)) {
        New-Item -Path $DeviceGuardPath -Force | Out-Null
    }
    New-ItemProperty -Path $DeviceGuardPath -Name 'EnableVirtualizationBasedSecurity' -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty -Path $DeviceGuardPath -Name 'RequirePlatformSecurityFeatures' -Value 1 -PropertyType DWord -Force | Out-Null
    Write-Host '[OK] VBS registry keys enabled.' -ForegroundColor Green
}

if ($PSCmdlet.ShouldProcess($HvciPath, 'Enable Hypervisor-Enforced Code Integrity (HVCI)')) {
    if (-not (Test-Path -Path $HvciPath)) {
        New-Item -Path $HvciPath -Force | Out-Null
    }
    New-ItemProperty -Path $HvciPath -Name 'Enabled' -Value 1 -PropertyType DWord -Force | Out-Null
    Write-Host '[OK] HVCI registry key enabled.' -ForegroundColor Green
}

Write-Warning 'A system reboot is required for BCD and VBS/HVCI changes to take effect.'
