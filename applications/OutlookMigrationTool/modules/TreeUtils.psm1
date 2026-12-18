#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================

# ==================================================
# OUTLOOK FOLDER IDENTIFICATION
# ==================================================

function Get-TreeDefaultFolders {
    param($Store, $DefaultFolders)
    $defaults = @{}
    $storeId = [string]$Store.StoreID
    foreach ($property in $DefaultFolders.PSObject.Properties) {
        $folder = $null
        try {
            $folder = $Store.GetDefaultFolder([int]$property.Value)
        }
        catch {
            continue
        }
        try {
            if ($null -eq $folder) {
                continue
            }
            $entryId = [string]$folder.EntryID
            if (-not $entryId -or [string]$folder.StoreID -ne $storeId) {
                throw 'An Outlook default folder could not be verified.'
            }
            if ($defaults.ContainsKey($entryId) -and $defaults[$entryId] -ne $property.Name) {
                throw 'Multiple default folder types reference the same Outlook folder.'
            }
            $defaults[$entryId] = $property.Name
        }
        finally {
            Release-OutlookObject -Object $folder
        }
    }
    return $defaults
}


# ==================================================
# OUTLOOK FOLDER STATISTICS
# ==================================================

function Get-TreeFolderStatistics {
    param($Folder, [int]$MailItemClass = 43)
    $items = $null
    [long]$count = 0
    [long]$size = 0
    try {
        $items = $Folder.Items
        $total = $items.Count
        for ($index = 1; $index -le $total; $index++) {
            $item = $null
            try {
                $item = $items.Item($index)
                if ($null -eq $item) {
                    throw 'An Outlook folder item could not be retrieved.'
                }
                if ([int]$item.Class -eq $MailItemClass) {
                    $count++
                    $size += [long]$item.Size
                }
            }
            finally {
                Release-OutlookObject -Object $item
            }
        }
        if ($items.Count -ne $total) {
            throw "The Outlook folder changed during enumeration: $($Folder.FolderPath)"
        }
    }
    finally {
        Release-OutlookObject -Object $items
    }
    return [PSCustomObject]@{
        Count = $count
        Size = $size
    }
}


function Format-TreeSize {
    param([long]$Size)
    if ($Size -ge 1TB) {
        return '{0:N2} TB' -f ($Size / 1TB)
    }
    if ($Size -ge 1GB) {
        return '{0:N2} GB' -f ($Size / 1GB)
    }
    if ($Size -ge 1MB) {
        return '{0:N2} MB' -f ($Size / 1MB)
    }
    if ($Size -ge 1KB) {
        return '{0:N2} KB' -f ($Size / 1KB)
    }
    return '{0:N0} B' -f $Size
}


# ==================================================
# OUTLOOK FOLDER TREE CONSTRUCTION
# ==================================================

