#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================

# ==================================================
# OUTLOOK PROFILE OPERATIONS
# ==================================================

function Get-OutlookProfiles {
    param([string[]]$RegistryPath)
    $profiles = New-Object 'System.Collections.Generic.List[string]'
    foreach ($path in $RegistryPath) {
        if (Test-Path -LiteralPath $path) {
            foreach ($profile in Get-ChildItem -LiteralPath $path -ErrorAction Stop) {
                if ($profile.PSChildName -notin $profiles) {
                    $profiles.Add($profile.PSChildName)
                }
            }
        }
    }
    return ,$profiles
}


function Get-OutlookExecutable {
    param([string]$Executable)
    $paths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
    )
    foreach ($path in $paths) {
        if (Test-Path -LiteralPath $path) {
            $key = Get-Item -LiteralPath $path -ErrorAction Stop
            $file = [Environment]::ExpandEnvironmentVariables([string]$key.GetValue('')).Trim('"')
            if ([IO.File]::Exists($file)) {
                return $file
            }
        }
    }
    foreach ($command in @(Get-Command -Name $Executable -CommandType Application -ErrorAction SilentlyContinue)) {
        if ([IO.File]::Exists($command.Source)) {
            return $command.Source
        }
    }
    throw 'Classic Microsoft Outlook could not be located.'
}


function New-OutlookProfile {
    param([string]$OutlookPath, [string]$Arguments)
    if (-not [IO.File]::Exists($OutlookPath)) {
        throw "Outlook executable not found: $OutlookPath"
    }
    Start-Process -FilePath $OutlookPath -ArgumentList $Arguments -ErrorAction Stop
}


# ==================================================
# OUTLOOK PROCESS OPERATIONS
# ==================================================

function Test-OutlookRunning {
    param([string]$ProcessName)
    return (@(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue).Count -gt 0)
}


function Wait-OutlookShutdown {
    param([string]$ProcessName, [int]$TimeoutSeconds, [int]$PollIntervalMs)
    if ($TimeoutSeconds -le 0 -or $PollIntervalMs -le 0) {
        throw 'Invalid Outlook shutdown timeout or polling interval.'
    }
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while (Test-OutlookRunning -ProcessName $ProcessName) {
        if ([DateTime]::UtcNow -ge $deadline) {
            throw 'Outlook has not closed. Close Outlook manually before continuing.'
        }
        Start-Sleep -Milliseconds $PollIntervalMs
    }
}


function Start-OutlookProfile {
    param([string]$OutlookPath, [string]$Profile, [string]$ProcessName)
    if (-not [IO.File]::Exists($OutlookPath)) {
        throw "Outlook executable not found: $OutlookPath"
    }
    if ([string]::IsNullOrWhiteSpace($Profile) -or $Profile.Contains('"')) {
        throw 'An invalid Outlook profile has been selected.'
    }
    if (Test-OutlookRunning -ProcessName $ProcessName) {
        throw 'Close the current Outlook profile before opening another profile.'
    }
    Start-Process -FilePath $OutlookPath -ArgumentList ('/profile "{0}"' -f $Profile) -ErrorAction Stop
}


# ==================================================
# OUTLOOK CONNECTION OPERATIONS
# ==================================================

function Release-OutlookObject {
    param($Object)
    if ($null -ne $Object -and [Runtime.InteropServices.Marshal]::IsComObject($Object)) {
        try {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($Object)
        }
        catch [Runtime.InteropServices.InvalidComObjectException] {
        }
    }
}


function Connect-Outlook {
    param(
        [string]$Profile,
        [string]$ComObject = 'Outlook.Application',
        [string]$NamespaceName = 'MAPI'
    )
    $outlook = $null
    $namespace = $null
    try {
        $outlook = [Runtime.InteropServices.Marshal]::GetActiveObject($ComObject)
        $namespace = $outlook.GetNamespace($NamespaceName)
        $current = [string]$namespace.CurrentProfileName
        if ([string]::IsNullOrWhiteSpace($current)) {
            throw 'Outlook has not finished loading its profile.'
        }
        if ($Profile -and $current -ne $Profile) {
            throw "Incorrect Outlook profile. Expected '$Profile', found '$current'."
        }
        return [PSCustomObject]@{
            Application = $outlook
            Namespace = $namespace
            Profile = $current
        }
    }
    catch {
        Release-OutlookObject -Object $namespace
        Release-OutlookObject -Object $outlook
        throw
    }
}


