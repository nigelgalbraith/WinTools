
#requires -Version 5.1

# ==================================================
# DEFINITION LOADING
# ==================================================

function Import-ToolDefinition {
    param(
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string[]]$RequiredConstants
    )
    $definition = Import-PowerShellDataFile -LiteralPath $Path -ErrorAction Stop
    foreach ($key in $RequiredConstants) {
        if (-not $definition.ContainsKey($key)) {
            throw "Missing definition field $key in $(Split-Path -Leaf $Path)."
        }
    }
    return $definition
}


function Get-ToolDefinitions {
    param(
        [string]$Root,
        [Parameter(Mandatory = $true)]
        [string[]]$RequiredConstants
    )
    $path = Join-Path $Root 'constants'
    foreach ($file in (Get-ChildItem -LiteralPath $path -Filter '*Constants.psd1' -File -ErrorAction Stop | Sort-Object Name)) {
        $definition = Import-ToolDefinition `
            -Path $file.FullName `
            -RequiredConstants $RequiredConstants
        [PSCustomObject]@{
            Name       = $file.BaseName -replace 'Constants$', ''
            Definition = $definition
        }
    }
}


# ==================================================
# MODULE LOADING
# ==================================================

function Import-ToolModules {
    param(
        [string]$Root,
        [object[]]$Modules
    )
    foreach ($module in $Modules) {
        if ($null -eq $module) {
            continue
        }
        if ($module -isnot [string] -or [string]::IsNullOrWhiteSpace($module)) {
            throw 'Invalid application module definition.'
        }
        Import-Module `
            -Name (Join-Path $Root $module) `
            -Global `
            -DisableNameChecking `
            -ErrorAction Stop
    }
}


# ==================================================
# CONFIGURATION
# ==================================================

function Read-ToolConfig {
    param(
        [string]$Root,
        [hashtable]$Definition,
        [string]$ComputerName,
        [Parameter(Mandatory = $true)]
        [string[]]$RequiredConstants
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
            'String' {
                if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                    throw "general.$key must be a non-empty string."
                }
                if ($rule.ContainsKey('Pattern') -and $value -notmatch $rule.Pattern) {
                    throw "Invalid configuration value: general.$key"
                }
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
            'StringArray' {
                if ($value -isnot [array]) {
                    throw "general.$key must be an array of strings."
                }
                foreach ($item in $value) {
                    if ($item -isnot [string] -or [string]::IsNullOrWhiteSpace($item)) {
                        throw "general.$key must contain only non-empty strings."
                    }
                    if ($rule.ContainsKey('Pattern') -and $item -notmatch $rule.Pattern) {
                        throw "Invalid array value: general.$key"
                    }
                }
            }
            'Object' {
                if ($value -isnot [System.Management.Automation.PSCustomObject]) {
                    throw "general.$key must be a JSON object."
                }
            }
            default {
                throw "Unsupported validation type: $($rule.Type)"
            }
        }
        $config[$rule.Target] = $value
    }
    $config.ComputerName = $ComputerName
    $config.Root = $Root
    $config.RequiredConstants = @($RequiredConstants)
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

# ==================================================
# PIPELINE EXECUTION
# ==================================================

