#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================

# ==================================================
# MANIFEST PATH OPERATIONS
# ==================================================

function Resolve-ManifestDirectory {
    param([string]$Path)
    $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::DesktopDirectory)
    $expanded = [Environment]::ExpandEnvironmentVariables($Path.Trim().Replace('%DESKTOP%', $desktop))
    if ($expanded -match '%[^%]+%' -or $expanded -notmatch '^[a-zA-Z]:[\\/]') {
        throw 'The migration manifest requires an absolute local directory.'
    }
    $full = [IO.Path]::GetFullPath($expanded)
    $drive = New-Object System.IO.DriveInfo([IO.Path]::GetPathRoot($full))
    if ($drive.DriveType -ne [IO.DriveType]::Fixed) {
        throw 'The migration manifest must be stored on a fixed local drive.'
    }
    Assert-SafePath -Path $full
    return $full
}


function Get-ManifestPaths {
    param([string]$Directory, $Settings)
    $full = Resolve-ManifestDirectory -Path $Directory
    $names = @{
        Manifest = $Settings.manifest_filename
        Plan = $Settings.plan_filename
        Journal = $Settings.journal_filename
        Results = $Settings.results_filename
        Recovery = $Settings.recovery_filename
        Log = $Settings.log_filename
        Lock = 'Migration.lock'
    }
    $paths = @{ Directory = $full }
    $used = @{}
    foreach ($key in $names.Keys) {
        $name = [string]$names[$key]
        if ([string]::IsNullOrWhiteSpace($name) -or
            $name -in @('.', '..') -or
            $name -ne [IO.Path]::GetFileName($name) -or
            $name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0 -or
            $name.EndsWith('.') -or $name.EndsWith(' ')) {
            throw "Invalid manifest filename: $name"
        }
        if ($used.ContainsKey($name)) {
            throw 'Manifest filenames must be unique.'
        }
        $used[$name] = $true
        $paths[$key] = Join-Path $full $name
        Assert-SafePath -Path $paths[$key]
    }
    return [PSCustomObject]$paths
}


# ==================================================
# PERSISTENT JSON OPERATIONS
# ==================================================

function Write-ManifestJson {
    param([string]$Path, $Data, [switch]$CreateOnly)
    Assert-SafePath -Path $Path
    $temporary = "$Path.$([Guid]::NewGuid().ToString('N')).tmp"
    $stream = $null
    try {
        $json = ConvertTo-Json -InputObject $Data -Depth 50 -ErrorAction Stop
        $encoding = New-Object System.Text.UTF8Encoding($false, $true)
        $bytes = $encoding.GetBytes($json + [Environment]::NewLine)
        $stream = [IO.File]::Open($temporary, 'CreateNew', 'Write', 'None')
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
        $stream.Dispose()
        $stream = $null
        if ($CreateOnly -or -not [IO.File]::Exists($Path)) {
            [IO.File]::Move($temporary, $Path)
        }
        else {
            [IO.File]::Replace($temporary, $Path, $null)
        }
    }
    finally {
        if ($null -ne $stream) {
            $stream.Dispose()
        }
        if ([IO.File]::Exists($temporary)) {
            [IO.File]::Delete($temporary)
        }
    }
}


function Read-ManifestJson {
    param([string]$Path)
    Assert-SafePath -Path $Path
    $encoding = New-Object System.Text.UTF8Encoding($false, $true)
    $json = [IO.File]::ReadAllText($Path, $encoding)
    $data = ConvertFrom-Json -InputObject $json -ErrorAction Stop
    if ($null -eq $data) {
        throw "Invalid or empty manifest file: $Path"
    }
    return ,$data
}


# ==================================================
# MANIFEST SESSION OPERATIONS
# ==================================================

function New-ManifestSession {
    param($Paths, $Manifest, $Lock)
    return [PSCustomObject]@{
        MigrationId = $Manifest.MigrationId
        Paths = $Paths
        Manifest = $Manifest
        Lock = $Lock
        Sequence = [long]0
        Operations = @{}
        ApprovedOperations = @{}
        Faulted = $false
        Closed = $false
    }
}


function Assert-ManifestSession {
    param($Session)
    if ($null -eq $Session -or $Session.Closed -or
        $Session.Faulted -or $null -eq $Session.Lock -or
        -not $Session.Lock.CanWrite -or
        $Session.MigrationId -ne $Session.Manifest.MigrationId) {
        throw 'The migration manifest session is unavailable.'
    }
}


