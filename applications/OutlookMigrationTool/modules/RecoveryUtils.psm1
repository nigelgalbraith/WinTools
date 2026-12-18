#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================

# ==================================================
# RECOVERY VALIDATION
# ==================================================

function Assert-RecoveryMailbox {
    param($Namespace, $Manifest, $Config)
    $destination = $Manifest.Destination
    if ($null -eq $destination -or -not $destination.StoreId -or -not $destination.Address) {
        throw 'The migration manifest has no valid destination mailbox.'
    }
    if ([string]$Namespace.CurrentProfileName -ne $destination.Profile) {
        throw 'The active Outlook profile does not match the migration profile.'
    }
    [void](Assert-OutlookDestinationAccount -Namespace $Namespace -StoreId $destination.StoreId -Address $destination.Address -AccountTypes $Config.outlook.account_types -AllowedTypes $Config.migration.destination_account_types -Profile $destination.Profile)
}


function Assert-RecoveryOperation {
    param($Operation, [string]$StoreId)
    if ($Operation.Type -notin @('CopyEmail', 'MoveEmail', 'ArchiveEmail', 'CreateFolder')) {
        throw "Unsupported recovery operation: $($Operation.Type)"
    }
    if (-not $Operation.OperationId -or $Operation.Destination.StoreId -ne $StoreId) {
        throw 'The recovery operation references an invalid mailbox or operation.'
    }
    if ($Operation.Type -in @('MoveEmail', 'ArchiveEmail') -and $Operation.Source.StoreId -ne $StoreId) {
        throw 'The original email belongs to an unexpected mailbox.'
    }
}


# ==================================================
# RECOVERY EMAIL RESOLUTION
# ==================================================

function Get-RecoveryEmail {
    param($Namespace, $Identity, $Expected, $Config, [string]$TemporaryDirectory)
    if (-not $Identity.EntryId -or -not $Identity.StoreId -or -not $Identity.FolderEntryId) {
        throw 'The recovery email identity is incomplete.'
    }
    $item = $null
    try {
        $item = Get-OutlookItem -Namespace $Namespace -EntryId $Identity.EntryId -StoreId $Identity.StoreId -FolderEntryId $Identity.FolderEntryId -MailItemClass $Config.outlook.mail_item_class
        [void](Assert-MigrationItemIdentity -Item $item -Expected $Expected -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory)
        $result = $item
        $item = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $item
    }
}


function Find-RecoveryEmails {
    param($Folder, $Expected, $Config, [string]$TemporaryDirectory)
    $matches = New-Object 'System.Collections.Generic.List[object]'
    $items = $null
    try {
        $items = $Folder.Items
        $total = $items.Count
        for ($index = 1; $index -le $total; $index++) {
            $item = $null
            try {
                $item = $items.Item($index)
                if ([int]$item.Class -ne $Config.outlook.mail_item_class) {
                    continue
                }
                $identifier = Get-EmailIdentifier -Item $item -MessageIdProperty $Config.outlook.message_id_property
                if ($identifier -cne $Expected.MessageId) {
                    continue
                }
                $fingerprint = Get-EmailFingerprint -Item $item -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory
                if ($fingerprint.ContentHash -ne $Expected.ContentHash -or $fingerprint.AttachmentCount -ne $Expected.AttachmentCount) {
                    continue
                }
                $identity = Get-OutlookItemIdentity -Item $item -ExpectedStoreId ([string]$Folder.StoreID) -MailItemClass $Config.outlook.mail_item_class
                $matches.Add($identity)
            }
            finally {
                Release-OutlookObject -Object $item
            }
        }
        if ($items.Count -ne $total) {
            throw 'The folder changed during recovery analysis.'
        }
        return ,$matches
    }
    finally {
        Release-OutlookObject -Object $items
    }
}


# ==================================================
# RECOVERY FOLDER RESOLUTION
# ==================================================

