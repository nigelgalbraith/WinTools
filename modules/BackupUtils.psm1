#requires -Version 5.1

# ==================================================
# CONFIGURATION AND STATUS
# ==================================================

function Get-BackupPath {
    param([object]$Value)
    if ($Value -isnot [string] -or [string]::IsNullOrWhiteSpace($Value)) {
        throw 'A non-empty backup path is required.'
    }
    $path = [Environment]::ExpandEnvironmentVariables($Value)
    if ($path -match '%[^%]+%|[\x00-\x1f"*?<>|]' -or $path -match '[. ]([\\/]|$)') {
        throw "Invalid or unresolved backup path: $Value"
    }
    if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        $path = $path.Replace('/', '\')
        if ($path -notmatch '^(?:[A-Za-z]:\\|\\\\[^\\]+\\[^\\]+)' -or $path.Substring(2).Contains(':')) {
            throw "Expected an absolute drive or UNC path: $Value"
        }
    }
    elseif (-not [IO.Path]::IsPathRooted($path)) {
        throw "Expected an absolute path: $Value"
    }
    $full = [IO.Path]::GetFullPath($path)
    if ($full.Length -gt [IO.Path]::GetPathRoot($full).Length) {
        $full = $full.TrimEnd([IO.Path]::DirectorySeparatorChar)
    }
    return $full
}


function Get-BackupJobs {
    param([object]$Jobs)
    if ($Jobs -isnot [System.Management.Automation.PSCustomObject] -or @($Jobs.PSObject.Properties).Count -eq 0) {
        throw 'Configure at least one named backup job.'
    }
    foreach ($property in $Jobs.PSObject.Properties) {
        $name = $property.Name
        $job = $property.Value
        if ([string]::IsNullOrWhiteSpace($name) -or $job -isnot [System.Management.Automation.PSCustomObject]) {
            throw "Invalid backup job: $name"
        }
        foreach ($field in 'CopyFolders','CopyFoldersExclude','CopyFiles','ZipArchives') {
            if ($job.$field -isnot [array]) { throw "$name.$field must be an array." }
        }
        [PSCustomObject]@{
            Name = $name
            CheckPath = Get-BackupPath -Value $job.CheckPath
            CopyFolders = $job.CopyFolders
            CopyFoldersExclude = $job.CopyFoldersExclude
            CopyFiles = $job.CopyFiles
            ZipArchives = $job.ZipArchives
        }
    }
}


function Get-BackupStatus {
    param([object]$Jobs)
    $status = [ordered]@{}
    foreach ($job in (Get-BackupJobs -Jobs $Jobs)) {
        $status[$job.Name] = if ([IO.Directory]::Exists($job.CheckPath)) { 'TARGET INITIALISED' } else { 'TARGET MISSING' }
    }
    return $status
}


# ==================================================
# BACKUP ITEM RETRIEVAL
# ==================================================

function New-BackupItem {
    param($Job, $Entry, [string]$Kind, [string]$Timestamp)
    if ($Entry -isnot [System.Management.Automation.PSCustomObject]) { throw "Invalid $Kind entry in $($Job.Name)." }
    $name = $Entry.copyName
    $target = $Entry.dest
    if ($Kind -eq 'Archive') {
        $name = $Entry.zipName
        if ($Entry.output -isnot [string]) { throw "Missing archive output in $($Job.Name)." }
        $target = $Entry.output.Replace('{timestamp}', $Timestamp)
    }
    if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)) { throw "Missing $Kind name in $($Job.Name)." }
    $destination = Get-BackupPath -Value $target
    $directory = $destination
    if ($Kind -ne 'Folder') { $directory = [IO.Path]::GetDirectoryName($destination) }
    [PSCustomObject]@{
        Job = $Job.Name
        Kind = $Kind
        Name = $name
        Source = Get-BackupPath -Value $Entry.src
        Destination = $destination
        Directory = $directory
        Exclusions = $Job.CopyFoldersExclude
    }
}


