#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================


# ==================================================
# PST BACKUP OPERATIONS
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
    Assert-SafePath -Path $sourcePath
    Assert-SafePath -Path $destinationPath
    if ($sourcePath -eq $destinationPath) {
        throw 'Source and destination PST paths must be different.'
    }
    if ([IO.Path]::GetExtension($sourcePath) -ne $Extension -or
        [IO.Path]::GetExtension($destinationPath) -ne $Extension) {
        throw 'Invalid PST file extension.'
    }
    if (-not [IO.File]::Exists($sourcePath)) {
        throw "Source PST not found: $sourcePath"
    }
    if ([IO.File]::Exists($destinationPath)) {
        throw "Destination PST already exists: $destinationPath"
    }
    if ($BufferSize -le 0) {
        throw 'Invalid backup buffer size.'
    }
    $directory = [IO.Path]::GetDirectoryName($destinationPath)
    [void][IO.Directory]::CreateDirectory($directory)
    Assert-SafePath -Path $directory
    $temporary = '{0}.{1}.tmp' -f $destinationPath, [Guid]::NewGuid().ToString('N')
    $inputStream = $null
    $outputStream = $null
    $algorithm = $null
    try {
        $inputStream = [IO.File]::Open(
            $sourcePath,
            [IO.FileMode]::Open,
            [IO.FileAccess]::Read,
            [IO.FileShare]::Read
        )
        $length = $inputStream.Length
        if ($length -le 0) {
            throw 'The source PST is empty.'
        }
        $outputStream = [IO.File]::Open(
            $temporary,
            [IO.FileMode]::CreateNew,
            [IO.FileAccess]::Write,
            [IO.FileShare]::None
        )
        $inputStream.CopyTo($outputStream, $BufferSize)
        $outputStream.Flush($true)
        $outputStream.Dispose()
        $outputStream = $null
        $algorithm = [Security.Cryptography.HashAlgorithm]::Create($HashAlgorithm)
        if ($null -eq $algorithm) {
            throw "Unsupported backup hash algorithm: $HashAlgorithm"
        }
        $inputStream.Position = 0
        $sourceHash = [BitConverter]::ToString(
            $algorithm.ComputeHash($inputStream)
        ).Replace('-', '')
        $destinationHash = Get-FileHash -LiteralPath $temporary -Algorithm $HashAlgorithm -ErrorAction Stop
        $file = Get-Item -LiteralPath $temporary -ErrorAction Stop
        if ($file.Length -ne $length -or
            $destinationHash.Hash -ne $sourceHash) {
            throw 'PST backup verification failed.'
        }
        [IO.File]::Move($temporary, $destinationPath)
        return [PSCustomObject]@{
            Source = $sourcePath
            Destination = $destinationPath
            Path = $destinationPath
            Length = $length
            Hash = $sourceHash
            Algorithm = $HashAlgorithm
            Verified = $true
            VerifiedUtc = [DateTime]::UtcNow.ToString('o')
        }
    }
    finally {
        if ($null -ne $algorithm) {
            $algorithm.Dispose()
        }
        if ($null -ne $outputStream) {
            $outputStream.Dispose()
        }
        if ($null -ne $inputStream) {
            $inputStream.Dispose()
        }
        if ([IO.File]::Exists($temporary)) {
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
        [string]$Extension = '.pst'
    )
    $sourcePath = [IO.Path]::GetFullPath($Source)
    $backupRoot = [IO.Path]::GetFullPath($BackupDirectory)
    $workingRoot = [IO.Path]::GetFullPath($WorkingDirectory)
    Assert-SafePath -Path $sourcePath
    Assert-SafePath -Path $backupRoot
    Assert-SafePath -Path $workingRoot
    if ($backupRoot -eq $workingRoot) {
        throw 'Backup and working directories must be different.'
    }
    $identifier = '{0}-{1}' -f (
        Get-Date -Format $Settings.timestamp_format
    ), [Guid]::NewGuid().ToString('N')
    $backupDirectory = Join-Path $backupRoot $identifier
    $workingDirectory = Join-Path $workingRoot $identifier
    $backupPath = Join-Path $backupDirectory $Settings.source_filename
    $destinationPath = Join-Path $backupDirectory $Settings.destination_filename
    $workingName = '{0}{1}{2}' -f (
        [IO.Path]::GetFileNameWithoutExtension($sourcePath)
    ), $Settings.working_suffix, $Extension
    $workingPath = Join-Path $workingDirectory $workingName
    $paths = @(
        $sourcePath
        $backupPath
        $destinationPath
        $workingPath
    )
    if (@($paths | Select-Object -Unique).Count -ne 4) {
        throw 'Migration PST paths must be unique.'
    }
    foreach ($path in $paths) {
        Assert-SafePath -Path $path
    }
    return [PSCustomObject]@{
        Source = $sourcePath
        Backup = $backupPath
        Destination = $destinationPath
        Working = $workingPath
        BackupDirectory = $backupDirectory
        WorkingDirectory = $workingDirectory
    }
}


function New-MigrationBackup {
    param(
        $Paths,
        $Settings,
        [string]$Extension = '.pst'
    )
    $backup = Copy-PstBackup -Source $Paths.Source -Destination $Paths.Backup -Extension $Extension -HashAlgorithm $Settings.hash_algorithm -BufferSize $Settings.buffer_size_bytes
    $working = Copy-PstBackup -Source $Paths.Backup -Destination $Paths.Working -Extension $Extension -HashAlgorithm $Settings.hash_algorithm -BufferSize $Settings.buffer_size_bytes
    if ($backup.Hash -ne $working.Hash) {
        throw 'The working PST does not match the source backup.'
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
    if ($null -eq $Backup -or -not $Backup.Verified) {
        return $false
    }
    $path = [string]$Backup.Path
    if ([string]::IsNullOrWhiteSpace($path)) {
        $path = [string]$Backup.Destination
    }
    if (-not [IO.File]::Exists($path)) {
        return $false
    }
    $file = Get-Item -LiteralPath $path -ErrorAction Stop
    if ($file.Length -ne [long]$Backup.Length) {
        return $false
    }
    $hash = Get-FileHash -LiteralPath $path -Algorithm $Backup.Algorithm -ErrorAction Stop
    return ($hash.Hash -eq $Backup.Hash)
}


function Test-MigrationSource {
    param($Backup)
    if ($null -eq $Backup -or
        -not [IO.File]::Exists([string]$Backup.Source)) {
        return $false
    }
    $file = Get-Item -LiteralPath $Backup.Source -ErrorAction Stop
    if ($file.Length -ne [long]$Backup.Length) {
        return $false
    }
    $hash = Get-FileHash -LiteralPath $Backup.Source -Algorithm $Backup.Algorithm -ErrorAction Stop
    return ($hash.Hash -eq $Backup.Hash)
}


# ==================================================
# MIGRATION DATE RANGE
# ==================================================

function Get-MigrationDateRange {
    param(
        [string]$Range,
        [datetime]$From = [DateTime]::MinValue,
        [datetime]$To = [DateTime]::Today
    )
    $today = [DateTime]::Today
    $allEmails = $false
    switch ($Range) {
        'All emails' {
            $From = [DateTime]::MinValue
            $To = [DateTime]::MaxValue
            $allEmails = $true
        }
        'Last 12 months' {
            $From = $today.AddMonths(-12)
            $To = $today
        }
        'Last 2 years' {
            $From = $today.AddYears(-2)
            $To = $today
        }
        'Last 5 years' {
            $From = $today.AddYears(-5)
            $To = $today
        }
        'Custom range' {
            if ($From.Date -gt $To.Date) {
                throw 'The start date must not be after the end date.'
            }
        }
        default {
            throw "Unsupported migration date range: $Range"
        }
    }
    if (-not $allEmails) {
        $From = $From.Date
        $To = $To.Date.AddDays(1).AddTicks(-1)
    }
    return [PSCustomObject]@{
        From = $From
        To = $To
        AllEmails = $allEmails
    }
}


function Get-MigrationEmailDate {
    param(
        $Item,
        [string]$DefaultFolder = ''
    )
    $properties = @('ReceivedTime', 'SentOn', 'CreationTime')
    if ($DefaultFolder -eq 'drafts' -or -not $Item.Sent) {
        $properties = @('CreationTime', 'LastModificationTime')
    }
    elseif ($DefaultFolder -eq 'sent_items') {
        $properties = @('SentOn', 'ReceivedTime', 'CreationTime')
    }
    foreach ($property in $properties) {
        try {
            $date = [datetime]$Item.$property
            if ($date.Year -ge 1900 -and $date.Year -lt 4500) {
                return $date
            }
        }
        catch {
            continue
        }
    }
    return $null
}


function Test-EmailDate {
    param(
        $Item,
        [datetime]$From,
        [datetime]$To,
        [string]$DefaultFolder = '',
        [bool]$AllEmails = $false
    )
    if ($AllEmails) {
        return $true
    }
    $date = Get-MigrationEmailDate -Item $Item -DefaultFolder $DefaultFolder
    if ($null -eq $date) {
        return $false
    }
    return ($date -ge $From -and $date -le $To)
}


# ==================================================
# EMAIL CONTENT HASHING
# ==================================================

function Get-MigrationTextHash {
    param(
        [AllowEmptyString()]
        [string]$Text
    )
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $encoding = New-Object System.Text.UTF8Encoding($false)
        $bytes = $encoding.GetBytes($Text)
        return [BitConverter]::ToString(
            $algorithm.ComputeHash($bytes)
        ).Replace('-', '')
    }
    finally {
        $algorithm.Dispose()
    }
}