function Resolve-ToolArgumentValue {
    param(
        [object]$Value,
        [hashtable]$Config,
        [switch]$ValidateOnly
    )
    if ($Value -is [array]) {
        $values = @(
            foreach ($item in $Value) {
                $resolvedItem = Resolve-ToolArgumentValue `
                    -Value $item `
                    -Config $Config `
                    -ValidateOnly:$ValidateOnly
                ,$resolvedItem
            }
        )
        return ,$values
    }
    if ($Value -isnot [string]) {
        return ,$Value
    }
    if ($Value -eq '@config') {
        return $Config
    }
    if (-not $Value.StartsWith('@config.')) {
        return $Value
    }
    $reference = $Value
    $parts = @($reference.Substring(8) -split '\.')
    if (@($parts | Where-Object {
        [string]::IsNullOrWhiteSpace($_)
    }).Count -gt 0) {
        throw "Invalid configuration reference: $reference"
    }
    if (-not $Config.ContainsKey($parts[0])) {
        throw "Unknown configuration reference: $reference"
    }
    $resolved = $Config[$parts[0]]
    for ($index = 1; $index -lt $parts.Count; $index++) {
        $name = $parts[$index]
        if ($null -eq $resolved) {
            if ($ValidateOnly) {
                return ,$null
            }
            throw "Configuration reference has not been populated: $reference"
        }
        if ($resolved -is [System.Collections.IDictionary]) {
            if (-not $resolved.Contains($name)) {
                throw "Unknown configuration property: $reference"
            }
            $resolved = $resolved[$name]
        }
        elseif ($resolved -is [PSCustomObject]) {
            $property = $resolved.PSObject.Properties[$name]
            if ($null -eq $property) {
                throw "Unknown configuration property: $reference"
            }
            $resolved = $property.Value
        }
        else {
            throw "Invalid nested configuration reference: $reference"
        }
    }
    return ,$resolved
}


function Resolve-ToolArguments {
    param(
        [hashtable]$Arguments,
        [hashtable]$Config,
        [switch]$ValidateOnly
    )
    $ErrorActionPreference = 'Stop'
    $resolved = @{}
    foreach ($key in $Arguments.Keys) {
        $resolved[$key] = Resolve-ToolArgumentValue `
            -Value $Arguments[$key] `
            -Config $Config `
            -ValidateOnly:$ValidateOnly
    }
    return $resolved
}


function Resolve-PipelineSteps {
    param(
        [hashtable]$Definition,
        [string]$State
    )
    if ($Definition.PIPELINE_STATES -isnot [hashtable]) {
        throw 'PIPELINE_STATES must be a hashtable.'
    }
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

function Test-ToolCommandArguments {
    param(
        [string]$Command,
        [hashtable]$Arguments,
        [hashtable]$Config
    )
    $commandInfo = Get-Command -Name $Command -ErrorAction Stop
    $null = Resolve-ToolArguments `
        -Arguments $Arguments `
        -Config $Config `
        -ValidateOnly
    if ($commandInfo.CommandType -in @('Application', 'ExternalScript')) {
        return
    }
    if ($null -eq $commandInfo.Parameters) {
        return
    }
    $parameterNames = @()
    foreach ($key in $Arguments.Keys) {
        if ($commandInfo.Parameters.ContainsKey($key)) {
            $parameterNames += $commandInfo.Parameters[$key].Name
            continue
        }
        $matches = @(
            $commandInfo.Parameters.Values | Where-Object {
                $_.Aliases -contains $key
            }
        )
        if ($matches.Count -ne 1) {
            throw "Unknown or ambiguous argument '$key' for command $Command."
        }
        $parameterNames += $matches[0].Name
    }
    if (@($parameterNames | Sort-Object -Unique).Count -ne $parameterNames.Count) {
        throw "Duplicate parameter arguments for command $Command."
    }
    $parameterSets = @($commandInfo.ParameterSets)
    if ($parameterSets.Count -eq 0) {
        return
    }
    foreach ($parameterSet in $parameterSets) {
        $available = @($parameterSet.Parameters | ForEach-Object { $_.Name })
        $mandatory = @(
            $parameterSet.Parameters |
                Where-Object { $_.IsMandatory } |
                ForEach-Object { $_.Name }
        )
        $unsupported = @(
            $parameterNames | Where-Object { $_ -notin $available }
        )
        $missing = @(
            $mandatory | Where-Object { $_ -notin $parameterNames }
        )
        if ($unsupported.Count -eq 0 -and $missing.Count -eq 0) {
            return
        }
    }
    throw "Arguments do not satisfy a valid parameter set for command $Command."
}


function Test-PipelineStep {
    param(
        [object]$Step,
        [hashtable]$Config
    )
    if ($Step -isnot [hashtable]) {
        throw 'Pipeline step must be a hashtable.'
    }
    if ($Step.Command -isnot [string] -or [string]::IsNullOrWhiteSpace($Step.Command)) {
        throw 'Pipeline step command is missing.'
    }
    if ($Step.Args -isnot [hashtable]) {
        throw "Invalid arguments for pipeline command: $($Step.Command)"
    }
    Test-ToolCommandArguments `
        -Command $Step.Command `
        -Arguments $Step.Args `
        -Config $Config
    if ($Step.Output -notin @('Host', 'List', 'Table', 'Discard', 'Store')) {
        throw "Unsupported pipeline output: $($Step.Output)"
    }
    if ($Step.ContainsKey('StopOnEmpty')) {
        if ($Step.StopOnEmpty -isnot [bool]) {
            throw "StopOnEmpty must be true or false: $($Step.Command)"
        }
        if ($Step.Output -ne 'Store') {
            throw "StopOnEmpty requires Store output: $($Step.Command)"
        }
    }
    if ($Step.Output -eq 'Store') {
        if ($Step.Result -isnot [string] -or [string]::IsNullOrWhiteSpace($Step.Result)) {
            throw "Missing pipeline result name: $($Step.Command)"
        }
        if (-not $Config.ContainsKey($Step.Result)) {
            throw "Unknown pipeline result key: $($Step.Result)"
        }
    }
    elseif ($Step.ContainsKey('Result')) {
        throw "Result requires Store output: $($Step.Command)"
    }
}


function Test-PipelineState {
    param(
        [hashtable]$Definition,
        [hashtable]$Config,
        [string]$State
    )
    $ErrorActionPreference = 'Stop'
    $steps = @(Resolve-PipelineSteps `
        -Definition $Definition `
        -State $State)
    if ($steps.Count -eq 0) {
        throw "Empty pipeline: $State"
    }
    $index = 0
    foreach ($step in $steps) {
        $index++
        try {
            Test-PipelineStep -Step $step -Config $Config
        }
        catch {
            throw "Pipeline $State, step $index ($($step.Command)): $($_.Exception.Message)"
        }
    }
}


function Test-ToolDefinition {
    param(
        [hashtable]$Definition,
        [hashtable]$Config,
        [switch]$SkipPipelines
    )
    $ErrorActionPreference = 'Stop'
    if ($Definition.ACTIONS -isnot [hashtable]) {
        throw 'ACTIONS must be a hashtable.'
    }
    if ($Definition.PIPELINE_STATES -isnot [hashtable]) {
        throw 'PIPELINE_STATES must be a hashtable.'
    }
    if ($Definition.ContainsKey('PIPELINE_STEPS') -and $Definition.PIPELINE_STEPS -isnot [hashtable]) {
        throw 'PIPELINE_STEPS must be a hashtable.'
    }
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
            Test-ToolCommandArguments `
                -Command $selection.Command `
                -Arguments $selection.Args `
                -Config $Config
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
        Test-ToolCommandArguments `
            -Command $statusConfig.Command `
            -Arguments $statusConfig.Args `
            -Config $Config
    }
    $null = Read-JsonFile `
        -Path (Join-Path $Config.Root $Definition.CONFIG_DOC)
    if (-not $SkipPipelines) {
        if ($Definition.ContainsKey('PIPELINE_STEPS')) {
            foreach ($key in ($Definition.PIPELINE_STEPS.Keys | Sort-Object)) {
                try {
                    Test-PipelineStep `
                        -Step $Definition.PIPELINE_STEPS[$key] `
                        -Config $Config
                }
                catch {
                    throw "Pipeline step $key`: $($_.Exception.Message)"
                }
            }
        }
        foreach ($state in ($Definition.PIPELINE_STATES.Keys | Sort-Object)) {
            Test-PipelineState `
                -Definition $Definition `
                -Config $Config `
                -State $state
        }
    }
}


# ==================================================
# PIPELINE EXECUTION
# ==================================================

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
                    $items = @(& $command @arguments)
                    Show-PagedOutput -Items $items -Format 'List'
                }
                'Table' {
                    $items = @(& $command @arguments)
                    Show-PagedOutput -Items $items -Format 'Table'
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
    'Import-ToolDefinition'
    'Get-ToolDefinitions'
    'Import-ToolModules'
    'Read-ToolConfig'
    'Resolve-ToolArguments'
    'Resolve-PipelineSteps'
    'Test-PipelineStep'
    'Test-PipelineState'
    'Test-ToolDefinition'
    'Invoke-ToolPipeline'
    'Get-ToolMenu'
    'Get-ToolStatus'
)