function New-MigrationManifest {
    param($Settings, $Source, $Destination, $Options)
    if ([int]$Settings.schema_version -ne 1) {
        throw 'Unsupported migration manifest schema version.'
    }
    if (-not $Source.Profile -or -not $Source.FilePath -or
        -not $Destination.Profile -or -not $Destination.Address -or
        -not $Destination.StoreId) {
        throw 'The migration source or destination is incomplete.'
    }
    $root = Resolve-ManifestDirectory -Path $Settings.location
    $id = '{0}-{1}' -f (Get-Date -Format $Settings.migration_id_format), [Guid]::NewGuid().ToString('N')
    if ($id -ne [IO.Path]::GetFileName($id) -or
        $id.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
        throw 'Invalid migration identifier.'
    }
    $directory = Join-Path $root $id
    $paths = Get-ManifestPaths -Directory $directory -Settings $Settings
    if ([IO.Directory]::Exists($directory)) {
        throw 'The migration directory already exists.'
    }
    [void][IO.Directory]::CreateDirectory($directory)
    $lock = $null
    try {
        $lock = [IO.File]::Open($paths.Lock, 'CreateNew', 'ReadWrite', 'None')
        $timestamp = [DateTime]::UtcNow.ToString('o')
        $manifest = [PSCustomObject]@{
            SchemaVersion = [int]$Settings.schema_version
            MigrationId = $id
            CreatedUtc = $timestamp
            UpdatedUtc = $timestamp
            Status = 'Created'
            Source = $Source
            Destination = $Destination
            Options = $Options
            Backups = [PSCustomObject]@{
                Source = $null
                Destination = $null
                Working = $null
            }
            Plan = [PSCustomObject]@{
                Saved = $false
                Approved = $false
                ApprovedUtc = $null
                Hash = $null
                OperationCount = 0
            }
            Results = [PSCustomObject]@{
                Saved = $false
                CompletedUtc = $null
            }
            Recovery = [PSCustomObject]@{
                Status = 'NotStarted'
                LastAttemptUtc = $null
                CompletedUtc = $null
            }
            Error = $null
        }
        Write-ManifestJson -Path $paths.Manifest -Data $manifest -CreateOnly
        $journal = [IO.File]::Open($paths.Journal, 'CreateNew', 'Write', 'Read')
        try {
            $journal.Flush($true)
        }
        finally {
            $journal.Dispose()
        }
        return (New-ManifestSession -Paths $paths -Manifest $manifest -Lock $lock)
    }
    catch {
        if ($null -ne $lock) {
            $lock.Dispose()
        }
        throw
    }
}


function Save-MigrationManifest {
    param($Session)
    Assert-ManifestSession -Session $Session
    try {
        $Session.Manifest.UpdatedUtc = [DateTime]::UtcNow.ToString('o')
        Write-ManifestJson -Path $Session.Paths.Manifest -Data $Session.Manifest
    }
    catch {
        $Session.Faulted = $true
        throw
    }
}


function Close-MigrationManifest {
    param($Session)
    if ($null -eq $Session -or $Session.Closed) {
        return
    }
    try {
        if ($null -ne $Session.Lock) {
            $Session.Lock.Dispose()
        }
    }
    finally {
        $Session.Lock = $null
        $Session.Closed = $true
    }
}


# ==================================================
# MIGRATION STATUS OPERATIONS
# ==================================================

