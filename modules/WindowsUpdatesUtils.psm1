
#requires -Version 5.1

# ==================================================
# STATUS FUNCTIONS
# ==================================================

function Get-WindowsUpdateStatus {
    param(
        [hashtable]$Config,
        [switch]$Menu
    )
    $ux = Get-RegistryProperties -Path $Config.UXPath
    $au = Get-RegistryProperties -Path $Config.AUPath
    $service = Get-ServiceConfiguration `
        -Name $Config.ServiceName `
        -RegistryPath $Config.ServiceRegistry `
        -ComputerName $Config.ComputerName `
        -RequireStable $false
    $pauseExpiry = [DateTimeOffset]::MinValue
    $isPaused = [DateTimeOffset]::TryParse(
        [string]$ux.PauseUpdatesExpiryTime,
        [ref]$pauseExpiry
    ) -and $pauseExpiry -gt [DateTimeOffset]::UtcNow
    $configuration = if ($au.NoAutoUpdate -eq $Config.AutomaticUpdatesDisabled) {
        'Automatic updates disabled by registry policy'
    }
    elseif ($service.Start -eq 4) {
        'Windows Update service disabled'
    }
    elseif ($isPaused) {
        'Active pause expiry detected'
    }
    else {
        'No detected pause or disabling override'
    }
    $startupMode = Get-ServiceStartupMode `
        -Start $service.Start `
        -Delayed $service.Delayed
    if ($Menu) {
        $backups = @(Get-BackupFiles `
            -Path $Config.BackupPath `
            -Filter $Config.BackupFilter `
            -Prefixes @($Config.BackupPrefix))
        return [ordered]@{
            'Configuration' = $configuration
            'Service'       = $service.Status
            'Startup type'  = $Config.StartupLabels[$startupMode]
            'Backups found' = $backups.Count
            'Backup folder' = $Config.BackupPath
        }
    }
    return [PSCustomObject]@{
        Configuration    = $configuration
        FeaturePauseEnd  = $ux.PauseFeatureUpdatesEndTime
        QualityPauseEnd  = $ux.PauseQualityUpdatesEndTime
        PauseExpiry      = $ux.PauseUpdatesExpiryTime
        MaxPauseDays     = $ux.FlightSettingsMaxPauseDays
        NoAutoUpdate     = $au.NoAutoUpdate
        NoAutoReboot     = $au.NoAutoRebootWithLoggedOnUsers
        ServiceStatus    = $service.Status
        ServiceStartMode = $Config.StartupLabels[$startupMode]
    }
}


# ==================================================
# UPDATE CONFIGURATION FUNCTIONS
# ==================================================

function Remove-WindowsUpdateOverrides {
    param(
        [hashtable]$RegistryProperties
    )
    Write-Warning 'Group Policy may reapply managed settings.'
    foreach ($path in $RegistryProperties.Keys) {
        Remove-RegistryProperties `
            -Path $path `
            -Properties $RegistryProperties[$path]
        if (-not (Test-RegistryPropertiesRemoved `
            -Path $path `
            -Properties $RegistryProperties[$path])) {
            throw "Registry removal verification failed: $path"
        }
    }
    Write-Host 'Windows Update overrides removed and verified.' -ForegroundColor Green
}


# ==================================================
# CONFIGURATION FUNCTIONS
# ==================================================

function Get-WindowsUpdateConfiguration {
    param(
        [object[]]$Registry,
        [object]$Service
    )
    return [ordered]@{
        Registry = $Registry
        Service  = $Service
    }
}


# ==================================================
# CONFIGURATION BACKUP FUNCTIONS
# ==================================================

function Read-WindowsUpdateBackup {
    param(
        [hashtable]$Config,
        [Parameter(Mandatory = $true)]
        [System.IO.FileInfo[]]$Backups
    )
    if ($Backups.Count -ne 1) {
        throw 'Exactly one Windows Update backup must be selected.'
    }
    $backup = $Backups[0]
    return Read-ConfigurationBackup `
        -Path $backup.FullName `
        -ComputerName $Config.ComputerName `
        -RequiredProperties $Config.RequiredBackupProperties
}


function Assert-WindowsUpdateConfiguration {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Configuration,
        [string]$ServiceName,
        [string]$ComputerName,
        [hashtable]$RegistryProperties
    )
    if (-not (Test-ServiceConfiguration `
        -Configuration $Configuration.Service `
        -Name $ServiceName `
        -ComputerName $ComputerName)) {
        throw 'Invalid service configuration.'
    }
    if (-not (Test-RegistrySnapshotStructure `
        -Snapshot $Configuration.Registry `
        -RegistryProperties $RegistryProperties)) {
        throw 'Invalid registry configuration.'
    }
}


# ==================================================
# CONFIGURATION RESTORATION FUNCTIONS
# ==================================================

function Restore-WindowsUpdateConfiguration {
    param(
        [hashtable]$Config,
        [Parameter(Mandatory = $true)]
        [object]$Configuration
    )
    Assert-WindowsUpdateConfiguration `
        -Configuration $Configuration `
        -ServiceName $Config.ServiceName `
        -ComputerName $Config.ComputerName `
        -RegistryProperties $Config.RegistryProperties
    Restore-RegistrySnapshot `
        -Snapshot $Configuration.Registry `
        -RegistryProperties $Config.RegistryProperties
    Restore-ServiceConfiguration `
        -Configuration $Configuration.Service `
        -Name $Config.ServiceName `
        -RegistryPath $Config.ServiceRegistry `
        -ComputerName $Config.ComputerName `
        -ServiceControlPath $Config.ServiceControl `
        -Timeout $Config.ServiceTimeout
    if (-not (Test-RegistrySnapshot -Snapshot $Configuration.Registry)) {
        throw 'Registry restoration verification failed.'
    }
    Write-Host 'Windows Update configuration restored.' -ForegroundColor Green
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-WindowsUpdateStatus'
    'Remove-WindowsUpdateOverrides'
    'Get-WindowsUpdateConfiguration'
    'Read-WindowsUpdateBackup'
    'Assert-WindowsUpdateConfiguration'
    'Restore-WindowsUpdateConfiguration'
)
