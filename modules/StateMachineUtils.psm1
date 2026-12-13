#requires -Version 5.1

# ==================================================
# CONFIGURATION
# ==================================================

function Get-ToolDefinitions {
    param(
        [string]$Root
    )
    $path = Join-Path $Root 'constants'
    foreach ($file in (Get-ChildItem -LiteralPath $path -Filter '*Constants.psd1' -File -ErrorAction Stop | Sort-Object Name)) {
        $definition = Import-PowerShellDataFile -LiteralPath $file.FullName -ErrorAction Stop
        foreach ($key in @('TOOL_TYPE', 'DESCRIPTION', 'CONFIG_PATH', 'CONFIG_DOC', 'REQUIRES_ADMIN', 'CONFIG', 'VALIDATION_CONFIG', 'DEPENDENCIES', 'ACTIONS', 'PIPELINE_STATES')) {
            if (-not $definition.ContainsKey($key)) {
                throw "Missing definition field $key in $($file.Name)."
            }
        }
        [PSCustomObject]@{
            Name       = $file.BaseName -replace 'Constants$', ''
            Definition = $definition
        }
    }
}


function Read-ToolConfig {
    param(
        [string]$Root,
        [hashtable]$Definition,
        [string]$ComputerName
    )
    $data = Read-JsonFile -Path (Join-Path $Root $Definition.CONFIG_PATH)
    if ($null -eq $data -or $data -isnot [PSCustomObject] -or @($data.PSObject.Properties.Name).Count -ne 1 -or $null -eq $data.general -or $data.general -isnot [PSCustomObject]) {
        throw 'Configuration must contain a single general object.'
    }
    $schema = $Definition.VALIDATION_CONFIG
    $config = $Definition.CONFIG.Clone()
    foreach ($key in @($config.Keys)) {
        if ($config[$key] -is [string]) {
            $config[$key] = [Environment]::ExpandEnvironmentVariables($config[$key])
        }
    }
    foreach ($key in $data.general.PSObject.Properties.Name) {
        if (-not $schema.ContainsKey($key)) {
            throw "Unknown configuration field: general.$key"
        }
    }
    foreach ($key in $schema.Keys) {
        $property = $data.general.PSObject.Properties[$key]
        if ($null -eq $property -or $null -eq $property.Value) {
            throw "Missing configuration field: general.$key"
        }
        $rule = $schema[$key]
        $value = $property.Value
        switch ($rule.Type) {
            'DirectoryPath' {
                if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                    throw "general.$key must be a non-empty directory path."
                }
                $value = [Environment]::ExpandEnvironmentVariables($value)
                if ($value -match '%[^%]+%') {
                    throw "Unresolved environment variable: general.$key"
                }
                if ($value -notmatch '^(?:[A-Za-z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
                    throw "general.$key must be an absolute filesystem path."
                }
                $value = Get-FullFileSystemPath -Path $value
                Assert-SafePath -Path $value -AllowMissing $true
                if (Test-Path -LiteralPath $value -ErrorAction Stop) {
                    Assert-Directory -Path $value
                }
            }
            'FilePath' {
                if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                    throw "general.$key must be a non-empty file path."
                }
                $value = [Environment]::ExpandEnvironmentVariables($value)
                if ($value -match '%[^%]+%') {
                    throw "Unresolved environment variable: general.$key"
                }
                if ($value -notmatch '^(?:[A-Za-z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
                    if ([System.IO.Path]::IsPathRooted($value)) {
                        throw "Invalid filesystem path: general.$key"
                    }
                    $value = Join-Path $Root $value
                }
                $value = Get-FullFileSystemPath -Path $value
                $allowMissing = $rule['AllowMissing'] -eq $true
                Assert-SafePath -Path $value -AllowMissing $allowMissing
                if (Test-Path -LiteralPath $value -ErrorAction Stop) {
                    if (-not (Test-Path -LiteralPath $value -PathType Leaf -ErrorAction Stop)) {
                        throw "Path is not a file: $value"
                    }
                }
                elseif (-not $allowMissing) {
                    throw "File does not exist: $value"
                }
            }
            'FolderName' {
                if ($value -isnot [string]) {
                    throw "general.$key must be a string."
                }
                Assert-SafeFileName -Name $value
            }
            'Integer' {
                if (($value -isnot [int] -and $value -isnot [long]) -or $value -lt $rule.Minimum -or $value -gt $rule.Maximum) {
                    throw "general.$key must be an integer between $($rule.Minimum) and $($rule.Maximum)."
                }
            }
            'Boolean' {
                if ($value -isnot [bool]) {
                    throw "general.$key must be true or false."
                }
            }
            default {
                throw "Unsupported validation type: $($rule.Type)"
            }
        }
        $config[$rule.Target] = $value
    }
    $config.ComputerName = $ComputerName
    if ($Definition.ContainsKey('DERIVED_PATHS')) {
        if ($Definition.DERIVED_PATHS -isnot [hashtable]) {
            throw 'DERIVED_PATHS must be a hashtable.'
        }
        $paths = @{}
        foreach ($key in $Definition.DERIVED_PATHS.Keys) {
            $rule = $Definition.DERIVED_PATHS[$key]
            if ($rule -isnot [hashtable]) {
                throw "Invalid derived path definition: $key"
            }
            if ($config.ContainsKey($key)) {
                throw "Derived path conflicts with existing configuration key: $key"
            }
            foreach ($field in @('Location', 'Folder')) {
                $reference = $rule[$field]
                if ($reference -isnot [string] -or [string]::IsNullOrWhiteSpace($reference)) {
                    throw "Invalid derived path field: $key.$field"
                }
                if (-not $config.ContainsKey($reference)) {
                    throw "Unknown derived path configuration reference: $reference"
                }
                if ($config[$reference] -isnot [string] -or [string]::IsNullOrWhiteSpace($config[$reference])) {
                    throw "Invalid derived path configuration value: $reference"
                }
            }
            $location = $config[$rule.Location]
            $folder = $config[$rule.Folder]
            if ($location -notmatch '^(?:[A-Za-z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
                throw "Derived path location must be an absolute filesystem path: $key"
            }
            Assert-SafeFileName -Name $folder
            $path = Get-FullFileSystemPath -Path (Join-Path $location $folder)
            Assert-SafePath -Path $path -AllowMissing $true
            if (Test-Path -LiteralPath $path -ErrorAction Stop) {
                Assert-Directory -Path $path
            }
            $paths[$key] = $path
        }
        foreach ($key in $paths.Keys) {
            $config[$key] = $paths[$key]
        }
    }
    return $config
}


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
# PIPELINE EXECUTION
# ==================================================

