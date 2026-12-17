#requires -Version 5.1

# ==================================================
# STATUS: STATICALLY REVIEWED - RUNTIME UNTESTED
# ==================================================


# ==================================================
# OUTLOOK FOLDER IDENTIFICATION
# ==================================================

function Get-TreeDefaultFolders {
    param($Store, $DefaultFolders)
    $defaults = @{}
    foreach ($property in $DefaultFolders.PSObject.Properties) {
        $folder = $null
        try {
            $folder = $Store.GetDefaultFolder([int]$property.Value)
            if ($null -ne $folder) {
                $defaults[[string]$folder.EntryID] = $property.Name
            }
        }
        catch {
            continue
        }
        finally {
            if ($null -ne $folder) {
                [void][Runtime.InteropServices.Marshal]::ReleaseComObject($folder)
            }
        }
    }
    return $defaults
}


# ==================================================
# OUTLOOK FOLDER STATISTICS
# ==================================================

function Get-TreeFolderStatistics {
    param(
        $Folder,
        [int]$MailItemClass
    )
    $items = $null
    $count = [long]0
    $size = [long]0
    try {
        $items = $Folder.Items
        $total = $items.Count
        for ($index = 1; $index -le $total; $index++) {
            $item = $null
            try {
                $item = $items.Item($index)
                if ([int]$item.Class -eq $MailItemClass) {
                    $count++
                    $size += [long]$item.Size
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
        if ($null -ne $items) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($items)
        }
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
        [string]$ParentDefaultFolder = '',
        [string[]]$ParentDefaultPath = @()
    )
    $result = New-Object 'System.Collections.Generic.List[object]'
    $children = $null
    try {
        $children = $Folder.Folders
        for ($index = 1; $index -le $children.Count; $index++) {
            $child = $null
            try {
                $child = $children.Item($index)
                $entryId = [string]$child.EntryID
                $name = [string]$child.Name
                $path = @($ParentPath) + @($name)
                $defaultName = $null
                $defaultAncestor = $ParentDefaultFolder
                $defaultPath = @()
                if ($DefaultFolders.ContainsKey($entryId)) {
                    $defaultName = $DefaultFolders[$entryId]
                }
                if ($defaultName -in $ExcludedFolders) {
                    continue
                }
                if (-not [string]::IsNullOrWhiteSpace($defaultName)) {
                    $defaultAncestor = $defaultName
                    $defaultPath = @()
                }
                elseif (-not [string]::IsNullOrWhiteSpace($defaultAncestor)) {
                    $defaultPath = @($ParentDefaultPath) + @($name)
                }
                if ([int]$child.DefaultItemType -eq $MailFolderItemType) {
                    $statistics = Get-TreeFolderStatistics `
                        -Folder $child `
                        -MailItemClass $MailItemClass
                    $result.Add([PSCustomObject]@{
                        EntryId = $entryId
                        StoreId = [string]$child.StoreID
                        Name = $name
                        RelativePath = [string[]]$path
                        DisplayPath = $path -join '\'
                        Depth = $Depth
                        DefaultFolder = $defaultName
                        DefaultAncestor = $defaultAncestor
                        DefaultRelativePath = [string[]]$defaultPath
                        Count = $statistics.Count
                        Size = $statistics.Size
                    })
                }
                $descendants = Get-TreeChildren `
                    -Folder $child `
                    -ParentPath $path `
                    -Depth ($Depth + 1) `
                    -DefaultFolders $DefaultFolders `
                    -ExcludedFolders $ExcludedFolders `
                    -MailItemClass $MailItemClass `
                    -MailFolderItemType $MailFolderItemType `
                    -ParentDefaultFolder $defaultAncestor `
                    -ParentDefaultPath $defaultPath
                foreach ($descendant in $descendants) {
                    $result.Add($descendant)
                }
            }
            finally {
                if ($null -ne $child) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($child)
                }
            }
        }
    }
    finally {
        if ($null -ne $children) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($children)
        }
    }
    return ,$result
}


function Get-OutlookFolderTree {
    param(
        $Namespace,
        [string]$StoreId,
        $DefaultFolders,
        [string[]]$ExcludedFolders,
        [int]$MailItemClass,
        [int]$MailFolderItemType
    )
    $store = $null
    $root = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        $root = $store.GetRootFolder()
        if ($null -eq $root) {
            throw 'Unable to locate the Outlook root folder.'
        }
        if ([string]$root.StoreID -ne $StoreId) {
            throw 'The Outlook root folder belongs to an unexpected store.'
        }
        $defaults = Get-TreeDefaultFolders `
            -Store $store `
            -DefaultFolders $DefaultFolders
        return ,(Get-TreeChildren `
            -Folder $root `
            -ParentPath @() `
            -Depth 0 `
            -DefaultFolders $defaults `
            -ExcludedFolders $ExcludedFolders `
            -MailItemClass $MailItemClass `
            -MailFolderItemType $MailFolderItemType)
    }
    finally {
        if ($null -ne $root) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($root)
        }
        if ($null -ne $store) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($store)
        }
    }
}


# ==================================================
# OUTLOOK FOLDER PATH RESOLUTION
# ==================================================

function Resolve-TreeFolder {
    param(
        $Namespace,
        [string]$StoreId,
        [string[]]$RelativePath
    )
    $store = $null
    $current = $null
    try {
        $store = $Namespace.GetStoreFromID($StoreId)
        $current = $store.GetRootFolder()
        if ($null -eq $current) {
            throw 'Unable to locate the Outlook root folder.'
        }
        if ([string]$current.StoreID -ne $StoreId) {
            throw 'The Outlook root folder belongs to an unexpected store.'
        }
        foreach ($name in $RelativePath) {
            $children = $null
            $next = $null
            try {
                $children = $current.Folders
                $next = $children.Item($name)
                if ($null -eq $next) {
                    throw "Source folder not found: $($RelativePath -join '\')"
                }
                if ([string]$next.StoreID -ne $StoreId) {
                    throw 'Resolved folder belongs to an unexpected Outlook store.'
                }
            }
            catch {
                if ($null -ne $next) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($next)
                }
                throw "Unable to resolve source folder '$($RelativePath -join '\')': $($_.Exception.Message)"
            }
            finally {
                if ($null -ne $children) {
                    [void][Runtime.InteropServices.Marshal]::ReleaseComObject($children)
                }
            }
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($current)
            $current = $next
        }
        $result = $current
        $current = $null
        return $result
    }
    finally {
        if ($null -ne $current) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($current)
        }
        if ($null -ne $store) {
            [void][Runtime.InteropServices.Marshal]::ReleaseComObject($store)
        }
    }
}


