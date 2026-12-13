
#requires -Version 5.1

param(
    [switch]$ValidateOnly
)


# ==================================================
# CONFIGURATION CONSTANTS
# ==================================================

$ROOT             = $PSScriptRoot
$LOADER_PATH      = $PSCommandPath
$POWERSHELL_PATH  = Join-Path $PSHOME 'powershell.exe'
$ADMIN_ROLE       = [Security.Principal.WindowsBuiltInRole]::Administrator
$COMPUTER_NAME    = $env:COMPUTERNAME
$MENU_TITLE       = 'WINDOWS TOOLS LOADER'
$MENU_WIDTH       = 60
$SELECTION_PROMPT = 'Select an option'
$RETURN_PROMPT    = 'Press Enter to return to the menu'
$EXIT_PROMPT      = 'Press Enter to exit'
$ERROR_DELAY      = 2
$EXIT_OPTION      = '0'
$EXIT_LABEL       = 'Exit'
$TOOL_COLOR       = 'Green'
$EXIT_COLOR       = 'Red'

$CORE_MODULES = @(
    'modules/SystemUtils.psm1'
    'modules/DisplayUtils.psm1'
    'modules/FileUtils.psm1'
    'modules/JsonUtils.psm1'
    'modules/StateMachineUtils.psm1'
)

$REQUIRED_CONSTANTS = @(
    'TOOL_TYPE'
    'DESCRIPTION'
    'CONFIG_PATH'
    'CONFIG_DOC'
    'REQUIRES_ADMIN'
    'MODULE'
    'CONFIG'
    'VALIDATION_CONFIG'
    'DEPENDENCIES'
    'ACTIONS'
    'PIPELINE_STATES'
)


# ==================================================
# STATE MACHINE
# ==================================================

enum State {
    INITIAL
    DISCOVER_TOOLS
    CHECK_PRIVILEGES
    ELEVATE
    TOOL_SELECTION
    CONFIG_LOADING
    CONFIG_VALIDATION
    BUILD_ACTIONS
    STATUS
    MENU_SELECTION
    TARGET_DISCOVERY
    TARGET_SELECTION
    CONFIG_HELP
    CONFIRM
    EXECUTE
    RETURN_PROMPT
    TOOL_ERROR
    FINALIZE
}


# ==================================================
# STATE HANDLERS
# ==================================================

function Initialize-Loader {
    param([hashtable]$Context)
    foreach ($module in $CORE_MODULES) {
        Import-Module `
            -Name (Join-Path $ROOT $module) `
            -Global `
            -DisableNameChecking `
            -ErrorAction Stop
    }
    $Context.State = [State]::DISCOVER_TOOLS
}


function Find-LoaderTools {
    param([hashtable]$Context)
    $Context.Tools = @(Get-ToolDefinitions `
        -Root $ROOT `
        -RequiredConstants $REQUIRED_CONSTANTS)
    if ($Context.Tools.Count -eq 0) {
        throw 'No tool definitions found.'
    }
    $Context.State = [State]::CHECK_PRIVILEGES
}


function Test-LoaderPrivileges {
    param([hashtable]$Context)
    $Context.IsAdministrator = Test-Administrator -Role $ADMIN_ROLE
    $requiresAdmin = @($Context.Tools | Where-Object {
        $_.Definition.REQUIRES_ADMIN
    }).Count -gt 0
    if (-not $Context.Validate -and -not $Context.IsAdministrator -and $requiresAdmin) {
        $Context.State = [State]::ELEVATE
        return
    }
    $Context.State = [State]::TOOL_SELECTION
}


