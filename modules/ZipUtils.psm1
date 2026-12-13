#requires -Version 5.1

# ==================================================
# ARCHIVE CREATION FUNCTIONS
# ==================================================

function New-ZipArchive {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$Destination,
        [string]$CompressionLevel = 'Optimal',
        [string[]]$Assemblies = @(
            'System.IO.Compression'
            'System.IO.Compression.FileSystem'
        )
    )
    Initialize-Assemblies -Assemblies $Assemblies
    $destinationPath = Get-FullFileSystemPath -Path $Destination
    Assert-SafePath -Path $destinationPath -AllowMissing $true
    Assert-Directory -Path (Split-Path -Parent $destinationPath)
    $level = [IO.Compression.CompressionLevel]$CompressionLevel
    $names = @{}
    foreach ($file in $Files) {
        Assert-RegularFile -Path $file.FullName
        Assert-SafeFileName -Name $file.Name
        if ($names.ContainsKey($file.Name)) {
            throw "Duplicate archive filename: $($file.Name)"
        }
        $names[$file.Name] = $true
    }
    $stream = [IO.File]::Open($destinationPath, [IO.FileMode]::CreateNew)
    try {
        $archive = [IO.Compression.ZipArchive]::new(
            $stream,
            [IO.Compression.ZipArchiveMode]::Create,
            $true
        )
        try {
            foreach ($file in $Files) {
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $archive,
                    $file.FullName,
                    $file.Name,
                    $level
                )
            }
        }
        finally {
            $archive.Dispose()
        }
    }
    finally {
        $stream.Dispose()
    }
}


# ==================================================
# ARCHIVE VALIDATION FUNCTIONS
# ==================================================

function Test-ZipArchive {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$ArchivePath,
        [string]$Algorithm = 'SHA256',
        [string[]]$Assemblies = @(
            'System.IO.Compression'
            'System.IO.Compression.FileSystem'
        )
    )
    Initialize-Assemblies -Assemblies $Assemblies
    Assert-RegularFile -Path $ArchivePath
    $fullPath = Get-FullFileSystemPath -Path $ArchivePath
    $archive = [IO.Compression.ZipFile]::OpenRead($fullPath)
    try {
        if ($archive.Entries.Count -ne $Files.Count) {
            return $false
        }
        $names = @{}
        foreach ($entry in $archive.Entries) {
            if ($entry.FullName -ne $entry.Name -or
                $names.ContainsKey($entry.Name)) {
                return $false
            }
            $names[$entry.Name] = $true
        }
        foreach ($file in $Files) {
            Assert-RegularFile -Path $file.FullName
            $entry = $archive.GetEntry($file.Name)
            if ($null -eq $entry -or $entry.Length -ne $file.Length) {
                return $false
            }
            $stream = $entry.Open()
            try {
                $archiveHash = (Get-FileHash `
                    -InputStream $stream `
                    -Algorithm $Algorithm `
                    -ErrorAction Stop).Hash
                $sourceHash = (Get-FileHash `
                    -LiteralPath $file.FullName `
                    -Algorithm $Algorithm `
                    -ErrorAction Stop).Hash
                if ($archiveHash -ne $sourceHash) {
                    return $false
                }
            }
            finally {
                $stream.Dispose()
            }
        }
        return $true
    }
    finally {
        $archive.Dispose()
    }
}


function Test-ZipEntries {
    param(
        [object[]]$Entries,
        [string[]]$Extensions,
        [string]$NamePattern
    )
    $names = @{}
    foreach ($entry in $Entries) {
        if ($entry.FullName -ne $entry.Name) {
            throw "Unsupported archive path: $($entry.FullName)"
        }
        if (-not (Test-AllowedFileName `
            -Name $entry.Name `
            -Extensions $Extensions `
            -NamePattern $NamePattern)) {
            throw "Unexpected archive filename: $($entry.Name)"
        }
        if ($names.ContainsKey($entry.Name)) {
            throw "Duplicate archive filename: $($entry.Name)"
        }
        $names[$entry.Name] = $true
    }
    return $true
}


# ==================================================
# ARCHIVE EXTRACTION FUNCTIONS
# ==================================================

function Expand-ZipArchive {
    param(
        [string]$ArchivePath,
        [string]$Destination,
        [string[]]$Extensions,
        [string]$NamePattern,
        [string[]]$Assemblies = @(
            'System.IO.Compression'
            'System.IO.Compression.FileSystem'
        )
    )
    Initialize-Assemblies -Assemblies $Assemblies
    Assert-RegularFile -Path $ArchivePath
    Assert-Directory -Path $Destination
    $archiveFile = Get-FullFileSystemPath -Path $ArchivePath
    $destinationPath = Get-FullFileSystemPath -Path $Destination
    $archive = [IO.Compression.ZipFile]::OpenRead($archiveFile)
    try {
        [void](Test-ZipEntries `
            -Entries @($archive.Entries) `
            -Extensions $Extensions `
            -NamePattern $NamePattern)
        foreach ($entry in $archive.Entries) {
            $target = Join-Path $destinationPath $entry.Name
            Assert-SafePath -Path $target -AllowMissing $true
            if (Test-Path -LiteralPath $target) {
                throw "Extraction destination already exists: $target"
            }
        }
        foreach ($entry in $archive.Entries) {
            $target = Join-Path $destinationPath $entry.Name
            [IO.Compression.ZipFileExtensions]::ExtractToFile(
                $entry,
                $target,
                $false
            )
        }
    }
    finally {
        $archive.Dispose()
    }
}


# ==================================================
# VERIFIED BACKUP FUNCTIONS
# ==================================================

function New-VerifiedBackup {
    param(
        [System.IO.FileInfo[]]$Files,
        [string]$Destination,
        [string]$CompressionLevel = 'Optimal',
        [string]$Algorithm = 'SHA256'
    )
    $destinationPath = Get-FullFileSystemPath -Path $Destination
    Assert-SafePath -Path $destinationPath -AllowMissing $true
    $parent = Split-Path -Parent $destinationPath
    Assert-Directory -Path $parent
    if (Test-Path -LiteralPath $destinationPath) {
        throw "Backup destination already exists: $destinationPath"
    }
    $pending = Join-Path $parent ([guid]::NewGuid().ToString() + '.pending')
    try {
        New-ZipArchive `
            -Files $Files `
            -Destination $pending `
            -CompressionLevel $CompressionLevel
        if (-not (Test-ZipArchive `
            -Files $Files `
            -ArchivePath $pending `
            -Algorithm $Algorithm)) {
            throw 'ZIP backup verification failed.'
        }
        Publish-File `
            -Source $pending `
            -Destination $destinationPath
    }
    finally {
        if (Test-Path -LiteralPath $pending -PathType Leaf) {
            Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue
        }
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'New-ZipArchive'
    'Test-ZipArchive'
    'Test-ZipEntries'
    'Expand-ZipArchive'
    'New-VerifiedBackup'
)