function Get-BackupFolders {
    param([object[]]$Jobs)
    foreach ($job in $Jobs) {
        foreach ($entry in $job.CopyFolders) {
            New-BackupItem -Job $job -Entry $entry -Kind 'Folder'
        }
    }
}


function Get-BackupFiles {
    param([object[]]$Jobs)
    foreach ($job in $Jobs) {
        foreach ($entry in $job.CopyFiles) {
            New-BackupItem -Job $job -Entry $entry -Kind 'File'
        }
    }
}


function Get-BackupArchives {
    param([object[]]$Jobs)
    $timestamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    foreach ($job in $Jobs) {
        foreach ($entry in $job.ZipArchives) {
            New-BackupItem -Job $job -Entry $entry -Kind 'Archive' -Timestamp $timestamp
        }
    }
}


# ==================================================
# VALIDATION
# ==================================================

function Test-BackupChildPath {
    param([string]$Parent, [string]$Path)
    $separator = [IO.Path]::DirectorySeparatorChar
    return ($Path.TrimEnd($separator) + $separator).StartsWith(($Parent.TrimEnd($separator) + $separator), [StringComparison]::OrdinalIgnoreCase)
}


function Assert-BackupMappings {
    param([object[]]$Items)
    $targets = @{}
    foreach ($item in $Items) {
        $src = $item.Source
        $dest = $item.Destination
        $type = if ($item.Kind -eq 'File') { 'Leaf' } else { 'Container' }
        if (-not (Test-Path -LiteralPath $src -PathType $type -ErrorAction Stop)) {
            throw "Missing or invalid source for $($item.Job) / $($item.Name): $src"
        }
        if ($targets.ContainsKey($dest)) { throw "Duplicate destination: $dest" }
        $targets[$dest] = $true
        if (!$item.Directory -or [IO.File]::Exists($item.Directory)) { throw "Invalid destination directory: $($item.Directory)" }
        Assert-SafePath -Path $dest -AllowMissing $true
        if ($item.Kind -ne 'Folder' -and [IO.Directory]::Exists($dest)) { throw "Expected a filename: $dest" }
        foreach ($other in $Items) {
            if ($dest -eq $other.Source) { throw "Destination matches a source: $dest" }
            if ($item.Kind -ne 'File' -and (Test-BackupChildPath -Parent $other.Source -Path $dest)) {
                throw "Destination is inside a source: $dest"
            }
            if ($item.Kind -eq 'Folder' -and (Test-BackupChildPath -Parent $dest -Path $other.Source)) {
                throw "Destination contains a source: $dest"
            }
        }
    }
}