function Get-RecoveryFolderTarget {
    param([string]$StoreId, [string]$MigrationId)
    if (-not $StoreId -or $MigrationId -notmatch '^[a-zA-Z0-9_-]+$') {
        throw 'The recovery folder identity is invalid.'
    }
    return New-MigrationFolderTarget -StoreId $StoreId -DefaultFolder '' -DefaultFolderType $null -Path @('Migration Recovery', $MigrationId)
}


function Get-RecoveryOriginalFolder {
    param($Namespace, $Operation, $Config)
    $folder = $null
    try {
        $folder = Get-OutlookFolder -Namespace $Namespace -EntryId $Operation.Source.FolderEntryId -StoreId $Operation.Source.StoreId
        if ([int]$folder.DefaultItemType -ne $Config.outlook.mail_folder_item_type) {
            throw 'The original folder is not a mail folder.'
        }
        if ([string]$folder.FolderPath -ne [string]$Operation.Source.FolderPath) {
            throw 'The original folder has been renamed or moved.'
        }
        $result = $folder
        $folder = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $folder
    }
}


function Get-RecoveryCreatedFolder {
    param($Namespace, $Operation, $After, $Config)
    $folder = $null
    $parent = $null
    try {
        if (-not $After.Verified -or -not $After.EntryId -or -not $After.ParentEntryId -or $After.StoreId -ne $Operation.Destination.StoreId) {
            throw 'The migration-created folder identity is incomplete.'
        }
        $folder = Get-OutlookFolder -Namespace $Namespace -EntryId $After.EntryId -StoreId $After.StoreId
        $parent = $folder.Parent
        if ([string]$folder.StoreID -ne $After.StoreId -or [string]$folder.EntryID -ne $After.EntryId -or [string]$folder.FolderPath -ne $After.FolderPath -or [string]$parent.EntryID -ne $After.ParentEntryId -or [int]$folder.DefaultItemType -ne $Config.outlook.mail_folder_item_type) {
            throw 'The migration-created folder identity has changed.'
        }
        $result = $folder
        $folder = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $parent
        Release-OutlookObject -Object $folder
    }
}


# ==================================================
# RECOVERY FOLDER CREATION
# ==================================================

function New-RecoveryFolder {
    param($Namespace, $Target, $Config, $Session, [string]$OperationId)
    if ($null -eq $Session -or -not $Session.Operations.ContainsKey($OperationId) -or $Session.Operations[$OperationId].UndoStatus -ne 'UndoPending') {
        throw 'Recovery folder creation requires a pending journal operation.'
    }
    $expectedTarget = Get-RecoveryFolderTarget -StoreId $Session.Manifest.Destination.StoreId -MigrationId $Session.MigrationId
    if ($Target.StoreId -ne $expectedTarget.StoreId -or $Target.Key -ne $expectedTarget.Key) {
        throw 'Unexpected recovery folder target.'
    }
    $folder = $null
    $child = $null
    $children = $null
    try {
        $folder = Get-OutlookRootFolder -Namespace $Namespace -StoreId $Target.StoreId
        foreach ($name in @($Target.Path)) {
            if ([string]::IsNullOrWhiteSpace($name) -or $name -in @('.', '..') -or $name -match '[\\/]') {
                throw 'Invalid recovery folder name.'
            }
            $child = Get-TreeChildFolder -Parent $folder -Name $name -StoreId $Target.StoreId
            if ($null -eq $child) {
                $children = $folder.Folders
                $child = $children.Add($name, 6)
                Release-OutlookObject -Object $children
                $children = $null
            }
            if ($null -eq $child -or [string]$child.StoreID -ne $Target.StoreId -or [string]$child.Name -ne $name -or [int]$child.DefaultItemType -ne $Config.outlook.mail_folder_item_type) {
                throw 'The recovery folder could not be verified.'
            }
            Release-OutlookObject -Object $folder
            $folder = $child
            $child = $null
        }
        $result = $folder
        $folder = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $children
        Release-OutlookObject -Object $child
        Release-OutlookObject -Object $folder
    }
}


