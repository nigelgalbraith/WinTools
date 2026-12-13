
#requires -Version 5.1

# ==================================================
# STATUS FUNCTIONS
# ==================================================

function Get-PrinterStatus {
    param(
        [hashtable]$Config,
        [switch]$Detailed
    )
    $service = Get-Service -Name $Config.ServiceName -ErrorAction Stop
    $files = @(Get-DirectoryFiles `
        -Path $Config.SpoolerPath `
        -Extensions $Config.Extensions `
        -AllowDirectories $true `
        -RejectUnexpectedFiles $false)
    $queueBackups = @(Get-BackupFiles `
        -Path $Config.BackupPath `
        -Filter $Config.BackupFilter `
        -Prefixes @($Config.BackupPrefix, $Config.RestorePrefix))
    $configurationBackups = @(Get-BackupFiles `
        -Path $Config.BackupPath `
        -Filter $Config.ConfigurationBackupFilter `
        -Prefixes @($Config.ConfigurationBackupPrefix))
    $printers = @()
    $drivers = @()
    if ($service.Status -eq 'Running') {
        $printers = @(Get-Printer -ErrorAction Stop)
        $drivers = @(Get-PrinterDriver -ErrorAction Stop)
    }
    $status = [ordered]@{
        'Spooler status'        = $service.Status
        'Startup type'          = $service.StartType
        'Installed printers'    = if ($service.Status -eq 'Running') { $printers.Count } else { 'Unavailable' }
        'Installed drivers'     = if ($service.Status -eq 'Running') { $drivers.Count } else { 'Unavailable' }
        'Spool files'           = $files.Count
        'Queue backups'         = $queueBackups.Count
        'Configuration backups' = $configurationBackups.Count
        'Backup folder'         = $Config.BackupPath
    }
    if ($Detailed) {
        return [PSCustomObject]@{
            Status   = $status
            Printers = $printers
        }
    }
    return $status
}


function Get-SelectedPrinterDrivers {
    param(
        [object[]]$Printers
    )
    $driverNames = @($Printers |
        Select-Object -ExpandProperty DriverName |
        Sort-Object -Unique)
    Get-PrinterDriver -ErrorAction Stop |
        Where-Object { $_.Name -in $driverNames } |
        Sort-Object Name
}


function Get-SelectedPrintJobs {
    param(
        [object[]]$Printers
    )
    foreach ($printer in $Printers) {
        Get-PrintJob -PrinterObject $printer -ErrorAction Stop
    }
}


# ==================================================
# DISPLAY FUNCTIONS
# ==================================================

function Show-PrinterStatus {
    param(
        [object]$Report
    )
    [PSCustomObject]$Report.Status | Format-List | Out-Host
    if ($Report.Printers.Count -gt 0) {
        $Report.Printers |
            Format-Table Name, DriverName, PortName, PrinterStatus -AutoSize |
            Out-Host
    }
}


function Show-SelectedPrintJobs {
    param(
        [object[]]$Printers,
        [object[]]$Jobs
    )
    foreach ($printer in $Printers) {
        $printerJobs = @($Jobs |
            Where-Object { $_.PrinterName -eq $printer.Name })
        Write-Host "`nPrinter: $($printer.Name)" -ForegroundColor Cyan
        if ($printerJobs.Count -eq 0) {
            Write-Host 'No pending print jobs.' -ForegroundColor White
            continue
        }
        $printerJobs | Format-Table -AutoSize | Out-Host
    }
}


# ==================================================
# PRINT QUEUE FUNCTIONS
# ==================================================