function Wait-OutlookConnection {
    param(
        [string]$Profile,
        [string]$ComObject,
        [string]$NamespaceName,
        [int]$TimeoutSeconds,
        [int]$PollIntervalMs
    )
    if ($TimeoutSeconds -le 0 -or $PollIntervalMs -le 0) {
        throw 'Invalid Outlook connection timeout or polling interval.'
    }
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $lastError = ''
    while ([DateTime]::UtcNow -lt $deadline) {
        $connection = $null
        try {
            $connection = Connect-Outlook -ComObject $ComObject -NamespaceName $NamespaceName
        }
        catch {
            $lastError = $_.Exception.Message
        }
        if ($null -ne $connection) {
            if ($Profile -and $connection.Profile -ne $Profile) {
                $current = $connection.Profile
                Disconnect-Outlook -Connection $connection
                throw "Incorrect Outlook profile. Expected '$Profile', found '$current'."
            }
            return $connection
        }
        Start-Sleep -Milliseconds $PollIntervalMs
    }
    throw "Outlook connection timed out: $Profile. $lastError"
}


function Disconnect-Outlook {
    param($Connection)
    if ($null -eq $Connection) {
        return
    }
    try {
        Release-OutlookObject -Object $Connection.Namespace
    }
    finally {
        $Connection.Namespace = $null
        try {
            Release-OutlookObject -Object $Connection.Application
        }
        finally {
            $Connection.Application = $null
        }
    }
}


function Close-Outlook {
    param(
        $Connection,
        [string]$ProcessName,
        [int]$TimeoutSeconds,
        [int]$PollIntervalMs
    )
    try {
        if (Test-OutlookRunning -ProcessName $ProcessName) {
            if ($null -eq $Connection -or $null -eq $Connection.Application) {
                throw 'Connect to Outlook before attempting to close it.'
            }
            $Connection.Application.Quit()
        }
    }
    finally {
        Disconnect-Outlook -Connection $Connection
    }
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    Wait-OutlookShutdown -ProcessName $ProcessName -TimeoutSeconds $TimeoutSeconds -PollIntervalMs $PollIntervalMs
}


# ==================================================
# OUTLOOK ACCOUNT OPERATIONS
# ==================================================

function Get-OutlookAccounts {
    param($Namespace)
    $accounts = New-Object 'System.Collections.Generic.List[object]'
    $collection = $null
    try {
        $collection = $Namespace.Accounts
        for ($index = 1; $index -le $collection.Count; $index++) {
            $account = $null
            $store = $null
            try {
                $account = $collection.Item($index)
                $store = $account.DeliveryStore
                $storeId = $null
                if ($null -ne $store) {
                    $storeId = [string]$store.StoreID
                }
                $accounts.Add([PSCustomObject]@{
                    Name = [string]$account.DisplayName
                    Address = [string]$account.SmtpAddress
                    AccountType = [int]$account.AccountType
                    StoreId = $storeId
                })
            }
            finally {
                Release-OutlookObject -Object $store
                Release-OutlookObject -Object $account
            }
        }
    }
    finally {
        Release-OutlookObject -Object $collection
    }
    return ,$accounts
}


function Get-OutlookAccountType {
    param([int]$AccountType, $AccountTypes)
    foreach ($property in $AccountTypes.PSObject.Properties) {
        if ([int]$property.Value -eq $AccountType) {
            return $property.Name
        }
    }
    return 'unknown'
}


function Get-OutlookDestinationAccounts {
    param($Namespace, $AccountTypes, [string[]]$AllowedTypes)
    $destinations = New-Object 'System.Collections.Generic.List[object]'
    foreach ($account in (Get-OutlookAccounts -Namespace $Namespace)) {
        $type = Get-OutlookAccountType -AccountType $account.AccountType -AccountTypes $AccountTypes
        if ($type -notin $AllowedTypes -or -not $account.StoreId -or -not $account.Address) {
            continue
        }
        $destinations.Add([PSCustomObject]@{
            Name = $account.Name
            Address = $account.Address
            AccountType = $account.AccountType
            TypeName = $type
            StoreId = $account.StoreId
            Profile = [string]$Namespace.CurrentProfileName
            DisplayName = ('{0} [{1}]' -f $account.Address, $type.ToUpperInvariant())
        })
    }
    return ,$destinations
}


