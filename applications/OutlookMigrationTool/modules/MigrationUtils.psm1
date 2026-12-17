#requires -Version 5.1

# ==================================================
# STATUS: STATICALLY REVIEWED - RUNTIME UNTESTED
# ==================================================


# ==================================================
# PST BACKUP AND VERIFICATION
# ==================================================

function Copy-PstBackup {
    param(
        [string]$Source,
        [string]$Destination,
        [string]$Extension = '.pst',
        [string]$HashAlgorithm = 'SHA256',
        [int]$BufferSize = 1048576
    )
    $sourcePath = [IO.Path]::GetFullPath($Source)
    $destinationPath = [IO.Path]::GetFullPath($Destination)
    if ([IO.Path]::GetExtension($sourcePath) -ne $Extension) {
        throw "Source is not a PST file: $sourcePath"
    }
    if ([IO.Path]::GetExtension($destinationPath) -ne $Extension) {
        throw "Destination is not a PST file: $destinationPath"
    }
    if (-not [IO.File]::Exists($sourcePath)) {
        throw "Source PST not found: $sourcePath"
    }
    if ($sourcePath -eq $destinationPath) {
        throw 'Source and destination cannot be the same file.'
    }
    if (Test-Path -LiteralPath $destinationPath) {
        throw "Destination already exists: $destinationPath"
    }
    if ($BufferSize -le 0) {
        throw 'Invalid backup buffer size.'
    }
    $parent = [IO.Path]::GetDirectoryName($destinationPath)
    [void][IO.Directory]::CreateDirectory($parent)
    $temporary = Join-Path $parent ('.outlookbackup-' + [guid]::NewGuid().ToString('N') + '.tmp')
    $inputStream = $null
    $outputStream = $null
    $temporaryCreated = $false
    try {
        $inputStream = [IO.File]::Open(
            $sourcePath,
            [IO.FileMode]::Open,
            [IO.FileAccess]::Read,
            [IO.FileShare]::Read
        )
        $outputStream = [IO.File]::Open(
            $temporary,
            [IO.FileMode]::CreateNew,
            [IO.FileAccess]::Write,
            [IO.FileShare]::None
        )
        $temporaryCreated = $true
        $length = $inputStream.Length
        if ($length -le 0) {
            throw 'The source PST is empty.'
        }
        $inputStream.CopyTo($outputStream, $BufferSize)
        $outputStream.Flush($true)
        $outputStream.Dispose()
        $outputStream = $null
        $info = Get-Item -LiteralPath $temporary -ErrorAction Stop
        if ($info.Length -ne $length) {
            throw 'PST size verification failed.'
        }
        $inputStream.Position = 0
        $sourceHash = Get-FileHash `
            -InputStream $inputStream `
            -Algorithm $HashAlgorithm `
            -ErrorAction Stop
        $copyHash = Get-FileHash `
            -LiteralPath $temporary `
            -Algorithm $HashAlgorithm `
            -ErrorAction Stop
        if ($sourceHash.Hash -ne $copyHash.Hash) {
            throw 'PST hash verification failed.'
        }
        [IO.File]::Move($temporary, $destinationPath)
        $temporaryCreated = $false
        return [PSCustomObject]@{
            Source = $sourcePath
            Destination = $destinationPath
            Length = $length
            Hash = $copyHash.Hash
            Algorithm = $HashAlgorithm
            Verified = $true
        }
    }
    finally {
        if ($null -ne $outputStream) {
            $outputStream.Dispose()
        }
        if ($null -ne $inputStream) {
            $inputStream.Dispose()
        }
        if ($temporaryCreated -and [IO.File]::Exists($temporary)) {
            [IO.File]::Delete($temporary)
        }
    }
}