function Get-MigrationNormalisedText {
    param(
        [AllowEmptyString()]
        [string]$Text
    )
    return $Text.Replace("`r`n", "`n").Replace("`r", "`n").Normalize(
        [Text.NormalizationForm]::FormC
    )
}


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
        Release-OutlookObject -Object $accessor
    }
    return $null
}


function Get-MigrationSenderAddress {
    param($Item)
    $sender = $null
    $exchangeUser = $null
    $accessor = $null
    try {
        $address = [string]$Item.SenderEmailAddress
        if ([string]$Item.SenderEmailType -eq 'EX') {
            $sender = $Item.Sender
            if ($null -ne $sender) {
                try {
                    $exchangeUser = $sender.GetExchangeUser()
                    if ($null -ne $exchangeUser) {
                        $smtp = [string]$exchangeUser.PrimarySmtpAddress
                        if (-not [string]::IsNullOrWhiteSpace($smtp)) {
                            $address = $smtp
                        }
                    }
                }
                catch {
                }
                if ($address -notmatch '@') {
                    try {
                        $accessor = $sender.PropertyAccessor
                        $smtp = [string]$accessor.GetProperty(
                            'http://schemas.microsoft.com/mapi/proptag/0x39FE001E'
                        )
                        if (-not [string]::IsNullOrWhiteSpace($smtp)) {
                            $address = $smtp
                        }
                    }
                    catch {
                    }
                }
            }
        }
        return $address.Trim().ToLowerInvariant()
    }
    finally {
        Release-OutlookObject -Object $accessor
        Release-OutlookObject -Object $exchangeUser
        Release-OutlookObject -Object $sender
    }
}


function Get-MigrationAttachmentHashes {
    param(
        $Item,
        [string]$TemporaryDirectory
    )
    $directory = Join-Path $TemporaryDirectory (
        [Guid]::NewGuid().ToString('N')
    )
    Assert-SafePath -Path $directory
    [void][IO.Directory]::CreateDirectory($directory)
    $attachments = $null
    $result = New-Object 'System.Collections.Generic.List[object]'
    try {
        $attachments = $Item.Attachments
        $total = $attachments.Count
        for ($index = 1; $index -le $total; $index++) {
            $attachment = $null
            $path = Join-Path $directory (
                '{0}.attachment' -f [Guid]::NewGuid().ToString('N')
            )
            try {
                $attachment = $attachments.Item($index)
                $attachment.SaveAsFile($path)
                $hash = Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop
                $file = Get-Item -LiteralPath $path -ErrorAction Stop
                $result.Add([PSCustomObject]@{
                    Name = [string]$attachment.FileName
                    Type = [int]$attachment.Type
                    Length = [long]$file.Length
                    Hash = $hash.Hash
                })
            }
            finally {
                Release-OutlookObject -Object $attachment
                if ([IO.File]::Exists($path)) {
                    [IO.File]::Delete($path)
                }
            }
        }
        if ($attachments.Count -ne $total) {
            throw 'The email attachments changed during verification.'
        }
        return ,$result
    }
    finally {
        Release-OutlookObject -Object $attachments
        if ([IO.Directory]::Exists($directory)) {
            [IO.Directory]::Delete($directory, $false)
        }
    }
}


function Get-EmailFingerprint {
    param(
        $Item,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory = (
            Join-Path $env:LOCALAPPDATA 'OutlookMigrationTool\Working'
        )
    )
    $identifier = Get-EmailIdentifier -Item $Item -MessageIdProperty $MessageIdProperty
    $attachments = Get-MigrationAttachmentHashes -Item $Item -TemporaryDirectory $TemporaryDirectory
    $sender = Get-MigrationSenderAddress -Item $Item
    $sentDate = $null
    try {
        $date = [datetime]$Item.SentOn
        if ($date.Year -ge 1900 -and $date.Year -lt 4500) {
            $sentDate = $date.ToUniversalTime().ToString(
                'yyyy-MM-ddTHH:mm:ssZ'
            )
        }
    }
    catch {
    }
    $subject = Get-MigrationNormalisedText -Text ([string]$Item.Subject)
    $body = Get-MigrationNormalisedText -Text ([string]$Item.Body)
    $bodyHash = Get-MigrationTextHash -Text $body
    $attachmentData = @(
        $attachments | Sort-Object -Property Name, Hash, Length, Type
    )
    $content = [ordered]@{
        Subject = $subject
        Sender = $sender
        SentUtc = $sentDate
        BodyHash = $bodyHash
        Attachments = $attachmentData
    }
    $json = ConvertTo-Json -InputObject $content -Depth 15 -Compress
    $contentHash = Get-MigrationTextHash -Text $json
    $strong = (
        -not [string]::IsNullOrWhiteSpace($identifier) -and
        -not [string]::IsNullOrWhiteSpace($sender) -and
        -not [string]::IsNullOrWhiteSpace($sentDate)
    )
    $key = $null
    if ($strong) {
        $key = Get-MigrationTextHash -Text ($identifier + "`n" + $contentHash)
    }
    return [PSCustomObject]@{
        MessageId = $identifier
        ContentHash = $contentHash
        BodyHash = $bodyHash
        AttachmentCount = $attachments.Count
        MatchKey = $key
        Strong = $strong
        Sender = $sender
        SentUtc = $sentDate
    }
}


# ==================================================
# EMAIL SNAPSHOT OPERATIONS
# ==================================================

function Get-MigrationItemSnapshot {
    param(
        $Item,
        $Folder,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory,
        [int]$MailItemClass = 43
    )
    $identity = Get-OutlookItemIdentity -Item $Item -ExpectedStoreId $Folder.StoreId -MailItemClass $MailItemClass
    if ($identity.FolderEntryId -ne $Folder.EntryId) {
        throw 'The email moved during mailbox analysis.'
    }
    $fingerprint = Get-EmailFingerprint -Item $Item -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory
    $date = Get-MigrationEmailDate -Item $Item -DefaultFolder $Folder.DefaultAncestor
    $dateUtc = $null
    if ($null -ne $date) {
        $dateUtc = $date.ToUniversalTime().ToString('o')
    }
    return [PSCustomObject]@{
        EntryId = $identity.EntryId
        StoreId = $identity.StoreId
        FolderEntryId = $identity.FolderEntryId
        FolderPath = $identity.FolderPath
        RelativePath = [string[]]$Folder.RelativePath
        DefaultFolder = $Folder.DefaultFolder
        DefaultAncestor = $Folder.DefaultAncestor
        DefaultRelativePath = [string[]]$Folder.DefaultRelativePath
        IsProtected = [bool]$Folder.IsProtected
        Size = $identity.Size
        DateUtc = $dateUtc
        MessageId = $fingerprint.MessageId
        ContentHash = $fingerprint.ContentHash
        MatchKey = $fingerprint.MatchKey
        Strong = $fingerprint.Strong
        AttachmentCount = $fingerprint.AttachmentCount
    }
}


function Get-MigrationItems {
    param(
        $Folder,
        [datetime]$From,
        [datetime]$To,
        [int]$MailItemClass,
        [string]$DefaultFolder = '',
        [bool]$AllEmails = $false
    )
    $result = New-Object 'System.Collections.Generic.List[object]'
    $items = $null
    try {
        $items = $Folder.Items
        $total = $items.Count
        for ($index = 1; $index -le $total; $index++) {
            $item = $null
            try {
                $item = $items.Item($index)
                if ([int]$item.Class -ne $MailItemClass) {
                    continue
                }
                if (-not (Test-EmailDate -Item $item -From $From -To $To -DefaultFolder $DefaultFolder -AllEmails $AllEmails)) {
                    continue
                }
                $identity = Get-OutlookItemIdentity -Item $item -ExpectedStoreId ([string]$Folder.StoreID) -MailItemClass $MailItemClass
                $result.Add($identity)
            }
            finally {
                Release-OutlookObject -Object $item
            }
        }
        if ($items.Count -ne $total) {
            throw 'The Outlook folder changed during enumeration.'
        }
        return ,$result
    }
    finally {
        Release-OutlookObject -Object $items
    }
}