function Assert-OutlookDestinationAccount {
    param(
        $Namespace,
        [string]$StoreId,
        [string]$Address,
        $AccountTypes,
        [string[]]$AllowedTypes,
        [string]$Profile = '',
        [string]$SourceStoreId = '',
        [string]$SourcePath = ''
    )
    if (-not $StoreId -or -not $Address) {
        throw 'No valid destination mailbox has been selected.'
    }
    if ($Profile -and [string]$Namespace.CurrentProfileName -ne $Profile) {
        throw 'The active Outlook profile does not match the destination profile.'
    }
    if ($SourceStoreId -and $StoreId -eq $SourceStoreId) {
        throw 'The source and destination Outlook stores must be different.'
    }
    $accounts = Get-OutlookDestinationAccounts -Namespace $Namespace -AccountTypes $AccountTypes -AllowedTypes $AllowedTypes
    $matches = @($accounts | Where-Object { $_.StoreId -eq $StoreId -and $_.Address -eq $Address })
    if ($matches.Count -ne 1) {
        throw 'The selected destination account could not be uniquely verified.'
    }
    $store = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        if ($null -eq $store -or [string]$store.StoreID -ne $StoreId) {
            throw 'The destination Outlook store could not be verified.'
        }
        if ($SourcePath -and $store.IsDataFileStore) {
            $destinationPath = [string]$store.FilePath
            if ($destinationPath -and [IO.Path]::GetFullPath($destinationPath) -eq [IO.Path]::GetFullPath($SourcePath)) {
                throw 'The original source PST cannot be used as the destination mailbox.'
            }
        }
        return $matches[0]
    }
    finally {
        Release-OutlookObject -Object $store
    }
}


# ==================================================
# OUTLOOK DATA STORE OPERATIONS
# ==================================================

function Get-OutlookStores {
    param($Namespace)
    $stores = New-Object 'System.Collections.Generic.List[object]'
    $collection = $null
    try {
        $collection = $Namespace.Stores
        for ($index = 1; $index -le $collection.Count; $index++) {
            $store = $null
            try {
                $store = $collection.Item($index)
                $isDataFile = [bool]$store.IsDataFileStore
                $filePath = $null
                if ($isDataFile) {
                    $filePath = [string]$store.FilePath
                }
                $stores.Add([PSCustomObject]@{
                    Name = [string]$store.DisplayName
                    StoreId = [string]$store.StoreID
                    FilePath = $filePath
                    IsDataFile = $isDataFile
                })
            }
            finally {
                Release-OutlookObject -Object $store
            }
        }
    }
    finally {
        Release-OutlookObject -Object $collection
    }
    return ,$stores
}


function Get-OutlookPstStores {
    param($Namespace, [string]$Extension = '.pst')
    $pstStores = New-Object 'System.Collections.Generic.List[object]'
    foreach ($store in (Get-OutlookStores -Namespace $Namespace)) {
        if ($store.IsDataFile -and $store.FilePath -and [IO.Path]::GetExtension($store.FilePath) -eq $Extension -and [IO.File]::Exists($store.FilePath)) {
            $pstStores.Add($store)
        }
    }
    return ,$pstStores
}