function New-MigrationPaths {
    param(
        [string]$Source,
        [string]$BackupDirectory,
        [string]$WorkingDirectory,
        $Settings,
        [string]$Extension
    )
    $sourcePath = [IO.Path]::GetFullPath($Source)
    $backupDirectory = [IO.Path]::GetFullPath($BackupDirectory)
    $workingDirectory = [IO.Path]::GetFullPath($WorkingDirectory)
    $name = [IO.Path]::GetFileNameWithoutExtension($sourcePath)
    $timestamp = Get-Date -Format $Settings.timestamp_format
    $backupName = '{0}{1}-{2}{3}' -f `
        $name,
        $Settings.backup_suffix,
        $timestamp,
        $Extension
    $workingName = '{0}{1}-{2}{3}' -f `
        $name,
        $Settings.working_suffix,
        $timestamp,
        $Extension
    $backupPath = Join-Path $backupDirectory $backupName
    $workingPath = Join-Path $workingDirectory $workingName
    if ($sourcePath -eq $backupPath -or
        $sourcePath -eq $workingPath -or
        $backupPath -eq $workingPath) {
        throw 'Source, backup and working PST paths must be different.'
    }
    foreach ($path in @($backupPath, $workingPath)) {
        if (Test-Path -LiteralPath $path) {
            throw "Migration file already exists: $path"
        }
    }
    return [PSCustomObject]@{
        Source = $sourcePath
        Backup = $backupPath
        Working = $workingPath
    }
}


function New-MigrationBackup {
    param(
        $Paths,
        $Settings,
        [string]$Extension
    )
    $backup = Copy-PstBackup `
        -Source $Paths.Source `
        -Destination $Paths.Backup `
        -Extension $Extension `
        -HashAlgorithm $Settings.hash_algorithm `
        -BufferSize $Settings.buffer_size_bytes
    if (-not $backup.Verified) {
        throw 'The original PST backup could not be verified.'
    }
    $working = Copy-PstBackup `
        -Source $Paths.Backup `
        -Destination $Paths.Working `
        -Extension $Extension `
        -HashAlgorithm $Settings.hash_algorithm `
        -BufferSize $Settings.buffer_size_bytes
    if (-not $working.Verified -or
        $working.Hash -ne $backup.Hash -or
        $working.Length -ne $backup.Length) {
        throw 'The working PST does not match the verified backup.'
    }
    return [PSCustomObject]@{
        Source = $Paths.Source
        Backup = $backup
        Working = $working
        Verified = $true
    }
}


function Test-MigrationBackup {
    param($Backup)
    if ($null -eq $Backup -or
        -not [IO.File]::Exists($Backup.Destination)) {
        return $false
    }
    $info = Get-Item -LiteralPath $Backup.Destination -ErrorAction Stop
    if ($info.Length -ne $Backup.Length) {
        return $false
    }
    $hash = Get-FileHash `
        -LiteralPath $Backup.Destination `
        -Algorithm $Backup.Algorithm `
        -ErrorAction Stop
    return ($hash.Hash -eq $Backup.Hash)
}


function Test-MigrationSource {
    param($Backup)
    if ($null -eq $Backup -or
        -not [IO.File]::Exists($Backup.Source)) {
        return $false
    }
    $info = Get-Item -LiteralPath $Backup.Source -ErrorAction Stop
    if ($info.Length -ne $Backup.Length) {
        return $false
    }
    $hash = Get-FileHash `
        -LiteralPath $Backup.Source `
        -Algorithm $Backup.Algorithm `
        -ErrorAction Stop
    return ($hash.Hash -eq $Backup.Hash)
}


# ==================================================
# EMAIL DATE SELECTION
# ==================================================

function Get-MigrationDateRange {
    param(
        [string]$Range,
        [datetime]$From,
        [datetime]$To
    )
    $today = [DateTime]::Today
    $end = $today.AddDays(1)
    switch ($Range) {
        'All emails' {
            $start = [DateTime]::MinValue
            $end = [DateTime]::MaxValue
        }
        'Last 12 months' {
            $start = $today.AddMonths(-12)
        }
        'Last 2 years' {
            $start = $today.AddYears(-2)
        }
        'Last 5 years' {
            $start = $today.AddYears(-5)
        }
        'Custom range' {
            if ($From.Date -gt $To.Date) {
                throw 'The start date cannot be after the end date.'
            }
            $start = $From.Date
            $end = $To.Date.AddDays(1)
        }
        default {
            throw "Unsupported email date range: $Range"
        }
    }
    if ($start -ge $end) {
        throw 'The email date range is invalid.'
    }
    return [PSCustomObject]@{
        From = $start
        To = $end
        AllEmails = ($Range -eq 'All emails')
    }
}


