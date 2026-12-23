#requires -Version 5.1

# ==================================================
# PATH FUNCTIONS
# ==================================================

function Get-FullFileSystemPath {
    param(
        [string]$Path
    )
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'Path cannot be empty.'
    }
    $provider = $null
    $drive = $null
    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath(
        $Path,
        [ref]$provider,
        [ref]$drive
    )
    if ($provider.Name -ne 'FileSystem') {
        throw "Not a filesystem path: $Path"
    }
    return [IO.Path]::GetFullPath($resolved)
}


# ==================================================
# VALIDATION FUNCTIONS
# ==================================================

function Assert-SafePath {
    param(
        [string]$Path,
        [bool]$AllowMissing = $false
    )
    $current = Get-FullFileSystemPath -Path $Path
    if (-not $AllowMissing -and -not (Test-Path -LiteralPath $current -ErrorAction Stop)) {
        throw "Path not found: $current"
    }
    while ($current) {
        if (Test-Path -LiteralPath $current -ErrorAction Stop) {
            $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                $fsutil = Join-Path $env:SystemRoot 'System32\fsutil.exe'
                $result = @(& $fsutil reparsepoint query $current 2>&1)
                if ($LASTEXITCODE -ne 0 -or !$result.Count) {
                    throw "Cannot read reparse tag for $current. $($result -join ' ')"
                }
                if ([string]$result[0] -notmatch '\b0x9000[0-9A-F]01A\b') {
                    throw "Unsupported reparse point: $current ($($result[0]))"
                }
            }
        }
        $parent = [IO.Path]::GetDirectoryName($current)
        if (!$parent -or $parent -eq $current) {
            break
        }
        $current = $parent
    }
}


function Assert-Directory {
    param(
        [string]$Path
    )
    Assert-SafePath -Path $Path
    if (-not (Test-Path -LiteralPath $Path -PathType Container -ErrorAction Stop)) {
        throw "Not a directory: $Path"
    }
}


function Assert-RegularFile {
    param(
        [string]$Path
    )
    Assert-SafePath -Path $Path
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf -ErrorAction Stop)) {
        throw "Not a regular file: $Path"
    }
}


function Assert-SafeFileName {
    param(
        [string]$Name
    )
    if ([string]::IsNullOrWhiteSpace($Name)) {
        throw 'Filename cannot be empty.'
    }
    if ($Name -in @('.', '..')) {
        throw "Invalid filename: $Name"
    }
    if ($Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
        throw "Invalid filename: $Name"
    }
    if ($Name.EndsWith('.') -or $Name.EndsWith(' ')) {
        throw "Invalid filename: $Name"
    }
    if ($Name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') {
        throw "Reserved Windows filename: $Name"
    }
}


function Test-AllowedFileName {
    param(
        [string]$Name,
        [string[]]$Extensions,
        [string]$NamePattern
    )
    Assert-SafeFileName -Name $Name
    if ($Extensions.Count -gt 0 -and [IO.Path]::GetExtension($Name) -notin $Extensions) {
        return $false
    }
    if ($NamePattern -and $Name -notmatch $NamePattern) {
        return $false
    }
    return $true
}


# ==================================================
# DIRECTORY FUNCTIONS
# ==================================================

function Initialize-Directory {
    param(
        [string]$Path
    )
    $fullPath = Get-FullFileSystemPath -Path $Path
    Assert-SafePath -Path $fullPath -AllowMissing $true
    if (-not (Test-Path -LiteralPath $fullPath -PathType Container -ErrorAction Stop)) {
        [void][IO.Directory]::CreateDirectory($fullPath)
    }
    Assert-Directory -Path $fullPath
}


function Get-DirectoryItems {
    param(
        [string]$Path,
        [bool]$Recurse = $false
    )
    Assert-Directory -Path $Path
    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Unexpected reparse point: $($item.FullName)"
        }
        $item
        if ($Recurse -and $item.PSIsContainer) {
            Get-DirectoryItems -Path $item.FullName -Recurse $true
        }
    }
}


function Get-DirectoryFiles {
    param(
        [string]$Path,
        [string[]]$Extensions,
        [string]$NamePattern,
        [bool]$AllowDirectories = $false,
        [bool]$RejectUnexpectedFiles = $true
    )
    foreach ($item in @(Get-DirectoryItems -Path $Path)) {
        if ($item.PSIsContainer) {
            if (-not $AllowDirectories) {
                throw "Unexpected directory: $($item.FullName)"
            }
            continue
        }
        if (-not (Test-AllowedFileName -Name $item.Name -Extensions $Extensions -NamePattern $NamePattern)) {
            if ($RejectUnexpectedFiles) {
                throw "Unexpected file: $($item.FullName)"
            }
            continue
        }
        $item
    }
}


# ==================================================
# BACKUP FILE FUNCTIONS
# ==================================================

function Get-TimestampedFilePath {
    param(
        [string]$Path,
        [string]$Prefix,
        [string]$Extension,
        [string]$TimestampFormat = 'yyyy-MM-dd_HH-mm-ss-fff'
    )
    $timestamp = Get-Date -Format $TimestampFormat
    $identifier = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $filename = '{0}_{1}_{2}{3}' -f $Prefix, $timestamp, $identifier, $Extension
    Assert-SafeFileName -Name $filename
    $destination = Join-Path $Path $filename
    if (Test-Path -LiteralPath $destination) {
        throw "File already exists: $destination"
    }
    return $destination
}


function Get-BackupFiles {
    param(
        [string]$Path,
        [string]$Filter,
        [string[]]$Prefixes
    )
    if (-not (Test-Path -LiteralPath $Path -PathType Container -ErrorAction Stop)) {
        return
    }
    Assert-Directory -Path $Path
    $files = foreach ($file in @(Get-ChildItem -LiteralPath $Path -Filter $Filter -File -ErrorAction Stop)) {
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            continue
        }
        if ($Prefixes.Count -eq 0) {
            $file
            continue
        }
        foreach ($prefix in $Prefixes) {
            if ($file.Name.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
                $file
                break
            }
        }
    }
    $files | Sort-Object LastWriteTime -Descending
}


# ==================================================
# FILE MANAGEMENT FUNCTIONS
# ==================================================

function Publish-File {
    param(
        [string]$Source,
        [string]$Destination
    )
    $sourcePath = Get-FullFileSystemPath -Path $Source
    $destinationPath = Get-FullFileSystemPath -Path $Destination
    Assert-RegularFile -Path $sourcePath
    Assert-SafePath -Path $destinationPath -AllowMissing $true
    Assert-Directory -Path (Split-Path -Parent $destinationPath)
    if (Test-Path -LiteralPath $destinationPath) {
        throw "Destination already exists: $destinationPath"
    }
    [IO.File]::Move($sourcePath, $destinationPath)
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-FullFileSystemPath'
    'Assert-SafePath'
    'Assert-Directory'
    'Assert-RegularFile'
    'Assert-SafeFileName'
    'Test-AllowedFileName'
    'Initialize-Directory'
    'Get-DirectoryItems'
    'Get-DirectoryFiles'
    'Get-TimestampedFilePath'
    'Get-BackupFiles'
    'Publish-File'
)