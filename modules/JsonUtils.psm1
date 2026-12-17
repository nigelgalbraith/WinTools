#requires -Version 5.1

# ==================================================
# OBJECT COMPARISON FUNCTIONS
# ==================================================

function Compare-Objects {
    param(
        [object]$Expected,
        [object]$Actual,
        [int]$Depth = 20
    )
    $expectedJson = ConvertTo-Json -InputObject $Expected -Depth $Depth -Compress
    $actualJson = ConvertTo-Json -InputObject $Actual -Depth $Depth -Compress
    return ($expectedJson -ceq $actualJson)
}


# ==================================================
# JSON FILE FUNCTIONS
# ==================================================

function Read-JsonFile {
    param(
        [string]$Path
    )
    $path = Get-FullFileSystemPath -Path $Path
    if (-not (Test-Path -LiteralPath $path -PathType Leaf -ErrorAction Stop)) {
        throw "Not a regular file: $path"
    }
    $content = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($content)) {
        throw "JSON file is empty: $path"
    }
    return ConvertFrom-Json -InputObject $content -ErrorAction Stop
}


function Write-JsonFile {
    param(
        [object]$Data,
        [string]$Path,
        [int]$Depth = 20,
        [bool]$Overwrite = $false
    )
    $destination = Get-FullFileSystemPath -Path $Path
    Assert-SafePath -Path $destination -AllowMissing $true
    $parent = Split-Path -Parent $destination
    Assert-Directory -Path $parent
    if ((Test-Path -LiteralPath $destination) -and -not $Overwrite) {
        throw "JSON destination already exists: $destination"
    }
    $pending = Join-Path $parent ([guid]::NewGuid().ToString() + '.pending')
    $json = ConvertTo-Json -InputObject $Data -Depth $Depth
    try {
        $stream = [IO.File]::Open($pending, [IO.FileMode]::CreateNew)
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($json)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush()
        }
        finally {
            $stream.Dispose()
        }
        $saved = Read-JsonFile -Path $pending
        $expected = ConvertFrom-Json -InputObject $json -ErrorAction Stop
        if (-not (Compare-Objects -Expected $expected -Actual $saved -Depth $Depth)) {
            throw 'JSON file verification failed.'
        }
        if (Test-Path -LiteralPath $destination) {
            if (-not $Overwrite) {
                throw "JSON destination already exists: $destination"
            }
            Assert-RegularFile -Path $destination
            [IO.File]::Replace($pending, $destination, $null)
        }
        else {
            Publish-File -Source $pending -Destination $destination
        }
    }
    finally {
        if (Test-Path -LiteralPath $pending -PathType Leaf) {
            Remove-Item -LiteralPath $pending -Force -ErrorAction SilentlyContinue
        }
    }
}


# ==================================================
# CONFIGURATION BACKUP FUNCTIONS
# ==================================================

function New-ConfigurationBackup {
    param(
        [string]$ComputerName,
        [System.Collections.IDictionary]$Configuration,
        [string]$Destination
    )
    $backup = [ordered]@{
        Computer = $ComputerName
        Created  = (Get-Date).ToString('o')
    }
    foreach ($key in $Configuration.Keys) {
        if ($backup.Contains($key)) {
            throw "Reserved configuration field: $key"
        }
        $backup[$key] = $Configuration[$key]
    }
    Write-JsonFile -Data $backup -Path $Destination
    return $Destination
}


function Test-ConfigurationComputer {
    param(
        [object]$Configuration,
        [string]$ComputerName
    )
    if ($null -eq $Configuration) {
        return $false
    }
    return ($Configuration.Computer -eq $ComputerName)
}


function Read-ConfigurationBackup {
    param(
        [string]$Path,
        [string]$ComputerName,
        [string[]]$RequiredProperties
    )
    $configuration = Read-JsonFile -Path $Path
    if (-not (Test-ConfigurationComputer -Configuration $configuration -ComputerName $ComputerName)) {
        throw 'Configuration backup belongs to another computer.'
    }
    foreach ($property in $RequiredProperties) {
        if ($null -eq $configuration.PSObject.Properties[$property]) {
            throw "Missing configuration property: $property"
        }
    }
    return $configuration
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Compare-Objects'
    'Read-JsonFile'
    'Write-JsonFile'
    'New-ConfigurationBackup'
    'Test-ConfigurationComputer'
    'Read-ConfigurationBackup'
)