function Get-OutlookStoreByPath {
    param($Namespace, [string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'An Outlook data file path is required.'
    }
    $full = [IO.Path]::GetFullPath($Path)
    $collection = $null
    try {
        $collection = $Namespace.Stores
        for ($index = 1; $index -le $collection.Count; $index++) {
            $store = $null
            $matched = $false
            try {
                $store = $collection.Item($index)
                if ($store.IsDataFileStore) {
                    $file = [string]$store.FilePath
                    if ($file -and [IO.Path]::GetFullPath($file) -eq $full) {
                        $matched = $true
                        return $store
                    }
                }
            }
            finally {
                if (-not $matched) {
                    Release-OutlookObject -Object $store
                }
            }
        }
    }
    finally {
        Release-OutlookObject -Object $collection
    }
    return $null
}


function Mount-OutlookStore {
    param(
        $Namespace,
        [string]$Path,
        [string]$Extension = '.pst',
        [int]$StoreType = 3,
        [switch]$Create
    )
    if ($Path -notmatch '^(?:[a-zA-Z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
        throw 'Use an absolute PST file path.'
    }
    $full = [IO.Path]::GetFullPath($Path)
    if ([IO.Path]::GetExtension($full) -ne $Extension) {
        throw "Invalid Outlook data file extension: $full"
    }
    if ($Create) {
        if ([IO.File]::Exists($full) -or [IO.Directory]::Exists($full)) {
            throw "The new PST path already exists: $full"
        }
        if (-not [IO.Directory]::Exists([IO.Path]::GetDirectoryName($full))) {
            throw "The PST directory does not exist: $full"
        }
    }
    elseif (-not [IO.File]::Exists($full)) {
        throw "Outlook data file not found: $full"
    }
    $existing = Get-OutlookStoreByPath -Namespace $Namespace -Path $full
    if ($null -ne $existing) {
        Release-OutlookObject -Object $existing
        throw "Outlook data file is already attached: $full"
    }
    $store = $null
    try {
        $Namespace.AddStoreEx($full, $StoreType)
        $store = Get-OutlookStoreByPath -Namespace $Namespace -Path $full
        if ($null -eq $store -or -not [string]$store.StoreID -or -not [IO.File]::Exists($full)) {
            throw "Unable to verify attached PST: $full"
        }
        return $store
    }
    catch {
        $mountError = $_.Exception.Message
        Release-OutlookObject -Object $store
        try {
            Dismount-OutlookStore -Namespace $Namespace -StoreId '' -Path $full -Extension $Extension
        }
        catch {
            throw "PST attachment failed: $mountError. Cleanup failed: $($_.Exception.Message). PST: $full"
        }
        throw "PST attachment failed: $mountError. Any resulting PST file has been retained: $full"
    }
}


function Dismount-OutlookStore {
    param(
        $Namespace,
        [string]$StoreId,
        [string]$Path,
        [string]$Extension = '.pst'
    )
    if ($Path -notmatch '^(?:[a-zA-Z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
        throw 'Use an absolute PST file path.'
    }
    $full = [IO.Path]::GetFullPath($Path)
    if ([IO.Path]::GetExtension($full) -ne $Extension) {
        throw 'Only an attached PST data file can be removed.'
    }
    $store = $null
    $root = $null
    try {
        $store = Get-OutlookStoreByPath -Namespace $Namespace -Path $full
        if ($null -eq $store) {
            return
        }
        $actualStoreId = [string]$store.StoreID
        if (-not $actualStoreId -or ($StoreId -and $actualStoreId -ne $StoreId)) {
            throw 'Outlook data file does not match the attached store.'
        }
        foreach ($account in (Get-OutlookAccounts -Namespace $Namespace)) {
            if ($account.StoreId -eq $actualStoreId) {
                throw 'Cannot remove an account delivery store.'
            }
        }
        $root = $store.GetRootFolder()
        if ($null -eq $root -or [string]$root.StoreID -ne $actualStoreId) {
            throw 'The PST root folder could not be verified.'
        }
        $Namespace.RemoveStore($root)
    }
    finally {
        Release-OutlookObject -Object $root
        Release-OutlookObject -Object $store
    }
    $remaining = Get-OutlookStoreByPath -Namespace $Namespace -Path $full
    if ($null -ne $remaining) {
        Release-OutlookObject -Object $remaining
        throw 'The Outlook data file remains attached.'
    }
}


# ==================================================
# OUTLOOK FOLDER OPERATIONS
# ==================================================

function Get-OutlookRootFolder {
    param($Namespace, [string]$StoreId)
    if (-not $StoreId) {
        throw 'An Outlook store identifier is required.'
    }
    $store = $null
    $root = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        if ($null -eq $store -or [string]$store.StoreID -ne $StoreId) {
            throw 'The Outlook store could not be verified.'
        }
        $root = $store.GetRootFolder()
        if ($null -eq $root -or [string]$root.StoreID -ne $StoreId) {
            throw 'The Outlook root folder could not be verified.'
        }
        return $root
    }
    catch {
        Release-OutlookObject -Object $root
        throw
    }
    finally {
        Release-OutlookObject -Object $store
    }
}


function Get-OutlookFolder {
    param($Namespace, [string]$EntryId, [string]$StoreId)
    if (-not $EntryId -or -not $StoreId) {
        throw 'An Outlook folder and store identifier are required.'
    }
    $folder = $null
    try {
        $folder = $Namespace.GetFolderFromID($EntryId, $StoreId)
        if ($null -eq $folder -or [string]$folder.StoreID -ne $StoreId -or [string]$folder.EntryID -ne $EntryId) {
            throw 'The selected Outlook folder could not be verified.'
        }
        return $folder
    }
    catch {
        Release-OutlookObject -Object $folder
        throw
    }
}


