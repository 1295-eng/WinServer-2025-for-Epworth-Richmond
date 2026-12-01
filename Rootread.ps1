# Hypervisor BCD & Virtualization Diagnostics Toolkit

PowerShell automation and read-only diagnostic scripts for auditing and managing hardware virtualization (`AMD-V / RVI` and `Intel VT-x / EPT`), Windows Hypervisor boot configuration (`BCD`), and `VBS / HVCI` states on Windows 11 and Windows Server 2025 hosts.

## Operational Principles
- **Read-Only First:** Diagnostic and audit scripts never alter host state and can be run before and after maintenance windows to verify baseline integrity.
- **Explicit Change Control:** State-modifying scripts require Administrator elevation, support `-WhatIf` / `-Confirm` dry runs, and clearly flag when a reboot is required.
- **Vendor-Neutral Awareness:** Designed to identify both AMD (`AMD-V / RVI`) and Intel (`VT-x / EPT`) virtualization capabilities alongside Windows hypervisor and control-plane configurations.

## Script Inventory

| Script | Mode | Scope | Purpose |
| :--- | :--- | :--- | :--- |
| `Invoke-HypervisorAudit.ps1` | Read-Only | User / Admin | Captures a JSON snapshot of CPU virtualization/SLAT state, VBS/HVCI posture, BCD launch setting, and active NICs, with optional baseline drift checking. |
| `Test-VirtualizationReadiness.ps1` | Read-Only | User | Checks firmware virtualization, SLAT (`RVI` / `EPT`), `HypervisorPlatform`, and `VBS` readiness prior to changes. |
| `Test-AmdvAvailability.ps1` | Read-Only | User | Audits hardware virtualization availability post-reboot. |
| `Test-HyperVAvailability.ps1` | Read-Only | User | Audits Hyper-V, VBS, and HVCI execution states. |
| `Compare-HypervisorBaseline.ps1` | Read-Only | User / Admin | Compares two JSON audit snapshots (e.g., `PreChange` vs. `PostChange`) and reports configuration or NIC drift. |
| `Unblock-AmdvHardware.ps1` | Mutating | Administrator | Adjusts BCD hypervisor boot launch and VBS/HVCI settings for exclusive Type-2 hypervisor access. |
| `Enable-SharedHypervisorControlPlane.ps1` | Mutating | Administrator | Configures `hypervisorlaunchtype auto` and enables `HypervisorPlatform` / `VirtualMachinePlatform` for shared control-plane workloads. |
| `Block-AmdvHardware.ps1` | Mutating | Administrator | Restores `hypervisorlaunchtype auto` and VBS/HVCI baseline settings (supports `-WhatIf`). |
| `Install-HyperV.ps1` | Mutating | Administrator | Enables the `Microsoft-Hyper-V` Windows optional feature and management tools. |

## Typical Maintenance Workflow
1. Capture a pre-change baseline and verify readiness:
   ```powershell
   .\Test-VirtualizationReadiness.ps1
   .\Invoke-HypervisorAudit.ps1 -Phase PreChange
