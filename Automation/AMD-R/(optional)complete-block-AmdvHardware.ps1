<#
.SYNOPSIS
    Unblock-AmdvHardware.ps1
    Part of the WinServer-2025-for-Epworth-Richmond Hypervisor BCD Automation Toolkit.
.DESCRIPTION
    Clears host-level hypervisor restrictions, resets BCD launch settings, and disables 
    Virtualization-Based Security (VBS) policies that lock AMD-V/RVI or Intel VT-x hardware pass-through.
.NOTES
    Must be run in an Elevated (Administrator) PowerShell session. A system reboot is required afterward.
#>

# Ensure script is running with Administrator privileges
If (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Error "[-] This script must be run as an Administrator. Please relaunch PowerShell elevated."
    Exit 1
}

Write-Host "[+] Initializing AMD-V/RVI and Hardware Virtualization Unblocker..." -ForegroundColor Cyan

# Step 1: Disable Hypervisor Launch Type in BCD Boot Store
Write-Host "[*] Configuring BCD boot settings (hypervisorlaunchtype)..." -ForegroundColor Yellow
bcdedit /set hypervisorlaunchtype off
if ($LASTEXITCODE -eq 0) {
    Write-Host "[+] Successfully set hypervisorlaunchtype to off." -ForegroundColor Green
} else {
    Write-Warning "[-] Failed to modify BCD hypervisor launch type."
}

# Step 2: Disable Optional Features that lock nested virtualization (Hyper-V / Virtual Machine Platform)
Write-Host "[*] Disabling conflicting host hypervisor features..." -ForegroundColor Yellow
$features = @("Microsoft-Hyper-V-All", "VirtualMachinePlatform", "HypervisorPlatform")
foreach ($feature in $features) {
    $state = Get-WindowsOptionalFeature -Online -FeatureName $feature -ErrorAction SilentlyContinue
    if ($state -and ($state.State -eq "Enabled")) {
        Disable-WindowsOptionalFeature -Online -FeatureName $feature -NoRestart -ErrorAction SilentlyContinue | Out-Null
        Write-Host "[+] Disabled optional feature: $feature" -ForegroundColor Green
    } else {
        Write-Host "[*] Feature already disabled or absent: $feature" -ForegroundColor Gray
    }
}

# Step 3: Disable Virtualization-Based Security (VBS) and Device Guard Locks in Registry
Write-Host "[*] Stripping VBS and Device Guard registry locks..." -ForegroundColor Yellow
$deviceGuardPath = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard"
if (-not (Test-Path $deviceGuardPath)) {
    New-Item -Path $deviceGuardPath -Force | Out-Null
}

Set-ItemProperty -Path $deviceGuardPath -Name "EnableVirtualizationBasedSecurity" -Value 0 -Type DWord -Force
Set-ItemProperty -Path $deviceGuardPath -Name "RequirePlatformSecurityFeatures" -Value 0 -Type DWord -Force
Write-Host "[+] VBS registry enforcement disabled." -ForegroundColor Green

# Step 4: Verification Check
Write-Host "[*] Performing post-execution validation..." -ForegroundColor Yellow
$bcdCheck = bcdedit /enum "{current}" | Select-String "hypervisorlaunchtype"
Write-Host "[+] Current BCD State: $bcdCheck" -ForegroundColor Cyan

Write-Host "`n[+] Unblock sequence complete!" -ForegroundColor Green
Write-Host "[!] ACTION REQUIRED: Please restart your host system / hypervisor now for changes to take effect." -ForegroundColor Yellow