function Set-MigrationManifestStatus {
    param($Session, [string]$Status, [string]$ErrorMessage = '')
    Assert-ManifestSession -Session $Session
    $current = $Session.Manifest.Status
    $transitions = @{
        Created = @('Analysed', 'Cancelled', 'Failed')
        Analysed = @('Approved', 'Cancelled', 'Failed')
        Approved = @('BackingUp', 'Cancelled', 'Failed')
        BackingUp = @('Ready', 'Cancelled', 'Failed', 'Interrupted')
        Ready = @('Running', 'Cancelled', 'Failed', 'Interrupted')
        Running = @('Completed', 'CompletedWithErrors', 'Cancelled', 'Failed', 'Interrupted')
        Completed = @()
        CompletedWithErrors = @()
        Cancelled = @()
        Failed = @()
        Interrupted = @()
    }
    if (-not $transitions.ContainsKey($current) -or
        ($Status -ne $current -and $Status -notin $transitions[$current])) {
        throw "Invalid migration status transition: $current -> $Status"
    }
    if ($Status -eq 'Ready') {
        if (-not $Session.Manifest.Plan.Approved) {
            throw 'The migration plan has not been approved.'
        }
        foreach ($type in @('Source', 'Destination', 'Working')) {
            $backup = $Session.Manifest.Backups.$type
            if ($null -eq $backup -or -not $backup.Verified) {
                throw "Required verified backup is missing: $type"
            }
        }
    }
    if ($Status -eq 'Completed') {
        if (-not $Session.Manifest.Results.Saved -or
            $Session.Operations.Count -ne $Session.Manifest.Plan.OperationCount) {
            throw 'The migration results are incomplete.'
        }
        foreach ($operation in $Session.Operations.Values) {
            if ($operation.Status -ne 'Completed') {
                throw 'The migration contains incomplete operations.'
            }
        }
    }
    $Session.Manifest.Status = $Status
    $Session.Manifest.Error = $ErrorMessage
    Save-MigrationManifest -Session $Session
}


# ==================================================
# MIGRATION BACKUP RECORDS
# ==================================================

function Set-MigrationManifestBackup {
    param(
        $Session,
        [ValidateSet('Source', 'Destination', 'Working')]
        [string]$Type,
        $Backup
    )
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -ne 'BackingUp') {
        throw 'Backup records can only be registered during backup preparation.'
    }
    if ($null -ne $Session.Manifest.Backups.$Type) {
        throw "A backup record already exists: $Type"
    }
    if ($null -eq $Backup -or -not $Backup.Verified -or
        $Backup.Algorithm -ne 'SHA256' -or
        $Backup.Hash -notmatch '^[a-fA-F0-9]{64}$' -or
        [long]$Backup.Length -le 0 -or
        -not $Backup.Path) {
        throw 'The backup verification record is incomplete.'
    }
    $path = [IO.Path]::GetFullPath([string]$Backup.Path)
    Assert-SafePath -Path $path
    if ([IO.Path]::GetExtension($path) -ne '.pst' -or
        -not [IO.File]::Exists($path)) {
        throw "Invalid backup PST: $path"
    }
    $file = Get-Item -LiteralPath $path -ErrorAction Stop
    if ([long]$file.Length -ne [long]$Backup.Length) {
        throw "Backup length has changed: $path"
    }
    if ($path -eq [IO.Path]::GetFullPath([string]$Session.Manifest.Source.FilePath)) {
        throw 'The original source PST cannot be registered as a backup.'
    }
    foreach ($property in $Session.Manifest.Backups.PSObject.Properties) {
        if ($null -ne $property.Value -and
            $path -eq [IO.Path]::GetFullPath([string]$property.Value.Path)) {
            throw 'Migration backup paths must be different.'
        }
    }
    $Session.Manifest.Backups.$Type = $Backup
    Save-MigrationManifest -Session $Session
}


# ==================================================
# MIGRATION PLAN OPERATIONS
# ==================================================

function New-MigrationOperation {
    param(
        [ValidateSet('CreateFolder', 'CopyEmail', 'MoveEmail', 'ArchiveEmail')]
        [string]$Type,
        $Source = $null,
        $Destination = $null,
        $Identity = $null,
        $Backup = $null,
        [string]$Description = ''
    )
    return [PSCustomObject]@{
        OperationId = [Guid]::NewGuid().ToString('N')
        Type = $Type
        Source = $Source
        Destination = $Destination
        Identity = $Identity
        Backup = $Backup
        Description = $Description
    }
}


function Get-MigrationPlanIndex {
    param($Operations)
    $index = @{}
    foreach ($operation in $Operations) {
        $id = [string]$operation.OperationId
        if (-not $id -or $index.ContainsKey($id) -or
            $operation.Type -notin @('CreateFolder', 'CopyEmail', 'MoveEmail', 'ArchiveEmail')) {
            throw "Invalid or duplicate migration operation: $id"
        }
        $index[$id] = ConvertTo-Json -InputObject $operation -Depth 50 -Compress -ErrorAction Stop
    }
    return $index
}


