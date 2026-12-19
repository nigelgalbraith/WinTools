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
    $ErrorActionPreference = 'Stop'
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
# MICROSOFT STORE UPDATE STATUS
# ==================================================

function Get-StoreUpdateStatus {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]$Config
    )
    $ErrorActionPreference = 'Stop'
    $mode = Get-RegistrySnapshot `
        -Path $Config.StoreDownloadPath `
        -Properties 'AutoDownload'
    $expiry = Get-RegistrySnapshot `
        -Path $Config.StoreStatePath `
        -Properties 'AutoUpdatePauseEndTime'
    return [PSCustomObject]@{
        ConfiguredPauseDate    = $Config.StorePauseDate
        AutoDownload           = $mode.Value
        AutoUpdatePauseEndTime = $expiry.Value
        DownloadType           = $mode.Type
        EndTimeType            = $expiry.Type
        EndTimePresent         = $expiry.Present
    }
}


# ==================================================
# MICROSOFT STORE UPDATE VERIFICATION
# ==================================================

function Assert-StoreUpdateStatus {
    param(
        [Parameter(Mandatory = $true)]
        [psobject]$Status,
        [Parameter(Mandatory = $true)]
        [int]$ExpectedMode,
        [string]$ExpectedEnd
    )
    if ($Status.DownloadType -ne 'DWord' -or
        $Status.AutoDownload -ne $ExpectedMode) {
        throw 'Microsoft Store automatic update registry verification failed.'
    }
    if ($PSBoundParameters.ContainsKey('ExpectedEnd')) {
        if ($Status.EndTimeType -ne 'String' -or
            $Status.AutoUpdatePauseEndTime -cne $ExpectedEnd) {
            throw 'Microsoft Store pause date registry verification failed.'
        }
    }
    elseif ($Status.EndTimePresent) {
        throw 'Microsoft Store pause date removal verification failed.'
    }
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
    $ErrorActionPreference = 'Stop'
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
    $ErrorActionPreference = 'Stop'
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
# CONFIGURATION RESTORATION VALIDATION
# ==================================================

function Assert-WindowsUpdateRestoration {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Configuration
    )
    $ErrorActionPreference = 'Stop'
    if (-not (Test-RegistrySnapshot -Snapshot $Configuration.Registry)) {
        throw 'Registry restoration verification failed.'
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-WindowsUpdateStatus'
    'Remove-WindowsUpdateOverrides'
    'Get-StoreUpdateStatus'
    'Assert-StoreUpdateStatus'
    'Get-WindowsUpdateConfiguration'
    'Read-WindowsUpdateBackup'
    'Assert-WindowsUpdateConfiguration'
    'Assert-WindowsUpdateRestoration'
)