# ==================================================
# MAILBOX INDEX CONSTRUCTION
# ==================================================

function Add-MigrationIndexEntry {
    param(
        [hashtable]$Index,
        [string]$Key,
        $Item
    )
    if ([string]::IsNullOrWhiteSpace($Key)) {
        return
    }
    if (-not $Index.ContainsKey($Key)) {
        $Index[$Key] = New-Object 'System.Collections.Generic.List[object]'
    }
    $Index[$Key].Add($Item)
}


function New-MigrationMailboxIndex {
    param(
        $Namespace,
        [string]$StoreId,
        $Folders,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory,
        [int]$MailItemClass = 43,
        [scriptblock]$ProgressAction = $null,
        [scriptblock]$CancelAction = $null
    )
    $index = [PSCustomObject]@{
        StoreId = $StoreId
        Items = (New-Object 'System.Collections.Generic.List[object]')
        ByEntryId = @{}
        ByMatchKey = @{}
        ByMessageId = @{}
        ByContentHash = @{}
        Folders = @{}
        Complete = $false
    }
    foreach ($record in $Folders) {
        if ($record.StoreId -ne $StoreId) {
            throw 'The folder index contains an unexpected Outlook store.'
        }
        $folder = $null
        $items = $null
        try {
            $folder = Get-OutlookFolder -Namespace $Namespace -EntryId $record.EntryId -StoreId $StoreId
            $index.Folders[$record.EntryId] = $record
            $items = $folder.Items
            $total = $items.Count
            for ($position = 1; $position -le $total; $position++) {
                if ($null -ne $CancelAction -and (& $CancelAction)) {
                    throw [OperationCanceledException]::new(
                        'Mailbox analysis cancelled.'
                    )
                }
                $item = $null
                try {
                    $item = $items.Item($position)
                    if ($null -eq $item) {
                        throw 'An Outlook email could not be retrieved.'
                    }
                    if ([int]$item.Class -ne $MailItemClass) {
                        continue
                    }
                    $snapshot = Get-MigrationItemSnapshot -Item $item -Folder $record -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory -MailItemClass $MailItemClass
                    if ($index.ByEntryId.ContainsKey($snapshot.EntryId)) {
                        throw 'A duplicate email identifier was encountered.'
                    }
                    $index.Items.Add($snapshot)
                    $index.ByEntryId[$snapshot.EntryId] = $snapshot
                    Add-MigrationIndexEntry -Index $index.ByMatchKey -Key $snapshot.MatchKey -Item $snapshot
                    Add-MigrationIndexEntry -Index $index.ByMessageId -Key $snapshot.MessageId -Item $snapshot
                    Add-MigrationIndexEntry -Index $index.ByContentHash -Key $snapshot.ContentHash -Item $snapshot
                    if ($null -ne $ProgressAction) {
                        & $ProgressAction $record.DisplayPath $position $total |
                            Out-Null
                    }
                }
                finally {
                    Release-OutlookObject -Object $item
                }
            }
            if ($items.Count -ne $total) {
                throw "Mailbox changed during analysis: $($record.DisplayPath)"
            }
        }
        finally {
            Release-OutlookObject -Object $items
            Release-OutlookObject -Object $folder
        }
    }
    $index.Complete = $true
    return $index
}


function Get-MigrationMatches {
    param(
        $Item,
        $Index
    )
    $strong = @()
    $possible = @()
    if ($Item.Strong -and
        -not [string]::IsNullOrWhiteSpace($Item.MatchKey) -and
        $Index.ByMatchKey.ContainsKey($Item.MatchKey)) {
        $strong = @($Index.ByMatchKey[$Item.MatchKey].ToArray())
    }
    if (-not [string]::IsNullOrWhiteSpace($Item.MessageId) -and
        $Index.ByMessageId.ContainsKey($Item.MessageId)) {
        $possible += @(
            $Index.ByMessageId[$Item.MessageId].ToArray()
        )
    }
    if (-not [string]::IsNullOrWhiteSpace($Item.ContentHash) -and
        $Index.ByContentHash.ContainsKey($Item.ContentHash)) {
        $possible += @(
            $Index.ByContentHash[$Item.ContentHash].ToArray()
        )
    }
    $possible = @(
        $possible | Sort-Object -Property EntryId -Unique
    )
    return [PSCustomObject]@{
        Strong = $strong
        Possible = $possible
        Ambiguous = (
            $strong.Count -gt 1 -or
            ($strong.Count -eq 0 -and $possible.Count -gt 0) -or
            $possible.Count -gt $strong.Count
        )
    }
}


# ==================================================
# DESTINATION FOLDER MAPPING
# ==================================================

function Get-MigrationFolderMapping {
    param(
        $Folder,
        [bool]$PreserveStructure,
        $DefaultFolders
    )
    $defaultName = [string]$Folder.DefaultFolder
    $destinationPath = @()
    $defaultType = $null
    if (-not [string]::IsNullOrWhiteSpace($defaultName)) {
        $property = $DefaultFolders.PSObject.Properties[$defaultName]
        if ($null -eq $property) {
            throw "Unknown default Outlook folder: $defaultName"
        }
        $defaultType = [int]$property.Value
    }
    elseif ($PreserveStructure -and
        -not [string]::IsNullOrWhiteSpace(
            [string]$Folder.DefaultAncestor
        )) {
        $defaultName = [string]$Folder.DefaultAncestor
        $property = $DefaultFolders.PSObject.Properties[$defaultName]
        if ($null -eq $property) {
            throw "Unknown default Outlook folder: $defaultName"
        }
        $defaultType = [int]$property.Value
        $destinationPath = @($Folder.DefaultRelativePath)
    }
    elseif ($PreserveStructure) {
        $destinationPath = @($Folder.RelativePath)
    }
    else {
        $path = @($Folder.RelativePath)
        if ($path.Count -eq 0) {
            throw 'The source folder path is empty.'
        }
        $destinationPath = @($path[$path.Count - 1])
    }
    return [PSCustomObject]@{
        SourcePath = [string[]]$Folder.RelativePath
        DestinationPath = [string[]]$destinationPath
        DefaultFolder = $defaultName
        DefaultFolderType = $defaultType
    }
}


function Get-MigrationFolderKey {
    param(
        [string]$DefaultFolder,
        [string[]]$Path
    )
    $parts = @(
        $DefaultFolder.ToLowerInvariant()
    )
    foreach ($name in $Path) {
        $parts += $name.ToLowerInvariant()
    }
    return ConvertTo-Json -InputObject $parts -Compress
}


function Get-MigrationFolderRecordKey {
    param($Folder)
    $defaultName = [string]$Folder.DefaultAncestor
    $path = @($Folder.RelativePath)
    if (-not [string]::IsNullOrWhiteSpace($defaultName)) {
        $path = @($Folder.DefaultRelativePath)
    }
    return Get-MigrationFolderKey -DefaultFolder $defaultName -Path $path
}


function Get-MigrationFolderIndex {
    param($Folders)
    $result = @{}
    foreach ($folder in $Folders) {
        $key = Get-MigrationFolderRecordKey -Folder $folder
        if ($result.ContainsKey($key)) {
            throw "Ambiguous destination folder: $($folder.DisplayPath)"
        }
        $result[$key] = $folder
    }
    return $result
}


function New-MigrationFolderTarget {
    param(
        [string]$StoreId,
        [string]$DefaultFolder,
        $DefaultFolderType,
        [string[]]$Path
    )
    return [PSCustomObject]@{
        StoreId = $StoreId
        DefaultFolder = $DefaultFolder
        DefaultFolderType = $DefaultFolderType
        Path = [string[]]$Path
        Key = (
            Get-MigrationFolderKey -DefaultFolder $DefaultFolder -Path $Path
        )
    }
}


function Get-MigrationChildFolder {
    param(
        $Parent,
        [string]$Name,
        [string]$StoreId
    )
    $children = $null
    $matched = $null
    $matches = 0
    try {
        $children = $Parent.Folders
        for ($index = 1; $index -le $children.Count; $index++) {
            $child = $null
            try {
                $child = $children.Item($index)
                if ([string]$child.StoreID -ne $StoreId) {
                    throw 'Unexpected Outlook child folder store.'
                }
                if ([string]::Equals(
                    [string]$child.Name,
                    $Name,
                    [StringComparison]::OrdinalIgnoreCase
                )) {
                    $matches++
                    if ($matches -eq 1) {
                        $matched = $child
                        $child = $null
                    }
                }
            }
            finally {
                Release-OutlookObject -Object $child
            }
        }
        if ($matches -gt 1) {
            throw "Ambiguous Outlook folder name: $Name"
        }
        $result = $matched
        $matched = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $matched
        Release-OutlookObject -Object $children
    }
}


