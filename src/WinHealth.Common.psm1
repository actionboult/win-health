#Requires -Version 5.1
<#
.SYNOPSIS
    Strictly read-only diagnostic collectors and health scoring engine for win-health.
#>

Set-StrictMode -Version Latest

function Test-WinHealthAdmin {
    [CmdletBinding()]
    param()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-BatteryRating {
    [CmdletBinding()]
    param([double]$HealthPercent)

    if ($HealthPercent -ge 85) { return 'Excellent' }
    if ($HealthPercent -ge 70) { return 'Good' }
    if ($HealthPercent -ge 50) { return 'Fair' }
    return 'Replace Soon'
}

function Get-WinHealthBattery {
    [CmdletBinding()]
    param()

    $result = [PSCustomObject]@{
        hasBattery            = $false
        manufacturer          = $null
        chemistry             = $null
        designCapacityMWh     = $null
        fullChargeCapacityMWh = $null
        healthPercent         = $null
        wearPercent           = $null
        cycleCount            = $null
        rating                = 'No Battery Detected'
        batteryCount          = 0
        batteries             = @()
        note                  = $null
    }

    $tempXml = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("win-health-battery-" + [Guid]::NewGuid().ToString('N') + '.xml')

    try {
        $null = & powercfg.exe /batteryreport /xml /output $tempXml 2>&1
        if (-not (Test-Path -LiteralPath $tempXml)) {
            $result.note = 'No battery report generated (typical on desktops or virtual machines).'
            return $result
        }

        [xml]$xml = Get-Content -LiteralPath $tempXml -Raw -Encoding UTF8
        $batteryNodes = @($xml.BatteryReport.Batteries.Battery)

        if ($batteryNodes.Count -eq 0 -or $null -eq $batteryNodes[0]) {
            $result.note = 'No physical battery detected.'
            return $result
        }

        $parsed = New-Object System.Collections.Generic.List[object]
        $totalDesign = [int64]0
        $totalFull = [int64]0
        $maxCycles = $null

        foreach ($node in $batteryNodes) {
            if ($null -eq $node) { continue }
            $design = if ($node.DesignCapacity) { [int64]$node.DesignCapacity } else { [int64]0 }
            $full = if ($node.FullChargeCapacity) { [int64]$node.FullChargeCapacity } else { [int64]0 }
            $cycles = if ($node.CycleCount -and $node.CycleCount -ne '0') { [int]$node.CycleCount } else { $null }
            $pct = if ($design -gt 0) { [math]::Round(($full / $design) * 100, 1) } else { $null }
            $wear = if ($null -ne $pct) { [math]::Round([math]::Max(0, 100 - $pct), 1) } else { $null }

            $totalDesign += $design
            $totalFull += $full
            if ($null -ne $cycles -and ($null -eq $maxCycles -or $cycles -gt $maxCycles)) {
                $maxCycles = $cycles
            }

            $parsed.Add([PSCustomObject]@{
                id                    = [string]$node.Id
                manufacturer          = [string]$node.Manufacturer
                chemistry             = [string]$node.Chemistry
                designCapacityMWh     = $design
                fullChargeCapacityMWh = $full
                healthPercent         = $pct
                wearPercent           = $wear
                cycleCount            = $cycles
                rating                = if ($null -ne $pct) { Get-BatteryRating -HealthPercent $pct } else { 'Unknown' }
            })
        }

        if ($parsed.Count -gt 0) {
            $overallPct = if ($totalDesign -gt 0) { [math]::Round(($totalFull / $totalDesign) * 100, 1) } else { $null }
            $result.hasBattery = $true
            $result.batteryCount = $parsed.Count
            $result.batteries = $parsed.ToArray()
            $result.manufacturer = $parsed[0].manufacturer
            $result.chemistry = $parsed[0].chemistry
            $result.designCapacityMWh = $totalDesign
            $result.fullChargeCapacityMWh = $totalFull
            $result.healthPercent = $overallPct
            $result.wearPercent = if ($null -ne $overallPct) { [math]::Round([math]::Max(0, 100 - $overallPct), 1) } else { $null }
            $result.cycleCount = $maxCycles
            $result.rating = if ($null -ne $overallPct) { Get-BatteryRating -HealthPercent $overallPct } else { 'Unknown' }
            if ($null -ne $overallPct -and $overallPct -gt 100) {
                $result.note = 'Full charge capacity reads slightly above factory design capacity (normal on newer cells).'
            }
        }
    }
    catch {
        $result.note = "Could not read battery report: $($_.Exception.Message)"
    }
    finally {
        if (Test-Path -LiteralPath $tempXml) {
            [System.IO.File]::Delete($tempXml)
        }
    }

    return $result
}

function Get-WinHealthStorage {
    [CmdletBinding()]
    param([bool]$IsAdmin = $false)

    $physicalList = New-Object System.Collections.Generic.List[object]
    $volumeList = New-Object System.Collections.Generic.List[object]

    try {
        if (Get-Command -Name 'Get-PhysicalDisk' -ErrorAction SilentlyContinue) {
            $disks = Get-PhysicalDisk -ErrorAction SilentlyContinue
            foreach ($d in $disks) {
                $wear = $null
                $tempC = $null
                $readErr = $null
                $writeErr = $null
                $powerHours = $null

                if ($IsAdmin -and (Get-Command -Name 'Get-StorageReliabilityCounter' -ErrorAction SilentlyContinue)) {
                    try {
                        $rel = $d | Get-StorageReliabilityCounter -ErrorAction Stop
                        if ($null -ne $rel) {
                            if ($null -ne $rel.Wear) { $wear = [int]$rel.Wear }
                            if ($null -ne $rel.Temperature) { $tempC = [int]$rel.Temperature }
                            if ($null -ne $rel.ReadErrorsTotal) { $readErr = [int64]$rel.ReadErrorsTotal }
                            if ($null -ne $rel.WriteErrorsTotal) { $writeErr = [int64]$rel.WriteErrorsTotal }
                            if ($null -ne $rel.PowerOnHours) { $powerHours = [int64]$rel.PowerOnHours }
                        }
                    }
                    catch {
                        # Some USB bridges and NVMe controllers do not expose SMART via Storage API.
                    }
                }

                $sizeGB = if ($d.Size) { [math]::Round($d.Size / 1GB, 1) } else { 0 }
                $physicalList.Add([PSCustomObject]@{
                    friendlyName      = [string]$d.FriendlyName
                    mediaType         = [string]$d.MediaType
                    busType           = [string]$d.BusType
                    sizeGB            = $sizeGB
                    healthStatus      = [string]$d.HealthStatus
                    operationalStatus = [string]$d.OperationalStatus
                    wearPercent       = $wear
                    temperatureC      = $tempC
                    readErrors        = $readErr
                    writeErrors       = $writeErr
                    powerOnHours      = $powerHours
                })
            }
        }
    }
    catch {
        # Fallback gracefully if Storage module is unavailable.
    }

    try {
        $logical = Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue
        foreach ($v in $logical) {
            if ($null -eq $v.Size -or $v.Size -le 0) { continue }
            $totalGB = [math]::Round($v.Size / 1GB, 1)
            $freeGB = [math]::Round($v.FreeSpace / 1GB, 1)
            $usedGB = [math]::Round($totalGB - $freeGB, 1)
            $freePct = [math]::Round(($v.FreeSpace / $v.Size) * 100, 1)
            $volumeList.Add([PSCustomObject]@{
                drive       = [string]$v.DeviceID
                label       = [string]$v.VolumeName
                totalGB     = $totalGB
                usedGB      = $usedGB
                freeGB      = $freeGB
                freePercent = $freePct
                lowSpace    = ($freePct -lt 15)
            })
        }
    }
    catch {
        # Ignore WMI errors on restricted environments.
    }

    return [PSCustomObject]@{
        smartAvailable = $IsAdmin
        physicalDisks  = $physicalList.ToArray()
        volumes        = $volumeList.ToArray()
    }
}

function Get-WinHealthMemory {
    [CmdletBinding()]
    param()

    $totalGB = 0.0
    $freeGB = 0.0
    $usedGB = 0.0
    $usedPct = 0.0
    $modules = New-Object System.Collections.Generic.List[object]
    $topProcs = New-Object System.Collections.Generic.List[object]
    $pageFileUsedMB = 0

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($null -ne $os) {
            $totalKB = [double]$os.TotalVisibleMemorySize
            $freeKB = [double]$os.FreePhysicalMemory
            $usedKB = [math]::Max(0, $totalKB - $freeKB)
            $totalGB = [math]::Round($totalKB / 1MB, 2)
            $freeGB = [math]::Round($freeKB / 1MB, 2)
            $usedGB = [math]::Round($usedKB / 1MB, 2)
            $usedPct = if ($totalKB -gt 0) { [math]::Round(($usedKB / $totalKB) * 100, 1) } else { 0 }
        }
    }
    catch {}

    try {
        $dimms = Get-CimInstance -ClassName Win32_PhysicalMemory -ErrorAction SilentlyContinue
        foreach ($m in $dimms) {
            $modules.Add([PSCustomObject]@{
                slot         = [string]$m.DeviceLocator
                capacityGB   = [math]::Round($m.Capacity / 1GB, 1)
                speedMHz     = if ($m.ConfiguredClockSpeed) { [int]$m.ConfiguredClockSpeed } else { [int]$m.Speed }
                manufacturer = [string]$m.Manufacturer
            })
        }
    }
    catch {}

    try {
        $pf = Get-CimInstance -ClassName Win32_PageFileUsage -ErrorAction SilentlyContinue
        foreach ($p in $pf) {
            $pageFileUsedMB += [int]$p.CurrentUsage
        }
    }
    catch {}

    try {
        $grouped = Get-Process -ErrorAction SilentlyContinue |
            Group-Object -Property ProcessName |
            ForEach-Object {
                $sumBytes = ($_.Group | Measure-Object -Property WorkingSet64 -Sum).Sum
                [PSCustomObject]@{
                    name          = $_.Name
                    processCount  = $_.Count
                    memoryMB      = [math]::Round(($sumBytes / 1MB), 1)
                }
            } |
            Sort-Object -Property memoryMB -Descending |
            Select-Object -First 8

        foreach ($g in $grouped) {
            $topProcs.Add($g)
        }
    }
    catch {}

    return [PSCustomObject]@{
        totalGB        = $totalGB
        usedGB         = $usedGB
        freeGB         = $freeGB
        usedPercent    = $usedPct
        pageFileUsedMB = $pageFileUsedMB
        modules        = $modules.ToArray()
        topProcesses   = $topProcs.ToArray()
    }
}

