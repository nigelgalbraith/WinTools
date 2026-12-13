#requires -Version 5.1

# ==================================================
# REGISTRY INFORMATION FUNCTIONS
# ==================================================

function Get-RegistryProperties {
    param(
        [string]$Path
    )
    if (-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) {
        return $null
    }
    return Get-ItemProperty -LiteralPath $Path -ErrorAction Stop
}


function Get-RegistrySnapshot {
    param(
        [string]$Path,
        [string[]]$Properties
    )
    $exists = Test-Path -LiteralPath $Path -ErrorAction Stop
    $key = $null
    if ($exists) {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
    }
    try {
        foreach ($property in $Properties) {
            $present = $exists -and ($key.GetValueNames() -contains $property)
            $value = $null
            $kind = $null
            if ($present) {
                $value = $key.GetValue(
                    $property,
                    $null,
                    [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames
                )
                $kind = $key.GetValueKind($property).ToString()
            }
            [PSCustomObject]@{
                Path       = $Path
                Name       = $property
                KeyPresent = $exists
                Present    = $present
                Value      = $value
                Type       = $kind
            }
        }
    }
    finally {
        if ($null -ne $key) {
            $key.Dispose()
        }
    }
}


function Get-RegistryConfiguration {
    param(
        [System.Collections.IDictionary]$RegistryProperties
    )
    foreach ($path in $RegistryProperties.Keys) {
        Get-RegistrySnapshot `
            -Path $path `
            -Properties $RegistryProperties[$path]
    }
}


# ==================================================
# REGISTRY VALUE FUNCTIONS
# ==================================================

function Convert-RegistryValue {
    param(
        [object]$Value,
        [string]$Type
    )
    switch ($Type) {
        'DWord' {
            return [int]$Value
        }
        'QWord' {
            return [long]$Value
        }
        'Binary' {
            return ,([byte[]]$Value)
        }
        'MultiString' {
            return ,([string[]]$Value)
        }
        'String' {
            return [string]$Value
        }
        'ExpandString' {
            return [string]$Value
        }
        default {
            throw "Unsupported registry value type: $Type"
        }
    }
}


function Set-RegistryValue {
    param(
        [string]$Path,
        [string]$Name,
        [object]$Value,
        [string]$Type
    )
    $converted = Convert-RegistryValue -Value $Value -Type $Type
    if (-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) {
        New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
    }
    New-ItemProperty `
        -LiteralPath $Path `
        -Name $Name `
        -Value $converted `
        -PropertyType $Type `
        -Force `
        -ErrorAction Stop | Out-Null
}


function Remove-RegistryProperties {
    param(
        [string]$Path,
        [string[]]$Properties
    )
    if (-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) {
        return
    }
    $key = Get-Item -LiteralPath $Path -ErrorAction Stop
    try {
        $names = @($key.GetValueNames())
    }
    finally {
        $key.Dispose()
    }
    foreach ($property in $Properties) {
        if ($names -contains $property) {
            Remove-ItemProperty `
                -LiteralPath $Path `
                -Name $property `
                -ErrorAction Stop
        }
    }
}


# ==================================================
# REGISTRY VALIDATION FUNCTIONS
# ==================================================

function Test-RegistryPropertiesRemoved {
    param(
        [string]$Path,
        [string[]]$Properties
    )
    $snapshot = @(Get-RegistrySnapshot `
        -Path $Path `
        -Properties $Properties)
    foreach ($entry in $snapshot) {
        if ($entry.Present) {
            return $false
        }
    }
    return $true
}


function Test-RegistrySnapshotStructure {
    param(
        [object[]]$Snapshot,
        [System.Collections.IDictionary]$RegistryProperties
    )
    $seen = @{}
    foreach ($entry in $Snapshot) {
        if ([string]::IsNullOrWhiteSpace($entry.Path)) {
            return $false
        }
        if ([string]::IsNullOrWhiteSpace($entry.Name)) {
            return $false
        }
        if ($entry.Present -isnot [bool]) {
            return $false
        }
        $identity = $entry.Path + '|' + $entry.Name
        if ($seen.ContainsKey($identity)) {
            return $false
        }
        $seen[$identity] = $true
        if ($RegistryProperties) {
            if (-not $RegistryProperties.Contains($entry.Path)) {
                return $false
            }
            if ($entry.Name -notin $RegistryProperties[$entry.Path]) {
                return $false
            }
        }
        if ($entry.Present) {
            try {
                [void](Convert-RegistryValue `
                    -Value $entry.Value `
                    -Type $entry.Type)
            }
            catch {
                return $false
            }
        }
    }
    if ($RegistryProperties) {
        $expectedCount = 0
        foreach ($path in $RegistryProperties.Keys) {
            $expectedCount += @($RegistryProperties[$path]).Count
        }
        if ($Snapshot.Count -ne $expectedCount) {
            return $false
        }
    }
    return $true
}


function Test-RegistrySnapshot {
    param(
        [object[]]$Snapshot
    )
    foreach ($entry in $Snapshot) {
        $actual = Get-RegistrySnapshot `
            -Path $entry.Path `
            -Properties @($entry.Name)
        if ($actual.Present -ne $entry.Present) {
            return $false
        }
        if (-not $entry.Present) {
            continue
        }
        if ($actual.Type -ne $entry.Type) {
            return $false
        }
        $expectedValue = Convert-RegistryValue `
            -Value $entry.Value `
            -Type $entry.Type
        $actualValue = Convert-RegistryValue `
            -Value $actual.Value `
            -Type $actual.Type
        if (-not (Compare-Objects `
            -Expected $expectedValue `
            -Actual $actualValue)) {
            return $false
        }
    }
    return $true
}


# ==================================================
# REGISTRY RESTORATION FUNCTIONS
# ==================================================

function Restore-RegistrySnapshot {
    param(
        [object[]]$Snapshot,
        [System.Collections.IDictionary]$RegistryProperties
    )
    if (-not (Test-RegistrySnapshotStructure `
        -Snapshot $Snapshot `
        -RegistryProperties $RegistryProperties)) {
        throw 'Invalid registry snapshot.'
    }
    foreach ($entry in $Snapshot) {
        if ($entry.Present) {
            Set-RegistryValue `
                -Path $entry.Path `
                -Name $entry.Name `
                -Value $entry.Value `
                -Type $entry.Type
        }
        else {
            Remove-RegistryProperties `
                -Path $entry.Path `
                -Properties @($entry.Name)
        }
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-RegistryProperties'
    'Get-RegistrySnapshot'
    'Get-RegistryConfiguration'
    'Convert-RegistryValue'
    'Set-RegistryValue'
    'Remove-RegistryProperties'
    'Test-RegistryPropertiesRemoved'
    'Test-RegistrySnapshotStructure'
    'Test-RegistrySnapshot'
    'Restore-RegistrySnapshot'
)