# Leading slash anchors a pattern to the source. Trailing slash selects directories.
function ConvertTo-BackupRule {
    param([object]$Pattern, [string]$Job)
    if ($Pattern -isnot [string] -or [string]::IsNullOrWhiteSpace($Pattern) -or $Pattern -match '[:<>"|\x00-\x1f]') {
        throw "Invalid exclusion in job $Job."
    }
    $text = $Pattern.Replace('\','/')
    $anchored = $text.StartsWith('/')
    $body = $text.Trim('/')
    if (!$body -or $text.Contains('//')) { throw "Invalid exclusion for job $Job - $Pattern" }
    foreach ($part in $body.Split('/')) {
        if ($part -match '[. ]$' -or $part.Contains('**')) {
            throw "Invalid exclusion component for job $Job - $part. Use * or ? within a path segment."
        }
    }
    $prefix = if ($anchored) { '\A' } else { '(?:\A|/)' }
    $expression = [regex]::Escape($body).Replace('\*','[^/]*').Replace('\?','[^/]')
    [PSCustomObject]@{
        Body = $body
        Folder = $text.EndsWith('/')
        Native = !$anchored -and !$body.Contains('/')
        Exact = $anchored -and $body -notmatch '[*?]'
        Matcher = [regex]::new($prefix + $expression + '\z', [Text.RegularExpressions.RegexOptions]::IgnoreCase, [TimeSpan]::FromSeconds(1))
    }
}


function Get-BackupExclusions {
    param([object]$Item)
    $folders = [Collections.Generic.List[string]]::new()
    $files = [Collections.Generic.List[string]]::new()
    $rules = @(foreach ($pattern in $Item.Exclusions) {
        ConvertTo-BackupRule -Pattern $pattern -Job $Item.Job
    })
    $scan = $false
    foreach ($rule in $rules) {
        if ($rule.Native) { $argument = $rule.Body }
        elseif ($rule.Exact) {
            $argument = [IO.Path]::Combine($Item.Source, $rule.Body.Replace('/', [IO.Path]::DirectorySeparatorChar))
        }
        else {
            $scan = $true
            continue
        }
        if ($rule.Folder) { $folders.Add($argument) }
        else { $files.Add($argument) }
    }
    # Expand unanchored paths and path masks to exact Robocopy arguments.
    if ($scan) {
        $pending = [Collections.Generic.Stack[string]]::new()
        $pending.Push($Item.Source)
        $offset = $Item.Source.TrimEnd([IO.Path]::DirectorySeparatorChar).Length + 1
        while ($pending.Count) {
            $parent = $pending.Pop()
            foreach ($child in (Get-ChildItem -LiteralPath $parent -Force -ErrorAction Stop)) {
                $relative = $child.FullName.Substring($offset).Replace('\','/')
                $excluded = $false
                foreach ($rule in $rules) {
                    if ($rule.Folder -ne $child.PSIsContainer -or !$rule.Matcher.IsMatch($relative)) { continue }
                    $excluded = $true
                    if (!$rule.Native -and !$rule.Exact) {
                        if ($child.PSIsContainer) { $folders.Add($child.FullName) }
                        else { $files.Add($child.FullName) }
                    }
                    break
                }
                if (!$child.PSIsContainer -or $excluded) { continue }
                if ($child.LinkType -in @('Junction','SymbolicLink')) {
                    $folders.Add($child.FullName)
                    continue
                }
                $pending.Push($child.FullName)
            }
        }
    }
    [PSCustomObject]@{ Folders = $folders.ToArray(); Files = $files.ToArray() }
}


function Test-BackupFolders {
    param([object[]]$Items, [string[]]$Options)
    if (!$Items.Count) { return }
    foreach ($option in $Options) {
        if ($option -notmatch '\A/(?:E|S|COPY:[DAT]+|DCOPY:[DAT]+|R:\d+|W:\d+|XJ|XO|XN|XC|MT(?::(?:[1-9]|[1-9]\d|1[01]\d|12[0-8]))?|L|NP)\z') {
            throw "Unsupported Robocopy option: $option"
        }
    }
    Assert-BackupMappings -Items $Items
    foreach ($item in $Items) {
        foreach ($pattern in $item.Exclusions) {
            $null = ConvertTo-BackupRule -Pattern $pattern -Job $item.Job
        }
    }
}


function Test-BackupFiles {
    param([object[]]$Items)
    Assert-BackupMappings -Items $Items
}


function Test-BackupArchives {
    param([object[]]$Items)
    Assert-BackupMappings -Items $Items
    foreach ($item in $Items) {
        $pending = New-Object 'System.Collections.Generic.Stack[string]'
        $pending.Push($item.Source)
        while ($pending.Count) {
            $current = $pending.Pop()
            foreach ($child in (Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop)) {
                if ($child.LinkType -in @('SymbolicLink','Junction')) { throw "Archive contains a link: $($child.FullName)" }
                if ($child.PSIsContainer) { $pending.Push($child.FullName) }
            }
        }
        if ([IO.Path]::GetExtension($item.Destination) -ne '.zip') { throw "Expected a .zip output: $($item.Destination)" }
    }
}


# ==================================================
# DIRECTORY CREATION
# ==================================================

function Initialize-BackupDirectories {
    param([object[]]$Items)
    foreach ($directory in @($Items | Select-Object -ExpandProperty Directory -Unique)) {
        Initialize-Directory -Path $directory
    }
}


# ==================================================
# COPY OPERATIONS
# ==================================================

function New-BackupResult {
    param($Item, [string]$Status)
    [PSCustomObject]@{
        Job = $Item.Job
        Task = $Item.Kind
        Name = $Item.Name
        Status = $Status
        Destination = $Item.Destination
    }
}


function Copy-BackupFolders {
    param([object[]]$Items, [string[]]$Options)
    $ErrorActionPreference = 'Stop'
    $PSNativeCommandUseErrorActionPreference = $false
    if (!$Items.Count) { return }
    $exe = Join-Path $env:SystemRoot 'System32\robocopy.exe'
    foreach ($item in $Items) {
        $exclude = Get-BackupExclusions -Item $item
        $arguments = @($item.Source, $item.Destination) + $Options
        if ($exclude.Folders.Count) {
            $arguments += '/XD'
            $arguments += $exclude.Folders
        }
        if ($exclude.Files.Count) {
            $arguments += '/XF'
            $arguments += $exclude.Files
        }
        if (($arguments -join ' ').Length + 2 * $arguments.Count + $exe.Length -gt 32000) {
            throw "Too many expanded exclusions for $($item.Name). Use a broader directory exclusion or split the job."
        }
        Write-Host "Copying $($item.Source) -> $($item.Destination)" -ForegroundColor Cyan
        & $exe @arguments | Out-Host
        $code = $LASTEXITCODE
        if ($code -lt 0 -or $code -ge 8) { throw "Robocopy failed for $($item.Name) with exit code $code." }
        $status = if ($Options -contains '/L') { 'Listed only' } elseif ($code -band 1) { 'Copied' } else { 'No files copied' }
        if ($code -band 4) { Write-Warning "Robocopy reported mismatches for $($item.Name)." }
        New-BackupResult -Item $item -Status "$status (exit $code)"
    }
}


function Copy-BackupFiles {
    param([object[]]$Items)
    foreach ($item in $Items) {
        Write-Host "Copying $($item.Source) -> $($item.Destination)" -ForegroundColor Cyan
        Copy-Item -LiteralPath $item.Source -Destination $item.Destination -Force -ErrorAction Stop
        New-BackupResult -Item $item -Status 'Copied'
    }
}


# ==================================================
# ARCHIVE CREATION
# ==================================================

function New-BackupArchives {
    param([object[]]$Items)
    if (!$Items.Count) { return }
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
    foreach ($item in $Items) {
        $output = $item.Destination
        $temporary = Join-Path $item.Directory ([IO.Path]::GetRandomFileName())
        Write-Host "Archiving $($item.Source) -> $output" -ForegroundColor Cyan
        try {
            [IO.Compression.ZipFile]::CreateFromDirectory($item.Source, $temporary, [IO.Compression.CompressionLevel]::Optimal, $false)
            if ([IO.File]::Exists($output)) { [IO.File]::Replace($temporary, $output, [System.Management.Automation.Language.NullString]::Value) }
            else { [IO.File]::Move($temporary, $output) }
        }
        finally {
            if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) }
        }
        New-BackupResult -Item $item -Status 'Archived'
    }
}


# ==================================================
# RESULTS
# ==================================================

function Show-BackupResults {
    param([object[]]$FolderResults, [object[]]$FileResults, [object[]]$ArchiveResults)
    $results = @($FolderResults) + @($FileResults) + @($ArchiveResults)
    if (!$results.Count) {
        Write-Host 'No backup items configured for this selection.' -ForegroundColor Yellow
        return
    }
    $results | Format-Table Job, Task, Name, Status -AutoSize -Wrap | Out-Host
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-BackupJobs'
    'Get-BackupStatus'
    'Get-BackupFolders'
    'Get-BackupFiles'
    'Get-BackupArchives'
    'Test-BackupFolders'
    'Test-BackupFiles'
    'Test-BackupArchives'
    'Initialize-BackupDirectories'
    'Copy-BackupFolders'
    'Copy-BackupFiles'
    'New-BackupArchives'
    'Show-BackupResults'
)