function Restart-LoaderElevated {
    param([hashtable]$Context)
    Start-Process `
        -FilePath $POWERSHELL_PATH `
        -ArgumentList ('-NoLogo -NoProfile -File "{0}"' -f $LOADER_PATH) `
        -WorkingDirectory $ROOT `
        -Verb RunAs `
        -ErrorAction Stop
    $Context.State = [State]::FINALIZE
}


function Select-LoaderTool {
    param([hashtable]$Context)
    $Context.Definition = $null
    $Context.Config = $null
    $Context.CurrentGroup = $null
    $Context.Action = $null
    $Context.ActionConfig = $null
    $Context.Targets = @()
    $Context.SelectedTargets = @()
    if ($Context.Validate) {
        if ($Context.ToolIndex -ge $Context.Tools.Count) {
            $Context.State = [State]::FINALIZE
            return
        }
        $Context.Definition = $Context.Tools[$Context.ToolIndex].Definition
        $Context.ToolIndex++
        $Context.State = [State]::CONFIG_LOADING
        return
    }
    $options = [ordered]@{}
    $descriptions = @{}
    $colors = @{}
    for ($i = 0; $i -lt $Context.Tools.Count; $i++) {
        $key = [string]($i + 1)
        $options[$key] = $Context.Tools[$i].Definition.TOOL_TYPE
        $descriptions[$key] = $Context.Tools[$i].Definition.DESCRIPTION
        $colors[$key] = $TOOL_COLOR
    }
    $options[$EXIT_OPTION] = $EXIT_LABEL
    $colors[$EXIT_OPTION] = $EXIT_COLOR
    Show-Menu `
        -Title $MENU_TITLE `
        -Width $MENU_WIDTH `
        -Options $options `
        -Colors $colors `
        -Descriptions $descriptions
    $choice = ([string](Read-Host $SELECTION_PROMPT)).Trim()
    if ($choice -eq $EXIT_OPTION) {
        $Context.State = [State]::FINALIZE
        return
    }
    if (-not $options.Contains($choice)) {
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Seconds $ERROR_DELAY
        return
    }
    $Context.Definition = $Context.Tools[([int]$choice - 1)].Definition
    $Context.State = [State]::CONFIG_LOADING
}


function Import-ToolConfiguration {
    param([hashtable]$Context)
    $definition = $Context.Definition
    if (-not $Context.Validate -and $definition.REQUIRES_ADMIN -and -not $Context.IsAdministrator) {
        throw 'Administrator privileges are required.'
    }
    $Context.Config = Read-ToolConfig `
        -Root $ROOT `
        -Definition $definition `
        -ComputerName $COMPUTER_NAME
    $Context.Config.Root = $ROOT
    $Context.Config.RequiredConstants = @($REQUIRED_CONSTANTS)
    Import-ToolModules `
        -Root $ROOT `
        -Modules $definition.MODULE
    $Context.State = [State]::CONFIG_VALIDATION
}


function Test-LoaderConfiguration {
    param([hashtable]$Context)
    Test-ToolDefinition `
        -Definition $Context.Definition `
        -Config $Context.Config
    $null = Read-JsonFile `
        -Path (Join-Path $ROOT $Context.Definition.CONFIG_DOC)
    if ($Context.Validate) {
        Write-Host "$($Context.Definition.TOOL_TYPE): definitions and configuration validated." -ForegroundColor Green
        $Context.State = [State]::TOOL_SELECTION
        return
    }
    if ($Context.Definition.ContainsKey('DERIVED_PATHS')) {
        foreach ($key in $Context.Definition.DERIVED_PATHS.Keys) {
            Initialize-Directory -Path $Context.Config[$key]
        }
    }
    $Context.State = [State]::BUILD_ACTIONS
}


function Build-LoaderActions {
    param([hashtable]$Context)
    $Context.Action = $null
    $Context.ActionConfig = $null
    $Context.Targets = @()
    $Context.SelectedTargets = @()
    $Context.Menu = Get-ToolMenu `
        -Definition $Context.Definition `
        -CurrentGroup $Context.CurrentGroup
    $Context.State = [State]::STATUS
}


function Get-LoaderStatus {
    param([hashtable]$Context)
    $Context.Status = Get-ToolStatus `
        -Definition $Context.Definition `
        -Config $Context.Config
    $Context.State = [State]::MENU_SELECTION
}


