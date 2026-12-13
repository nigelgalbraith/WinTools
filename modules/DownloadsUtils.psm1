# ==================================================
# SOFTWARE LIST DISCOVERY
# ==================================================

function Get-SoftwareLists {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Container -ErrorAction Stop)) {
        return @()
    }
    Get-ChildItem -LiteralPath $Path -Filter '*.txt' -File -ErrorAction Stop |
        Sort-Object Name
}


function Get-SoftwareListPath {
    param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$SoftwareList
    )
    if (-not (Test-Path -LiteralPath $SoftwareList.FullName -PathType Leaf -ErrorAction Stop)) {
        throw "Software list does not exist: $($SoftwareList.FullName)"
    }
    return $SoftwareList.FullName
}


# ==================================================
# CONFIGURED APPLICATIONS
# ==================================================

function Get-ConfiguredApplications {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )
    if (-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) {
        return @()
    }
    Get-Content -LiteralPath $Path -ErrorAction Stop |
        ForEach-Object { $_.Trim() } |
        Where-Object { $_ -and -not $_.StartsWith('#') } |
        Select-Object -Unique
}


# ==================================================
# STATUS AND INFORMATION
# ==================================================

function Get-DownloadsStatus {
    param(
        [Parameter(Mandatory)]
        [System.Collections.IDictionary]$Config
    )
    $version = & $Config.WinGetCommand --version
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to determine WinGet version.'
    }
    $softwareListCount = 0
    if (Test-Path -LiteralPath $Config.SoftwareListLocation -PathType Container -ErrorAction Stop) {
        $softwareListCount = @(Get-ChildItem -LiteralPath $Config.SoftwareListLocation -Filter '*.txt' -File -ErrorAction Stop).Count
    }
    return [ordered]@{
        'WinGet version' = $version
        'Software list folder' = $Config.SoftwareListLocation
        'Available software lists' = $softwareListCount
        'Download folder' = $Config.DownloadPath
        'Installation enabled' = $Config.Install
        'Silent installation' = $Config.SilentInstall
    }
}


function Get-WinGetVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Command
    )
    & $Command --version
    if ($LASTEXITCODE -ne 0) {
        throw 'Unable to determine WinGet version.'
    }
}


function Get-InstalledApplications {
    param(
        [Parameter(Mandatory)]
        [string]$Command
    )
    & $Command list --accept-source-agreements
    if ($LASTEXITCODE -ne 0) {
        throw "Unable to list installed applications. Exit code: $LASTEXITCODE"
    }
}


# ==================================================
# SEARCH APPLICATIONS
# ==================================================

function Search-WinGetApplications {
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        [Parameter(Mandatory)]
        [string]$Source,
        [Parameter(Mandatory)]
        [string[]]$Applications
    )
    foreach ($application in $Applications) {
        Write-Host "`nSearching: $application" -ForegroundColor Cyan
        & $Command search --id $application --exact --source $Source --accept-source-agreements | Out-Host
        $exitCode = $LASTEXITCODE
        [PSCustomObject]@{
            Application = $application
            Operation = 'Search'
            Result = if ($exitCode -eq 0) { 'Found' } else { 'Failed' }
            ExitCode = $exitCode
        }
    }
}


# ==================================================
# DOWNLOAD APPLICATIONS
# ==================================================

function Download-Applications {
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        [Parameter(Mandatory)]
        [string]$Source,
        [Parameter(Mandatory)]
        [string[]]$Applications,
        [Parameter(Mandatory)]
        [string]$Destination
    )
    if (-not (Test-Path -LiteralPath $Destination -PathType Container)) {
        throw "Download folder does not exist: $Destination"
    }
    foreach ($application in $Applications) {
        Write-Host "`nDownloading: $application" -ForegroundColor Cyan
        & $Command download --id $application --exact --source $Source --download-directory $Destination --accept-source-agreements --accept-package-agreements | Out-Host
        $exitCode = $LASTEXITCODE
        [PSCustomObject]@{
            Application = $application
            Operation = 'Download'
            Result = if ($exitCode -eq 0) { 'Downloaded' } else { 'Failed' }
            ExitCode = $exitCode
        }
    }
}


# ==================================================
# INSTALL APPLICATIONS
# ==================================================

function Install-Applications {
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        [Parameter(Mandatory)]
        [string]$Source,
        [Parameter(Mandatory)]
        [string[]]$Applications,
        [Parameter(Mandatory)]
        [bool]$Install,
        [Parameter(Mandatory)]
        [bool]$Silent
    )
    if (-not $Install) {
        throw 'Application installation is disabled in the configuration.'
    }
    foreach ($application in $Applications) {
        Write-Host "`nInstalling: $application" -ForegroundColor Cyan
        $arguments = @(
            'install'
            '--id'
            $application
            '--exact'
            '--source'
            $Source
            '--no-upgrade'
            '--accept-source-agreements'
            '--accept-package-agreements'
        )
        if ($Silent) {
            $arguments += '--silent'
            $arguments += '--disable-interactivity'
        }
        & $Command @arguments | Out-Host
        $exitCode = $LASTEXITCODE
        [PSCustomObject]@{
            Application = $application
            Operation = 'Install'
            Result = if ($exitCode -eq 0) { 'Success' } else { 'Failed' }
            ExitCode = $exitCode
        }
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-SoftwareLists'
    'Get-SoftwareListPath'
    'Get-ConfiguredApplications'
    'Get-DownloadsStatus'
    'Get-WinGetVersion'
    'Get-InstalledApplications'
    'Search-WinGetApplications'
    'Download-Applications'
    'Install-Applications'
)