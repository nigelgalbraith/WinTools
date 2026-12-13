
#requires -Version 5.1

# ==================================================
# PIPELINE DISCOVERY
# ==================================================

function Get-TestPipelineNames {
    param(
        [string[]]$Tools,
        [string]$Root,
        [string[]]$RequiredConstants
    )
    $ErrorActionPreference = 'Stop'
    if ($Tools.Count -ne 1) {
        throw 'Select exactly one tool for individual pipeline validation.'
    }
    $tool = $Tools[0]
    Assert-SafeFileName -Name $tool
    $path = Join-Path (Join-Path $Root 'constants') $tool
    $definition = Import-ToolDefinition `
        -Path $path `
        -RequiredConstants $RequiredConstants
    if ($definition.PIPELINE_STATES -isnot [hashtable]) {
        throw 'PIPELINE_STATES must be a hashtable.'
    }
    $states = @($definition.PIPELINE_STATES.Keys | Sort-Object)
    if ($states.Count -eq 0) {
        throw 'No pipeline states defined.'
    }
    return $states
}


# ==================================================
# PIPELINE VALIDATION
# ==================================================

function Test-PipelineStructures {
    param(
        [string[]]$Tools,
        [string]$Root,
        [string[]]$RequiredConstants,
        [string]$ComputerName,
        [string[]]$Pipelines
    )
    $ErrorActionPreference = 'Stop'
    if ($Tools.Count -eq 0) {
        throw 'No tool definitions selected.'
    }
    $selectedOnly = $PSBoundParameters.ContainsKey('Pipelines')
    if ($selectedOnly) {
        if ($Tools.Count -ne 1) {
            throw 'Individual pipeline validation requires exactly one tool.'
        }
        if ($Pipelines.Count -eq 0) {
            throw 'No pipelines selected.'
        }
    }
    foreach ($tool in $Tools) {
        $definition = $null
        $config = $null
        $states = @()
        $ready = $false
        $detail = ''
        if ($selectedOnly) {
            $states = @($Pipelines | Sort-Object -Unique)
        }
        try {
            Assert-SafeFileName -Name $tool
            $path = Join-Path (Join-Path $Root 'constants') $tool
            $definition = Import-ToolDefinition `
                -Path $path `
                -RequiredConstants $RequiredConstants
            if ($definition.PIPELINE_STATES -isnot [hashtable]) {
                throw 'PIPELINE_STATES must be a hashtable.'
            }
            $available = @($definition.PIPELINE_STATES.Keys | Sort-Object)
            if ($available.Count -eq 0) {
                throw 'No pipeline states defined.'
            }
            if ($selectedOnly) {
                foreach ($state in $states) {
                    if (-not $definition.PIPELINE_STATES.ContainsKey($state)) {
                        throw "Unknown pipeline state: $state"
                    }
                }
            }
            else {
                $states = $available
            }
            $config = Read-ToolConfig `
                -Root $Root `
                -Definition $definition `
                -ComputerName $ComputerName `
                -RequiredConstants $RequiredConstants
            Import-ToolModules `
                -Root $Root `
                -Modules $definition.MODULE
            $ready = $true
        }
        catch {
            $detail = $_.Exception.Message
        }
        if (-not $ready) {
            [PSCustomObject]@{
                Tool     = $tool
                Pipeline = 'DEFINITION'
                Status   = 'FAIL'
                Detail   = $detail
            }
            foreach ($state in $states) {
                [PSCustomObject]@{
                    Tool     = $tool
                    Pipeline = $state
                    Status   = 'SKIPPED'
                    Detail   = 'Tool preparation failed.'
                }
            }
            continue
        }
        try {
            Test-ToolDefinition `
                -Definition $definition `
                -Config $config `
                -SkipPipelines
            [PSCustomObject]@{
                Tool     = $tool
                Pipeline = 'DEFINITION'
                Status   = 'PASS'
                Detail   = 'Definition and configuration validated.'
            }
        }
        catch {
            [PSCustomObject]@{
                Tool     = $tool
                Pipeline = 'DEFINITION'
                Status   = 'FAIL'
                Detail   = $_.Exception.Message
            }
        }
        if (-not $selectedOnly -and $definition.PIPELINE_STEPS -is [hashtable]) {
            foreach ($key in ($definition.PIPELINE_STEPS.Keys | Sort-Object)) {
                try {
                    Test-PipelineStep `
                        -Step $definition.PIPELINE_STEPS[$key] `
                        -Config $config
                }
                catch {
                    [PSCustomObject]@{
                        Tool     = $tool
                        Pipeline = "STEP: $key"
                        Status   = 'FAIL'
                        Detail   = $_.Exception.Message
                    }
                }
            }
        }
        foreach ($state in $states) {
            try {
                Test-PipelineState `
                    -Definition $definition `
                    -Config $config `
                    -State $state
                [PSCustomObject]@{
                    Tool     = $tool
                    Pipeline = $state
                    Status   = 'PASS'
                    Detail   = 'Pipeline structure validated.'
                }
            }
            catch {
                [PSCustomObject]@{
                    Tool     = $tool
                    Pipeline = $state
                    Status   = 'FAIL'
                    Detail   = $_.Exception.Message
                }
            }
        }
    }
}


