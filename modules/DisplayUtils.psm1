
#requires -Version 5.1

# ==================================================
# MENU DISPLAY FUNCTIONS
# ==================================================

function Show-Menu {
    param(
        [string]$Title,
        [int]$Width = 60,
        [System.Collections.IDictionary]$Options,
        [System.Collections.IDictionary]$Status,
        [System.Collections.IDictionary]$Colors,
        [System.Collections.IDictionary]$Descriptions,
        [ConsoleColor]$HeaderColor = 'Cyan',
        [ConsoleColor]$TextColor = 'White',
        [string]$Separator = '=',
        [bool]$ClearScreen = $true
    )
    if ($ClearScreen) {
        Clear-Host
    }
    $Width = [Math]::Max($Width, $Title.Length)
    $line = $Separator * $Width
    $padding = [int][Math]::Floor(($Width - $Title.Length) / 2)
    Write-Host $line -ForegroundColor $HeaderColor
    Write-Host ((' ' * $padding) + $Title) -ForegroundColor $HeaderColor
    Write-Host $line -ForegroundColor $HeaderColor
    Write-Host ''
    if ($Status -and $Status.Count -gt 0) {
        $labelWidth = ($Status.Keys | ForEach-Object {
            ([string]$_).Length
        } | Measure-Object -Maximum).Maximum
        foreach ($key in $Status.Keys) {
            $label = ([string]$key).PadRight($labelWidth)
            Write-Host ('{0} : {1}' -f $label, $Status[$key]) -ForegroundColor $TextColor
        }
        Write-Host ''
    }
    foreach ($key in $Options.Keys) {
        $color = $TextColor
        if ($Colors -and $Colors.Contains($key)) {
            $color = [ConsoleColor]$Colors[$key]
        }
        Write-Host ('{0}. {1}' -f $key, $Options[$key]) -ForegroundColor $color
        if ($Descriptions -and $Descriptions.Contains($key)) {
            $indent = ' ' * (([string]$key).Length + 2)
            Write-Host ($indent + $Descriptions[$key]) -ForegroundColor $TextColor
        }
    }
    Write-Host ''
    Write-Host $line -ForegroundColor $HeaderColor
    Write-Host ''
}


# ==================================================
# CONFIRMATION FUNCTIONS
# ==================================================

function Confirm-Operation {
    param(
        [string]$Message,
        [string]$Prompt = 'Type Y to continue',
        [string]$Response = 'Y',
        [ConsoleColor]$Color = 'Yellow'
    )
    Write-Host ''
    Write-Host $Message -ForegroundColor $Color
    return (([string](Read-Host $Prompt)).Trim() -eq $Response)
}


# ==================================================
# SELECTION FUNCTIONS
# ==================================================

function Select-Item {
    param(
        [object[]]$Items,
        [string]$DisplayProperty,
        [string]$Prompt = 'Select an option',
        [string]$CancelLabel = 'Cancel',
        [int]$CancelOption = 0,
        [ConsoleColor]$TextColor = 'White',
        [ConsoleColor]$CancelColor = 'Red'
    )
    if ($Items.Count -eq 0) {
        return
    }
    if ($CancelOption -ge 1 -and $CancelOption -le $Items.Count) {
        throw 'Cancel option conflicts with an item number.'
    }
    for ($i = 0; $i -lt $Items.Count; $i++) {
        $display = $Items[$i]
        if ($DisplayProperty) {
            $display = $Items[$i].$DisplayProperty
        }
        Write-Host ('{0}. {1}' -f ($i + 1), $display) -ForegroundColor $TextColor
    }
    Write-Host ('{0}. {1}' -f $CancelOption, $CancelLabel) -ForegroundColor $CancelColor
    $number = 0
    $choice = Read-Host $Prompt
    if (-not [int]::TryParse($choice, [ref]$number)) {
        throw 'Invalid selection.'
    }
    if ($number -eq $CancelOption) {
        return
    }
    if ($number -lt 1 -or $number -gt $Items.Count) {
        throw 'Selection out of range.'
    }
    return $Items[$number - 1]
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Show-Menu'
    'Confirm-Operation'
    'Select-Item'
)
