<#
.SYNOPSIS
    Displays the Hypervisor BCD & Virtualization Diagnostics Toolkit overview and workflow.
#>
[CmdletBinding()]
param()

Write-Output @"
Hypervisor BCD & Virtualization Diagnostics Toolkit
===================================================
Read-Only Audit Scripts : Invoke-HypervisorAudit.ps1, Test-VirtualizationReadiness.ps1,
                          Test-AmdvAvailability.ps1, Test-HyperVAvailability.ps1,
                          Compare-HypervisorBaseline.ps1
Mutating Scripts (Admin) : Unblock-AmdvHardware.ps1, Enable-SharedHypervisorControlPlane.ps1,
                          Block-AmdvHardware.ps1, Install-HyperV.ps1

Workflow:
  1. .\Test-VirtualizationReadiness.ps1
     .\Invoke-HypervisorAudit.ps1 -Phase PreChange
  2. Preview (-WhatIf) and run the required change script during maintenance window.
  3. Reboot if required, then run .\Invoke-HypervisorAudit.ps1 -Phase PostChange
"@