function Get-TreeChildren {
    param(
        $Folder,
        [string[]]$ParentPath,
        [int]$Depth,
        [hashtable]$DefaultFolders,
        [string[]]$ExcludedFolders,
        [int]$MailItemClass,
        [int]$MailFolderItemType,
        [string]$ExpectedStoreId,
        [string[]]$ProtectedFolders,
        [System.Collections.Generic.List[object]]$Result,
        [hashtable]$Identifiers,
        [string]$ParentDefaultFolder = '',
        [string[]]$ParentDefaultPath = @(),
        [bool]$ParentProtected = $false,
        [switch]$SkipStatistics
    )
    if ([string]$Folder.StoreID -ne $ExpectedStoreId) {
        throw 'The Outlook parent folder belongs to an unexpected store.'
    }
    $children = $null
    try {
        $children = $Folder.Folders
        $total = $children.Count
        for ($index = 1; $index -le $total; $index++) {
            $child = $null
            try {
                $child = $children.Item($index)
                $identity = Get-OutlookFolderIdentity -Folder $child -ExpectedStoreId $ExpectedStoreId
                $entryId = $identity.EntryId
                $name = $identity.Name
                if ([string]::IsNullOrWhiteSpace($name)) {
                    throw 'An Outlook folder has no name.'
                }
                if ($Identifiers.ContainsKey($entryId)) {
                    throw "Duplicate Outlook folder identifier: $($identity.FolderPath)"
                }
                $Identifiers[$entryId] = $true
                $defaultName = $DefaultFolders[$entryId]
                if ($defaultName -in $ExcludedFolders) {
                    continue
                }
                $path = @($ParentPath) + @($name)
                $defaultAncestor = $ParentDefaultFolder
                $defaultPath = @()
                if ($defaultName) {
                    $defaultAncestor = $defaultName
                }
                elseif ($defaultAncestor) {
                    $defaultPath = @($ParentDefaultPath) + @($name)
                }
                $protected = $ParentProtected -or ($defaultName -in $ProtectedFolders)
                if ($identity.DefaultItemType -eq $MailFolderItemType) {
                    [long]$count = 0
                    [long]$size = 0
                    if (-not $SkipStatistics) {
                        $statistics = Get-TreeFolderStatistics -Folder $child -MailItemClass $MailItemClass
                        $count = $statistics.Count
                        $size = $statistics.Size
                    }
                    $Result.Add([PSCustomObject]@{
                        EntryId = $entryId
                        StoreId = $ExpectedStoreId
                        Name = $name
                        RelativePath = [string[]]$path
                        DisplayPath = ($path -join '\')
                        FolderPath = $identity.FolderPath
                        Depth = $Depth
                        DefaultFolder = $defaultName
                        DefaultAncestor = $defaultAncestor
                        DefaultRelativePath = [string[]]$defaultPath
                        IsProtected = $protected
                        StatisticsAvailable = (-not $SkipStatistics)
                        Count = $count
                        Size = $size
                    })
                }
                $parameters = @{
                    Folder = $child
                    ParentPath = $path
                    Depth = ($Depth + 1)
                    DefaultFolders = $DefaultFolders
                    ExcludedFolders = $ExcludedFolders
                    MailItemClass = $MailItemClass
                    MailFolderItemType = $MailFolderItemType
                    ExpectedStoreId = $ExpectedStoreId
                    ProtectedFolders = $ProtectedFolders
                    Result = $Result
                    Identifiers = $Identifiers
                    ParentDefaultFolder = $defaultAncestor
                    ParentDefaultPath = $defaultPath
                    ParentProtected = $protected
                    SkipStatistics = $SkipStatistics
                }
                Get-TreeChildren @parameters
            }
            finally {
                Release-OutlookObject -Object $child
            }
        }
        if ($children.Count -ne $total) {
            throw "The Outlook folder hierarchy changed during enumeration: $($Folder.FolderPath)"
        }
    }
    finally {
        Release-OutlookObject -Object $children
    }
}


function Get-OutlookFolderTree {
    param(
        $Namespace,
        [string]$StoreId,
        $DefaultFolders,
        [string[]]$ExcludedFolders = @(),
        [int]$MailItemClass = 43,
        [int]$MailFolderItemType = 0,
        [string[]]$ProtectedFolders = @(),
        [switch]$SkipStatistics
    )
    if (-not $StoreId) {
        throw 'An Outlook store identifier is required.'
    }
    $store = $null
    $root = $null
    $result = New-Object 'System.Collections.Generic.List[object]'
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        if ($null -eq $store -or [string]$store.StoreID -ne $StoreId) {
            throw 'The Outlook store could not be verified.'
        }
        $root = $store.GetRootFolder()
        $identity = Get-OutlookFolderIdentity -Folder $root -ExpectedStoreId $StoreId
        $defaults = Get-TreeDefaultFolders -Store $store -DefaultFolders $DefaultFolders
        $identifiers = @{}
        $identifiers[$identity.EntryId] = $true
        $parameters = @{
            Folder = $root
            ParentPath = @()
            Depth = 0
            DefaultFolders = $defaults
            ExcludedFolders = $ExcludedFolders
            MailItemClass = $MailItemClass
            MailFolderItemType = $MailFolderItemType
            ExpectedStoreId = $StoreId
            ProtectedFolders = $ProtectedFolders
            Result = $result
            Identifiers = $identifiers
            SkipStatistics = $SkipStatistics
        }
        Get-TreeChildren @parameters
        return ,$result
    }
    finally {
        Release-OutlookObject -Object $root
        Release-OutlookObject -Object $store
    }
}


# ==================================================
# OUTLOOK FOLDER PATH RESOLUTION
# ==================================================

function Get-TreeChildFolder {
    param(
        $Parent,
        [string]$Name,
        [string]$StoreId
    )
    if ([string]::IsNullOrWhiteSpace($Name) -or -not $StoreId) {
        throw 'A folder name and store identifier are required.'
    }
    if ($null -eq $Parent -or [string]$Parent.StoreID -ne $StoreId) {
        throw 'The parent folder belongs to an unexpected store.'
    }
    $children = $null
    $match = $null
    try {
        $children = $Parent.Folders
        $total = $children.Count
        for ($index = 1; $index -le $total; $index++) {
            $candidate = $null
            try {
                $candidate = $children.Item($index)
                if ($null -eq $candidate -or [string]$candidate.StoreID -ne $StoreId) {
                    throw 'An Outlook child folder could not be verified.'
                }
                if ([string]::Equals([string]$candidate.Name, $Name, [StringComparison]::OrdinalIgnoreCase)) {
                    if ($null -ne $match) {
                        throw "Ambiguous Outlook folder name: $Name"
                    }
                    $match = $candidate
                    $candidate = $null
                }
            }
            finally {
                Release-OutlookObject -Object $candidate
            }
        }
        if ($children.Count -ne $total) {
            throw 'The Outlook folder hierarchy changed during path resolution.'
        }
        return $match
    }
    catch {
        Release-OutlookObject -Object $match
        throw
    }
    finally {
        Release-OutlookObject -Object $children
    }
}