function Reset-PrinterQueues {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Printers
    )
    foreach ($printer in $Printers) {
        $jobs = @(Get-PrintJob -PrinterObject $printer -ErrorAction Stop)
        foreach ($job in $jobs) {
            Remove-PrintJob `
                -InputObject $job `
                -Confirm:$false `
                -ErrorAction Stop
        }
        $remaining = @(Get-PrintJob -PrinterObject $printer -ErrorAction Stop)
        if ($remaining.Count -gt 0) {
            throw "Print queue could not be completely cleared: $($printer.Name)"
        }
        Write-Host "Printer queue reset: $($printer.Name) ($($jobs.Count) jobs removed)." -ForegroundColor Green
    }
}


function New-PrintQueueBackup {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$BackupPath,
        [string]$Prefix,
        [string]$Extension,
        [string]$TimestampFormat
    )
    $ErrorActionPreference = 'Stop'
    if ($Files.Count -eq 0) {
        return
    }
    $backup = Get-TimestampedFilePath `
        -Path $BackupPath `
        -Prefix $Prefix `
        -Extension $Extension `
        -TimestampFormat $TimestampFormat
    New-VerifiedBackup `
        -Files $Files `
        -Destination $backup
    Assert-RegularFile -Path $backup
    return $backup
}


function Remove-PrintQueueFiles {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$ServiceName,
        [string]$SpoolerPath,
        [string[]]$Extensions,
        [string]$BackupPath
    )
    $ErrorActionPreference = 'Stop'
    Assert-ServiceStatus `
        -Name $ServiceName `
        -Status 'Stopped'
    if ($Files.Count -gt 0) {
        if ([string]::IsNullOrWhiteSpace($BackupPath)) {
            throw 'A verified backup is required before clearing spool files.'
        }
        if (-not (Test-ZipArchive `
            -Files $Files `
            -ArchivePath $BackupPath)) {
            throw 'Current spool files do not match the verified backup.'
        }
    }
    $current = @(Get-DirectoryFiles `
        -Path $SpoolerPath `
        -Extensions $Extensions `
        -AllowDirectories $true `
        -RejectUnexpectedFiles $false)
    if ($current.Count -ne $Files.Count) {
        throw 'Print queue changed after backup preparation.'
    }
    foreach ($file in $current) {
        if ($file.FullName -notin $Files.FullName) {
            throw "Unexpected spool file: $($file.FullName)"
        }
    }
    foreach ($file in $Files) {
        Assert-ServiceStatus `
            -Name $ServiceName `
            -Status 'Stopped'
        Assert-RegularFile -Path $file.FullName
        Remove-Item `
            -LiteralPath $file.FullName `
            -Force `
            -ErrorAction Stop
    }
    $remaining = @(Get-DirectoryFiles `
        -Path $SpoolerPath `
        -Extensions $Extensions `
        -AllowDirectories $true `
        -RejectUnexpectedFiles $false)
    if ($remaining.Count -gt 0) {
        throw 'Print queue could not be completely cleared.'
    }
}