function Select-ToolAction {
    param([hashtable]$Context)
    $menu = $Context.Menu
    Show-Menu `
        -Title $menu.Title `
        -Width $Context.Config.MenuWidth `
        -Options $menu.Options `
        -Colors $menu.Colors `
        -Status $Context.Status
    $choice = ([string](Read-Host $SELECTION_PROMPT)).Trim()
    if ($choice -eq $EXIT_OPTION) {
        if ([string]::IsNullOrEmpty($Context.CurrentGroup)) {
            $Context.State = [State]::TOOL_SELECTION
        }
        else {
            $Context.CurrentGroup = $menu.ParentGroup
            $Context.State = [State]::BUILD_ACTIONS
        }
        return
    }
    if ($menu.GroupMap.ContainsKey($choice)) {
        $Context.CurrentGroup = $menu.GroupMap[$choice]
        $Context.State = [State]::BUILD_ACTIONS
        return
    }
    if ($choice -eq 'H' -and [string]::IsNullOrEmpty($Context.CurrentGroup)) {
        $Context.State = [State]::CONFIG_HELP
        return
    }
    if (-not $menu.ActionMap.ContainsKey($choice)) {
        Write-Host 'Invalid selection.' -ForegroundColor Yellow
        Start-Sleep -Seconds $ERROR_DELAY
        return
    }
    $Context.Action = $Context.Definition.ACTIONS[$menu.ActionMap[$choice]]
    $Context.ActionConfig = $Context.Config.Clone()
    if ($Context.Action.ContainsKey('TargetSelection')) {
        $Context.State = [State]::TARGET_DISCOVERY
    }
    else {
        $Context.State = [State]::CONFIRM
    }
}


function Get-LoaderTargets {
    param([hashtable]$Context)
    $selection = $Context.Action.TargetSelection
    if ($selection.ContainsKey('DiscoveryState')) {
        $steps = @(Resolve-PipelineSteps `
            -Definition $Context.Definition `
            -State $selection.DiscoveryState)
        $completed = Invoke-ToolPipeline `
            -Steps $steps `
            -Config $Context.ActionConfig `
            -PassThru
        if (-not $completed) {
            $Context.State = [State]::BUILD_ACTIONS
            return
        }
    }
    $command = $selection.Command
    $arguments = Resolve-ToolArguments `
        -Arguments $selection.Args `
        -Config $Context.ActionConfig
    $Context.Targets = @(& $command @arguments)
    $Context.State = [State]::TARGET_SELECTION
}


function Select-LoaderTargets {
    param([hashtable]$Context)
    $selection = $Context.Action.TargetSelection
    $Context.SelectedTargets = @(Select-ToolTargets `
        -Targets $Context.Targets `
        -Title $selection.Title `
        -Width $Context.Config.MenuWidth `
        -DisplayProperty $selection.DisplayProperty `
        -AllLabel $selection.AllLabel `
        -Prompt $SELECTION_PROMPT)
    if ($Context.SelectedTargets.Count -eq 0) {
        $Context.State = [State]::BUILD_ACTIONS
        return
    }
    $Context.ActionConfig[$selection.ConfigKey] = $Context.SelectedTargets
    $Context.State = [State]::CONFIRM
}


function Show-LoaderConfigHelp {
    param([hashtable]$Context)
    Show-ToolConfigDoc `
        -Root $ROOT `
        -Definition $Context.Definition
    $Context.State = [State]::RETURN_PROMPT
}


function Confirm-ToolAction {
    param([hashtable]$Context)
    if (-not $Context.Action.Confirm) {
        $Context.State = [State]::EXECUTE
        return
    }
    if ($Context.SelectedTargets.Count -gt 0) {
        $selection = $Context.Action.TargetSelection
        Write-Host "`nSelected targets:" -ForegroundColor Cyan
        foreach ($target in $Context.SelectedTargets) {
            $display = $target
            if ($selection.DisplayProperty) {
                $display = $target.($selection.DisplayProperty)
            }
            Write-Host "  $display" -ForegroundColor White
        }
    }
    $confirmed = Confirm-Operation `
        -Message $Context.Action.Confirm `
        -Prompt $Context.Config.ConfirmPrompt `
        -Response $Context.Config.ConfirmResponse
    if (-not $confirmed) {
        $Context.State = [State]::BUILD_ACTIONS
        return
    }
    $Context.State = [State]::EXECUTE
}


function Invoke-LoaderAction {
    param([hashtable]$Context)
    $steps = @(Resolve-PipelineSteps `
        -Definition $Context.Definition `
        -State $Context.Action.ExecuteState)
    Invoke-ToolPipeline `
        -Steps $steps `
        -Config $Context.ActionConfig
    $Context.State = [State]::RETURN_PROMPT
}


function Wait-LoaderReturn {
    param([hashtable]$Context)
    [void](Read-Host $RETURN_PROMPT)
    $Context.State = [State]::BUILD_ACTIONS
}


function Show-LoaderToolError {
    param([hashtable]$Context)
    Write-Host "`nTOOL FAILED: $($Context.ErrorMessage)" -ForegroundColor Red
    [void](Read-Host $RETURN_PROMPT)
    $Context.State = [State]::TOOL_SELECTION
}