function Get-MigrationEmailDate {
    param(
        $Item,
        [string]$DefaultFolder
    )
    if ($DefaultFolder -eq 'drafts' -or -not $Item.Sent) {
        $properties = @(
            'CreationTime'
            'SentOn'
            'ReceivedTime'
        )
    }
    elseif ($DefaultFolder -eq 'sent_items') {
        $properties = @(
            'SentOn'
            'ReceivedTime'
            'CreationTime'
        )
    }
    else {
        $properties = @(
            'ReceivedTime'
            'SentOn'
            'CreationTime'
        )
    }
    foreach ($property in $properties) {
        try {
            $date = [datetime]$Item.$property
            if ($date.Year -ge 1601 -and $date.Year -lt 4500) {
                return $date
            }
        }
        catch {
            continue
        }
    }
    throw 'The email does not contain a usable date.'
}


function Test-EmailDate {
    param(
        $Item,
        [datetime]$From,
        [datetime]$To,
        [string]$DefaultFolder,
        [bool]$AllEmails = $false
    )
    if ($AllEmails) {
        return $true
    }
    $date = Get-MigrationEmailDate `
        -Item $Item `
        -DefaultFolder $DefaultFolder
    return ($date -ge $From -and $date -lt $To)
}


function Get-MigrationItems {
    param(
        $Folder,
        [datetime]$From,
        [datetime]$To,
        [int]$MailItemClass,
        [string]$DefaultFolder,
        [bool]$AllEmails = $false
    )
    $items = New-Object 'System.Collections.Generic.List[object]'
    $collection = $null
    try {
        $collection = $Folder.Items
        $count = $collection.Count
        $storeId = [string]$Folder.StoreID
        for ($index = 1; $index -le $count; $index++) {
            $item = $null
            try {
                $item = $collection.Item($index)
                if ([int]$item.Class -ne $MailItemClass) {
                    continue
                }
                if (-not (Test-EmailDate `
                    -Item $item `
                    -From $From `
                    -To $To `
                    -DefaultFolder $DefaultFolder `
                    -AllEmails $AllEmails)) {
                    continue
                }
                $entryId = [string]$item.EntryID
                if ([string]::IsNullOrWhiteSpace($entryId)) {
                    throw 'A source email does not have an Outlook Entry ID.'
                }
                $items.Add([PSCustomObject]@{
                    EntryId = $entryId
                    StoreId = $storeId
                    Size = [long]$item.Size
                })
            }
            finally {
                if ($null -ne $item) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($item)
                }
            }
        }
    }
    finally {
        if ($null -ne $collection) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($collection)
        }
    }
    return ,$items
}


# ==================================================
# DESTINATION FOLDER OPERATIONS
# ==================================================

function Get-MigrationFolder {
    param(
        $Root,
        [string[]]$FolderPath,
        [string]$DestinationStoreId,
        [int]$MailFolderItemType
    )
    if ($null -eq $Root) {
        throw 'The destination root folder is unavailable.'
    }
    if ([string]$Root.StoreID -ne $DestinationStoreId) {
        throw 'Destination root belongs to an unexpected Outlook store.'
    }
    if ($FolderPath.Count -eq 0) {
        throw 'A destination folder path must be supplied.'
    }
    $folder = $Root
    $ownsFolder = $false
    try {
        foreach ($name in $FolderPath) {
            if ([string]::IsNullOrWhiteSpace($name)) {
                throw 'Invalid destination folder name.'
            }
            $children = $null
            $child = $null
            try {
                $children = $folder.Folders
                for ($index = 1; $index -le $children.Count; $index++) {
                    $existing = $null
                    try {
                        $existing = $children.Item($index)
                        if ([string]$existing.Name -eq $name) {
                            if ($null -ne $child) {
                                throw "Ambiguous destination folder: $name"
                            }
                            $child = $existing
                            $existing = $null
                        }
                    }
                    finally {
                        if ($null -ne $existing) {
                            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($existing)
                        }
                    }
                }
                if ($null -eq $child) {
                    $child = $children.Add($name)
                }
                if ($null -eq $child) {
                    throw "Unable to create destination folder: $name"
                }
                if ([string]$child.StoreID -ne $DestinationStoreId) {
                    throw 'Destination folder belongs to an unexpected Outlook store.'
                }
                if ([int]$child.DefaultItemType -ne $MailFolderItemType) {
                    throw "Destination folder is not an email folder: $name"
                }
            }
            catch {
                if ($null -ne $child) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($child)
                }
                throw
            }
            finally {
                if ($null -ne $children) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($children)
                }
            }
            if ($ownsFolder) {
                [void][Runtime.InteropServices.Marshal]::ReleaseComObject($folder)
            }
            $folder = $child
            $ownsFolder = $true
        }
        $result = $folder
        $ownsFolder = $false
        return $result
    }
    finally {
        if ($ownsFolder -and $null -ne $folder) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($folder)
        }
    }
}


function Get-MigrationFolderMapping {
    param(
        $Folder,
        [bool]$PreserveStructure,
        $DefaultFolders
    )
    $path = [string[]]$Folder.RelativePath
    if ($path.Count -eq 0) {
        throw 'The source folder does not have a relative path.'
    }
    $defaultName = $null
    $defaultType = $null
    $destinationPath = [string[]]@()
    if (-not [string]::IsNullOrWhiteSpace($Folder.DefaultFolder)) {
        $defaultName = $Folder.DefaultFolder
    }
    elseif ($PreserveStructure -and
        -not [string]::IsNullOrWhiteSpace($Folder.DefaultAncestor)) {
        $defaultName = $Folder.DefaultAncestor
        $destinationPath = [string[]]$Folder.DefaultRelativePath
        if ($destinationPath.Count -eq 0) {
            throw 'The source subfolder does not have a valid relative path.'
        }
    }
    elseif ($PreserveStructure) {
        $destinationPath = $path
    }
    else {
        $destinationPath = [string[]]@($Folder.Name)
    }
    if (-not [string]::IsNullOrWhiteSpace($defaultName)) {
        $property = $DefaultFolders.PSObject.Properties[$defaultName]
        if ($null -eq $property) {
            throw "Unknown Outlook default folder: $defaultName"
        }
        $defaultType = [int]$property.Value
    }
    return [PSCustomObject]@{
        SourcePath = $path
        DestinationPath = $destinationPath
        DefaultFolder = $defaultName
        DefaultFolderType = $defaultType
    }
}


function Resolve-MigrationDestination {
    param(
        $Namespace,
        [string]$DestinationStoreId,
        $Mapping,
        [int]$MailFolderItemType
    )
    $store = $null
    $root = $null
    $destination = $null
    try {
        $store = $Namespace.GetStoreFromID($DestinationStoreId)
        if ($null -ne $Mapping.DefaultFolderType) {
            $root = $store.GetDefaultFolder(
                [int]$Mapping.DefaultFolderType
            )
            if ($null -eq $root) {
                throw "Destination default folder is unavailable: $($Mapping.DefaultFolder)"
            }
        }
        else {
            $root = $store.GetRootFolder()
        }
        if ($null -eq $root) {
            throw 'The destination root folder is unavailable.'
        }
        if ([string]$root.StoreID -ne $DestinationStoreId) {
            throw 'Destination root belongs to an unexpected Outlook store.'
        }
        if ($Mapping.DestinationPath.Count -gt 0) {
            $destination = Get-MigrationFolder `
                -Root $root `
                -FolderPath $Mapping.DestinationPath `
                -DestinationStoreId $DestinationStoreId `
                -MailFolderItemType $MailFolderItemType
        }
        elseif ($null -ne $Mapping.DefaultFolderType) {
            $destination = $root
            $root = $null
        }
        else {
            throw 'The destination folder mapping is invalid.'
        }
        if ([string]$destination.StoreID -ne $DestinationStoreId) {
            throw 'Resolved destination belongs to an unexpected Outlook store.'
        }
        if ([int]$destination.DefaultItemType -ne $MailFolderItemType) {
            throw 'Resolved destination is not an email folder.'
        }
        $result = $destination
        $destination = $null
        return $result
    }
    finally {
        if ($null -ne $destination) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($destination)
        }
        if ($null -ne $root) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($root)
        }
        if ($null -ne $store) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($store)
        }
    }
}


# ==================================================
# DUPLICATE DETECTION
# ==================================================

function Get-EmailIdentifier {
    param(
        $Item,
        [string]$MessageIdProperty
    )
    $accessor = $null
    try {
        $accessor = $Item.PropertyAccessor
        $identifier = [string]$accessor.GetProperty($MessageIdProperty)
        if (-not [string]::IsNullOrWhiteSpace($identifier)) {
            return $identifier.Trim()
        }
    }
    catch {
        return $null
    }
    finally {
        if ($null -ne $accessor) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($accessor)
        }
    }
    return $null
}


function Get-EmailFingerprint {
    param(
        $Item,
        [string]$MessageIdProperty
    )
    return Get-EmailIdentifier `
        -Item $Item `
        -MessageIdProperty $MessageIdProperty
}


function Get-MigrationIdentifiers {
    param(
        $Folder,
        [string]$MessageIdProperty,
        [int]$MailItemClass
    )
    $identifiers = New-Object System.Collections.Hashtable(
        [System.StringComparer]::Ordinal
    )
    $collection = $null
    try {
        $collection = $Folder.Items
        $count = $collection.Count
        for ($index = 1; $index -le $count; $index++) {
            $item = $null
            try {
                $item = $collection.Item($index)
                if ([int]$item.Class -ne $MailItemClass) {
                    continue
                }
                $identifier = Get-EmailIdentifier `
                    -Item $item `
                    -MessageIdProperty $MessageIdProperty
                if (-not [string]::IsNullOrWhiteSpace($identifier)) {
                    if (-not $identifiers.ContainsKey($identifier)) {
                        $identifiers[$identifier] = 0
                    }
                    $identifiers[$identifier]++
                }
            }
            finally {
                if ($null -ne $item) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($item)
                }
            }
        }
    }
    finally {
        if ($null -ne $collection) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($collection)
        }
    }
    return $identifiers
}


function Get-MigrationDecision {
    param(
        $Item,
        [hashtable]$Identifiers,
        [bool]$SkipDuplicates,
        [string]$MessageIdProperty
    )
    if (-not $SkipDuplicates) {
        return 'Copy'
    }
    $identifier = Get-EmailIdentifier `
        -Item $Item `
        -MessageIdProperty $MessageIdProperty
    if (-not [string]::IsNullOrWhiteSpace($identifier) -and
        $null -ne $Identifiers -and
        $Identifiers.ContainsKey($identifier) -and
        $Identifiers[$identifier] -gt 0) {
        $Identifiers[$identifier]--
        return 'Skip'
    }
    return 'Copy'
}


# ==================================================
# EMAIL MIGRATION AND VERIFICATION
# ==================================================

function Copy-MigrationItem {
    param(
        $Item,
        $Destination,
        [string]$WorkingStoreId,
        [string]$DestinationStoreId,
        [string]$MessageIdProperty
    )
    $parent = $null
    $copy = $null
    $migrated = $null
    $migratedParent = $null
    try {
        if ([string]::IsNullOrWhiteSpace($WorkingStoreId) -or
            [string]::IsNullOrWhiteSpace($DestinationStoreId)) {
            throw 'Source and destination stores must be identified.'
        }
        if ($WorkingStoreId -eq $DestinationStoreId) {
            throw 'Destination cannot be the working PST.'
        }
        $parent = $Item.Parent
        if ([string]$parent.StoreID -ne $WorkingStoreId) {
            throw 'Email does not belong to the working PST.'
        }
        if ([string]$Destination.StoreID -ne $DestinationStoreId) {
            throw 'Destination does not belong to the selected mailbox.'
        }
        $identifier = Get-EmailIdentifier `
            -Item $Item `
            -MessageIdProperty $MessageIdProperty
        $copy = $Item.Copy()
        if ($null -eq $copy) {
            throw 'Outlook could not create an email copy.'
        }
        $migrated = $copy.Move($Destination)
        if ($null -eq $migrated) {
            throw 'Outlook did not return the migrated email.'
        }
        $migratedParent = $migrated.Parent
        if ([string]$migratedParent.EntryID -ne [string]$Destination.EntryID -or
            [string]$migratedParent.StoreID -ne $DestinationStoreId) {
            throw 'Destination folder verification failed.'
        }
        $entryId = [string]$migrated.EntryID
        if ([string]::IsNullOrWhiteSpace($entryId)) {
            throw 'The migrated email does not have an Outlook Entry ID.'
        }
        return [PSCustomObject]@{
            EntryId = $entryId
            StoreId = $DestinationStoreId
            Identifier = $identifier
            Verified = $true
        }
    }
    finally {
        if ($null -ne $migratedParent) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($migratedParent)
        }
        if ($null -ne $migrated -and
            -not [object]::ReferenceEquals($migrated, $copy)) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($migrated)
        }
        if ($null -ne $copy) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($copy)
        }
        if ($null -ne $parent) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($parent)
        }
    }
}


function Invoke-MigrationItem {
    param(
        $Namespace,
        $SourceItem,
        $Destination,
        [string]$WorkingStoreId,
        [string]$DestinationStoreId,
        [hashtable]$Identifiers,
        [bool]$SkipDuplicates,
        [string]$MessageIdProperty,
        [int]$MailItemClass
    )
    $item = $null
    try {
        if ($SourceItem.StoreId -ne $WorkingStoreId) {
            throw 'The selected email does not belong to the working PST.'
        }
        if ($WorkingStoreId -eq $DestinationStoreId) {
            throw 'Destination cannot be the working PST.'
        }
        if ([string]$Destination.StoreID -ne $DestinationStoreId) {
            throw 'Destination does not belong to the selected mailbox.'
        }
        $item = $Namespace.GetItemFromID(
            $SourceItem.EntryId,
            $WorkingStoreId
        )
        if ($null -eq $item) {
            throw 'The source email could not be located.'
        }
        if ([int]$item.Class -ne $MailItemClass) {
            throw 'The selected item is not an email message.'
        }
        $decision = Get-MigrationDecision `
            -Item $item `
            -Identifiers $Identifiers `
            -SkipDuplicates $SkipDuplicates `
            -MessageIdProperty $MessageIdProperty
        if ($decision -eq 'Skip') {
            return [PSCustomObject]@{
                Status = 'Skipped'
                Size = $SourceItem.Size
                Verified = $false
                Error = $null
            }
        }
        $result = Copy-MigrationItem `
            -Item $item `
            -Destination $Destination `
            -WorkingStoreId $WorkingStoreId `
            -DestinationStoreId $DestinationStoreId `
            -MessageIdProperty $MessageIdProperty
        return [PSCustomObject]@{
            Status = 'Copied'
            Size = $SourceItem.Size
            EntryId = $result.EntryId
            StoreId = $result.StoreId
            Verified = $result.Verified
            Error = $null
        }
    }
    catch {
        return [PSCustomObject]@{
            Status = 'Failed'
            Size = $SourceItem.Size
            Verified = $false
            Error = $_.Exception.Message
        }
    }
    finally {
        if ($null -ne $item) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($item)
        }
    }
}


# ==================================================
# MIGRATION STATISTICS
# ==================================================

function New-MigrationStatistics {
    return @{
        Total = [long]0
        Processed = [long]0
        Copied = [long]0
        Skipped = [long]0
        Failed = [long]0
        Verified = [long]0
        TotalSize = [long]0
        CopiedSize = [long]0
        SkippedSize = [long]0
        FailedSize = [long]0
        Cancelled = $false
        PreparationComplete = $false
        Started = Get-Date
        Finished = $null
    }
}


function Update-MigrationStatistics {
    param(
        [hashtable]$Statistics,
        $Result
    )
    switch ($Result.Status) {
        'Copied' {
            $Statistics.Copied++
            $Statistics.CopiedSize += [long]$Result.Size
            if ($Result.Verified) {
                $Statistics.Verified++
            }
        }
        'Skipped' {
            $Statistics.Skipped++
            $Statistics.SkippedSize += [long]$Result.Size
        }
        'Failed' {
            $Statistics.Failed++
            $Statistics.FailedSize += [long]$Result.Size
        }
        default {
            throw "Unknown migration result: $($Result.Status)"
        }
    }
    $Statistics.Processed++
}


function Get-MigrationProgress {
    param([hashtable]$Statistics)
    $percent = 0
    if ($Statistics.Total -gt 0) {
        $percent = [int][Math]::Floor(
            ($Statistics.Processed / $Statistics.Total) * 100
        )
    }
    elseif ($Statistics.PreparationComplete) {
        $percent = 100
    }
    $percent = [Math]::Max(0, [Math]::Min(100, $percent))
    return [PSCustomObject]@{
        Percent = $percent
        Total = $Statistics.Total
        Processed = $Statistics.Processed
        Copied = $Statistics.Copied
        Skipped = $Statistics.Skipped
        Failed = $Statistics.Failed
        Verified = $Statistics.Verified
        Remaining = [Math]::Max(
            0,
            ($Statistics.Total - $Statistics.Processed)
        )
    }
}


function Complete-MigrationStatistics {
    param(
        [hashtable]$Statistics,
        [bool]$Cancelled
    )
    $Statistics.Cancelled = $Cancelled
    $Statistics.Finished = Get-Date
    return [PSCustomObject]@{
        Total = $Statistics.Total
        Processed = $Statistics.Processed
        Copied = $Statistics.Copied
        Skipped = $Statistics.Skipped
        Failed = $Statistics.Failed
        Verified = $Statistics.Verified
        TotalSize = $Statistics.TotalSize
        CopiedSize = $Statistics.CopiedSize
        SkippedSize = $Statistics.SkippedSize
        FailedSize = $Statistics.FailedSize
        Remaining = [Math]::Max(
            0,
            ($Statistics.Total - $Statistics.Processed)
        )
        Cancelled = $Statistics.Cancelled
        PreparationComplete = $Statistics.PreparationComplete
        Started = $Statistics.Started
        Finished = $Statistics.Finished
        Duration = ($Statistics.Finished - $Statistics.Started)
        Successful = (
            $Statistics.PreparationComplete -and
            -not $Statistics.Cancelled -and
            $Statistics.Failed -eq 0 -and
            $Statistics.Processed -eq $Statistics.Total -and
            $Statistics.Verified -eq $Statistics.Copied
        )
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Copy-PstBackup'
    'New-MigrationPaths'
    'New-MigrationBackup'
    'Test-MigrationBackup'
    'Test-MigrationSource'
    'Get-MigrationDateRange'
    'Get-MigrationEmailDate'
    'Test-EmailDate'
    'Get-MigrationItems'
    'Get-MigrationFolder'
    'Get-MigrationFolderMapping'
    'Resolve-MigrationDestination'
    'Get-EmailIdentifier'
    'Get-EmailFingerprint'
    'Get-MigrationIdentifiers'
    'Get-MigrationDecision'
    'Copy-MigrationItem'
    'Invoke-MigrationItem'
    'New-MigrationStatistics'
    'Update-MigrationStatistics'
    'Get-MigrationProgress'
    'Complete-MigrationStatistics'
)