function Backup-PrintQueue {
    param(
        [hashtable]$Config,
        [string]$Prefix
    )
    $ErrorActionPreference = 'Stop'
    if (-not $Prefix) {
        $Prefix = $Config.BackupPrefix
    }
    $status = Get-ServiceStatus -Name $Config.ServiceName
    if ($status -notin @('Running', 'Stopped')) {
        throw "Unexpected Print Spooler state: $status"
    }
    $wasRunning = $status -eq 'Running'
    try {
        if ($wasRunning) {
            Stop-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
        Assert-ServiceStatus `
            -Name $Config.ServiceName `
            -Status 'Stopped'
        $files = @(Get-DirectoryFiles `
            -Path $Config.SpoolerPath `
            -Extensions $Config.Extensions `
            -AllowDirectories $true `
            -RejectUnexpectedFiles $false)
        if ($files.Count -eq 0) {
            Write-Host 'No spool files to back up.' -ForegroundColor Cyan
            return
        }
        $backup = New-PrintQueueBackup `
            -Files $files `
            -BackupPath $Config.BackupPath `
            -Prefix $Prefix `
            -Extension $Config.BackupExtension `
            -TimestampFormat $Config.TimestampFormat
        Write-Host "Queue backup created: $backup" -ForegroundColor Green
    }
    finally {
        if ($wasRunning) {
            Start-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
    }
}


function Clear-PrintQueue {
    param(
        [hashtable]$Config
    )
    $ErrorActionPreference = 'Stop'
    $status = Get-ServiceStatus -Name $Config.ServiceName
    if ($status -notin @('Running', 'Stopped')) {
        throw "Unexpected Print Spooler state: $status"
    }
    $wasRunning = $status -eq 'Running'
    try {
        if ($wasRunning) {
            Stop-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
        Assert-ServiceStatus `
            -Name $Config.ServiceName `
            -Status 'Stopped'
        $files = @(Get-DirectoryFiles `
            -Path $Config.SpoolerPath `
            -Extensions $Config.Extensions `
            -AllowDirectories $true `
            -RejectUnexpectedFiles $false)
        if ($files.Count -eq 0) {
            Write-Host 'No spool files to clear.' -ForegroundColor Cyan
            return
        }
        $backup = New-PrintQueueBackup `
            -Files $files `
            -BackupPath $Config.BackupPath `
            -Prefix $Config.BackupPrefix `
            -Extension $Config.BackupExtension `
            -TimestampFormat $Config.TimestampFormat
        if (-not $backup) {
            throw 'Verified queue backup was not created.'
        }
        Write-Host "Queue backup created: $backup" -ForegroundColor Green
        Remove-PrintQueueFiles `
            -Files $files `
            -ServiceName $Config.ServiceName `
            -SpoolerPath $Config.SpoolerPath `
            -Extensions $Config.Extensions `
            -BackupPath $backup
        Write-Host "Print queue cleared: $($files.Count) spool files removed." -ForegroundColor Green
    }
    finally {
        if ($wasRunning) {
            Start-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
    }
}


function Restore-PrintQueue {
    param(
        [hashtable]$Config,
        [Parameter(Mandatory = $true)]
        [System.IO.FileInfo[]]$Backups
    )
    $ErrorActionPreference = 'Stop'
    if ($Backups.Count -ne 1) {
        throw 'Exactly one queue backup must be selected.'
    }
    $backup = $Backups[0]
    Assert-RegularFile -Path $backup.FullName
    Initialize-Assemblies -Assemblies @(
        'System.IO.Compression'
        'System.IO.Compression.FileSystem'
    )
    $archive = [IO.Compression.ZipFile]::OpenRead($backup.FullName)
    try {
        [void](Test-ZipEntries `
            -Entries @($archive.Entries) `
            -Extensions $Config.Extensions)
    }
    finally {
        $archive.Dispose()
    }
    $status = Get-ServiceStatus -Name $Config.ServiceName
    if ($status -notin @('Running', 'Stopped')) {
        throw "Unexpected Print Spooler state: $status"
    }
    $wasRunning = $status -eq 'Running'
    $destination = $null
    $queueCleared = $false
    $allowRestart = $true
    try {
        if ($wasRunning) {
            Stop-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
        Assert-ServiceStatus `
            -Name $Config.ServiceName `
            -Status 'Stopped'
        $files = @(Get-DirectoryFiles `
            -Path $Config.SpoolerPath `
            -Extensions $Config.Extensions `
            -AllowDirectories $true `
            -RejectUnexpectedFiles $false)
        if ($files.Count -gt 0) {
            $destination = New-PrintQueueBackup `
                -Files $files `
                -BackupPath $Config.BackupPath `
                -Prefix $Config.RestorePrefix `
                -Extension $Config.BackupExtension `
                -TimestampFormat $Config.TimestampFormat
            if (-not $destination) {
                throw 'Verified pre-restore backup was not created.'
            }
            Write-Host "Pre-restore backup created: $destination" -ForegroundColor Green
        }
        try {
            Remove-PrintQueueFiles `
                -Files $files `
                -ServiceName $Config.ServiceName `
                -SpoolerPath $Config.SpoolerPath `
                -Extensions $Config.Extensions `
                -BackupPath $destination
            $queueCleared = $true
            Assert-ServiceStatus `
                -Name $Config.ServiceName `
                -Status 'Stopped'
            Expand-ZipArchive `
                -ArchivePath $backup.FullName `
                -Destination $Config.SpoolerPath `
                -Extensions $Config.Extensions
        }
        catch {
            $failure = $_.Exception.Message
            $allowRestart = $false
            try {
                Assert-ServiceStatus `
                    -Name $Config.ServiceName `
                    -Status 'Stopped'
                $remaining = @(Get-DirectoryFiles `
                    -Path $Config.SpoolerPath `
                    -Extensions $Config.Extensions `
                    -AllowDirectories $true `
                    -RejectUnexpectedFiles $false)
                if (-not $queueCleared) {
                    if ($destination -and (Test-ZipArchive `
                        -Files $remaining `
                        -ArchivePath $destination)) {
                        $allowRestart = $true
                    }
                    elseif (-not $destination -and $remaining.Count -eq 0) {
                        $allowRestart = $true
                    }
                    else {
                        throw 'Original queue may have been partially cleared.'
                    }
                }
                else {
                    if ($remaining.Count -gt 0) {
                        throw 'Unexpected spool files remain after failed extraction.'
                    }
                    if ($destination) {
                        Expand-ZipArchive `
                            -ArchivePath $destination `
                            -Destination $Config.SpoolerPath `
                            -Extensions $Config.Extensions
                        $restored = @(Get-DirectoryFiles `
                            -Path $Config.SpoolerPath `
                            -Extensions $Config.Extensions `
                            -AllowDirectories $true `
                            -RejectUnexpectedFiles $false)
                        if (-not (Test-ZipArchive `
                            -Files $restored `
                            -ArchivePath $destination)) {
                            throw 'Original queue recovery verification failed.'
                        }
                    }
                    $allowRestart = $true
                }
            }
            catch {
                $recoveryFailure = $_.Exception.Message
                throw "Queue restoration failed: $failure. Recovery failed: $recoveryFailure. Backup: $destination. Automatic spooler restart suppressed."
            }
            throw "Queue restoration failed: $failure. Original queue retained or recovered."
        }
        Write-Host 'Print queue restored.' -ForegroundColor Green
    }
    finally {
        if ($wasRunning -and $allowRestart) {
            Start-SystemService `
                -Name $Config.ServiceName `
                -Timeout $Config.ServiceTimeout
        }
    }
}


# ==================================================
# PRINTER MANAGEMENT FUNCTIONS
# ==================================================

function Remove-Printers {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [object[]]$Printers,
        [switch]$RequireAllRemoved
    )
    $printerNames = @($Printers | Select-Object -ExpandProperty Name)
    foreach ($printer in $Printers) {
        Remove-Printer `
            -InputObject $printer `
            -Confirm:$false `
            -ErrorAction Stop
        Write-Host "Printer removed: $($printer.Name)" -ForegroundColor Green
    }
    $remaining = @(Get-Printer -ErrorAction Stop)
    if ($RequireAllRemoved -and $remaining.Count -gt 0) {
        throw 'Not all printer queues could be removed.'
    }
    if (@($remaining | Where-Object { $_.Name -in $printerNames }).Count -gt 0) {
        throw 'Not all selected printer queues could be removed.'
    }
    Write-Host "Printers removed: $($Printers.Count)" -ForegroundColor Green
}


function Remove-UnusedPrinterDrivers {
    param(
        [object[]]$Printers,
        [object[]]$Drivers
    )
    $usedDrivers = @($Printers |
        Select-Object -ExpandProperty DriverName |
        Sort-Object -Unique)
    $unusedDrivers = @($Drivers |
        Where-Object { $_.Name -notin $usedDrivers })
    $removed = 0
    $failed = @()
    foreach ($driver in $unusedDrivers) {
        try {
            Remove-PrinterDriver `
                -Name $driver.Name `
                -Confirm:$false `
                -ErrorAction Stop
            $removed++
            Write-Host "Driver removed: $($driver.Name)" -ForegroundColor Green
        }
        catch {
            $failed += $driver.Name
            Write-Warning "Driver retained: $($driver.Name). $($_.Exception.Message)"
        }
    }
    Write-Host "Drivers removed: $removed" -ForegroundColor Green
    if ($failed.Count -gt 0) {
        Write-Warning "Drivers retained: $($failed.Count)"
    }
}


# ==================================================
# CONFIGURATION BACKUP FUNCTIONS
# ==================================================

function Backup-PrinterConfiguration {
    param(
        [string]$PrintBrmPath,
        [string]$ServiceName,
        [string]$Destination
    )
    $ErrorActionPreference = 'Stop'
    if (-not (Test-Path -LiteralPath $PrintBrmPath -PathType Leaf)) {
        throw "Printer migration utility not found: $PrintBrmPath"
    }
    Assert-ServiceStatus `
        -Name $ServiceName `
        -Status 'Running'
    Assert-SafePath `
        -Path $Destination `
        -AllowMissing $true
    Assert-Directory -Path (Split-Path -Parent $Destination)
    if (Test-Path -LiteralPath $Destination) {
        throw "Backup destination already exists: $Destination"
    }
    & $PrintBrmPath -B -F $Destination | Out-Host
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "Printer configuration backup failed. Exit code: $exitCode"
    }
    Assert-RegularFile -Path $Destination
    if ((Get-Item -LiteralPath $Destination -ErrorAction Stop).Length -eq 0) {
        throw 'Printer configuration backup is empty.'
    }
    Write-Host "Printer configuration backup created: $Destination" -ForegroundColor Green
}


function Restore-PrinterConfiguration {
    param(
        [hashtable]$Config,
        [Parameter(Mandatory = $true)]
        [System.IO.FileInfo[]]$Backups
    )
    $ErrorActionPreference = 'Stop'
    if ($Backups.Count -ne 1) {
        throw 'Exactly one printer configuration backup must be selected.'
    }
    $backup = $Backups[0]
    Assert-RegularFile -Path $backup.FullName
    if ($backup.Length -eq 0) {
        throw 'Selected printer configuration backup is empty.'
    }
    if (-not (Test-Path -LiteralPath $Config.PrintBrmPath -PathType Leaf)) {
        throw "Printer migration utility not found: $($Config.PrintBrmPath)"
    }
    Assert-ServiceStatus `
        -Name $Config.ServiceName `
        -Status 'Running'
    & $Config.PrintBrmPath -R -F $backup.FullName | Out-Host
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "Printer configuration restore failed. Exit code: $exitCode"
    }
    Write-Host 'Printer configuration import completed.' -ForegroundColor Green
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-PrinterStatus'
    'Get-SelectedPrinterDrivers'
    'Get-SelectedPrintJobs'
    'Show-PrinterStatus'
    'Show-SelectedPrintJobs'
    'Reset-PrinterQueues'
    'Backup-PrintQueue'
    'Clear-PrintQueue'
    'Restore-PrintQueue'
    'Remove-Printers'
    'Remove-UnusedPrinterDrivers'
    'Backup-PrinterConfiguration'
    'Restore-PrinterConfiguration'
)