function Resolve-ToolArguments {
    param(
        [hashtable]$Arguments,
        [hashtable]$Config
    )
    $resolved = @{}
    foreach ($key in $Arguments.Keys) {
        $value = $Arguments[$key]
        if ($value -is [string] -and $value -eq '@config') {
            $value = $Config
        }
        elseif ($value -is [string] -and $value.StartsWith('@config.')) {
            $name = $value.Substring(8)
            if (-not $Config.ContainsKey($name)) {
                throw "Unknown configuration reference: $value"
            }
            $value = $Config[$name]
        }
        $resolved[$key] = $value
    }
    return $resolved
}


function Resolve-PipelineSteps {
    param(
        [hashtable]$Definition,
        [string]$State
    )
    if (-not $Definition.PIPELINE_STATES.ContainsKey($State)) {
        throw "Unknown pipeline state: $State"
    }
    foreach ($reference in @($Definition.PIPELINE_STATES[$State])) {
        if ($reference -is [string]) {
            if ($Definition.PIPELINE_STEPS -isnot [hashtable]) {
                throw 'PIPELINE_STEPS must be a hashtable.'
            }
            if (-not $Definition.PIPELINE_STEPS.ContainsKey($reference)) {
                throw "Unknown pipeline step: $reference in $State"
            }
            $step = $Definition.PIPELINE_STEPS[$reference]
        }
        elseif ($reference -is [hashtable]) {
            $step = $reference
        }
        else {
            throw "Invalid pipeline step in $State"
        }
        if ($step -isnot [hashtable]) {
            throw "Invalid pipeline step definition in $State"
        }
        $step
    }
}


# ==================================================
# DEFINITION VALIDATION
# ==================================================