function Resolve-TreeFolder {
    param(
        $Namespace,
        [string]$StoreId,
        [string[]]$RelativePath,
        [string]$ExpectedEntryId = '',
        [int]$MailFolderItemType = -1,
        [switch]$AllowMissing
    )
    $current = $null
    try {
        $current = Get-OutlookRootFolder -Namespace $Namespace -StoreId $StoreId
        foreach ($name in $RelativePath) {
            $next = Get-TreeChildFolder -Parent $current -Name $name -StoreId $StoreId
            if ($null -eq $next) {
                if ($AllowMissing) {
                    return $null
                }
                throw "Outlook folder not found: $($RelativePath -join '\')"
            }
            Release-OutlookObject -Object $current
            $current = $next
        }
        if ($ExpectedEntryId -and [string]$current.EntryID -ne $ExpectedEntryId) {
            throw 'The resolved Outlook folder identifier does not match the expected folder.'
        }
        if ($MailFolderItemType -ge 0 -and [int]$current.DefaultItemType -ne $MailFolderItemType) {
            throw 'The resolved Outlook folder has an unexpected item type.'
        }
        $result = $current
        $current = $null
        return $result
    }
    finally {
        Release-OutlookObject -Object $current
    }
}


# ==================================================
# FOLDER LIST CONSTRUCTION
# ==================================================

function New-OutlookFolderListItem {
    param($Folder, [bool]$Checked = $false)
    $name = ('    ' * $Folder.Depth) + $Folder.Name
    $item = New-Object System.Windows.Forms.ListViewItem($name)
    if ($Folder.StatisticsAvailable -eq $false) {
        [void]$item.SubItems.Add('Not calculated')
        [void]$item.SubItems.Add('Not calculated')
    }
    else {
        [void]$item.SubItems.Add(('{0:N0}' -f $Folder.Count))
        [void]$item.SubItems.Add((Format-TreeSize -Size $Folder.Size))
    }
    $item.Tag = $Folder
    $item.Checked = $Checked
    return $item
}


function Set-TreeFolderList {
    param([System.Windows.Forms.ListView]$List, $Folders)
    $List.BeginUpdate()
    try {
        $List.Items.Clear()
        foreach ($folder in $Folders) {
            $item = New-OutlookFolderListItem -Folder $folder
            [void]$List.Items.Add($item)
        }
    }
    finally {
        $List.EndUpdate()
    }
}


# ==================================================
# FOLDER SELECTION OPERATIONS
# ==================================================

function Get-TreeSelection {
    param([System.Windows.Forms.ListView]$List)
    $selection = New-Object 'System.Collections.Generic.List[object]'
    foreach ($item in $List.CheckedItems) {
        if ($null -ne $item.Tag) {
            $selection.Add($item.Tag)
        }
    }
    return ,$selection
}


function Set-TreeSelection {
    param([System.Windows.Forms.ListView]$List, [bool]$Checked)
    $List.BeginUpdate()
    try {
        foreach ($item in $List.Items) {
            $item.Checked = $Checked
        }
    }
    finally {
        $List.EndUpdate()
    }
}


function Get-TreeSelectionTotals {
    param([System.Windows.Forms.ListView]$List)
    [long]$folders = 0
    [long]$emails = 0
    [long]$size = 0
    $statisticsAvailable = $true
    foreach ($item in $List.CheckedItems) {
        if ($null -eq $item.Tag) {
            continue
        }
        $folders++
        if ($item.Tag.StatisticsAvailable -eq $false) {
            $statisticsAvailable = $false
        }
        else {
            $emails += [long]$item.Tag.Count
            $size += [long]$item.Tag.Size
        }
    }
    $formattedSize = 'Not calculated'
    if ($statisticsAvailable) {
        $formattedSize = Format-TreeSize -Size $size
    }
    return [PSCustomObject]@{
        Folders = $folders
        Emails = $emails
        Size = $size
        FormattedSize = $formattedSize
        StatisticsAvailable = $statisticsAvailable
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-TreeFolderStatistics'
    'Format-TreeSize'
    'Get-OutlookFolderTree'
    'Get-TreeChildFolder'
    'Resolve-TreeFolder'
    'New-OutlookFolderListItem'
    'Set-TreeFolderList'
    'Get-TreeSelection'
    'Set-TreeSelection'
    'Get-TreeSelectionTotals'
)