
#requires -Version 5.1

# ==================================================
# SOURCE PARSING
# ==================================================

function Get-PowerShellAst {
    param(
        [string]$Path
    )
    Assert-RegularFile -Path $Path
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
        [string[]]$Modules
    )
    $folder = Join-Path $Root $ModuleFolder
    foreach ($module in $Modules) {
        Assert-SafeFileName -Name $module
        $path = Get-FullFileSystemPath `
            -Path (Join-Path $folder $module)
        $ast = Get-PowerShellAst -Path $path
        $functions = $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
        }, $false)
        foreach ($function in $functions) {
            [PSCustomObject]@{
                Name = $function.Name
                Module = $module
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
            $path = Get-FullFileSystemPath `
                -Path (Join-Path $Root $file)
            Assert-RegularFile -Path $path
            $path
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
                if ([string]::IsNullOrWhiteSpace($name)) {
                    continue
                }
                if ($name -match '\\') {
                    $name = ($name -split '\\')[-1]
                }
                if ($name -notin $Functions.Name) {
                    continue
                }
                [PSCustomObject]@{
                    Name = $name
                    Path = $path
                    Line = $command.Extent.StartLineNumber
                    Type = 'Command'
                }
            }
            $tables = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.HashtableAst]
            }, $true)
            foreach ($table in $tables) {
                foreach ($entry in $table.KeyValuePairs) {
                    $key = $entry.Item1
                    if ($key -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        continue
                    }
                    if ($key.Value -ne 'Command') {
                        continue
                    }
                    $value = $entry.Item2
                    if ($value -isnot [System.Management.Automation.Language.PipelineAst]) {
                        continue
                    }
                    if ($value.PipelineElements.Count -ne 1) {
                        continue
                    }
                    $element = $value.PipelineElements[0]
                    if ($element -isnot [System.Management.Automation.Language.CommandExpressionAst]) {
                        continue
                    }
                    $expression = $element.Expression
                    if ($expression -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        continue
                    }
                    $name = $expression.Value
                    if ($name -match '\\') {
                        $name = ($name -split '\\')[-1]
                    }
                    if ($name -notin $Functions.Name) {
                        continue
                    }
                    [PSCustomObject]@{
                        Name = $name
                        Path = $path
                        Line = $expression.Extent.StartLineNumber
                        Type = 'Pipeline'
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
                $parent = $string.Parent
                $excluded = $false
                while ($null -ne $parent) {
                    if ($parent -is [System.Management.Automation.Language.CommandAst]) {
                        $commandName = $parent.GetCommandName()
                        if ($commandName -match '\\') {
                            $commandName = ($commandName -split '\\')[-1]
                        }
                        if ($commandName -eq 'Export-ModuleMember') {
                            $excluded = $true
                            break
                        }
                        if ($parent.CommandElements[0] -eq $string) {
                            $excluded = $true
                            break
                        }
                    }
                    if ($parent -is [System.Management.Automation.Language.HashtableAst]) {
                        foreach ($entry in $parent.KeyValuePairs) {
                            if ($entry.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                                $entry.Item1.Value -eq 'Command' -and
                                $string.Extent.StartOffset -ge $entry.Item2.Extent.StartOffset -and
                                $string.Extent.EndOffset -le $entry.Item2.Extent.EndOffset) {
                                $excluded = $true
                                break
                            }
                        }
                        if ($excluded) {
                            break
                        }
                    }
                    $parent = $parent.Parent
                }
                if ($excluded) {
                    continue
                }
                [PSCustomObject]@{
                    Name = $string.Value
                    Path = $path
                    Line = $string.Extent.StartLineNumber
                    Type = 'Possible reference'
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
                $_.Type -ne 'Possible reference'
            }
        )
        $external = @(
            $matches | Where-Object {
                $_.Path -ne $function.Path -and
                $_.Type -ne 'Possible reference'
            }
        )
        $possible = @(
            $matches | Where-Object {
                $_.Type -eq 'Possible reference'
            }
        )
        $status = if ($external.Count -gt 0) {
            'EXTERNAL'
        }
        elseif ($internal.Count -gt 0) {
            'INTERNAL'
        }
        elseif ($possible.Count -gt 0) {
            'POSSIBLE'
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
            Possible = $possible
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
                'POSSIBLE' { 'Magenta' }
                'UNUSED' { 'Yellow' }
                default { 'White' }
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
            foreach ($reference in $result.Possible) {
                Write-Host (
                    '    Possible reference: {0}:{1}' -f
                    $reference.Path,
                    $reference.Line
                ) -ForegroundColor Magenta
            }
        }
    }
    $external = @($Results | Where-Object { $_.Status -eq 'EXTERNAL' }).Count
    $internal = @($Results | Where-Object { $_.Status -eq 'INTERNAL' }).Count
    $possible = @($Results | Where-Object { $_.Status -eq 'POSSIBLE' }).Count
    $unused = @($Results | Where-Object { $_.Status -eq 'UNUSED' }).Count
    Write-Host "`nFUNCTION USAGE SUMMARY" -ForegroundColor Cyan
    Write-Host "Total functions: $($Results.Count)" -ForegroundColor White
    Write-Host "External: $external" -ForegroundColor Green
    Write-Host "Internal: $internal" -ForegroundColor Cyan
    Write-Host "Possible: $possible" -ForegroundColor Magenta
    Write-Host "Unused: $unused" -ForegroundColor Yellow
    Write-Host 'Possible means an unconfirmed quoted reference was detected.' -ForegroundColor Magenta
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
    'Get-PowerShellAst'
    'Get-ModuleFunctions'
    'Get-FunctionUsage'
    'Show-FunctionUsage'
    'Get-FunctionDocumentation'
    'Show-FunctionDocumentation'
)