function Test-ToolDefinition {
    param(
        [hashtable]$Definition,
        [hashtable]$Config
    )
    foreach ($name in $Definition.DEPENDENCIES) {
        $null = Get-Command -Name $name -ErrorAction Stop
    }
    if (-not $Definition.ACTIONS.ContainsKey('0') -or $null -ne $Definition.ACTIONS['0'].ExecuteState) {
        throw 'Tool must define option 0 as Return.'
    }
    foreach ($key in $Definition.ACTIONS.Keys) {
        $action = $Definition.ACTIONS[$key]
        if ($action -isnot [hashtable]) {
            throw "Invalid action definition: $key"
        }
        if ($action.ContainsKey('Group')) {
            if ($null -ne $action.Group -and $action.Group -isnot [string]) {
                throw "Invalid menu group for action $key."
            }
            if (-not [string]::IsNullOrWhiteSpace($action.Group)) {
                foreach ($group in ($action.Group -split '\\')) {
                    if ([string]::IsNullOrWhiteSpace($group) -or $group -ne $group.Trim()) {
                        throw "Invalid menu group path for action $key."
                    }
                }
            }
        }
        if ($key -eq '0') {
            continue
        }
        if ($key -notmatch '^[1-9][0-9]*$') {
            throw "Invalid menu option: $key"
        }
        $state = $action.ExecuteState
        if (-not $state -or -not $Definition.PIPELINE_STATES.ContainsKey($state)) {
            throw "Missing pipeline for action $key."
        }
        if ($action.ContainsKey('TargetSelection')) {
            $selection = $action.TargetSelection
            if ($selection -isnot [hashtable]) {
                throw "Invalid target selection for action $key."
            }
            foreach ($field in @('Title', 'Command', 'ConfigKey')) {
                if ($selection[$field] -isnot [string] -or [string]::IsNullOrWhiteSpace($selection[$field])) {
                    throw "Invalid target selection field $field for action $key."
                }
            }
            if ($selection.ContainsKey('DiscoveryState')) {
                if ($selection.DiscoveryState -isnot [string] -or [string]::IsNullOrWhiteSpace($selection.DiscoveryState)) {
                    throw "Invalid discovery state for action $key."
                }
                if (-not $Definition.PIPELINE_STATES.ContainsKey($selection.DiscoveryState)) {
                    throw "Unknown discovery pipeline: $($selection.DiscoveryState)"
                }
            }
            if ($selection.ContainsKey('DisplayProperty')) {
                if ($selection.DisplayProperty -isnot [string] -or [string]::IsNullOrWhiteSpace($selection.DisplayProperty)) {
                    throw "Invalid target display property for action $key."
                }
            }
            if ($selection.ContainsKey('AllLabel')) {
                if ($null -ne $selection.AllLabel -and $selection.AllLabel -isnot [string]) {
                    throw "Invalid target ALL label for action $key."
                }
            }
            if ($selection.Args -isnot [hashtable]) {
                throw "Invalid target selection arguments for action $key."
            }
            if (-not $Config.ContainsKey($selection.ConfigKey)) {
                throw "Unknown target selection configuration key: $($selection.ConfigKey)"
            }
            if ($Config[$selection.ConfigKey] -isnot [array]) {
                throw "Target selection configuration must be an array: $($selection.ConfigKey)"
            }
            $null = Get-Command -Name $selection.Command -ErrorAction Stop
            $null = Resolve-ToolArguments -Arguments $selection.Args -Config $Config
        }
    }
    $steps = @()
    if ($Definition.ContainsKey('PIPELINE_STEPS')) {
        if ($Definition.PIPELINE_STEPS -isnot [hashtable]) {
            throw 'PIPELINE_STEPS must be a hashtable.'
        }
        $steps += @($Definition.PIPELINE_STEPS.Values)
    }
    foreach ($state in $Definition.PIPELINE_STATES.Keys) {
        $pipeline = @(Resolve-PipelineSteps `
            -Definition $Definition `
            -State $state)
        if ($pipeline.Count -eq 0) {
            throw "Empty pipeline: $state"
        }
        $steps += $pipeline
    }
    foreach ($step in $steps) {
        if ($step -isnot [hashtable]) {
            throw 'Pipeline step must be a hashtable.'
        }
        if (-not $step.Command) {
            throw 'Pipeline step command is missing.'
        }
        if ($step.Args -isnot [hashtable]) {
            throw "Invalid arguments for pipeline command: $($step.Command)"
        }
        $null = Get-Command -Name $step.Command -ErrorAction Stop
        $null = Resolve-ToolArguments -Arguments $step.Args -Config $Config
        if ($step.Output -notin @('Host', 'List', 'Table', 'Discard', 'Store')) {
            throw "Unsupported pipeline output: $($step.Output)"
        }
        if ($step.ContainsKey('StopOnEmpty')) {
            if ($step.StopOnEmpty -isnot [bool]) {
                throw "StopOnEmpty must be true or false: $($step.Command)"
            }
            if ($step.Output -ne 'Store') {
                throw "StopOnEmpty requires Store output: $($step.Command)"
            }
        }
        if ($step.Output -eq 'Store') {
            if ($step.Result -isnot [string] -or [string]::IsNullOrWhiteSpace($step.Result)) {
                throw "Missing pipeline result name: $($step.Command)"
            }
            if (-not $Config.ContainsKey($step.Result)) {
                throw "Unknown pipeline result key: $($step.Result)"
            }
        }
    }
    if ($null -ne $Definition.STATUS_FN_CONFIG) {
        $statusConfig = $Definition.STATUS_FN_CONFIG
        if ($statusConfig -isnot [hashtable]) {
            throw 'STATUS_FN_CONFIG must be a hashtable.'
        }
        if ($statusConfig.Command -isnot [string] -or [string]::IsNullOrWhiteSpace($statusConfig.Command)) {
            throw 'Status command is missing.'
        }
        if ($statusConfig.Args -isnot [hashtable]) {
            throw 'Status command arguments must be a hashtable.'
        }
        $null = Get-Command -Name $statusConfig.Command -ErrorAction Stop
        $null = Resolve-ToolArguments -Arguments $statusConfig.Args -Config $Config
    }
}


