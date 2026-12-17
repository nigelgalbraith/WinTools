#requires -Version 5.1

# ==================================================
# STATUS: STATICALLY REVIEWED - RUNTIME UNTESTED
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
    $registryPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\$Executable"
    )
    foreach ($path in $registryPaths) {
        if (Test-Path -LiteralPath $path) {
            $key = Get-Item -LiteralPath $path -ErrorAction Stop
            $file = [Environment]::ExpandEnvironmentVariables(
                [string]$key.GetValue('')
            ).Trim('"')
            if ([IO.File]::Exists($file)) {
                return $file
            }
        }
    }
    $commands = @(Get-Command -Name $Executable -CommandType Application -ErrorAction SilentlyContinue)
    foreach ($command in $commands) {
        if ([IO.File]::Exists($command.Source)) {
            return $command.Source
        }
    }
    throw 'Classic Microsoft Outlook could not be located.'
}


function New-OutlookProfile {
    param(
        [string]$OutlookPath,
        [string]$Arguments
    )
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
    $processes = @(Get-Process -Name $ProcessName -ErrorAction SilentlyContinue)
    return ($processes.Count -gt 0)
}


function Wait-OutlookShutdown {
    param(
        [string]$ProcessName,
        [int]$TimeoutSeconds,
        [int]$PollIntervalMs
    )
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
    param(
        [string]$OutlookPath,
        [string]$Profile,
        [string]$ProcessName
    )
    if (-not [IO.File]::Exists($OutlookPath)) {
        throw "Outlook executable not found: $OutlookPath"
    }
    if ([string]::IsNullOrWhiteSpace($Profile)) {
        throw 'An Outlook profile must be selected.'
    }
    if ($Profile.Contains('"')) {
        throw 'The Outlook profile name contains an unsupported character.'
    }
    if (Test-OutlookRunning -ProcessName $ProcessName) {
        throw 'Close the current Outlook profile before opening another profile.'
    }
    $arguments = '/profile "{0}"' -f $Profile
    Start-Process -FilePath $OutlookPath -ArgumentList $arguments -ErrorAction Stop
}


# ==================================================
# OUTLOOK CONNECTION
# ==================================================