function Save-MigrationPlan {
    param($Session, [object[]]$Operations, $Summary)
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -ne 'Created' -or $Session.Manifest.Plan.Saved) {
        throw 'A migration plan has already been saved.'
    }
    [void](Get-MigrationPlanIndex -Operations $Operations)
    $plan = [PSCustomObject]@{
        SchemaVersion = $Session.Manifest.SchemaVersion
        MigrationId = $Session.MigrationId
        CreatedUtc = [DateTime]::UtcNow.ToString('o')
        Summary = $Summary
        Operations = @($Operations)
    }
    try {
        Write-ManifestJson -Path $Session.Paths.Plan -Data $plan -CreateOnly
        $hash = Get-FileHash -LiteralPath $Session.Paths.Plan -Algorithm SHA256 -ErrorAction Stop
        $Session.Manifest.Plan.Saved = $true
        $Session.Manifest.Plan.Hash = $hash.Hash
        $Session.Manifest.Plan.OperationCount = @($Operations).Count
        Set-MigrationManifestStatus -Session $Session -Status 'Analysed'
    }
    catch {
        $Session.Faulted = $true
        throw
    }
}


function Read-MigrationPlan {
    param($Session)
    if (-not $Session.Manifest.Plan.Saved) {
        throw 'No migration plan has been saved.'
    }
    Assert-SafePath -Path $Session.Paths.Plan
    $encoding = New-Object System.Text.UTF8Encoding($false, $true)
    $bytes = [IO.File]::ReadAllBytes($Session.Paths.Plan)
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $hash = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
    }
    finally {
        $sha.Dispose()
    }
    if ($hash -ne $Session.Manifest.Plan.Hash) {
        throw 'The saved migration plan has changed.'
    }
    $plan = ConvertFrom-Json -InputObject ($encoding.GetString($bytes)) -ErrorAction Stop
    if ($plan.MigrationId -ne $Session.MigrationId -or
        $plan.SchemaVersion -ne $Session.Manifest.SchemaVersion -or
        @($plan.Operations).Count -ne $Session.Manifest.Plan.OperationCount) {
        throw 'The migration plan does not match its manifest.'
    }
    return $plan
}


function Approve-MigrationPlan {
    param($Session)
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -ne 'Analysed') {
        throw 'The migration plan is not awaiting approval.'
    }
    $plan = Read-MigrationPlan -Session $Session
    $Session.ApprovedOperations = Get-MigrationPlanIndex -Operations $plan.Operations
    $Session.Manifest.Plan.Approved = $true
    $Session.Manifest.Plan.ApprovedUtc = [DateTime]::UtcNow.ToString('o')
    Set-MigrationManifestStatus -Session $Session -Status 'Approved'
}


# ==================================================
# JOURNAL STATE VALIDATION
# ==================================================