function Invoke-ToolPipeline {
    param(
        [object[]]$Steps,
        [hashtable]$Config,
        [switch]$PassThru
    )
    $ErrorActionPreference = 'Stop'
    foreach ($step in $Steps) {
        $command = $step.Command
        try {
            $arguments = Resolve-ToolArguments `
                -Arguments $step.Args `
                -Config $Config
            switch ($step.Output) {
                'Store' {
                    $result = @(& $command @arguments)
                    if ($Config[$step.Result] -is [array]) {
                        $Config[$step.Result] = $result
                    }
                    elseif ($result.Count -eq 1) {
                        $Config[$step.Result] = $result[0]
                    }
                    elseif ($result.Count -eq 0) {
                        $Config[$step.Result] = $null
                    }
                    else {
                        throw "Expected a single result: $($step.Result)"
                    }
                    if ($step.StopOnEmpty -eq $true -and ($result.Count -eq 0 -or ($result.Count -eq 1 -and $null -eq $result[0]))) {
                        if ($PassThru) {
                            return $false
                        }
                        return
                    }
                }
                'List' {
                    & $command @arguments | Format-List | Out-Host
                }
                'Table' {
                    & $command @arguments | Format-Table -AutoSize | Out-Host
                }
                'Discard' {
                    & $command @arguments | Out-Null
                }
                'Host' {
                    & $command @arguments | Out-Host
                }
                default {
                    throw "Unsupported pipeline output: $($step.Output)"
                }
            }
        }
        catch {
            throw "Pipeline command $command failed: $($_.Exception.Message). Earlier changes may remain applied."
        }
    }
    if ($PassThru) {
        return $true
    }
}


# ==================================================
# TARGET SELECTION
# ==================================================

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
    $colors = @{}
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
        $colors[$key] = 'White'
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
        $options[$allOption] = $AllLabel
        $colors[$allOption] = 'Yellow'
    }
    $options['0'] = 'Return to previous menu'
    $colors['0'] = 'Red'
    while ($true) {
        Show-Menu `
            -Title $Title `
            -Width $Width `
            -Options $options `
            -Colors $colors
        if ($Targets.Count -eq 0) {
            Write-Host 'No available targets found.' -ForegroundColor Yellow
        }
        $choice = ([string](Read-Host $Prompt)).Trim()
        if ($choice -eq '0') {
            return
        }
        if ($null -ne $allOption -and $choice -eq $allOption) {
            return $Targets
        }
        if ($options.Contains($choice)) {
            return $Targets[([int]$choice - 1)]
        }
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Seconds 2
    }
}