function Resolve-MigrationTarget {
    param(
        $Namespace,
        $Target,
        [int]$MailFolderItemType = 0,
        [switch]$AllowMissing
    )
    $current = $null
    try {
        if ($null -ne $Target.DefaultFolderType) {
            $current = Get-OutlookDefaultFolder -Namespace $Namespace -StoreId $Target.StoreId -FolderType ([int]$Target.DefaultFolderType)
        }
        else {
            $current = Get-OutlookRootFolder -Namespace $Namespace -StoreId $Target.StoreId
        }
        foreach ($name in @($Target.Path)) {
            $next = Get-MigrationChildFolder -Parent $current -Name $name -StoreId $Target.StoreId
            if ($null -eq $next) {
                if ($AllowMissing) {
                    return $null
                }
                throw "Destination folder not found: $name"
            }
            Release-OutlookObject -Object $current
            $current = $next
        }
        if ([string]$current.StoreID -ne $Target.StoreId) {
            throw 'The resolved folder belongs to an unexpected store.'
        }
        if ((@($Target.Path).Count -gt 0 -or
            $null -ne $Target.DefaultFolderType) -and
            [int]$current.DefaultItemType -ne $MailFolderItemType) {
            throw 'The destination folder is not a mail folder.'
        }
        $result = $current
        $current = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $current
    }
}


function Resolve-MigrationDestination {
    param(
        $Namespace,
        [string]$DestinationStoreId,
        $Mapping,
        [int]$MailFolderItemType = 0
    )
    $target = New-MigrationFolderTarget -StoreId $DestinationStoreId -DefaultFolder $Mapping.DefaultFolder -DefaultFolderType $Mapping.DefaultFolderType -Path $Mapping.DestinationPath
    return Resolve-MigrationTarget -Namespace $Namespace -Target $target -MailFolderItemType $MailFolderItemType
}


# ==================================================
# MIGRATION FOLDER PLANNING
# ==================================================