function Update-MigrationJournalState {
    param($Session, $Record, [switch]$ValidateOnly)
    $id = [string]$Record.OperationId
    if (-not $id -or
        $Record.MigrationId -ne $Session.MigrationId -or
        $Record.SchemaVersion -ne $Session.Manifest.SchemaVersion -or
        [long]$Record.Sequence -ne ([long]$Session.Sequence + 1)) {
        throw 'Invalid migration journal record identity or sequence.'
    }
    $state = $Session.Operations[$id]
    if ($Record.Status -eq 'Pending') {
        if ($null -ne $state -or
            -not $Session.Manifest.Plan.Approved -or
            -not $Session.ApprovedOperations.ContainsKey($id) -or
            $null -eq $Record.Data.Operation -or
            $null -eq $Record.Data.Before -or
            $Record.Data.Operation.OperationId -ne $id -or
            $Record.Data.Operation.Type -ne $Record.Type) {
            throw "Invalid pending migration operation: $id"
        }
        $json = ConvertTo-Json -InputObject $Record.Data.Operation -Depth 50 -Compress -ErrorAction Stop
        if ($json -cne $Session.ApprovedOperations[$id]) {
            throw "Migration operation differs from the approved plan: $id"
        }
        if (-not $ValidateOnly) {
            $Session.Operations[$id] = [PSCustomObject]@{
                OperationId = $id
                Type = $Record.Type
                Status = 'Pending'
                Operation = $Record.Data.Operation
                Before = $Record.Data.Before
                After = $null
                StartedSequence = $Record.Sequence
                CompletedSequence = $null
                UndoStatus = 'NotStarted'
                UndoBefore = $null
                UndoAfter = $null
                Error = $null
            }
        }
    }
    else {
        if ($null -eq $state -or $state.Type -ne $Record.Type) {
            throw "Journal operation could not be identified: $id"
        }
        switch ($Record.Status) {
            { $_ -in @('Completed', 'Failed', 'Uncertain') } {
                if ($state.Status -ne 'Pending') {
                    throw "Invalid migration operation transition: $id"
                }
                if ($Record.Status -eq 'Completed' -and
                    ($null -eq $Record.Data -or -not $Record.Data.Verified)) {
                    throw 'A completed operation requires verified resulting identity.'
                }
                if (-not $ValidateOnly) {
                    $state.Status = $Record.Status
                    $state.After = $Record.Data
                    $state.CompletedSequence = $Record.Sequence
                    $state.Error = $Record.Error
                }
            }
            'UndoPending' {
                if ($state.Status -ne 'Completed' -or
                    $state.UndoStatus -notin @('NotStarted', 'UndoFailed', 'UndoConflict') -or
                    $null -eq $Record.Data) {
                    throw "Invalid pending recovery operation: $id"
                }
                if (-not $ValidateOnly) {
                    $state.UndoStatus = 'UndoPending'
                    $state.UndoBefore = $Record.Data
                    $state.UndoAfter = $null
                }
            }
            { $_ -in @('Undone', 'UndoFailed', 'UndoUncertain') } {
                if ($state.UndoStatus -ne 'UndoPending') {
                    throw "Invalid recovery operation transition: $id"
                }
                if ($Record.Status -eq 'Undone' -and
                    ($null -eq $Record.Data -or -not $Record.Data.Verified)) {
                    throw 'A completed recovery operation requires verification.'
                }
                if (-not $ValidateOnly) {
                    $state.UndoStatus = $Record.Status
                    $state.UndoAfter = $Record.Data
                    $state.Error = $Record.Error
                }
            }
            'UndoConflict' {
                if ($state.Status -ne 'Completed' -or
                    $state.UndoStatus -notin @('NotStarted', 'UndoFailed', 'UndoConflict')) {
                    throw "Invalid recovery conflict: $id"
                }
                if (-not $ValidateOnly) {
                    $state.UndoStatus = 'UndoConflict'
                    $state.Error = $Record.Error
                }
            }
            default {
                throw "Unsupported journal status: $($Record.Status)"
            }
        }
    }
    if (-not $ValidateOnly) {
        $Session.Sequence = [long]$Record.Sequence
    }
}


# ==================================================
# PERSISTENT JOURNAL OPERATIONS
# ==================================================

function Write-MigrationJournal {
    param(
        $Session,
        [string]$OperationId,
        [string]$Type,
        [string]$Status,
        $Data = $null,
        [string]$ErrorMessage = ''
    )
    Assert-ManifestSession -Session $Session
    $record = [PSCustomObject]@{
        SchemaVersion = $Session.Manifest.SchemaVersion
        MigrationId = $Session.MigrationId
        Sequence = ([long]$Session.Sequence + 1)
        TimestampUtc = [DateTime]::UtcNow.ToString('o')
        OperationId = $OperationId
        Type = $Type
        Status = $Status
        Data = $Data
        Error = $ErrorMessage
    }
    Update-MigrationJournalState -Session $Session -Record $record -ValidateOnly
    $stream = $null
    try {
        Assert-SafePath -Path $Session.Paths.Journal
        $json = ConvertTo-Json -InputObject $record -Depth 50 -Compress -ErrorAction Stop
        $encoding = New-Object System.Text.UTF8Encoding($false, $true)
        $bytes = $encoding.GetBytes($json + "`n")
        $stream = [IO.File]::Open($Session.Paths.Journal, 'Open', 'Write', 'Read')
        [void]$stream.Seek(0, [IO.SeekOrigin]::End)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
        $stream.Dispose()
        $stream = $null
        Update-MigrationJournalState -Session $Session -Record $record
    }
    catch {
        $Session.Faulted = $true
        throw "Unable to persist migration journal. Mailbox modifications must stop. $($_.Exception.Message)"
    }
    finally {
        if ($null -ne $stream) {
            $stream.Dispose()
        }
    }
}