# ==================================================
# MAIN
# ==================================================

function Main {
    param(
        [bool]$Validate
    )
    $ErrorActionPreference = 'Stop'
    $context = @{
        State           = [State]::INITIAL
        Validate        = $Validate
        Tools           = @()
        ToolIndex       = 0
        IsAdministrator = $false
        Definition      = $null
        Config          = $null
        CurrentGroup    = $null
        Menu            = $null
        Status          = $null
        Action          = $null
        ActionConfig    = $null
        Targets         = @()
        SelectedTargets = @()
        ErrorMessage    = $null
        ExitCode        = 0
    }
    $handlers = @{
        ([State]::INITIAL)           = 'Initialize-Loader'
        ([State]::DISCOVER_TOOLS)    = 'Find-LoaderTools'
        ([State]::CHECK_PRIVILEGES)  = 'Test-LoaderPrivileges'
        ([State]::ELEVATE)           = 'Restart-LoaderElevated'
        ([State]::TOOL_SELECTION)    = 'Select-LoaderTool'
        ([State]::CONFIG_LOADING)    = 'Import-ToolConfiguration'
        ([State]::CONFIG_VALIDATION) = 'Test-LoaderConfiguration'
        ([State]::BUILD_ACTIONS)     = 'Build-LoaderActions'
        ([State]::STATUS)            = 'Get-LoaderStatus'
        ([State]::MENU_SELECTION)    = 'Select-ToolAction'
        ([State]::TARGET_DISCOVERY)  = 'Get-LoaderTargets'
        ([State]::TARGET_SELECTION)  = 'Select-LoaderTargets'
        ([State]::CONFIG_HELP)       = 'Show-LoaderConfigHelp'
        ([State]::CONFIRM)           = 'Confirm-ToolAction'
        ([State]::EXECUTE)           = 'Invoke-LoaderAction'
        ([State]::RETURN_PROMPT)     = 'Wait-LoaderReturn'
        ([State]::TOOL_ERROR)        = 'Show-LoaderToolError'
    }
    while ($context.State -ne [State]::FINALIZE) {
        try {
            $handler = $handlers[$context.State]
            if (-not $handler) {
                throw "Unknown state: $($context.State)"
            }
            & $handler -Context $context
        }
        catch {
            $context.ErrorMessage = $_.Exception.Message
            if (-not $Validate -and $context.State -in @(
                [State]::TARGET_DISCOVERY
                [State]::TARGET_SELECTION
                [State]::CONFIG_HELP
                [State]::CONFIRM
                [State]::EXECUTE
            )) {
                Write-Host "`nOPERATION FAILED" -ForegroundColor Red
                Write-Host $context.ErrorMessage -ForegroundColor Red
                $context.State = [State]::RETURN_PROMPT
            }
            elseif (-not $Validate -and $context.State -in @(
                [State]::CONFIG_LOADING
                [State]::CONFIG_VALIDATION
                [State]::BUILD_ACTIONS
                [State]::STATUS
                [State]::MENU_SELECTION
                [State]::RETURN_PROMPT
            )) {
                $context.State = [State]::TOOL_ERROR
            }
            else {
                Write-Host "`nINITIALIZATION FAILED: $($context.ErrorMessage)" -ForegroundColor Red
                $context.ExitCode = 1
                $context.State = [State]::FINALIZE
            }
        }
    }
    if ($context.ExitCode -ne 0) {
        if (-not $Validate) {
            [void](Read-Host $EXIT_PROMPT)
        }
        exit $context.ExitCode
    }
}


# ==================================================
# EXECUTION
# ==================================================

Main -Validate $ValidateOnly.IsPresent