# ==================================================
# RECOVERY PLAN
# ==================================================

function New-RecoveryPlan {
    param(
        $Namespace,
        $Session,
        $Config,
        [string]$TemporaryDirectory,
        [scriptblock]$ProgressAction = $null,
        [scriptblock]$CancelAction = $null
    )
    Assert-RecoveryMailbox -Namespace $Namespace -Manifest $Session.Manifest -Config $Config
    if ($Session.Faulted -or $Session.Closed -or $Session.Manifest.Status -notin @('Completed', 'CompletedWithErrors', 'Cancelled', 'Failed', 'Interrupted')) {
        throw 'The migration is unavailable for recovery.'
    }
    $migrationPlan = Read-MigrationPlan -Session $Session
    $operations = @($migrationPlan.Operations | Sort-Object -Property @{Expression = { if ($Session.Operations.ContainsKey($_.OperationId)) { $Session.Operations[$_.OperationId].StartedSequence } else { -1 } }} -Descending)
    $entries = New-Object 'System.Collections.Generic.List[object]'
    $summary = [ordered]@{
        RestoreEmail = 0
        RecoverCopy = 0
        RemoveFolder = 0
        AlreadyRecovered = 0
        NotExecuted = 0
        Conflict = 0
        Uncertain = 0
        Retry = 0
        Total = 0
    }
    $position = 0
    foreach ($operation in $operations) {
        if ($null -ne $CancelAction -and (& $CancelAction)) {
            throw [OperationCanceledException]::new('Recovery analysis cancelled.')
        }
        Assert-RecoveryOperation -Operation $operation -StoreId $Session.Manifest.Destination.StoreId
        $position++
        $decision = 'NotExecuted'
        $reason = 'The migration operation was not executed.'
        $after = $null
        $record = $Session.Operations[$operation.OperationId]
        if ($null -ne $record) {
            if ($record.UndoStatus -eq 'Undone') {
                $decision = 'AlreadyRecovered'
                $reason = 'The operation has already been recovered.'
            }
            elseif ($record.Status -in @('Pending', 'Uncertain') -or $record.UndoStatus -in @('UndoPending', 'UndoUncertain')) {
                $decision = 'Uncertain'
                $reason = 'An interrupted operation requires reconciliation.'
                if ($record.Status -eq 'Completed' -and $record.UndoStatus -eq 'UndoPending') {
                    $resolution = Resolve-RecoveryInterruption -Namespace $Namespace -Session $Session -OperationId $operation.OperationId -Config $Config -TemporaryDirectory $TemporaryDirectory
                    if ($resolution -eq 'Retry') {
                        $decision = 'Retry'
                        $reason = 'The original state is verified; close the pending attempt before retrying.'
                        $after = $record.After
                    }
                }
            }
            elseif ($record.Status -eq 'Completed') {
                $after = $record.After
                if ($null -eq $after -or -not $after.Verified) {
                   $decision = 'Uncertain'
                    $reason = 'The migration result could not be verified.'
                }
                else {
                    $item = $null
                    $folder = $null
                    try {
                        if ($operation.Type -eq 'CreateFolder') {
                            $folder = Get-RecoveryCreatedFolder -Namespace $Namespace -Operation $operation -After $after -Config $Config
                            $decision = 'RemoveFolder'
                            $reason = 'Remove the migration-created folder if empty after recovery.'
                        }
                        else {
                            $item = Get-RecoveryEmail -Namespace $Namespace -Identity $after -Expected $operation.Identity -Config $Config -TemporaryDirectory $TemporaryDirectory
                            if ($operation.Type -eq 'CopyEmail') {
                                $decision = 'RecoverCopy'
                                $reason = 'Move the migrated copy into the recovery folder.'
                            }
                            else {
                                $folder = Get-RecoveryOriginalFolder -Namespace $Namespace -Operation $operation -Config $Config
                                $decision = 'RestoreEmail'
                                $reason = 'Return the email to its original folder.'
                            }
                        }
                    }
                    catch {
                        $decision = 'Conflict'
                        $reason = $_.Exception.Message
                    }
                    finally {
                        Release-OutlookObject -Object $item
                        Release-OutlookObject -Object $folder
                    }
                }
            }
        }
        $summary[$decision]++
        $entries.Add([PSCustomObject]@{
            OperationId = $operation.OperationId
            Type = $operation.Type
            Decision = $decision
            Reason = $reason
            Operation = $operation
            After = $after
        })
        if ($null -ne $ProgressAction) {
            & $ProgressAction $position $operations.Count | Out-Null
        }
    }
    $summary.Total = $entries.Count
    return [PSCustomObject]@{
        MigrationId = $Session.MigrationId
        StoreId = $Session.Manifest.Destination.StoreId
        CreatedUtc = [DateTime]::UtcNow.ToString('o')
        JournalSequence = $Session.Sequence
        Entries = $entries.ToArray()
        Summary = [PSCustomObject]$summary
    }
}


