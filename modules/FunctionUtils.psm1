
#requires -Version 5.1

# ==================================================
# FUNCTION TARGETS
# ==================================================

function Get-FunctionTargets {
    param(
        [string[]]$Modules
    )
    foreach ($module in $Modules) {
        [PSCustomObject]@{
            Name = $module
        }
    }
}


# ==================================================
# SOURCE PARSING
# ==================================================

function Get-PowerShellAst {
    param(
        [string]$Path
    )
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile(
        $Path,
        [ref]$tokens,
        [ref]$errors
    )
    if ($errors.Count -gt 0) {
        throw "Unable to parse $Path`: $($errors[0].Message)"
    }
    return $ast
}


# ==================================================
# FUNCTION DISCOVERY
# ==================================================

function Get-ModuleFunctions {
    param(
        [string]$Root,
        [string]$ModuleFolder,
        [object[]]$Modules
    )
    $folder = Join-Path $Root $ModuleFolder
    foreach ($module in $Modules) {
        Assert-SafeFileName -Name $module.Name
        $path = Get-FullFileSystemPath `
            -Path (Join-Path $folder $module.Name)
        $ast = Get-PowerShellAst -Path $path
        $functions = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
        }, $false)
        foreach ($function in $functions) {
            [PSCustomObject]@{
                Name = $function.Name
                Module = $module.Name
                Path = $path
                Line = $function.Extent.StartLineNumber
                Ast = $function
            }
        }
    }
}


# ==================================================
# FUNCTION USAGE ANALYSIS
# ==================================================

function Get-FunctionUsage {
    param(
        [string]$Root,
        [string]$ModuleFolder,
        [object[]]$Functions,
        [string[]]$CheckFolders,
        [string[]]$CheckFiles,
        [string[]]$SourceExtensions
    )
    $paths = @(
        foreach ($folder in (@($ModuleFolder) + $CheckFolders)) {
            $path = Join-Path $Root $folder
            Get-ChildItem `
                -LiteralPath $path `
                -File `
                -Recurse `
                -ErrorAction Stop |
                Where-Object {
                    $_.Extension -in $SourceExtensions
                } |
                Select-Object -ExpandProperty FullName
        }
        foreach ($file in $CheckFiles) {
            $path = Join-Path $Root $file
            (Get-Item -LiteralPath $path -ErrorAction Stop).FullName
        }
    )
    $references = @(
        foreach ($path in ($paths | Sort-Object -Unique)) {
            $ast = Get-PowerShellAst -Path $path
            $commands = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst]
            }, $true)
            foreach ($command in $commands) {
                $name = $command.GetCommandName()
                if (-not [string]::IsNullOrWhiteSpace($name)) {
                    [PSCustomObject]@{
                        Name = $name
                        Path = $path
                        Line = $command.Extent.StartLineNumber
                        Type = 'Command'
                    }
                }
            }
            $strings = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                $node.StringConstantType -ne [System.Management.Automation.Language.StringConstantType]::BareWord
            }, $true)
            foreach ($string in $strings) {
                if ($string.Value -notin $Functions.Name) {
                    continue
                }
                if ($string.Parent -is [System.Management.Automation.Language.CommandAst]) {
                    $commandName = $string.Parent.GetCommandName()
                    if ($commandName -eq 'Export-ModuleMember') {
                        continue
                    }
                    if ($commandName -eq $string.Value) {
                        continue
                    }
                }
                [PSCustomObject]@{
                    Name = $string.Value
                    Path = $path
                    Line = $string.Extent.StartLineNumber
                    Type = 'Reference'
                }
            }
        }
    )
    foreach ($function in $Functions) {
        $matches = @(
            $references | Where-Object {
                $_.Name -eq $function.Name
            }
        )
        $internal = @(
            $matches | Where-Object {
                $_.Path -eq $function.Path -and
                $_.Type -eq 'Command'
            }
        )
        $external = @(
            $matches | Where-Object {
                $_.Path -ne $function.Path
            }
        )
        $status = if ($external.Count -gt 0) {
            'EXTERNAL'
        }
        elseif ($internal.Count -gt 0) {
            'INTERNAL'
        }
        else {
            'UNUSED'
        }
        [PSCustomObject]@{
            Module = $function.Module
            Function = $function.Name
            Line = $function.Line
            Status = $status
            Internal = $internal
            External = $external
        }
    }
}


# ==================================================
# FUNCTION USAGE DISPLAY
# ==================================================

function Show-FunctionUsage {
    param(
        [object[]]$Results
    )
    foreach ($group in ($Results | Group-Object -Property Module)) {
        Write-Host ''
        Write-Host $group.Name -ForegroundColor Cyan
        Write-Host ''
        foreach ($result in ($group.Group | Sort-Object Function)) {
            $color = switch ($result.Status) {
                'EXTERNAL' { 'Green' }
                'INTERNAL' { 'Cyan' }
                'UNUSED' { 'Yellow' }
            }
            Write-Host (
                '{0} [line {1}] - {2}' -f
                $result.Function,
                $result.Line,
                $result.Status
            ) -ForegroundColor $color
            foreach ($reference in $result.External) {
                Write-Host (
                    '    External ({0}): {1}:{2}' -f
                    $reference.Type,
                    $reference.Path,
                    $reference.Line
                ) -ForegroundColor White
            }
            foreach ($reference in $result.Internal) {
                Write-Host (
                    '    Internal ({0}): {1}:{2}' -f
                    $reference.Type,
                    $reference.Path,
                    $reference.Line
                ) -ForegroundColor White
            }
        }
    }
    $external = @($Results | Where-Object { $_.Status -eq 'EXTERNAL' }).Count
    $internal = @($Results | Where-Object { $_.Status -eq 'INTERNAL' }).Count
    $unused = @($Results | Where-Object { $_.Status -eq 'UNUSED' }).Count
    Write-Host "`nFUNCTION USAGE SUMMARY" -ForegroundColor Cyan
    Write-Host "Total functions: $($Results.Count)" -ForegroundColor White
    Write-Host "External: $external" -ForegroundColor Green
    Write-Host "Internal: $internal" -ForegroundColor Cyan
    Write-Host "Unused: $unused" -ForegroundColor Yellow
    Write-Host 'Unused means no matching usage was detected.' -ForegroundColor Yellow
    Write-Host 'Static references do not establish runtime usage.' -ForegroundColor Yellow
}


# ==================================================
# FUNCTION DOCUMENTATION
# ==================================================

function Get-FunctionDocumentation {
    param(
        [object[]]$Functions
    )
    foreach ($function in $Functions) {
        $ast = $function.Ast
        $parameters = @(
            if ($null -ne $ast.Body.ParamBlock) {
                foreach ($parameter in $ast.Body.ParamBlock.Parameters) {
                    $parameter.Extent.Text
                }
            }
            elseif ($null -ne $ast.Parameters) {
                foreach ($parameter in $ast.Parameters) {
                    $parameter.Extent.Text
                }
            }
        )
        $help = $ast.GetHelpContent()
        $synopsis = $null
        $description = $null
        $examples = @()
        if ($null -ne $help) {
            $synopsis = $help.Synopsis
            $description = $help.Description
            $examples = @($help.Examples)
        }
        [PSCustomObject]@{
            Module = $function.Module
            Function = $function.Name
            Line = $function.Line
            Parameters = $parameters
            Synopsis = $synopsis
            Description = $description
            Examples = $examples
        }
    }
}


# ==================================================
# FUNCTION DOCUMENTATION DISPLAY
# ==================================================

function Show-FunctionDocumentation {
    param(
        [object[]]$Results
    )
    foreach ($group in ($Results | Group-Object -Property Module)) {
        Write-Host ''
        Write-Host $group.Name -ForegroundColor Cyan
        foreach ($result in ($group.Group | Sort-Object Function)) {
            Write-Host ''
            Write-Host (
                '{0} [line {1}]' -f
                $result.Function,
                $result.Line
            ) -ForegroundColor Green
            if ($result.Synopsis) {
                Write-Host '    Synopsis:' -ForegroundColor Yellow
                Write-Host "        $($result.Synopsis)"
            }
            if ($result.Description) {
                Write-Host '    Description:' -ForegroundColor Yellow
                Write-Host "        $($result.Description)"
            }
            if ($result.Parameters.Count -gt 0) {
                Write-Host '    Parameters:' -ForegroundColor Yellow
                foreach ($parameter in $result.Parameters) {
                    Write-Host "        $parameter"
                }
            }
            else {
                Write-Host '    Parameters: None' -ForegroundColor White
            }
            if ($result.Examples.Count -gt 0) {
                Write-Host '    Examples:' -ForegroundColor Yellow
                foreach ($example in $result.Examples) {
                    Write-Host "        $example"
                }
            }
            if (-not $result.Synopsis -and -not $result.Description) {
                Write-Host '    No comment-based documentation.' -ForegroundColor Yellow
            }
        }
    }
    Write-Host ''
    Write-Host "Total functions: $($Results.Count)" -ForegroundColor Cyan
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-FunctionTargets'
    'Get-PowerShellAst'
    'Get-ModuleFunctions'
    'Get-FunctionUsage'
    'Show-FunctionUsage'
    'Get-FunctionDocumentation'
    'Show-FunctionDocumentation'
)