function Get-WinHealthSystem {
    [CmdletBinding()]
    param()

    $manufacturer = 'Unknown'
    $model = 'Unknown'
    $osCaption = 'Windows'
    $osBuild = ''
    $uptimeDays = 0.0
    $cpuName = 'Unknown'
    $cpuCores = 0
    $cpuLogical = 0
    $cpuLoadPct = $null
    $biosDate = $null
    $powerPlan = 'Unknown'

    try {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
        if ($null -ne $cs) {
            $manufacturer = [string]$cs.Manufacturer
            $model = [string]$cs.Model
        }
    }
    catch {}

    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($null -ne $os) {
            $osCaption = [string]$os.Caption
            $osBuild = [string]$os.BuildNumber
            if ($os.LastBootUpTime) {
                $span = (Get-Date) - $os.LastBootUpTime
                $uptimeDays = [math]::Round($span.TotalDays, 1)
            }
        }
    }
    catch {}

    try {
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $cpu) {
            $cpuName = ([string]$cpu.Name).Trim()
            $cpuCores = [int]$cpu.NumberOfCores
            $cpuLogical = [int]$cpu.NumberOfLogicalProcessors
            if ($null -ne $cpu.LoadPercentage) { $cpuLoadPct = [int]$cpu.LoadPercentage }
        }
    }
    catch {}

    try {
        $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $bios -and $bios.ReleaseDate) {
            $biosDate = $bios.ReleaseDate.ToString('yyyy-MM-dd')
        }
    }
    catch {}

    try {
        $activeScheme = & powercfg.exe /getactivescheme 2>$null
        if ($activeScheme -and $activeScheme -match '\(([^)]+)\)') {
            $powerPlan = $matches[1]
        }
    }
    catch {}

    return [PSCustomObject]@{
        manufacturer = $manufacturer
        model        = $model
        osCaption    = $osCaption
        osBuild      = $osBuild
        uptimeDays   = $uptimeDays
        cpuName      = $cpuName
        cpuCores     = $cpuCores
        cpuLogical   = $cpuLogical
        cpuLoadPct   = $cpuLoadPct
        biosDate     = $biosDate
        powerPlan    = $powerPlan
    }
}