function Read-MigrationJournal {
    param($Session)
    Assert-ManifestSession -Session $Session
    Assert-SafePath -Path $Session.Paths.Journal
    $stream = $null
    $reader = $null
    try {
        $Session.Sequence = [long]0
        $Session.Operations = @{}
        $stream = [IO.File]::Open($Session.Paths.Journal, 'Open', 'Read', 'Read')
        if ($stream.Length -gt 0) {
            [void]$stream.Seek(-1, [IO.SeekOrigin]::End)
            if ($stream.ReadByte() -ne 10) {
                throw 'The migration journal contains an incomplete final record.'
            }
            [void]$stream.Seek(0, [IO.SeekOrigin]::Begin)
        }
        $encoding = New-Object System.Text.UTF8Encoding($false, $true)
        $reader = New-Object IO.StreamReader($stream, $encoding)
        while (-not $reader.EndOfStream) {
            $record = ConvertFrom-Json -InputObject $reader.ReadLine() -ErrorAction Stop
            Update-MigrationJournalState -Session $Session -Record $record
        }
    }
    catch {
        $Session.Faulted = $true
        throw
    }
    finally {
        if ($null -ne $reader) {
            $reader.Dispose()
        }
        elseif ($null -ne $stream) {
            $stream.Dispose()
        }
    }
}


# ==================================================
# MIGRATION OPERATION JOURNALLING
# ==================================================

function Start-MigrationOperation {
    param($Session, $Operation, $Before)
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -ne 'Running') {
        throw 'The migration is not running.'
    }
    $data = [PSCustomObject]@{
        Operation = $Operation
        Before = $Before
    }
    Write-MigrationJournal -Session $Session -OperationId $Operation.OperationId -Type $Operation.Type -Status 'Pending' -Data $data
    return $Operation.OperationId
}


function Complete-MigrationOperation {
    param(
        $Session,
        [string]$OperationId,
        [ValidateSet('Completed', 'Failed', 'Uncertain')]
        [string]$Status,
        $After = $null,
        [string]$ErrorMessage = ''
    )
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -ne 'Running' -or
        -not $Session.Operations.ContainsKey($OperationId)) {
        throw 'The migration operation is unavailable.'
    }
    $operation = $Session.Operations[$OperationId]
    Write-MigrationJournal -Session $Session -OperationId $OperationId -Type $operation.Type -Status $Status -Data $After -ErrorMessage $ErrorMessage
}


# ==================================================
# MANIFEST SESSION REOPENING
# ==================================================

function Open-MigrationManifest {
    param([string]$Directory, $Settings)
    $paths = Get-ManifestPaths -Directory $Directory -Settings $Settings
    if (-not [IO.Directory]::Exists($paths.Directory)) {
        throw 'The migration directory does not exist.'
    }
    $lock = $null
    try {
        $lock = [IO.File]::Open($paths.Lock, 'OpenOrCreate', 'ReadWrite', 'None')
        $manifest = Read-ManifestJson -Path $paths.Manifest
        if ([int]$manifest.SchemaVersion -ne 1 -or
            [int]$manifest.SchemaVersion -ne [int]$Settings.schema_version -or
            $manifest.MigrationId -ne [IO.Path]::GetFileName($paths.Directory)) {
            throw 'The migration manifest identity or schema is invalid.'
        }
        if ([IO.File]::Exists((Join-Path $paths.Directory 'RecoveryJournal.jsonl'))) {
            throw 'This migration uses a legacy recovery journal and requires the previous recovery implementation.'
        }
        $session = New-ManifestSession -Paths $paths -Manifest $manifest -Lock $lock
        if ($manifest.Plan.Saved) {
            $plan = Read-MigrationPlan -Session $session
            if ($manifest.Plan.Approved) {
                $session.ApprovedOperations = Get-MigrationPlanIndex -Operations $plan.Operations
            }
        }
        Read-MigrationJournal -Session $session
        if ($manifest.Status -in @('BackingUp', 'Ready', 'Running')) {
            Set-MigrationManifestStatus -Session $session -Status 'Interrupted' -ErrorMessage 'The previous migration did not finish normally.'
        }
        if ($manifest.Recovery.Status -eq 'Running') {
            $manifest.Recovery.Status = 'Interrupted'
            Save-MigrationManifest -Session $session
        }
        return $session
    }
    catch {
        if ($null -ne $lock) {
            $lock.Dispose()
        }
        throw
    }
}


# ==================================================
# MIGRATION OPERATION QUERIES
# ==================================================

function Get-MigrationOperations {
    param($Session)
    return ,@($Session.Operations.Values | Sort-Object -Property StartedSequence)
}


function Get-MigrationUndoOperations {
    param($Session)
    $operations = @(
        $Session.Operations.Values |
            Where-Object {
                $_.Status -eq 'Completed' -and
                $_.UndoStatus -in @('NotStarted', 'UndoFailed', 'UndoConflict')
            } |
            Sort-Object -Property CompletedSequence -Descending
    )
    return ,$operations
}