# ==================================================
# FOLDER LIST CONSTRUCTION
# ==================================================

function New-OutlookFolderListItem {
    param(
        $Folder,
        [bool]$Checked = $false
    )
    $indent = '    ' * $Folder.Depth
    $name = '{0}{1}' -f $indent, $Folder.Name
    $item = New-Object System.Windows.Forms.ListViewItem($name)
    [void]$item.SubItems.Add(('{0:N0}' -f $Folder.Count))
    [void]$item.SubItems.Add((Format-TreeSize -Size $Folder.Size))
    $item.Tag = $Folder
    $item.Checked = $Checked
    return $item
}


function Set-TreeFolderList {
    param(
        [System.Windows.Forms.ListView]$List,
        $Folders
    )
    $List.BeginUpdate()
    try {
        $List.Items.Clear()
        foreach ($folder in $Folders) {
            $item = New-OutlookFolderListItem `
                -Folder $folder `
                -Checked $false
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
    param(
        [System.Windows.Forms.ListView]$List,
        [bool]$Checked
    )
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
    $folders = [long]0
    $emails = [long]0
    $size = [long]0
    foreach ($item in $List.CheckedItems) {
        if ($null -ne $item.Tag) {
            $folders++
            $emails += [long]$item.Tag.Count
            $size += [long]$item.Tag.Size
        }
    }
    return [PSCustomObject]@{
        Folders = $folders
        Emails = $emails
        Size = $size
        FormattedSize = Format-TreeSize -Size $size
    }
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'Get-TreeDefaultFolders'
    'Get-TreeFolderStatistics'
    'Format-TreeSize'
    'Get-TreeChildren'
    'Get-OutlookFolderTree'
    'Resolve-TreeFolder'
    'New-OutlookFolderListItem'
    'Set-TreeFolderList'
    'Get-TreeSelection'
    'Set-TreeSelection'
    'Get-TreeSelectionTotals'
)