function Get-OutlookDefaultFolder {
    param($Namespace, [string]$StoreId, [int]$FolderType)
    if (-not $StoreId) {
        throw 'An Outlook store identifier is required.'
    }
    $store = $null
    $folder = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        if ($null -eq $store -or [string]$store.StoreID -ne $StoreId) {
            throw 'The Outlook store could not be verified.'
        }
        $folder = $store.GetDefaultFolder($FolderType)
        if ($null -eq $folder -or [string]$folder.StoreID -ne $StoreId) {
            throw "The Outlook default folder could not be verified: $FolderType"
        }
        return $folder
    }
    catch {
        Release-OutlookObject -Object $folder
        throw
    }
    finally {
        Release-OutlookObject -Object $store
    }
}


function Get-OutlookFolderIdentity {
    param($Folder, [string]$ExpectedStoreId = '')
    if ($null -eq $Folder) {
        throw 'An Outlook folder is required.'
    }
    $storeId = [string]$Folder.StoreID
    $entryId = [string]$Folder.EntryID
    if (-not $storeId -or -not $entryId) {
        throw 'The Outlook folder could not be identified.'
    }
    if ($ExpectedStoreId -and $storeId -ne $ExpectedStoreId) {
        throw 'The Outlook folder belongs to an unexpected store.'
    }
    return [PSCustomObject]@{
        Name = [string]$Folder.Name
        EntryId = $entryId
        StoreId = $storeId
        FolderPath = [string]$Folder.FolderPath
        DefaultItemType = [int]$Folder.DefaultItemType
    }
}


# ==================================================
# OUTLOOK MAIL ITEM OPERATIONS
# ==================================================

function Get-OutlookItem {
    param(
        $Namespace,
        [string]$EntryId,
        [string]$StoreId,
        [string]$FolderEntryId = '',
        [int]$MailItemClass = 43
    )
    if (-not $EntryId -or -not $StoreId) {
        throw 'An Outlook item and store identifier are required.'
    }
    $item = $null
    $parent = $null
    try {
        $item = $Namespace.GetItemFromID($EntryId, $StoreId)
        if ($null -eq $item -or [int]$item.Class -ne $MailItemClass -or [string]$item.EntryID -ne $EntryId) {
            throw 'The selected Outlook email could not be verified.'
        }
        $parent = $item.Parent
        if ($null -eq $parent -or [string]$parent.StoreID -ne $StoreId) {
            throw 'The Outlook email belongs to an unexpected store.'
        }
        if ($FolderEntryId -and [string]$parent.EntryID -ne $FolderEntryId) {
            throw 'The Outlook email is no longer in its expected folder.'
        }
        return $item
    }
    catch {
        Release-OutlookObject -Object $item
        throw
    }
    finally {
        Release-OutlookObject -Object $parent
    }
}


function Get-OutlookItemIdentity {
    param($Item, [string]$ExpectedStoreId = '', [int]$MailItemClass = 43)
    if ($null -eq $Item -or [int]$Item.Class -ne $MailItemClass) {
        throw 'A valid Outlook email is required.'
    }
    $parent = $null
    try {
        $parent = $Item.Parent
        $folder = Get-OutlookFolderIdentity -Folder $parent -ExpectedStoreId $ExpectedStoreId
        $entryId = [string]$Item.EntryID
        if (-not $entryId) {
            throw 'The Outlook email does not have a persistent identifier.'
        }
        return [PSCustomObject]@{
            EntryId = $entryId
            StoreId = $folder.StoreId
            FolderEntryId = $folder.EntryId
            FolderPath = $folder.FolderPath
            Size = [long]$Item.Size
        }
    }
    finally {
        Release-OutlookObject -Object $parent
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-OutlookProfiles'
    'Get-OutlookExecutable'
    'New-OutlookProfile'
    'Test-OutlookRunning'
    'Wait-OutlookShutdown'
    'Start-OutlookProfile'
    'Release-OutlookObject'
    'Connect-Outlook'
    'Wait-OutlookConnection'
    'Disconnect-Outlook'
    'Close-Outlook'
    'Get-OutlookAccounts'
    'Get-OutlookAccountType'
    'Get-OutlookDestinationAccounts'
    'Assert-OutlookDestinationAccount'
    'Get-OutlookStores'
    'Get-OutlookPstStores'
    'Get-OutlookStoreByPath'
    'Mount-OutlookStore'
    'Dismount-OutlookStore'
    'Get-OutlookRootFolder'
    'Get-OutlookFolder'
    'Get-OutlookDefaultFolder'
    'Get-OutlookFolderIdentity'
    'Get-OutlookItem'
    'Get-OutlookItemIdentity'
)