function Get-MigrationUncertainOperations {
    param($Session)
    $operations = @(
        $Session.Operations.Values |
            Where-Object {
                $_.Status -in @('Pending', 'Uncertain') -or
                $_.UndoStatus -in @('UndoPending', 'UndoUncertain')
            }
    )
    return ,$operations
}


# ==================================================
# RECOVERY STATUS OPERATIONS
# ==================================================

function Set-MigrationRecoveryStatus {
    param(
        $Session,
        [ValidateSet('Running', 'Completed', 'CompletedWithConflicts', 'Cancelled', 'Failed', 'Interrupted')]
        [string]$Status
    )
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Status -notin @('Completed', 'CompletedWithErrors', 'Cancelled', 'Failed', 'Interrupted')) {
        throw 'Recovery cannot begin until the migration has stopped.'
    }
    $current = $Session.Manifest.Recovery.Status
    if ($Status -eq 'Running') {
        if ($current -notin @('NotStarted', 'CompletedWithConflicts', 'Cancelled', 'Failed', 'Interrupted')) {
            throw "Recovery cannot start from status: $current"
        }
        $Session.Manifest.Recovery.LastAttemptUtc = [DateTime]::UtcNow.ToString('o')
        $Session.Manifest.Recovery.CompletedUtc = $null
    }
    elseif ($current -ne 'Running') {
        throw 'Recovery is not running.'
    }
    if ($Status -eq 'Completed') {
        $remaining = Get-MigrationUndoOperations -Session $Session
        $uncertain = Get-MigrationUncertainOperations -Session $Session
        if ($remaining.Count -gt 0 -or $uncertain.Count -gt 0) {
            throw 'Recovery contains unresolved operations.'
        }
        $Session.Manifest.Recovery.CompletedUtc = [DateTime]::UtcNow.ToString('o')
    }
    $Session.Manifest.Recovery.Status = $Status
    Save-MigrationManifest -Session $Session
}


# ==================================================
# RECOVERY OPERATION JOURNALLING
# ==================================================

function Start-MigrationUndoOperation {
    param($Session, [string]$OperationId, $Before)
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Recovery.Status -ne 'Running' -or
        -not $Session.Operations.ContainsKey($OperationId)) {
        throw 'The recovery operation is unavailable.'
    }
    $operation = $Session.Operations[$OperationId]
    Write-MigrationJournal -Session $Session -OperationId $OperationId -Type $operation.Type -Status 'UndoPending' -Data $Before
}


function Complete-MigrationUndoOperation {
    param(
        $Session,
        [string]$OperationId,
        [ValidateSet('Undone', 'UndoFailed', 'UndoUncertain')]
        [string]$Status,
        $After = $null,
        [string]$ErrorMessage = ''
    )
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Recovery.Status -ne 'Running' -or
        -not $Session.Operations.ContainsKey($OperationId)) {
        throw 'The recovery operation is unavailable.'
    }
    $operation = $Session.Operations[$OperationId]
    Write-MigrationJournal -Session $Session -OperationId $OperationId -Type $operation.Type -Status $Status -Data $After -ErrorMessage $ErrorMessage
}


function Set-MigrationUndoConflict {
    param($Session, [string]$OperationId, [string]$Reason)
    Assert-ManifestSession -Session $Session
    if ($Session.Manifest.Recovery.Status -ne 'Running' -or
        -not $Session.Operations.ContainsKey($OperationId)) {
        throw 'The recovery operation is unavailable.'
    }
    $operation = $Session.Operations[$OperationId]
    Write-MigrationJournal -Session $Session -OperationId $OperationId -Type $operation.Type -Status 'UndoConflict' -ErrorMessage $Reason
}


# ==================================================
# MIGRATION RESULTS
# ==================================================

function Save-MigrationResults {
    param($Session, $Results)
    Assert-ManifestSession -Session $Session
    $data = [PSCustomObject]@{
        SchemaVersion = $Session.Manifest.SchemaVersion
        MigrationId = $Session.MigrationId
        SavedUtc = [DateTime]::UtcNow.ToString('o')
        Results = $Results
    }
    try {
        Write-ManifestJson -Path $Session.Paths.Results -Data $data -CreateOnly
        $Session.Manifest.Results.Saved = $true
        $Session.Manifest.Results.CompletedUtc = $data.SavedUtc
        Save-MigrationManifest -Session $Session
    }
    catch {
        $Session.Faulted = $true
        throw
    }
}