function Get-WinHealthStartupAndEvents {
    [CmdletBinding()]
    param([bool]$IsAdmin = $false)

    $startupEntries = New-Object System.Collections.Generic.List[object]

    $runKeys = @(
        @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'; Scope = 'User Registry' },
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'; Scope = 'System Registry' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Scope = 'System Registry (32-bit)' }
    )

    foreach ($rk in $runKeys) {
        if (Test-Path -LiteralPath $rk.Path) {
            $props = Get-ItemProperty -LiteralPath $rk.Path -ErrorAction SilentlyContinue
            if ($null -ne $props) {
                foreach ($p in $props.PSObject.Properties) {
                    if ($p.Name -notlike 'PS*') {
                        $startupEntries.Add([PSCustomObject]@{
                            name    = $p.Name
                            scope   = $rk.Scope
                            command = [string]$p.Value
                        })
                    }
                }
            }
        }
    }

    foreach ($sf in @(
        @{ Path = [Environment]::GetFolderPath('Startup'); Scope = 'User Startup Folder' },
        @{ Path = [Environment]::GetFolderPath('CommonStartup'); Scope = 'Common Startup Folder' }
    )) {
        if ($sf.Path -and (Test-Path -LiteralPath $sf.Path)) {
            Get-ChildItem -LiteralPath $sf.Path -File -ErrorAction SilentlyContinue | ForEach-Object {
                $startupEntries.Add([PSCustomObject]@{
                    name    = $_.Name
                    scope   = $sf.Scope
                    command = $_.FullName
                })
            }
        }
    }

    $unexpectedShutdowns = $null
    $diskErrors = $null
    $since = (Get-Date).AddDays(-30)

    if ($IsAdmin -and (Get-Command -Name 'Get-WinEvent' -ErrorAction SilentlyContinue)) {
        try {
            $kp = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = 41; StartTime = $since } -ErrorAction SilentlyContinue
            $unexpectedShutdowns = if ($null -ne $kp) { @($kp).Count } else { 0 }
        }
        catch {
            $unexpectedShutdowns = $null
        }

        try {
            $de = Get-WinEvent -FilterHashtable @{ LogName = 'System'; Id = @(7, 11, 51, 55); Level = 2; StartTime = $since } -ErrorAction SilentlyContinue
            $diskErrors = if ($null -ne $de) { @($de).Count } else { 0 }
        }
        catch {
            $diskErrors = $null
        }
    }

    return [PSCustomObject]@{
        startupCount            = $startupEntries.Count
        startupApps             = $startupEntries.ToArray()
        unexpectedShutdowns30d  = $unexpectedShutdowns
        diskErrors30d           = $diskErrors
    }
}

