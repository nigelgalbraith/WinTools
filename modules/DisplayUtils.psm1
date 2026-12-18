
#requires -Version 5.1

# ==================================================
# DISPLAY CONSTANTS
# ==================================================

$script:MAX_MENU_ROWS = 20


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
# CONFIGURATION DISPLAY FUNCTIONS
# ==================================================

function Show-ToolConfigDoc {
    param(
        [string]$Root,
        [hashtable]$Definition,
        [ValidateRange(40, 160)]
        [int]$Width = 60,
        [ConsoleColor]$HeaderColor = 'Cyan',
        [ConsoleColor]$LabelColor = 'Yellow',
        [ConsoleColor]$TextColor = 'White',
        [string]$Separator = '-',
        [ValidateRange(1, 8)]
        [int]$IndentSize = 4
    )
    $doc = Read-JsonFile -Path (Join-Path $Root $Definition.CONFIG_DOC)
    if ($null -eq $doc.DESCRIPTION -or $doc.DESCRIPTION -isnot [PSCustomObject]) {
        throw 'Configuration documentation must contain a DESCRIPTION object.'
    }
    if ($null -eq $doc.PSObject.Properties['EXAMPLE']) {
        throw 'Configuration documentation is missing its EXAMPLE.'
    }
    Write-Host ''
    Write-Host "Configuration: $($Definition.CONFIG_PATH)" -ForegroundColor $HeaderColor
    Write-Host ($Separator * $Width) -ForegroundColor $HeaderColor
    Write-Host ''
    $pending = New-Object 'System.Collections.Generic.Stack[object]'
    $properties = @($doc.DESCRIPTION.PSObject.Properties)
    for ($index = $properties.Count - 1; $index -ge 0; $index--) {
        $pending.Push([PSCustomObject]@{
            Name  = $properties[$index].Name
            Value = $properties[$index].Value
            Level = 0
        })
    }
    while ($pending.Count -gt 0) {
        $entry = $pending.Pop()
        $indentWidth = [Math]::Min(
            ($entry.Level * $IndentSize),
            ($Width - 20)
        )
        $indent = ' ' * $indentWidth
        if ($entry.Value -is [PSCustomObject]) {
            Write-Host ($indent + $entry.Name.ToUpperInvariant()) -ForegroundColor $HeaderColor
            Write-Host ($indent + ($Separator * ($Width - $indentWidth))) -ForegroundColor $HeaderColor
            Write-Host ''
            $properties = @($entry.Value.PSObject.Properties)
            for ($index = $properties.Count - 1; $index -ge 0; $index--) {
                $pending.Push([PSCustomObject]@{
                    Name  = $properties[$index].Name
                    Value = $properties[$index].Value
                    Level = $entry.Level + 1
                })
            }
            continue
        }
        Write-Host ($indent + $entry.Name) -ForegroundColor $LabelColor
        $descriptionIndentWidth = [Math]::Min(
            ($indentWidth + $IndentSize),
            ($Width - 16)
        )
        $descriptionIndent = ' ' * $descriptionIndentWidth
        $availableWidth = $Width - $descriptionIndentWidth
        $description = if ($null -eq $entry.Value) {
            ''
        }
        elseif ($entry.Value -is [string]) {
            $entry.Value
        }
        else {
            ConvertTo-Json -InputObject $entry.Value -Depth 20 -Compress
        }
        foreach ($paragraph in ($description -split '\r?\n')) {
            if ([string]::IsNullOrWhiteSpace($paragraph)) {
                Write-Host ''
                continue
            }
            $words = @($paragraph.Trim() -split '\s+')
            $line = ''
            foreach ($word in $words) {
                if ([string]::IsNullOrEmpty($line)) {
                    $line = $word
                    continue
                }
                if (($line.Length + 1 + $word.Length) -le $availableWidth) {
                    $line += ' ' + $word
                }
                else {
                    Write-Host ($descriptionIndent + $line) -ForegroundColor $TextColor
                    $line = $word
                }
            }
            if (-not [string]::IsNullOrEmpty($line)) {
                Write-Host ($descriptionIndent + $line) -ForegroundColor $TextColor
            }
        }
        Write-Host ''
    }
    Write-Host 'Example:' -ForegroundColor $HeaderColor
    Write-Host ($Separator * $Width) -ForegroundColor $HeaderColor
    ConvertTo-Json -InputObject $doc.EXAMPLE -Depth 20 | Out-Host
    Write-Host ''
    Write-Host ($Separator * $Width) -ForegroundColor $HeaderColor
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


function Select-ToolTargets {
    param(
        [object[]]$Targets,
        [string]$Title,
        [int]$Width,
        [string]$DisplayProperty,
        [string]$AllLabel,
        [string]$Prompt = 'Select an option',
        [switch]$AutoSelectSingle
    )
    $options = [ordered]@{}
    for ($i = 0; $i -lt $Targets.Count; $i++) {
        $target = $Targets[$i]
        if ($null -eq $target) {
            throw 'Target cannot be null.'
        }
        $display = $target
        if ($DisplayProperty) {
            if ($null -eq $target.PSObject.Properties[$DisplayProperty]) {
                throw "Target display property not found: $DisplayProperty"
            }
            $display = $target.$DisplayProperty
        }
        if ([string]::IsNullOrWhiteSpace([string]$display)) {
            throw 'Target display value cannot be empty.'
        }
        $key = [string]($i + 1)
        $options[$key] = [string]$display
    }
    if ($AutoSelectSingle) {
        if ($Targets.Count -eq 0) {
            Write-Host 'No available targets found.' -ForegroundColor Yellow
            return
        }
        if ($Targets.Count -eq 1) {
            return $Targets[0]
        }
    }
    $allOption = $null
    if ($Targets.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($AllLabel)) {
        $allOption = [string]($Targets.Count + 1)
    }
    $pageCount = [Math]::Max(
        1,
        [int][Math]::Ceiling($Targets.Count / $script:MAX_MENU_ROWS)
    )
    $currentPage = 0
    while ($true) {
        $pageOptions = [ordered]@{}
        $pageColors = @{}
        $startIndex = $currentPage * $script:MAX_MENU_ROWS
        $endIndex = [Math]::Min(
            ($startIndex + $script:MAX_MENU_ROWS),
            $Targets.Count
        )
        for ($i = $startIndex; $i -lt $endIndex; $i++) {
            $key = [string]($i + 1)
            $pageOptions[$key] = $options[$key]
            $pageColors[$key] = 'White'
        }
        if ($null -ne $allOption -and $currentPage -eq ($pageCount - 1)) {
            $pageOptions[$allOption] = $AllLabel
            $pageColors[$allOption] = 'Yellow'
        }
        if ($currentPage -gt 0) {
            $pageOptions['P'] = 'Previous page'
            $pageColors['P'] = 'Cyan'
        }
        if ($currentPage -lt ($pageCount - 1)) {
            $pageOptions['N'] = 'Next page'
            $pageColors['N'] = 'Cyan'
        }
        $pageOptions['0'] = 'Return to previous menu'
        $pageColors['0'] = 'Red'
        $pageTitle = $Title
        if ($pageCount -gt 1) {
            $pageTitle = "$Title - Page $($currentPage + 1) of $pageCount"
        }
        Show-Menu `
            -Title $pageTitle `
            -Width $Width `
            -Options $pageOptions `
            -Colors $pageColors
        if ($Targets.Count -eq 0) {
            Write-Host 'No available targets found.' -ForegroundColor Yellow
        }
        $choice = ([string](Read-Host $Prompt)).Trim()
        if ($choice -eq '0') {
            return
        }
        if ($choice -eq 'P' -and $currentPage -gt 0) {
            $currentPage--
            continue
        }
        if ($choice -eq 'N' -and $currentPage -lt ($pageCount - 1)) {
            $currentPage++
            continue
        }
        if ($pageOptions.Contains($choice)) {
            if ($null -ne $allOption -and $choice -eq $allOption) {
                return $Targets
            }
            return $Targets[([int]$choice - 1)]
        }
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Seconds 2
    }
}

# ==================================================
# PAGED OUTPUT FUNCTIONS
# ==================================================

function Show-PagedOutput {
    param(
        [AllowEmptyCollection()]
        [object[]]$Items,
        [ValidateSet('Table', 'List')]
        [string]$Format = 'Table'
    )
    if ($Items.Count -eq 0) {
        return
    }
    $pageCount = [int][Math]::Ceiling(
        $Items.Count / $script:MAX_MENU_ROWS
    )
    $currentPage = 0
    while ($true) {
        $startIndex = $currentPage * $script:MAX_MENU_ROWS
        $endIndex = [Math]::Min(
            ($startIndex + $script:MAX_MENU_ROWS - 1),
            ($Items.Count - 1)
        )
        $pageItems = @($Items[$startIndex..$endIndex])
        if ($pageCount -gt 1) {
            Clear-Host
            Write-Host "Page $($currentPage + 1) of $pageCount" -ForegroundColor Cyan
            Write-Host ''
        }
        switch ($Format) {
            'Table' {
                $pageItems | Format-Table -AutoSize | Out-Host
            }
            'List' {
                $pageItems | Format-List | Out-Host
            }
        }
        if ($pageCount -eq 1) {
            return
        }
        if ($currentPage -gt 0) {
            Write-Host 'P. Previous page' -ForegroundColor Cyan
        }
        if ($currentPage -lt ($pageCount - 1)) {
            Write-Host 'N. Next page' -ForegroundColor Cyan
        }
        Write-Host '0. Finish viewing' -ForegroundColor Red
        $choice = ([string](Read-Host 'Select an option')).Trim()
        if ($choice -eq '0') {
            return
        }
        if ($choice -eq 'P' -and $currentPage -gt 0) {
            $currentPage--
            continue
        }
        if ($choice -eq 'N' -and $currentPage -lt ($pageCount - 1)) {
            $currentPage++
            continue
        }
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Seconds 2
    }
}

# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Show-Menu'
    'Show-ToolConfigDoc'
    'Confirm-Operation'
    'Select-Item'
    'Select-ToolTargets'
    'Show-PagedOutput'
)