function Save-MigrationRecoveryResults {
    param($Session, $Results)
    Assert-ManifestSession -Session $Session
    $attempts = @()
    try {
        if ([IO.File]::Exists($Session.Paths.Recovery)) {
            $existing = Read-ManifestJson -Path $Session.Paths.Recovery
            if ($existing.MigrationId -ne $Session.MigrationId -or
                $existing.SchemaVersion -ne $Session.Manifest.SchemaVersion) {
                throw 'Recovery results do not match the migration manifest.'
            }
            $attempts = @($existing.Attempts)
        }
        $attempts += [PSCustomObject]@{
            AttemptId = [Guid]::NewGuid().ToString('N')
            SavedUtc = [DateTime]::UtcNow.ToString('o')
            Results = $Results
        }
        $data = [PSCustomObject]@{
            SchemaVersion = $Session.Manifest.SchemaVersion
            MigrationId = $Session.MigrationId
            Attempts = $attempts
        }
        Write-ManifestJson -Path $Session.Paths.Recovery -Data $data
    }
    catch {
        $Session.Faulted = $true
        throw
    }
}


# ==================================================
# MIGRATION HISTORY
# ==================================================

function Get-MigrationHistory {
    param($Settings)
    $root = Resolve-ManifestDirectory -Path $Settings.location
    $history = New-Object 'System.Collections.Generic.List[object]'
    if (-not [IO.Directory]::Exists($root)) {
        return ,@()
    }
    foreach ($directory in (Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction Stop)) {
        $entry = [PSCustomObject]@{
            MigrationId = $directory.Name
            Directory = $directory.FullName
            CreatedUtc = $directory.CreationTimeUtc.ToString('o')
            UpdatedUtc = $directory.LastWriteTimeUtc.ToString('o')
            SourceProfile = $null
            SourcePath = $null
            DestinationProfile = $null
            DestinationAddress = $null
            Status = 'Unavailable'
            RecoveryStatus = 'Unavailable'
            OperationCount = 0
            Valid = $false
            Error = $null
        }
        try {
            $paths = Get-ManifestPaths -Directory $directory.FullName -Settings $Settings
            $manifest = Read-ManifestJson -Path $paths.Manifest
            if ($manifest.MigrationId -ne $directory.Name -or
                $manifest.SchemaVersion -ne $Settings.schema_version) {
                throw 'Invalid migration manifest identity or schema.'
            }
            $entry.CreatedUtc = $manifest.CreatedUtc
            $entry.UpdatedUtc = $manifest.UpdatedUtc
            $entry.SourceProfile = $manifest.Source.Profile
            $entry.SourcePath = $manifest.Source.FilePath
            $entry.DestinationProfile = $manifest.Destination.Profile
            $entry.DestinationAddress = $manifest.Destination.Address
            $entry.Status = $manifest.Status
            $entry.RecoveryStatus = $manifest.Recovery.Status
            $entry.OperationCount = $manifest.Plan.OperationCount
            $entry.Valid = $true
            if ([IO.File]::Exists((Join-Path $directory.FullName 'RecoveryJournal.jsonl'))) {
                $entry.Valid = $false
                $entry.Error = 'Legacy recovery journal requires the previous recovery implementation.'
            }
        }
        catch {
            $entry.Error = $_.Exception.Message
        }
        $history.Add($entry)
    }
    return ,@($history | Sort-Object -Property CreatedUtc -Descending)
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Resolve-ManifestDirectory'
    'Get-ManifestPaths'
    'New-MigrationManifest'
    'Open-MigrationManifest'
    'Close-MigrationManifest'
    'Set-MigrationManifestStatus'
    'Set-MigrationManifestBackup'
    'New-MigrationOperation'
    'Save-MigrationPlan'
    'Read-MigrationPlan'
    'Approve-MigrationPlan'
    'Start-MigrationOperation'
    'Complete-MigrationOperation'
    'Get-MigrationOperations'
    'Get-MigrationUndoOperations'
    'Get-MigrationUncertainOperations'
    'Set-MigrationRecoveryStatus'
    'Start-MigrationUndoOperation'
    'Complete-MigrationUndoOperation'
    'Set-MigrationUndoConflict'
    'Save-MigrationResults'
    'Save-MigrationRecoveryResults'
    'Get-MigrationHistory'
)