
#requires -Version 5.1

# ==================================================
# TEST TARGETS
# ==================================================

function Get-TestTargets {
    param(
        [string[]]$ConstantsModules
    )
    foreach ($module in $ConstantsModules) {
        [PSCustomObject]@{
            Name = $module
        }
    }
}


# ==================================================
# PIPELINE VALIDATION
# ==================================================

function Test-PipelineStructures {
    param(
        [object[]]$Tools,
        [string]$Root,
        [string[]]$RequiredConstants,
        [string]$ComputerName
    )
    $ErrorActionPreference = 'Stop'
    foreach ($tool in $Tools) {
        try {
            Assert-SafeFileName -Name $tool.Name
            $path = Join-Path (Join-Path $Root 'constants') $tool.Name
            $definition = Import-ToolDefinition `
                -Path $path `
                -RequiredConstants $RequiredConstants
            $config = Read-ToolConfig `
                -Root $Root `
                -Definition $definition `
                -ComputerName $ComputerName
            $config.Root = $Root
            $config.RequiredConstants = @($RequiredConstants)
            Import-ToolModules `
                -Root $Root `
                -Modules $definition.MODULE
            Test-ToolDefinition `
                -Definition $definition `
                -Config $config
            $null = Read-JsonFile `
                -Path (Join-Path $Root $definition.CONFIG_DOC)
            [PSCustomObject]@{
                Tool   = $tool.Name
                Status = 'PASS'
                Detail = 'Definition and configuration validated.'
            }
        }
        catch {
            [PSCustomObject]@{
                Tool   = $tool.Name
                Status = 'FAIL'
                Detail = $_.Exception.Message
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
    $passed = @($Results | Where-Object { $_.Status -eq 'PASS' }).Count
    $failed = @($Results | Where-Object { $_.Status -eq 'FAIL' }).Count
    Write-Host "`nPIPELINE VALIDATION SUMMARY" -ForegroundColor Cyan
    $Results | Format-Table -AutoSize -Wrap | Out-Host
    Write-Host "Passed: $passed" -ForegroundColor Green
    Write-Host "Failed: $failed" -ForegroundColor Red
}


# ==================================================
# TEST RESULTS VALIDATION
# ==================================================

function Assert-TestResults {
    param(
        [object[]]$Results
    )
    if (@($Results | Where-Object { $_.Status -eq 'FAIL' }).Count -gt 0) {
        throw 'Pipeline structural validation failed.'
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-TestTargets'
    'Test-PipelineStructures'
    'Show-TestResults'
    'Assert-TestResults'
)