# ==================================================
# RECOVERY EMAIL MOVEMENT
# ==================================================

function Move-RecoveryEmail {
    param(
        $Item,
        $Destination,
        $Operation,
        $Config,
        [string]$TemporaryDirectory
    )
    $storeId = [string]$Operation.Destination.StoreId
    Assert-RecoveryOperation -Operation $Operation -StoreId $storeId
    $identity = Get-OutlookItemIdentity -Item $Item -ExpectedStoreId $storeId -MailItemClass $Config.outlook.mail_item_class
    $target = Get-OutlookFolderIdentity -Folder $Destination -ExpectedStoreId $storeId
    if ($identity.FolderEntryId -eq $target.EntryId) {
        throw 'The email is already in the recovery destination.'
    }
    if ([int]$Destination.DefaultItemType -ne $Config.outlook.mail_folder_item_type) {
        throw 'The recovery destination is not a mail folder.'
    }
    return Move-MigrationItem -Item $Item -Destination $Destination -StoreId $storeId -Expected $Operation.Identity -MessageIdProperty $Config.outlook.message_id_property -TemporaryDirectory $TemporaryDirectory
}


# ==================================================
# RECOVERY FOLDER CLEANUP
# ==================================================

function Remove-RecoveryFolder {
    param($Namespace, $Operation, $After, $Config)
    $folder = $null
    $parent = $null
    $items = $null
    $children = $null
    $deletedItems = $null
    $remaining = $null
    try {
        $folder = Get-RecoveryCreatedFolder -Namespace $Namespace -Operation $Operation -After $After -Config $Config
        $parent = $folder.Parent
        $items = $folder.Items
        $children = $folder.Folders
        if ($items.Count -gt 0 -or $children.Count -gt 0) {
            return [PSCustomObject]@{
                OriginalPath = $After.FolderPath
                Removed = $false
                Retained = $true
                Verified = $false
                Reason = 'The folder is not empty and has been retained.'
            }
        }
        $deletedItems = Get-OutlookDefaultFolder -Namespace $Namespace -StoreId $After.StoreId -FolderType $Config.outlook.default_folders.deleted_items
        $deletedPath = [string]$deletedItems.FolderPath
        $folderPath = [string]$folder.FolderPath
        if ($folderPath -eq $deletedPath -or $folderPath.StartsWith($deletedPath.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
            throw 'A folder inside Deleted Items cannot be removed safely.'
        }
        $name = [string]$folder.Name
        if ($items.Count -ne 0 -or $children.Count -ne 0) {
            throw 'The folder changed immediately before cleanup.'
        }
        [void]$folder.MoveTo($deletedItems)
        $remaining = Get-TreeChildFolder -Parent $parent -Name $name -StoreId $After.StoreId
        if ($null -ne $remaining) {
            throw 'Folder removal could not be verified.'
        }
        return [PSCustomObject]@{
            OriginalPath = $folderPath
            Removed = $true
            Retained = $false
            Verified = $true
            Reason = ''
        }
    }
    finally {
        Release-OutlookObject -Object $remaining
        Release-OutlookObject -Object $deletedItems
        Release-OutlookObject -Object $children
        Release-OutlookObject -Object $items
        Release-OutlookObject -Object $parent
        Release-OutlookObject -Object $folder
    }
}


# ==================================================
# INTERRUPTED RECOVERY ANALYSIS
# ==================================================

function Resolve-RecoveryInterruption {
    param(
        $Namespace,
        $Session,
        [string]$OperationId,
        $Config,
        [string]$TemporaryDirectory
    )
    Assert-RecoveryMailbox -Namespace $Namespace -Manifest $Session.Manifest -Config $Config
    $record = $Session.Operations[$OperationId]
    if ($null -eq $record) {
        throw 'The recovery operation was not found.'
    }
    if ($record.Status -in @('Pending', 'Uncertain')) {
        return 'ManualReview'
    }
    if ($record.UndoStatus -notin @('UndoPending', 'UndoUncertain')) {
        throw 'The recovery operation is not interrupted.'
    }
    $before = $record.UndoBefore
    if ($null -eq $before) {
        return 'ManualReview'
    }
    $item = $null
    $destination = $null
    $folder = $null
    try {
        if ($record.Type -eq 'CreateFolder') {
            $folder = Get-RecoveryCreatedFolder -Namespace $Namespace -Operation $record.Operation -After $record.After -Config $Config
            if ($null -ne $folder) {
                return 'Retry'
            }
            return 'ManualReview'
        }
        if ($record.Type -notin @('CopyEmail', 'MoveEmail', 'ArchiveEmail')) {
            return 'ManualReview'
        }
        $item = Get-RecoveryEmail -Namespace $Namespace -Identity $before.Item -Expected $record.Operation.Identity -Config $Config -TemporaryDirectory $TemporaryDirectory
        if ($before.Destination.EntryId) {
            $destination = Get-OutlookFolder -Namespace $Namespace -EntryId $before.Destination.EntryId -StoreId $before.Destination.StoreId
        }
        elseif ($record.Type -eq 'CopyEmail' -and $before.Target) {
            $destination = Resolve-MigrationTarget -Namespace $Namespace -Target $before.Target -AllowMissing
            if ($null -eq $destination) { return 'Retry' }
        }
        else { return 'ManualReview' }
        $matches = Find-RecoveryEmails -Folder $destination -Expected $record.Operation.Identity -Config $Config -TemporaryDirectory $TemporaryDirectory
        if ($null -ne $item -and $matches.Count -eq 0) {
            return 'Retry'
        }
        return 'ManualReview'
    }
    catch {
        return 'ManualReview'
    }
    finally {
        Release-OutlookObject -Object $folder
        Release-OutlookObject -Object $destination
        Release-OutlookObject -Object $item
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

function Invoke-RecoveryOperation {
    param($Namespace, $Session, $Entry, $Config, [string]$TemporaryDirectory)
    Assert-RecoveryMailbox -Namespace $Namespace -Manifest $Session.Manifest -Config $Config
    $id = [string]$Entry.OperationId
    $record = $Session.Operations[$id]
    if ($null -eq $record -or $record.Status -ne 'Completed') { throw 'Recovery operation is unavailable.' }
    $operation = $record.Operation
    $after = $record.After
    Assert-RecoveryOperation -Operation $operation -StoreId $Session.Manifest.Destination.StoreId
    if ($record.UndoStatus -eq 'UndoPending') {
        if ((Resolve-RecoveryInterruption -Namespace $Namespace -Session $Session -OperationId $id -Config $Config -TemporaryDirectory $TemporaryDirectory) -ne 'Retry') { throw 'Interrupted recovery requires manual review.' }
        Complete-MigrationUndoOperation -Session $Session -OperationId $id -Status 'UndoFailed' -ErrorMessage 'Original state verified after interruption.'
    }
    if ($record.UndoStatus -notin @('NotStarted', 'UndoFailed', 'UndoConflict')) { throw 'Recovery operation cannot be retried.' }
    $item = $null
    $folder = $null
    $target = $null
    $pending = $false
    $mutation = $false
    try {
        if ($operation.Type -eq 'CreateFolder') {
            $folder = Get-RecoveryCreatedFolder -Namespace $Namespace -Operation $operation -After $after -Config $Config
            $before = @{ Folder = $after }
        }
        else {
            $item = Get-RecoveryEmail -Namespace $Namespace -Identity $after -Expected $operation.Identity -Config $Config -TemporaryDirectory $TemporaryDirectory
            if ($operation.Type -eq 'CopyEmail') {
                $target = Get-RecoveryFolderTarget -StoreId $Session.Manifest.Destination.StoreId -MigrationId $Session.MigrationId
                $before = @{ Item = $after; Target = $target }
            }
            else {
                $folder = Get-RecoveryOriginalFolder -Namespace $Namespace -Operation $operation -Config $Config
                $before = @{ Item = $after; Destination = (Get-OutlookFolderIdentity -Folder $folder -ExpectedStoreId $operation.Destination.StoreId) }
            }
        }
        Start-MigrationUndoOperation -Session $Session -OperationId $id -Before $before
        $pending = $true
        $mutation = $true
        if ($operation.Type -eq 'CreateFolder') {
            Release-OutlookObject -Object $folder
            $folder = $null
            $result = Remove-RecoveryFolder -Namespace $Namespace -Operation $operation -After $after -Config $Config
            if ($result.Retained) {
                Complete-MigrationUndoOperation -Session $Session -OperationId $id -Status 'UndoFailed' -After $result -ErrorMessage $result.Reason
                return $result
            }
        }
        else {
            if ($operation.Type -eq 'CopyEmail') {
                $folder = New-RecoveryFolder -Namespace $Namespace -Target $target -Config $Config -Session $Session -OperationId $id
            }
            $result = Move-RecoveryEmail -Item $item -Destination $folder -Operation $operation -Config $Config -TemporaryDirectory $TemporaryDirectory
        }
        Complete-MigrationUndoOperation -Session $Session -OperationId $id -Status 'Undone' -After $result
        return $result
    }
    catch {
        $message = $_.Exception.Message
        if (-not $Session.Faulted) {
            if ($pending -and $record.UndoStatus -eq 'UndoPending') {
                $status = if ($mutation) { 'UndoUncertain' } else { 'UndoFailed' }
                Complete-MigrationUndoOperation -Session $Session -OperationId $id -Status $status -ErrorMessage $message
            }
            elseif (-not $pending -and $record.UndoStatus -in @('NotStarted', 'UndoFailed', 'UndoConflict')) {
                Set-MigrationUndoConflict -Session $Session -OperationId $id -Reason $message
            }
        }
        throw
    }
    finally {
        Release-OutlookObject -Object $folder
        Release-OutlookObject -Object $item
    }
}


Export-ModuleMember -Function @(
    'Invoke-RecoveryOperation'
    'Assert-RecoveryMailbox'
    'Assert-RecoveryOperation'
    'Get-RecoveryEmail'
    'Find-RecoveryEmails'
    'Get-RecoveryFolderTarget'
    'Get-RecoveryOriginalFolder'
    'Get-RecoveryCreatedFolder'
    'New-RecoveryFolder'
    'New-RecoveryPlan'
    'Move-RecoveryEmail'
    'Remove-RecoveryFolder'
    'Resolve-RecoveryInterruption'
)