function Add-MigrationFolderOperations {
    param(
        $Target,
        [hashtable]$ExistingFolders,
        [hashtable]$PlannedFolders,
        $Operations
    )
    $path = @()
    foreach ($name in @($Target.Path)) {
        if ([string]::IsNullOrWhiteSpace($name)) {
            throw 'A destination folder name is empty.'
        }
        $path += $name
        $child = New-MigrationFolderTarget -StoreId $Target.StoreId -DefaultFolder $Target.DefaultFolder -DefaultFolderType $Target.DefaultFolderType -Path $path
        if ($ExistingFolders.ContainsKey($child.Key) -or
            $PlannedFolders.ContainsKey($child.Key)) {
            continue
        }
        $operation = New-MigrationOperation -Type 'CreateFolder' -Destination $child -Description (
                'Create folder: {0}' -f ($path -join '\')
            )
        $Operations.Add($operation)
        $PlannedFolders[$child.Key] = $operation.OperationId
    }
}


# ==================================================
# MIGRATION PLAN CONSTRUCTION
# ==================================================

function New-MigrationPlan {
    param(
        $SourceIndex,
        $DestinationIndex,
        $SelectedFolders,
        $DateRange,
        $Config,
        [bool]$PreserveStructure = $true,
        [bool]$SkipDuplicates = $true,
        [bool]$MoveExistingMatches = $false,
        [bool]$ArchiveUnmatched = $false,
        $ArchiveCutoffDate = $null
    )
    if (-not $SourceIndex.Complete -or
        -not $DestinationIndex.Complete) {
        throw 'Both mailbox indexes must be complete.'
    }
    if ($SourceIndex.StoreId -eq $DestinationIndex.StoreId) {
        throw 'Source and destination stores must be different.'
    }
    if ($ArchiveUnmatched -and $null -eq $ArchiveCutoffDate) {
        throw 'Archiving requires an explicit cutoff date.'
    }
    if ($MoveExistingMatches -and -not $SkipDuplicates) {
        throw 'Moving existing matches requires duplicate detection.'
    }
    $operations = New-Object 'System.Collections.Generic.List[object]'
    $decisions = New-Object 'System.Collections.Generic.List[object]'
    $selected = @{}
    $plannedFolders = @{}
    $claimed = @{}
    $existingFolders = Get-MigrationFolderIndex -Folders $DestinationIndex.Folders.Values
    $protectedDefaults = @(
        $Config.reconciliation.protected_default_folders
    )
    $archiveDefaults = @(
        $Config.reconciliation.archive_default_folders
    )
    $summary = [ordered]@{
        SourceEmails = $SourceIndex.Items.Count
        DestinationEmails = $DestinationIndex.Items.Count
        SelectedEmails = 0
        Copy = 0
        Skip = 0
        Move = 0
        Archive = 0
        Retain = 0
        Ambiguous = 0
        Protected = 0
        CreateFolder = 0
        CopySize = [long]0
        BackupSize = [long]0
        OperationCount = 0
    }
    foreach ($folder in $SelectedFolders) {
        $selected[$folder.EntryId] = $true
    }
    foreach ($source in $SourceIndex.Items) {
        if (-not $selected.ContainsKey($source.FolderEntryId)) {
            continue
        }
        if (-not $DateRange.AllEmails) {
            if ([string]::IsNullOrWhiteSpace($source.DateUtc)) {
                $summary.Ambiguous++
                continue
            }
            $date = [datetime]::Parse($source.DateUtc).ToLocalTime()
            if ($date -lt $DateRange.From -or
                $date -gt $DateRange.To) {
                continue
            }
        }
        $summary.SelectedEmails++
        $mapping = Get-MigrationFolderMapping -Folder $source -PreserveStructure $PreserveStructure -DefaultFolders $Config.outlook.default_folders
        $target = New-MigrationFolderTarget -StoreId $DestinationIndex.StoreId -DefaultFolder $mapping.DefaultFolder -DefaultFolderType $mapping.DefaultFolderType -Path $mapping.DestinationPath
        $matches = Get-MigrationMatches -Item $source -Index $DestinationIndex
        $decision = 'Copy'
        $reason = 'Email is missing from the destination.'
        $matched = $null
        if ($SkipDuplicates) {
            if ($matches.Ambiguous) {
                $decision = 'Ambiguous'
                $reason = 'The destination contains non-unique or conflicting matches.'
            }
            elseif ($matches.Strong.Count -eq 1) {
                $matched = $matches.Strong[0]
                $matchedKey = Get-MigrationFolderRecordKey -Folder $matched
                if ($claimed.ContainsKey($matched.EntryId)) {
                    $decision = 'Ambiguous'
                    $reason = 'Multiple source emails reference the same destination email.'
                }
                elseif ($matchedKey -eq $target.Key) {
                    $decision = 'Skip'
                    $reason = 'A matching email exists in the correct folder.'
                    $claimed[$matched.EntryId] = $true
                }
                elseif ($matched.IsProtected -or
                    $matched.DefaultAncestor -in $protectedDefaults) {
                    $decision = 'Protected'
                    $reason = 'The matching destination email is protected.'
                }
                elseif ($MoveExistingMatches -and
                    $target.DefaultFolder -notin $protectedDefaults -and
                    $source.Strong -and
                    $SourceIndex.ByMatchKey[$source.MatchKey].Count -eq 1) {
                    $decision = 'Move'
                    $reason = 'A unique matching email exists in another folder.'
                    $claimed[$matched.EntryId] = $true
                }
                else {
                    $decision = 'Retain'
                    $reason = 'A matching email exists in another folder.'
                }
            }
        }
        if ($decision -in @('Copy', 'Move')) {
            Add-MigrationFolderOperations -Target $target -ExistingFolders $existingFolders -PlannedFolders $plannedFolders -Operations $operations
            if ($decision -eq 'Copy') {
                $operation = New-MigrationOperation -Type 'CopyEmail' -Source $source -Destination $target -Identity $source -Description $reason
                $summary.CopySize += [long]$source.Size
            }
            else {
                $operation = New-MigrationOperation -Type 'MoveEmail' -Source $matched -Destination $target -Identity $matched -Backup $matched -Description $reason
                $summary.BackupSize += [long]$matched.Size
            }
            $operations.Add($operation)
        }
        $summary[$decision]++
        $decisions.Add([PSCustomObject]@{
            EntryId = $source.EntryId
            Folder = $source.FolderPath
            Decision = $decision
            Reason = $reason
        })
    }
    if ($ArchiveUnmatched) {
        $cutoff = ([datetime]$ArchiveCutoffDate).ToUniversalTime()
        $archiveName = [string]$Config.reconciliation.archive_folder
        if ([string]::IsNullOrWhiteSpace($archiveName)) {
            throw 'The migration archive folder name is empty.'
        }
        foreach ($destination in $DestinationIndex.Items) {
            if ($destination.IsProtected -or
                $destination.DefaultAncestor -in $protectedDefaults -or
                $destination.DefaultAncestor -notin $archiveDefaults) {
                continue
            }
            if ($claimed.ContainsKey($destination.EntryId)) {
                continue
            }
            if (@($destination.RelativePath).Count -gt 0 -and
                $destination.RelativePath[0] -eq $archiveName) {
                continue
            }
            if ([string]::IsNullOrWhiteSpace($destination.DateUtc)) {
                $summary.Ambiguous++
                continue
            }
            $date = [datetime]::Parse(
                $destination.DateUtc
            ).ToUniversalTime()
            if ($date -ge $cutoff) {
                $summary.Retain++
                continue
            }
            if (-not $destination.Strong) {
                $summary.Ambiguous++
                continue
            }
            $matches = Get-MigrationMatches -Item $destination -Index $SourceIndex
            if ($matches.Strong.Count -gt 0 -or
                $matches.Possible.Count -gt 0) {
                $summary.Retain++
                continue
            }
            $path = @($archiveName) + @($destination.RelativePath)
            $target = New-MigrationFolderTarget -StoreId $DestinationIndex.StoreId -DefaultFolder '' -DefaultFolderType $null -Path $path
            Add-MigrationFolderOperations -Target $target -ExistingFolders $existingFolders -PlannedFolders $plannedFolders -Operations $operations
            $operation = New-MigrationOperation -Type 'ArchiveEmail' -Source $destination -Destination $target -Identity $destination -Backup $destination -Description 'Older destination email absent from the source mailbox.'
            $operations.Add($operation)
            $claimed[$destination.EntryId] = $true
            $summary.Archive++
            $summary.BackupSize += [long]$destination.Size
            $decisions.Add([PSCustomObject]@{
                EntryId = $destination.EntryId
                Folder = $destination.FolderPath
                Decision = 'Archive'
                Reason = $operation.Description
            })
        }
    }
    $summary.CreateFolder = $plannedFolders.Count
    $summary.OperationCount = $operations.Count
    return [PSCustomObject]@{
        Operations = $operations.ToArray()
        Decisions = $decisions.ToArray()
        Summary = [PSCustomObject]$summary
    }
}


# ==================================================
# EMAIL IDENTITY VERIFICATION
# ==================================================

function Assert-MigrationItemIdentity {
    param(
        $Item,
        $Expected,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory,
        [switch]$RequireMessageId
    )
    $fingerprint = Get-EmailFingerprint -Item $Item -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory
    if ($fingerprint.ContentHash -ne $Expected.ContentHash) {
        throw 'Email content verification failed.'
    }
    if ($fingerprint.AttachmentCount -ne
        [int]$Expected.AttachmentCount) {
        throw 'Email attachment verification failed.'
    }
    if ($RequireMessageId -or
        -not [string]::IsNullOrWhiteSpace(
            [string]$Expected.MessageId
        )) {
        if ($fingerprint.MessageId -cne $Expected.MessageId) {
            throw 'Email message identifier verification failed.'
        }
    }
    return $fingerprint
}


function Get-MigrationVerifiedItem {
    param(
        $Namespace,
        $Snapshot,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory,
        [int]$MailItemClass = 43
    )
    $item = $null
    try {
        $item = Get-OutlookItem -Namespace $Namespace -EntryId $Snapshot.EntryId -StoreId $Snapshot.StoreId -FolderEntryId $Snapshot.FolderEntryId -MailItemClass $MailItemClass
        [void](Assert-MigrationItemIdentity -Item $item -Expected $Snapshot -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory)
        $result = $item
        $item = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $item
    }
}


# ==================================================
# OUTLOOK EMAIL COPY AND MOVE
# ==================================================

function Copy-MigrationItem {
    param(
        $Item,
        $Destination,
        [string]$WorkingStoreId,
        [string]$DestinationStoreId,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory = (
            Join-Path $env:LOCALAPPDATA 'OutlookMigrationTool\Working'
        ),
        $Expected = $null
    )
    $sourceIdentity = Get-OutlookItemIdentity -Item $Item -ExpectedStoreId $WorkingStoreId
    $destinationIdentity = Get-OutlookFolderIdentity -Folder $Destination -ExpectedStoreId $DestinationStoreId
    if ($sourceIdentity.StoreId -eq $destinationIdentity.StoreId) {
        throw 'Cross-store email copying requires different Outlook stores.'
    }
    if ($null -eq $Expected) {
        $Expected = Get-EmailFingerprint -Item $Item -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory
    }
    $copy = $null
    $moved = $null
    try {
        $copy = $Item.Copy()
        if ($null -eq $copy) {
            throw 'Outlook did not return the copied email.'
        }
        $moved = $copy.Move($Destination)
        if ($null -eq $moved) {
            throw 'Outlook did not return the destination email.'
        }
        $identity = Get-OutlookItemIdentity -Item $moved -ExpectedStoreId $DestinationStoreId
        if ($identity.FolderEntryId -ne $destinationIdentity.EntryId) {
            throw 'The copied email is not in the expected destination folder.'
        }
        $fingerprint = Assert-MigrationItemIdentity -Item $moved -Expected $Expected -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory
        return [PSCustomObject]@{
            EntryId = $identity.EntryId
            StoreId = $identity.StoreId
            FolderEntryId = $identity.FolderEntryId
            FolderPath = $identity.FolderPath
            MessageId = $fingerprint.MessageId
            ContentHash = $fingerprint.ContentHash
            MatchKey = $fingerprint.MatchKey
            AttachmentCount = $fingerprint.AttachmentCount
            Size = $identity.Size
            Verified = $true
        }
    }
    finally {
        Release-OutlookObject -Object $moved
        Release-OutlookObject -Object $copy
    }
}


function Move-MigrationItem {
    param(
        $Item,
        $Destination,
        [string]$StoreId,
        $Expected,
        [string]$MessageIdProperty,
        [string]$TemporaryDirectory
    )
    $source = Get-OutlookItemIdentity -Item $Item -ExpectedStoreId $StoreId
    $target = Get-OutlookFolderIdentity -Folder $Destination -ExpectedStoreId $StoreId
    if ($source.FolderEntryId -eq $target.EntryId) {
        throw 'The email is already in the requested destination folder.'
    }
    [void](Assert-MigrationItemIdentity -Item $Item -Expected $Expected -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory)
    $moved = $null
    try {
        $moved = $Item.Move($Destination)
        if ($null -eq $moved) {
            throw 'Outlook did not return the moved email.'
        }
        $identity = Get-OutlookItemIdentity -Item $moved -ExpectedStoreId $StoreId
        if ($identity.FolderEntryId -ne $target.EntryId) {
            throw 'The moved email is not in the expected folder.'
        }
        $fingerprint = Assert-MigrationItemIdentity -Item $moved -Expected $Expected -MessageIdProperty $MessageIdProperty -TemporaryDirectory $TemporaryDirectory
        return [PSCustomObject]@{
            EntryId = $identity.EntryId
            StoreId = $identity.StoreId
            FolderEntryId = $identity.FolderEntryId
            FolderPath = $identity.FolderPath
            MessageId = $fingerprint.MessageId
            ContentHash = $fingerprint.ContentHash
            MatchKey = $fingerprint.MatchKey
            AttachmentCount = $fingerprint.AttachmentCount
            Size = $identity.Size
            Verified = $true
        }
    }
    finally {
        Release-OutlookObject -Object $moved
    }
}


# ==================================================
# DESTINATION BACKUP FOLDERS
# ==================================================

function Get-MigrationFolder {
    param(
        $Root,
        [string[]]$FolderPath,
        [string]$DestinationStoreId,
        [int]$MailFolderItemType = 0
    )
    if ([string]$Root.StoreID -ne $DestinationStoreId) {
        throw 'The backup root belongs to an unexpected store.'
    }
    $current = $Root
    $ownsCurrent = $false
    try {
        foreach ($name in $FolderPath) {
            if ([string]::IsNullOrWhiteSpace($name)) {
                throw 'A backup folder name is empty.'
            }
            $next = Get-MigrationChildFolder -Parent $current -Name $name -StoreId $DestinationStoreId
            if ($null -eq $next) {
                $children = $null
                try {
                    $children = $current.Folders
                    $next = $children.Add($name, 6)
                }
                finally {
                    Release-OutlookObject -Object $children
                }
            }
            if ($null -eq $next -or
                [string]$next.StoreID -ne $DestinationStoreId -or
                [int]$next.DefaultItemType -ne $MailFolderItemType) {
                Release-OutlookObject -Object $next
                throw 'The backup folder could not be verified.'
            }
            if ($ownsCurrent) {
                Release-OutlookObject -Object $current
            }
            $current = $next
            $ownsCurrent = $true
        }
        if (-not $ownsCurrent) {
            throw 'A non-empty backup folder path is required.'
        }
        $result = $current
        $ownsCurrent = $false
        return $result
    }
    finally {
        if ($ownsCurrent) {
            Release-OutlookObject -Object $current
        }
    }
}


# ==================================================
# DESTINATION BACKUP OPERATIONS
# ==================================================

function New-MigrationDestinationBackup {
    param(
        $Namespace,
        [string]$DestinationStoreId,
        [string]$BackupPath,
        $Operations,
        $Config,
        [string]$TemporaryDirectory,
        [scriptblock]$ProgressAction = $null,
        [scriptblock]$CancelAction = $null
    )
    $directory = [IO.Path]::GetDirectoryName($BackupPath)
    [void][IO.Directory]::CreateDirectory($directory)
    Assert-SafePath -Path $BackupPath
    $store = $null
    $root = $null
    $backupStoreId = ''
    $records = New-Object 'System.Collections.Generic.List[object]'
    $seen = @{}
    $mountAttempted = $false
    $required = @(
        $Operations | Where-Object {
            $_.Type -in @('MoveEmail', 'ArchiveEmail')
        }
    )
    try {
        $mountAttempted = $true
        $store = Mount-OutlookStore -Create -Namespace $Namespace -Path $BackupPath -Extension $Config.outlook.pst_extension -StoreType $Config.outlook.pst_store_type
        $backupStoreId = [string]$store.StoreID
        if ($backupStoreId -eq $DestinationStoreId) {
            throw 'The backup PST and destination mailbox are not separate.'
        }
        $root = $store.GetRootFolder()
        $position = 0
        foreach ($operation in $required) {
            if ($null -ne $CancelAction -and (& $CancelAction)) {
                throw [OperationCanceledException]::new(
                    'Destination backup cancelled.'
                )
            }
            $source = $operation.Source
            if ($source.StoreId -ne $DestinationStoreId) {
                throw 'The backup operation references an unexpected store.'
            }
            if ($seen.ContainsKey($source.EntryId)) {
                throw 'The migration plan modifies the same email more than once.'
            }
            $seen[$source.EntryId] = $true
            $item = $null
            $backupFolder = $null
            try {
                $item = Get-MigrationVerifiedItem -Namespace $Namespace -Snapshot $source -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory -MailItemClass $Config.outlook.mail_item_class
                $path = @('Destination Backup') + @(
                    $source.RelativePath
                )
                $backupFolder = Get-MigrationFolder -Root $root -FolderPath $path -DestinationStoreId $backupStoreId -MailFolderItemType $Config.outlook.mail_folder_item_type
                $result = Copy-MigrationItem -Item $item -Destination $backupFolder -WorkingStoreId $DestinationStoreId -DestinationStoreId $backupStoreId -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory -Expected $source
                if (-not $result.Verified) {
                    throw 'A destination backup email could not be verified.'
                }
                $records.Add([PSCustomObject]@{
                    OperationId = $operation.OperationId
                    Original = $source
                    Backup = $result
                    BackupRelativePath = [string[]]$path
                })
                $position++
                if ($null -ne $ProgressAction) {
                    & $ProgressAction $position $required.Count |
                        Out-Null
                }
            }
            finally {
                Release-OutlookObject -Object $backupFolder
                Release-OutlookObject -Object $item
            }
        }
    }
    finally {
        Release-OutlookObject -Object $root
        Release-OutlookObject -Object $store
        if ($mountAttempted -and $backupStoreId) {
            Dismount-OutlookStore -Namespace $Namespace -StoreId $backupStoreId -Path $BackupPath -Extension $Config.outlook.pst_extension
        }
    }
    if ($records.Count -ne $required.Count) {
        throw 'The destination backup is incomplete.'
    }
    $file = Get-Item -LiteralPath $BackupPath -ErrorAction Stop
    if ($file.Length -le 0) {
        throw 'The destination backup PST is empty.'
    }
    $hash = Get-FileHash -LiteralPath $BackupPath -Algorithm SHA256 -ErrorAction Stop
    $backup = [PSCustomObject]@{
        Path = $file.FullName
        Length = [long]$file.Length
        Hash = $hash.Hash
        Algorithm = 'SHA256'
        Verified = $true
        VerifiedUtc = [DateTime]::UtcNow.ToString('o')
    }
    $backup | Add-Member -NotePropertyName 'Items' -NotePropertyValue ($records.ToArray())
    $backup | Add-Member -NotePropertyName 'ItemCount' -NotePropertyValue $records.Count
    $backup | Add-Member -NotePropertyName 'ContentVerified' -NotePropertyValue $true
    return $backup
}


# ==================================================
# MIGRATION PROTECTION VALIDATION
# ==================================================

function Assert-MigrationUnprotectedItem {
    param(
        $Namespace,
        $Snapshot,
        $Config
    )
    if ($Snapshot.IsProtected -or
        $Snapshot.DefaultAncestor -in @(
            $Config.reconciliation.protected_default_folders
        )) {
        throw 'The selected destination email is protected.'
    }
    $folders = Get-OutlookFolderTree -Namespace $Namespace -StoreId $Snapshot.StoreId -DefaultFolders $Config.outlook.default_folders -ExcludedFolders @() -MailItemClass $Config.outlook.mail_item_class -MailFolderItemType $Config.outlook.mail_folder_item_type -ProtectedFolders $Config.reconciliation.protected_default_folders -SkipStatistics
    $matches = @(
        $folders | Where-Object {
            $_.EntryId -eq $Snapshot.FolderEntryId
        }
    )
    if ($matches.Count -ne 1) {
        throw 'The current email folder could not be verified.'
    }
    if ($matches[0].IsProtected) {
        throw 'The current email folder is protected.'
    }
    if ($matches[0].DefaultAncestor -ne $Snapshot.DefaultAncestor) {
        throw 'The email folder classification has changed.'
    }
}


function Assert-MigrationDestinationBackup {
    param(
        $Session,
        $Operation
    )
    $backup = $Session.Manifest.Backups.Destination
    if ($null -eq $backup -or
        -not $backup.Verified -or
        -not $backup.ContentVerified) {
        throw 'A verified destination backup is required.'
    }
    $matches = @(
        $backup.Items | Where-Object {
            $_.OperationId -eq $Operation.OperationId -and
            $_.Original.EntryId -eq $Operation.Source.EntryId -and
            $_.Original.ContentHash -eq $Operation.Source.ContentHash -and
            $_.Backup.Verified
        }
    )
    if ($matches.Count -ne 1) {
        throw 'No verified backup exists for the selected destination email.'
    }
    return $matches[0]
}


# ==================================================
# JOURNALLED FOLDER CREATION
# ==================================================

function Invoke-MigrationCreateFolder {
    param(
        $Namespace,
        $Session,
        $Operation,
        $Config
    )
    $target = $Operation.Destination
    $path = @($target.Path)
    if ($path.Count -eq 0) {
        throw 'A folder creation operation requires a folder name.'
    }
    $parentPath = @()
    if ($path.Count -gt 1) {
        $parentPath = @($path[0..($path.Count - 2)])
    }
    $parentTarget = New-MigrationFolderTarget -StoreId $target.StoreId -DefaultFolder $target.DefaultFolder -DefaultFolderType $target.DefaultFolderType -Path $parentPath
    $parent = $null
    $existing = $null
    $created = $null
    $children = $null
    $started = $false
    $mutationAttempted = $false
    try {
        $parent = Resolve-MigrationTarget -Namespace $Namespace -Target $parentTarget -MailFolderItemType $Config.outlook.mail_folder_item_type
        $name = $path[$path.Count - 1]
        $existing = Get-MigrationChildFolder -Parent $parent -Name $name -StoreId $target.StoreId
        if ($null -ne $existing) {
            throw 'The destination folder appeared after analysis. Reanalyse the migration.'
        }
        $before = [PSCustomObject]@{
            Parent = (
                Get-OutlookFolderIdentity -Folder $parent -ExpectedStoreId $target.StoreId
            )
            Name = $name
            Existed = $false
            Target = $target
        }
        [void](Start-MigrationOperation -Session $Session -Operation $Operation -Before $before)
        $started = $true
        $children = $parent.Folders
        $mutationAttempted = $true
        $created = $children.Add($name, 6)
        $identity = Get-OutlookFolderIdentity -Folder $created -ExpectedStoreId $target.StoreId
        if ($identity.Name -ne $name -or
            $identity.DefaultItemType -ne
                $Config.outlook.mail_folder_item_type) {
            throw 'The newly created folder could not be verified.'
        }
        $after = [PSCustomObject]@{
            EntryId = $identity.EntryId
            StoreId = $identity.StoreId
            FolderPath = $identity.FolderPath
            ParentEntryId = $before.Parent.EntryId
            Name = $identity.Name
            Target = $target
            Created = $true
            Verified = $true
        }
        Complete-MigrationOperation -Session $Session -OperationId $Operation.OperationId -Status 'Completed' -After $after
        return $after
    }
    catch {
        $message = $_.Exception.Message
        if ($started -and -not $Session.Faulted) {
            $status = 'Failed'
            if ($mutationAttempted) {
                $status = 'Uncertain'
            }
            Complete-MigrationOperation -Session $Session -OperationId $Operation.OperationId -Status $status -ErrorMessage $message
        }
        throw
    }
    finally {
        Release-OutlookObject -Object $children
        Release-OutlookObject -Object $created
        Release-OutlookObject -Object $existing
        Release-OutlookObject -Object $parent
    }
}


# ==================================================
# WORKING PST EMAIL RESOLUTION
# ==================================================

function Resolve-MigrationSourceItem {
    param(
        $Namespace,
        [string]$WorkingStoreId,
        $Snapshot,
        $Config,
        [string]$TemporaryDirectory
    )
    $folder = $null
    $items = $null
    $matched = $null
    $matches = 0
    try {
        $folder = Resolve-TreeFolder -Namespace $Namespace -StoreId $WorkingStoreId -RelativePath $Snapshot.RelativePath -MailFolderItemType $Config.outlook.mail_folder_item_type
        try {
            $item = Get-OutlookItem -Namespace $Namespace -EntryId $Snapshot.EntryId -StoreId $WorkingStoreId -FolderEntryId ([string]$folder.EntryID) -MailItemClass $Config.outlook.mail_item_class
            try {
                [void](Assert-MigrationItemIdentity -Item $item -Expected $Snapshot -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory)
                $result = $item
                $item = $null
                return $result
            }
            finally {
                Release-OutlookObject -Object $item
            }
        }
        catch {
        }
        $items = $folder.Items
        for ($index = 1; $index -le $items.Count; $index++) {
            $candidate = $null
            try {
                $candidate = $items.Item($index)
                if ([int]$candidate.Class -ne
                    $Config.outlook.mail_item_class) {
                    continue
                }
                $identifier = Get-EmailIdentifier -Item $candidate -MessageIdProperty $Config.outlook.message_id_property
                if ($identifier -cne $Snapshot.MessageId) {
                    continue
                }
                $fingerprint = Get-EmailFingerprint -Item $candidate -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory
                if ($fingerprint.ContentHash -ne
                    $Snapshot.ContentHash) {
                    continue
                }
                $matches++
                if ($matches -eq 1) {
                    $matched = $candidate
                    $candidate = $null
                }
            }
            finally {
                Release-OutlookObject -Object $candidate
            }
        }
        if ($matches -ne 1) {
            throw 'The source email could not be uniquely resolved in the working PST.'
        }
        $result = $matched
        $matched = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $matched
        Release-OutlookObject -Object $items
        Release-OutlookObject -Object $folder
    }
}


# ==================================================
# JOURNALLED EMAIL MIGRATION
# ==================================================

function Invoke-MigrationEmailOperation {
    param(
        $Namespace,
        $Session,
        $Operation,
        [string]$WorkingStoreId,
        $Config,
        [string]$TemporaryDirectory
    )
    $item = $null
    $destination = $null
    $started = $false
    $mutationAttempted = $false
    try {
        $target = $Operation.Destination
        if ($target.StoreId -ne
            $Session.Manifest.Destination.StoreId) {
            throw 'The operation references an unexpected destination mailbox.'
        }
        $destination = Resolve-MigrationTarget -Namespace $Namespace -Target $target -MailFolderItemType $Config.outlook.mail_folder_item_type
        $backupRecord = $null
        if ($Operation.Type -eq 'CopyEmail') {
            $item = Resolve-MigrationSourceItem -Namespace $Namespace -WorkingStoreId $WorkingStoreId -Snapshot $Operation.Source -Config $Config -TemporaryDirectory $TemporaryDirectory
        }
        elseif ($Operation.Type -in @('MoveEmail', 'ArchiveEmail')) {
            if ($Operation.Source.StoreId -ne $target.StoreId) {
                throw 'The operation references an unexpected source mailbox.'
            }
            Assert-MigrationUnprotectedItem -Namespace $Namespace -Snapshot $Operation.Source -Config $Config
            $backupRecord = Assert-MigrationDestinationBackup -Session $Session -Operation $Operation
            $item = Get-MigrationVerifiedItem -Namespace $Namespace -Snapshot $Operation.Source -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory -MailItemClass $Config.outlook.mail_item_class
        }
        else {
            throw "Unsupported email operation: $($Operation.Type)"
        }
        $identity = Get-OutlookItemIdentity -Item $item -MailItemClass $Config.outlook.mail_item_class
        $before = [PSCustomObject]@{
            Item = $identity
            Original = $Operation.Source
            Destination = (
                Get-OutlookFolderIdentity -Folder $destination -ExpectedStoreId $target.StoreId
            )
            Fingerprint = $Operation.Identity
            Backup = $backupRecord
        }
        [void](Start-MigrationOperation -Session $Session -Operation $Operation -Before $before)
        $started = $true
        $mutationAttempted = $true
        if ($Operation.Type -eq 'CopyEmail') {
            $after = Copy-MigrationItem -Item $item -Destination $destination -WorkingStoreId $WorkingStoreId -DestinationStoreId $target.StoreId -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory -Expected $Operation.Identity
        }
        else {
            $after = Move-MigrationItem -Item $item -Destination $destination -StoreId $target.StoreId -Expected $Operation.Identity -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory
        }
        Complete-MigrationOperation -Session $Session -OperationId $Operation.OperationId -Status 'Completed' -After $after
        return $after
    }
    catch {
        $message = $_.Exception.Message
        if ($started -and -not $Session.Faulted) {
            $status = 'Failed'
            if ($mutationAttempted) {
                $status = 'Uncertain'
            }
            Complete-MigrationOperation -Session $Session -OperationId $Operation.OperationId -Status $status -ErrorMessage $message
        }
        throw
    }
    finally {
        Release-OutlookObject -Object $destination
        Release-OutlookObject -Object $item
    }
}


# ==================================================
# MIGRATION OPERATION DISPATCH
# ==================================================

function Invoke-MigrationItem {
    param(
        $Namespace,
        $Session,
        $Operation,
        [string]$WorkingStoreId,
        $Config,
        [string]$TemporaryDirectory
    )
    if ($Session.Faulted -or $Session.Closed) {
        throw 'The migration journal is unavailable.'
    }
    if ($Session.Manifest.Status -ne 'Running') {
        throw 'The migration session is not running.'
    }
    if ($Operation.Destination.StoreId -ne
        $Session.Manifest.Destination.StoreId) {
        throw 'The operation destination does not match the migration manifest.'
    }
    $size = [long]0
    if ($null -ne $Operation.Source) {
        $size = [long]$Operation.Source.Size
    }
    try {
        switch ($Operation.Type) {
            'CreateFolder' {
                $result = Invoke-MigrationCreateFolder -Namespace $Namespace -Session $Session -Operation $Operation -Config $Config
                $status = 'FolderCreated'
            }
            'CopyEmail' {
                $result = Invoke-MigrationEmailOperation -Namespace $Namespace -Session $Session -Operation $Operation -WorkingStoreId $WorkingStoreId -Config $Config -TemporaryDirectory $TemporaryDirectory
                $status = 'Copied'
            }
            'MoveEmail' {
                $result = Invoke-MigrationEmailOperation -Namespace $Namespace -Session $Session -Operation $Operation -WorkingStoreId $WorkingStoreId -Config $Config -TemporaryDirectory $TemporaryDirectory
                $status = 'Moved'
            }
            'ArchiveEmail' {
                $result = Invoke-MigrationEmailOperation -Namespace $Namespace -Session $Session -Operation $Operation -WorkingStoreId $WorkingStoreId -Config $Config -TemporaryDirectory $TemporaryDirectory
                $status = 'Archived'
            }
            default {
                throw "Unsupported migration operation: $($Operation.Type)"
            }
        }
        return [PSCustomObject]@{
            OperationId = $Operation.OperationId
            Type = $Operation.Type
            Status = $status
            Size = $size
            Verified = $true
            After = $result
            Error = $null
        }
    }
    catch {
        $status = 'Failed'
        if ($Session.Faulted) {
            $status = 'Uncertain'
        }
        elseif ($Session.Operations.ContainsKey(
            $Operation.OperationId
        )) {
            $record = $Session.Operations[$Operation.OperationId]
            if ($record.Status -in @('Pending', 'Uncertain')) {
                $status = 'Uncertain'
            }
        }
        return [PSCustomObject]@{
            OperationId = $Operation.OperationId
            Type = $Operation.Type
            Status = $status
            Size = $size
            Verified = $false
            After = $null
            Error = $_.Exception.Message
        }
    }
}


# ==================================================
# MIGRATION STATISTICS
# ==================================================

function New-MigrationStatistics {
    return @{
        Total = 0
        Processed = 0
        Copied = 0
        Moved = 0
        Archived = 0
        FolderCreated = 0
        Skipped = 0
        Failed = 0
        Uncertain = 0
        Verified = 0
        TotalSize = [long]0
        CopiedSize = [long]0
        MovedSize = [long]0
        ArchivedSize = [long]0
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
    $Statistics.Processed++
    switch ($Result.Status) {
        'Copied' {
            $Statistics.Copied++
            $Statistics.CopiedSize += [long]$Result.Size
        }
        'Moved' {
            $Statistics.Moved++
            $Statistics.MovedSize += [long]$Result.Size
        }
        'Archived' {
            $Statistics.Archived++
            $Statistics.ArchivedSize += [long]$Result.Size
        }
        'FolderCreated' {
            $Statistics.FolderCreated++
        }
        'Skipped' {
            $Statistics.Skipped++
        }
        'Failed' {
            $Statistics.Failed++
            $Statistics.FailedSize += [long]$Result.Size
        }
        'Uncertain' {
            $Statistics.Uncertain++
            $Statistics.FailedSize += [long]$Result.Size
        }
        default {
            throw "Unknown migration result: $($Result.Status)"
        }
    }
    if ($Result.Verified) {
        $Statistics.Verified++
    }
}


function Get-MigrationProgress {
    param([hashtable]$Statistics)
    $percent = 0
    if ($Statistics.Total -gt 0) {
        $percent = [int][Math]::Floor(
            ($Statistics.Processed / $Statistics.Total) * 100
        )
        $percent = [Math]::Min(100, $percent)
    }
    elseif ($Statistics.PreparationComplete) {
        $percent = 100
    }
    return [PSCustomObject]@{
        Percent = $percent
        Total = $Statistics.Total
        Processed = $Statistics.Processed
        Copied = $Statistics.Copied
        Moved = $Statistics.Moved
        Archived = $Statistics.Archived
        FolderCreated = $Statistics.FolderCreated
        Skipped = $Statistics.Skipped
        Failed = $Statistics.Failed
        Uncertain = $Statistics.Uncertain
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
        [bool]$Cancelled = $false
    )
    $Statistics.Cancelled = $Cancelled
    $Statistics.Finished = Get-Date
    $successful = (
        $Statistics.PreparationComplete -and
        -not $Cancelled -and
        $Statistics.Failed -eq 0 -and
        $Statistics.Uncertain -eq 0 -and
        $Statistics.Processed -eq $Statistics.Total -and
        $Statistics.Verified -eq $Statistics.Total
    )
    return [PSCustomObject]@{
        Total = $Statistics.Total
        Processed = $Statistics.Processed
        Copied = $Statistics.Copied
        Moved = $Statistics.Moved
        Archived = $Statistics.Archived
        FolderCreated = $Statistics.FolderCreated
        Skipped = $Statistics.Skipped
        Failed = $Statistics.Failed
        Uncertain = $Statistics.Uncertain
        Verified = $Statistics.Verified
        Remaining = [Math]::Max(
            0,
            ($Statistics.Total - $Statistics.Processed)
        )
        TotalSize = $Statistics.TotalSize
        CopiedSize = $Statistics.CopiedSize
        MovedSize = $Statistics.MovedSize
        ArchivedSize = $Statistics.ArchivedSize
        FailedSize = $Statistics.FailedSize
        Cancelled = $Cancelled
        PreparationComplete = $Statistics.PreparationComplete
        Started = $Statistics.Started
        Finished = $Statistics.Finished
        Duration = (
            $Statistics.Finished - $Statistics.Started
        )
        Successful = $successful
    }
}


# ==================================================
# MIGRATION PLAN EXECUTION
# ==================================================

function Invoke-MigrationPlan {
    param(
        $Namespace,
        $Session,
        [string]$WorkingStoreId,
        $Config,
        [string]$TemporaryDirectory,
        [scriptblock]$ProgressAction = $null,
        [scriptblock]$CancelAction = $null
    )
    if ($Session.Manifest.Status -ne 'Ready') {
        throw 'The migration session is not ready for execution.'
    }
    $plan = Read-MigrationPlan -Session $Session
    [void](Assert-OutlookDestinationAccount -Namespace $Namespace -StoreId $Session.Manifest.Destination.StoreId -Address $Session.Manifest.Destination.Address -AccountTypes $Config.outlook.account_types -AllowedTypes $Config.migration.destination_account_types -Profile $Session.Manifest.Destination.Profile -SourceStoreId $WorkingStoreId -SourcePath $Session.Manifest.Source.FilePath)
    foreach ($backup in @($Session.Manifest.Backups.Source, $Session.Manifest.Backups.Destination)) {
        if (-not (Test-MigrationBackup -Backup $backup)) {
            throw "Migration backup verification failed: $($backup.Path)"
        }
    }
    $statistics = New-MigrationStatistics
    $statistics.Total = @($plan.Operations).Count
    $statistics.PreparationComplete = $true
    $results = New-Object 'System.Collections.Generic.List[object]'
    $cancelled = $false
    $fatalError = $null
    foreach ($operation in $plan.Operations) {
        if ($null -ne $operation.Source) {
            $statistics.TotalSize += [long]$operation.Source.Size
        }
    }
    Set-MigrationManifestStatus -Session $Session -Status 'Running'
    try {
        foreach ($operation in $plan.Operations) {
            if ($null -ne $CancelAction -and (& $CancelAction)) {
                $cancelled = $true
                break
            }
            $result = Invoke-MigrationItem -Namespace $Namespace -Session $Session -Operation $operation -WorkingStoreId $WorkingStoreId -Config $Config -TemporaryDirectory $TemporaryDirectory
            $results.Add($result)
            Update-MigrationStatistics -Statistics $statistics -Result $result
            $progress = Get-MigrationProgress -Statistics $statistics
            if ($null -ne $ProgressAction) {
                & $ProgressAction $progress $result |
                    Out-Null
            }
            if ($result.Status -in @('Failed', 'Uncertain') -or
                $Session.Faulted) {
                $fatalError = $result.Error
                break
            }
        }
    }
    catch {
        $fatalError = $_.Exception.Message
    }
    $summary = Complete-MigrationStatistics -Statistics $statistics -Cancelled $cancelled
    $output = [PSCustomObject]@{
        Summary = $summary
        Operations = $results.ToArray()
        Analysis = $plan.Summary
        Error = $fatalError
        JournalAvailable = (-not $Session.Faulted)
    }
    if (-not $Session.Faulted) {
        Save-MigrationResults -Session $Session -Results $output
        if ($statistics.Uncertain -gt 0) {
            Set-MigrationManifestStatus -Session $Session -Status 'Interrupted' -ErrorMessage $fatalError
        }
        elseif ($cancelled) {
            Set-MigrationManifestStatus -Session $Session -Status 'Cancelled'
        }
        elseif ($null -ne $fatalError) {
            Set-MigrationManifestStatus -Session $Session -Status 'CompletedWithErrors' -ErrorMessage $fatalError
        }
        elseif ($summary.Successful) {
            Set-MigrationManifestStatus -Session $Session -Status 'Completed'
        }
        else {
            Set-MigrationManifestStatus -Session $Session -Status 'CompletedWithErrors'
        }
    }
    return $output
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
    'Get-EmailIdentifier'
    'Get-EmailFingerprint'
    'Get-MigrationItems'
    'Get-MigrationItemSnapshot'
    'New-MigrationMailboxIndex'
    'Get-MigrationMatches'
    'Get-MigrationFolderMapping'
    'Get-MigrationFolderKey'
    'Get-MigrationFolderRecordKey'
    'Get-MigrationFolderIndex'
    'New-MigrationFolderTarget'
    'Get-MigrationChildFolder'
    'Resolve-MigrationTarget'
    'Resolve-MigrationDestination'
    'New-MigrationPlan'
    'Assert-MigrationItemIdentity'
    'Get-MigrationVerifiedItem'
    'Copy-MigrationItem'
    'Move-MigrationItem'
    'Get-MigrationFolder'
    'New-MigrationDestinationBackup'
    'Assert-MigrationUnprotectedItem'
    'Assert-MigrationDestinationBackup'
    'Invoke-MigrationCreateFolder'
    'Invoke-MigrationEmailOperation'
    'Resolve-MigrationSourceItem'
    'Invoke-MigrationItem'
    'New-MigrationStatistics'
    'Update-MigrationStatistics'
    'Get-MigrationProgress'
    'Complete-MigrationStatistics'
    'Invoke-MigrationPlan'
)