function Release-OutlookObject {
    param($Object)
    if ($null -ne $Object -and
        [Runtime.InteropServices.Marshal]::IsComObject($Object)) {
        try {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($Object)
        }
        catch [System.Runtime.InteropServices.InvalidComObjectException] {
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
        if (-not [string]::IsNullOrWhiteSpace($Profile) -and
            $current -ne $Profile) {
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
        throw "Unable to connect to Outlook: $($_.Exception.Message)"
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
    $lastError = $null
    while ([DateTime]::UtcNow -lt $deadline) {
        $connection = $null
        try {
            $connection = Connect-Outlook `
                -Profile '' `
                -ComObject $ComObject `
                -NamespaceName $NamespaceName
        }
        catch {
            $lastError = $_.Exception.Message
        }
        if ($null -ne $connection) {
            if ($connection.Profile -ne $Profile) {
                $current = $connection.Profile
                Disconnect-Outlook -Connection $connection
                throw "Incorrect Outlook profile. Expected '$Profile', found '$current'."
            }
            return $connection
        }
        Start-Sleep -Milliseconds $PollIntervalMs
    }
    throw "Outlook profile connection timed out: $Profile. Complete any Outlook prompts and return focus to the migration tool. $lastError"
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
    if (-not (Test-OutlookRunning -ProcessName $ProcessName)) {
        Disconnect-Outlook -Connection $Connection
        return
    }
    if ($null -ne $Connection) {
        try {
            if ($null -ne $Connection.Application) {
                $Connection.Application.Quit()
            }
        }
        finally {
            Disconnect-Outlook -Connection $Connection
        }
    }
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    Wait-OutlookShutdown `
        -ProcessName $ProcessName `
        -TimeoutSeconds $TimeoutSeconds `
        -PollIntervalMs $PollIntervalMs
}


function Switch-OutlookProfile {
    param(
        $Connection,
        [string]$Profile,
        [string]$OutlookPath,
        $Settings
    )
    if ([string]::IsNullOrWhiteSpace($Profile)) {
        throw 'An Outlook profile must be selected.'
    }
    if ($null -ne $Connection) {
        $current = $null
        if ($null -ne $Connection.Namespace -and
            (Test-OutlookRunning -ProcessName $Settings.process_name)) {
            try {
                $current = [string]$Connection.Namespace.CurrentProfileName
            }
            catch {
                $current = $null
            }
        }
        if ([string]::IsNullOrWhiteSpace($current)) {
            Disconnect-Outlook -Connection $Connection
            $Connection = $null
        }
        elseif ($current -eq $Profile) {
            $Connection.Profile = $current
            return $Connection
        }
        else {
            Close-Outlook `
                -Connection $Connection `
                -ProcessName $Settings.process_name `
                -TimeoutSeconds $Settings.shutdown_timeout_seconds `
                -PollIntervalMs $Settings.poll_interval_ms
            $Connection = $null
        }
    }
    if (Test-OutlookRunning -ProcessName $Settings.process_name) {
        return Wait-OutlookConnection `
            -Profile $Profile `
            -ComObject $Settings.com_object `
            -NamespaceName $Settings.namespace `
            -TimeoutSeconds $Settings.profile_switch_timeout_seconds `
            -PollIntervalMs $Settings.poll_interval_ms
    }
    Start-OutlookProfile `
        -OutlookPath $OutlookPath `
        -Profile $Profile `
        -ProcessName $Settings.process_name
    return Wait-OutlookConnection `
        -Profile $Profile `
        -ComObject $Settings.com_object `
        -NamespaceName $Settings.namespace `
        -TimeoutSeconds $Settings.profile_switch_timeout_seconds `
        -PollIntervalMs $Settings.poll_interval_ms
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
    param(
        [int]$AccountType,
        $AccountTypes
    )
    foreach ($property in $AccountTypes.PSObject.Properties) {
        if ([int]$property.Value -eq $AccountType) {
            return $property.Name
        }
    }
    return 'unknown'
}


function Get-OutlookDestinationAccounts {
    param(
        $Namespace,
        $AccountTypes,
        [string[]]$AllowedTypes
    )
    $accounts = Get-OutlookAccounts -Namespace $Namespace
    $destinations = New-Object 'System.Collections.Generic.List[object]'
    foreach ($account in $accounts) {
        $type = Get-OutlookAccountType `
            -AccountType $account.AccountType `
            -AccountTypes $AccountTypes
        if ($type -in $AllowedTypes -and
            -not [string]::IsNullOrWhiteSpace($account.StoreId)) {
            $displayName = $account.Address
            if ([string]::IsNullOrWhiteSpace($displayName)) {
                $displayName = $account.Name
            }
            $destinations.Add([PSCustomObject]@{
                Name = $account.Name
                Address = $account.Address
                AccountType = $account.AccountType
                TypeName = $type
                StoreId = $account.StoreId
                DisplayName = ('{0} [{1}]' -f $displayName, $type.ToUpperInvariant())
            })
        }
    }
    return ,$destinations
}


function Assert-OutlookDestinationAccount {
    param(
        $Namespace,
        [string]$StoreId,
        [string]$Address,
        $AccountTypes,
        [string[]]$AllowedTypes
    )
    if ([string]::IsNullOrWhiteSpace($StoreId)) {
        throw 'No destination mailbox has been selected.'
    }
    $accounts = Get-OutlookDestinationAccounts `
        -Namespace $Namespace `
        -AccountTypes $AccountTypes `
        -AllowedTypes $AllowedTypes
    $matches = @(
        $accounts | Where-Object {
            $_.StoreId -eq $StoreId -and
            $_.Address -eq $Address
        }
    )
    if ($matches.Count -ne 1) {
        throw 'The selected destination account could not be uniquely verified. Select the destination mailbox again.'
    }
    return $matches[0]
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
    param(
        $Namespace,
        [string]$Extension
    )
    $stores = Get-OutlookStores -Namespace $Namespace
    $pstStores = New-Object 'System.Collections.Generic.List[object]'
    foreach ($store in $stores) {
        if ($store.IsDataFile -and
            -not [string]::IsNullOrWhiteSpace($store.FilePath) -and
            [IO.Path]::GetExtension($store.FilePath) -eq $Extension -and
            [IO.File]::Exists($store.FilePath)) {
            $pstStores.Add($store)
        }
    }
    return ,$pstStores
}


function Get-OutlookStoreByPath {
    param(
        $Namespace,
        [string]$Path
    )
    $full = [IO.Path]::GetFullPath($Path)
    $collection = $null
    try {
        $collection = $Namespace.Stores
        for ($index = 1; $index -le $collection.Count; $index++) {
            $store = $null
            $matched = $false
            try {
                $store = $collection.Item($index)
                if (-not $store.IsDataFileStore) {
                    continue
                }
                $file = [string]$store.FilePath
                if (-not [string]::IsNullOrWhiteSpace($file)) {
                    $matched = ([IO.Path]::GetFullPath($file) -eq $full)
                }
                if ($matched) {
                    return $store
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
        [int]$StoreType = 3
    )
    $full = [IO.Path]::GetFullPath($Path)
    if (-not [IO.File]::Exists($full)) {
        throw "Outlook data file not found: $full"
    }
    if ([IO.Path]::GetExtension($full) -ne $Extension) {
        throw "Invalid Outlook data file extension: $full"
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
        if ($null -eq $store) {
            throw "Unable to locate attached Outlook data file: $full"
        }
        if ([string]::IsNullOrWhiteSpace([string]$store.StoreID)) {
            throw "Unable to identify attached Outlook data file: $full"
        }
        return $store
    }
    catch {
        $mountError = $_.Exception.Message
        Release-OutlookObject -Object $store
        $store = $null
        try {
            Dismount-OutlookStore `
                -Namespace $Namespace `
                -StoreId '' `
                -Path $full `
                -Extension $Extension
        }
        catch {
            throw "PST attachment failed: $mountError. Cleanup also failed: $($_.Exception.Message). Working PST: $full"
        }
        throw "PST attachment failed: $mountError"
    }
}


function Dismount-OutlookStore {
    param(
        $Namespace,
        [string]$StoreId,
        [string]$Path,
        [string]$Extension = '.pst'
    )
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
        if ([string]::IsNullOrWhiteSpace($actualStoreId)) {
            throw 'Unable to identify the attached PST.'
        }
        if (-not [string]::IsNullOrWhiteSpace($StoreId) -and
            $actualStoreId -ne $StoreId) {
            throw 'Outlook data file does not match the attached store.'
        }
        $accounts = Get-OutlookAccounts -Namespace $Namespace
        foreach ($account in $accounts) {
            if ($account.StoreId -eq $actualStoreId) {
                throw 'Cannot remove an account delivery store.'
            }
        }
        $root = $store.GetRootFolder()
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
    param(
        $Namespace,
        [string]$StoreId
    )
    $store = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        return $store.GetRootFolder()
    }
    finally {
        Release-OutlookObject -Object $store
    }
}


function Get-OutlookFolder {
    param(
        $Namespace,
        [string]$EntryId,
        [string]$StoreId
    )
    $folder = $Namespace.GetFolderFromID($EntryId, $StoreId)
    try {
        if ($null -eq $folder) {
            throw 'The selected Outlook folder could not be located.'
        }
        if ([string]$folder.StoreID -ne $StoreId) {
            throw 'The selected Outlook folder belongs to a different store.'
        }
        return $folder
    }
    catch {
        Release-OutlookObject -Object $folder
        throw
    }
}


function Get-OutlookDefaultFolder {
    param(
        $Namespace,
        [string]$StoreId,
        [int]$FolderType
    )
    $store = $null
    $folder = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        $folder = $store.GetDefaultFolder($FolderType)
        if ($null -eq $folder) {
            throw "The Outlook default folder is unavailable: $FolderType"
        }
        if ([string]$folder.StoreID -ne $StoreId) {
            throw 'The Outlook default folder belongs to a different store.'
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
    'Switch-OutlookProfile'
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
)