function Get-WinHealthScoreAndTips {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [object]$Report
    )

    $score = 100
    $tips = New-Object System.Collections.Generic.List[object]

    # Battery deductions
    if ($Report.battery.hasBattery -and $null -ne $Report.battery.healthPercent) {
        $hp = [double]$Report.battery.healthPercent
        if ($hp -lt 50) {
            $score -= 28
            $tips.Add([PSCustomObject]@{
                severity = 'high'
                area     = 'Battery'
                message  = "Battery capacity is down to $hp% of factory design. Consider battery replacement for reliable unplugged runtime."
            })
        }
        elseif ($hp -lt 70) {
            $score -= 18
            $tips.Add([PSCustomObject]@{
                severity = 'medium'
                area     = 'Battery'
                message  = "Battery health is $hp% (Fair). Avoid leaving the laptop at 0% or baking hot while charging."
            })
        }
        elseif ($hp -lt 85) {
            $score -= 8
            $tips.Add([PSCustomObject]@{
                severity = 'info'
                area     = 'Battery'
                message  = "Battery health is $hp% (Good). Enabling a manufacturer 80% charge limit helps slow future wear."
            })
        }

        if ($null -ne $Report.battery.cycleCount -and $Report.battery.cycleCount -ge 500) {
            $tips.Add([PSCustomObject]@{
                severity = 'info'
                area     = 'Battery'
                message  = "Battery has $($Report.battery.cycleCount) charge cycles. Moderate wear is expected around 500+ cycles."
            })
        }
    }

    # Storage deductions
    foreach ($disk in $Report.storage.physicalDisks) {
        if ($disk.healthStatus -and $disk.healthStatus -ne 'Healthy') {
            $score -= 30
            $tips.Add([PSCustomObject]@{
                severity = 'high'
                area     = 'Storage'
                message  = "Drive '$($disk.friendlyName)' reports status '$($disk.healthStatus)'. Back up important files immediately!"
            })
        }
        if ($null -ne $disk.wearPercent -and $disk.wearPercent -ge 80) {
            $score -= 20
            $tips.Add([PSCustomObject]@{
                severity = 'high'
                area     = 'Storage'
                message  = "SSD '$($disk.friendlyName)' wear is at $($disk.wearPercent)%. Plan a backup and replacement soon."
            })
        }
        elseif ($null -ne $disk.wearPercent -and $disk.wearPercent -ge 50) {
            $score -= 8
            $tips.Add([PSCustomObject]@{
                severity = 'medium'
                area     = 'Storage'
                message  = "SSD '$($disk.friendlyName)' wear is at $($disk.wearPercent)%. Keep regular backups."
            })
        }
        if ($null -ne $disk.temperatureC -and $disk.temperatureC -ge 70) {
            $score -= 8
            $tips.Add([PSCustomObject]@{
                severity = 'medium'
                area     = 'Thermal'
                message  = "Drive '$($disk.friendlyName)' temperature is $($disk.temperatureC) C. Check vents and fan dust."
            })
        }
    }

    foreach ($vol in $Report.storage.volumes) {
        if ($vol.freePercent -lt 10) {
            $score -= 12
            $tips.Add([PSCustomObject]@{
                severity = 'high'
                area     = 'Disk Space'
                message  = "Drive $($vol.drive) only has $($vol.freePercent)% free ($($vol.freeGB) GB). Free up space — SSDs slow down when nearly full."
            })
        }
        elseif ($vol.freePercent -lt 15) {
            $score -= 6
            $tips.Add([PSCustomObject]@{
                severity = 'medium'
                area     = 'Disk Space'
                message  = "Drive $($vol.drive) has $($vol.freePercent)% free ($($vol.freeGB) GB). Aim to keep at least 15-20% free."
            })
        }
    }

    # Memory deductions
    if ($Report.memory.usedPercent -ge 90) {
        $score -= 12
        $tips.Add([PSCustomObject]@{
            severity = 'high'
            area     = 'Memory'
            message  = "RAM usage is very high ($($Report.memory.usedPercent)%). Close heavy browser tabs/apps or check the top processes list."
        })
    }
    elseif ($Report.memory.usedPercent -ge 80) {
        $score -= 6
        $tips.Add([PSCustomObject]@{
            severity = 'medium'
            area     = 'Memory'
            message  = "RAM usage is $($Report.memory.usedPercent)% ($($Report.memory.usedGB)/$($Report.memory.totalGB) GB)."
        })
    }

    # Uptime & Startup
    if ($Report.system.uptimeDays -ge 14) {
        $score -= 7
        $tips.Add([PSCustomObject]@{
            severity = 'medium'
            area     = 'Uptime'
            message  = "Laptop has not been fully restarted in $($Report.system.uptimeDays) days. A restart clears stale memory and applies updates."
        })
    }
    elseif ($Report.system.uptimeDays -ge 7) {
        $score -= 3
        $tips.Add([PSCustomObject]@{
            severity = 'info'
            area     = 'Uptime'
            message  = "Uptime is $($Report.system.uptimeDays) days. Restart periodically for best responsiveness."
        })
    }

    if ($Report.diagnostics.startupCount -ge 12) {
        $score -= 7
        $tips.Add([PSCustomObject]@{
            severity = 'medium'
            area     = 'Startup'
            message  = "$($Report.diagnostics.startupCount) startup entries found. Disable unnecessary ones in Task Manager -> Startup apps for faster boot."
        })
    }
    elseif ($Report.diagnostics.startupCount -ge 8) {
        $score -= 3
        $tips.Add([PSCustomObject]@{
            severity = 'info'
            area     = 'Startup'
            message  = "$($Report.diagnostics.startupCount) startup entries found. Review which apps truly need to launch at login."
        })
    }

    # Events
    if ($null -ne $Report.diagnostics.unexpectedShutdowns30d -and $Report.diagnostics.unexpectedShutdowns30d -ge 3) {
        $score -= 10
        $tips.Add([PSCustomObject]@{
            severity = 'high'
            area     = 'Stability'
            message  = "$($Report.diagnostics.unexpectedShutdowns30d) unexpected shutdowns (Event ID 41) in the last 30 days. Check thermals, drivers, or power adapter."
        })
    }
    if ($null -ne $Report.diagnostics.diskErrors30d -and $Report.diagnostics.diskErrors30d -ge 1) {
        $score -= 12
        $tips.Add([PSCustomObject]@{
            severity = 'high'
            area     = 'Storage'
            message  = "$($Report.diagnostics.diskErrors30d) critical disk error events logged in the last 30 days. Back up data and inspect SMART health."
        })
    }

    if (-not $Report.isAdmin) {
        $tips.Add([PSCustomObject]@{
            severity = 'info'
            area     = 'Tip'
            message  = 'Run win-health.bat as Administrator to unlock SSD SMART wear %, temperature, and 30-day stability event counts.'
        })
    }

    if ($score -lt 0) { $score = 0 }
    if ($score -gt 100) { $score = 100 }

    $grade = if ($score -ge 90) { 'A' }
             elseif ($score -ge 80) { 'B' }
             elseif ($score -ge 65) { 'C' }
             elseif ($score -ge 50) { 'D' }
             else { 'F' }

    $label = if ($score -ge 85) { 'Healthy' }
             elseif ($score -ge 65) { 'Needs Attention' }
             else { 'Action Recommended' }

    return [PSCustomObject]@{
        score           = $score
        grade           = $grade
        label           = $label
        recommendations = $tips.ToArray()
    }
}

Export-ModuleMember -Function @(
    'Test-WinHealthAdmin',
    'Get-WinHealthBattery',
    'Get-WinHealthStorage',
    'Get-WinHealthMemory',
    'Get-WinHealthSystem',
    'Get-WinHealthStartupAndEvents',
    'Get-WinHealthScoreAndTips'
)
