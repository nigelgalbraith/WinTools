#requires -Version 5.1

# ==================================================
# PATH RESOLUTION AND SAFETY
# ==================================================

function Resolve-DirectoryPath {
    param([Parameter(Mandatory)][string]$Path)
    $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim())
    if ($expanded -notmatch '^(?:[a-zA-Z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
        throw 'Select an absolute directory path.'
    }
    $full = [IO.Path]::GetFullPath($expanded)
    if (-not [IO.Directory]::Exists($full)) {
        throw "Directory does not exist: $full"
    }
    $root = [IO.Path]::GetPathRoot($full)
    if ($full.Length -gt $root.Length) { $full = $full.TrimEnd('\') }
    return $full
}


function Assert-SafePath {
    param([Parameter(Mandatory)][string]$Path)
    $current = $Path
    while ($current) {
        try {
            $attributes = [IO.File]::GetAttributes($current)
            if ($attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) {
                throw "Linked or offline path not allowed: $current"
            }
        }
        catch [IO.FileNotFoundException] {
        }
        catch [IO.DirectoryNotFoundException] {
        }
        $current = [IO.Path]::GetDirectoryName($current)
    }
}


function Test-DirectoryPaths {
    param([string]$Destination, $Plan)
    $destinationPrefix = $Destination.TrimEnd('\') + '\'
    $sourceFiles = @{}
    foreach ($entry in $Plan.Files) {
        $sourceFiles[$entry.Source] = $true
    }
    foreach ($directory in $Plan.SourceDirectories) {
        $sourcePrefix = $directory.TrimEnd('\') + '\'
        if ($destinationPrefix.StartsWith($sourcePrefix, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Destination is inside a selected source directory: $directory"
        }
    }
    foreach ($entry in $Plan.Files) {
        if ($sourceFiles.ContainsKey($entry.Destination)) {
            throw "Destination overlaps a selected source file: $($entry.Destination)"
        }
        foreach ($directory in $Plan.SourceDirectories) {
            $sourcePrefix = $directory.TrimEnd('\') + '\'
            if ($entry.Destination.StartsWith($sourcePrefix, [StringComparison]::OrdinalIgnoreCase) -or
                $entry.Destination -eq $directory) {
                throw "Destination overlaps a selected source directory: $($entry.Destination)"
            }
        }
    }
    foreach ($directory in $Plan.Directories) {
        if ($sourceFiles.ContainsKey($directory)) {
            throw "Destination directory overlaps a selected source file: $directory"
        }
        foreach ($sourceDirectory in $Plan.SourceDirectories) {
            $sourcePrefix = $sourceDirectory.TrimEnd('\') + '\'
            $targetPrefix = $directory.TrimEnd('\') + '\'
            if ($targetPrefix.StartsWith($sourcePrefix, [StringComparison]::OrdinalIgnoreCase)) {
                throw "Destination overlaps a selected source directory: $directory"
            }
        }
    }
}


# ==================================================
# COPY LIST CONSTRUCTION
# ==================================================

function Get-CopyPlan {
    param([string]$Source, [string]$Destination, [hashtable]$Selection)
    $pending = New-Object 'System.Collections.Generic.Stack[object]'
    $files = New-Object 'System.Collections.Generic.List[object]'
    $directories = New-Object 'System.Collections.Generic.List[string]'
    $sourceDirectories = New-Object 'System.Collections.Generic.List[string]'
    $issues = New-Object 'System.Collections.Generic.List[string]'
    $ancestors = @{}
    [long]$bytes = 0
    $prefix = $Source.TrimEnd('\') + '\'
    foreach ($selectedPath in $Selection.Keys) {
        if (-not $Selection[$selectedPath]) {
            continue
        }
        $current = $selectedPath
        while ($current) {
            $ancestors[$current] = $true
            if ($current -eq $Source) {
                break
            }
            $current = [IO.Path]::GetDirectoryName($current)
        }
    }
    $pending.Push(@{ Path = $Source; Selected = $false })
    while ($pending.Count -gt 0) {
        $entry = $pending.Pop()
        $path = $entry.Path
        $selected = $entry.Selected
        if ($Selection.ContainsKey($path)) {
            $selected = $Selection[$path]
        }
        if (-not $selected -and -not $ancestors.ContainsKey($path)) {
            continue
        }
        try {
            $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if ($item.Attributes -band ([IO.FileAttributes]::ReparsePoint -bor [IO.FileAttributes]::Offline)) {
                $issues.Add("Skipped linked or offline item: $path")
                continue
            }
            $target = $Destination
            if ($path -ne $Source) {
                $relative = $path.Substring($prefix.Length)
                $target = Join-Path $Destination $relative
            }
            if ($item.PSIsContainer) {
                if ($selected) {
                    $directories.Add($target)
                    $sourceDirectories.Add($path)
                }
                $children = Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop
                foreach ($child in $children) {
                    $pending.Push(@{ Path = $child.FullName; Selected = $selected })
                }
            }
            elseif ($selected) {
                $files.Add([PSCustomObject]@{ Source = $path; Destination = $target; Length = $item.Length; LastWriteTimeUtc = $item.LastWriteTimeUtc })
                $bytes += $item.Length
            }
        }
        catch {
            $issues.Add("${path}: $($_.Exception.Message)")
        }
    }
    return [PSCustomObject]@{ Files = $files; Directories = $directories; SourceDirectories = $sourceDirectories; Issues = $issues; Bytes = $bytes }
}


Export-ModuleMember -Function @('Resolve-DirectoryPath', 'Assert-SafePath', 'Test-DirectoryPaths', 'Get-CopyPlan')