# ==================================================
# TEST RESULTS DISPLAY
# ==================================================

function Show-TestResults {
    param(
        [object[]]$Results
    )
    $definitions = @(
        $Results | Where-Object {
            $_.Pipeline -eq 'DEFINITION'
        }
    )
    $stepFailures = @(
        $Results | Where-Object {
            $_.Pipeline -like 'STEP: *' -and $_.Status -eq 'FAIL'
        }
    )
    $pipelines = @(
        $Results | Where-Object {
            $_.Pipeline -ne 'DEFINITION' -and $_.Pipeline -notlike 'STEP: *'
        }
    )
    $passed = @(
        $pipelines | Where-Object { $_.Status -eq 'PASS' }
    ).Count
    $failed = @(
        $pipelines | Where-Object { $_.Status -eq 'FAIL' }
    ).Count
    $skipped = @(
        $pipelines | Where-Object { $_.Status -eq 'SKIPPED' }
    ).Count
    $definitionsPassed = @(
        $definitions | Where-Object { $_.Status -eq 'PASS' }
    ).Count
    $definitionsFailed = @(
        $definitions | Where-Object { $_.Status -eq 'FAIL' }
    ).Count
    foreach ($group in ($Results | Group-Object -Property Tool)) {
        Write-Host ''
        Write-Host $group.Name -ForegroundColor Cyan
        Write-Host ('-' * 60) -ForegroundColor Cyan
        foreach ($result in $group.Group) {
            $color = switch ($result.Status) {
                'PASS'    { 'Green' }
                'FAIL'    { 'Red' }
                'SKIPPED' { 'Yellow' }
                default   { 'White' }
            }
            Write-Host (
                '{0,-8} {1}' -f $result.Status, $result.Pipeline
            ) -ForegroundColor $color
            if ($result.Status -ne 'PASS') {
                Write-Host "         $($result.Detail)" -ForegroundColor $color
            }
        }
    }
    Write-Host ''
    Write-Host 'PIPELINE VALIDATION SUMMARY' -ForegroundColor Cyan
    Write-Host ('=' * 60) -ForegroundColor Cyan
    Write-Host "Tools selected         : $($definitions.Count)"
    Write-Host "Tool definitions passed: $definitionsPassed" -ForegroundColor Green
    Write-Host "Tool definitions failed: $definitionsFailed" -ForegroundColor Red
    Write-Host "Reusable step failures : $($stepFailures.Count)" -ForegroundColor Red
    Write-Host "Pipelines selected     : $($pipelines.Count)"
    Write-Host "Pipelines checked      : $($passed + $failed)"
    Write-Host "Pipelines passed       : $passed" -ForegroundColor Green
    Write-Host "Pipelines failed       : $failed" -ForegroundColor Red
    Write-Host "Pipelines skipped      : $skipped" -ForegroundColor Yellow
    Write-Host ('=' * 60) -ForegroundColor Cyan
    Write-Host 'Structural validation only. No application pipelines executed.'
    if ($definitionsFailed -gt 0) {
        Write-Host 'Failed tool definitions may limit pipeline discovery.' -ForegroundColor Yellow
    }
}


# ==================================================
# TEST RESULTS VALIDATION
# ==================================================

function Assert-TestResults {
    param(
        [object[]]$Results
    )
    if ($Results.Count -eq 0) {
        throw 'No pipeline validation results were returned.'
    }
    if (@($Results | Where-Object { $_.Status -eq 'FAIL' }).Count -gt 0) {
        throw 'Pipeline structural validation failed.'
    }
    if (@($Results | Where-Object { $_.Status -eq 'SKIPPED' }).Count -gt 0) {
        throw 'Pipeline structural validation incomplete.'
    }
    if (@($Results | Where-Object { $_.Status -ne 'PASS' }).Count -gt 0) {
        throw 'Unexpected pipeline validation status.'
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-TestPipelineNames'
    'Test-PipelineStructures'
    'Show-TestResults'
    'Assert-TestResults'
)