# ==================================================
# MENU EXECUTION
# ==================================================

function Get-ToolMenu {
    param(
        [hashtable]$Definition,
        [string]$CurrentGroup
    )
    $actionKeys = @($Definition.ACTIONS.Keys | Where-Object { $_ -ne '0' } | Sort-Object { [int]$_ })
    $options = [ordered]@{}
    $colors = @{}
    $actionMap = @{}
    $groupMap = @{}
    $groups = @{}
    $hasGroups = $false
    $title = $Definition.TOOL_TYPE
    $parentGroup = ''
    $number = 1
    foreach ($key in $actionKeys) {
        if (-not [string]::IsNullOrWhiteSpace($Definition.ACTIONS[$key].Group)) {
            $hasGroups = $true
            break
        }
    }
    if (-not [string]::IsNullOrEmpty($CurrentGroup)) {
        $parts = @($CurrentGroup -split '\\')
        $title = $parts[-1]
        if ($parts.Count -gt 1) {
            $parentGroup = $parts[0..($parts.Count - 2)] -join '\'
        }
    }
    foreach ($key in $actionKeys) {
        $action = $Definition.ACTIONS[$key]
        $group = [string]$action.Group
        if ($hasGroups -and [string]::IsNullOrWhiteSpace($group)) {
            $group = 'GENERAL OPERATIONS'
        }
        if (-not $hasGroups) {
            $options[$key] = $action.Name
            $colors[$key] = $action.Color
            $actionMap[$key] = $key
            continue
        }
        if ($group -eq $CurrentGroup) {
            $option = [string]$number
            $options[$option] = $action.Name
            $colors[$option] = $action.Color
            $actionMap[$option] = $key
            $number++
            continue
        }
        if ([string]::IsNullOrEmpty($CurrentGroup)) {
            $relativeGroup = $group
        }
        else {
            $prefix = $CurrentGroup + '\'
            if (-not $group.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                continue
            }
            $relativeGroup = $group.Substring($prefix.Length)
        }
        $childGroup = ($relativeGroup -split '\\')[0]
        if ([string]::IsNullOrEmpty($CurrentGroup)) {
            $groupPath = $childGroup
        }
        else {
            $groupPath = $CurrentGroup + '\' + $childGroup
        }
        if ($groups.ContainsKey($groupPath)) {
            continue
        }
        $option = [string]$number
        $options[$option] = $childGroup
        $colors[$option] = 'White'
        $groupMap[$option] = $groupPath
        $groups[$groupPath] = $true
        $number++
    }
    if (-not [string]::IsNullOrEmpty($CurrentGroup) -and $options.Count -eq 0) {
        throw "Unknown or empty menu group: $CurrentGroup"
    }
    if ([string]::IsNullOrEmpty($CurrentGroup)) {
        $options['H'] = 'View configuration help'
        $colors['H'] = 'Cyan'
        $options['0'] = $Definition.ACTIONS['0'].Name
    }
    else {
        $options['0'] = 'Return to previous menu'
    }
    $colors['0'] = $Definition.ACTIONS['0'].Color
    return @{
        Title       = $title
        Options     = $options
        Colors      = $colors
        ActionMap   = $actionMap
        GroupMap    = $groupMap
        ParentGroup = $parentGroup
    }
}


function Get-ToolStatus {
    param(
        [hashtable]$Definition,
        [hashtable]$Config
    )
    if ($null -eq $Definition.STATUS_FN_CONFIG) {
        return [ordered]@{}
    }
    try {
        $command = $Definition.STATUS_FN_CONFIG.Command
        $arguments = Resolve-ToolArguments `
            -Arguments $Definition.STATUS_FN_CONFIG.Args `
            -Config $Config
        $status = & $command @arguments
        if ($status -isnot [System.Collections.IDictionary]) {
            throw 'Status command must return a dictionary.'
        }
        return $status
    }
    catch {
        return [ordered]@{
            'Status error' = $_.Exception.Message
        }
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-ToolDefinitions'
    'Read-ToolConfig'
    'Show-ToolConfigDoc'
    'Resolve-ToolArguments'
    'Resolve-PipelineSteps'
    'Test-ToolDefinition'
    'Invoke-ToolPipeline'
    'Select-ToolTargets'
    'Get-ToolMenu'
    'Get-ToolStatus'
)