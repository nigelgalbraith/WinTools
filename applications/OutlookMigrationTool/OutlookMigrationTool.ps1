#requires -Version 5.1

# ==================================================
# STATUS: RUNTIME UNTESTED
# ==================================================


# ==================================================
# APPLICATION CONSTANTS
# ==================================================

$ROOT = $PSScriptRoot
$CONFIG_PATH = Join-Path $ROOT 'config/OutlookMigrationConfig.json'
$MODULES = @(
    'modules/FileUtils.psm1'
    'modules/TreeUtils.psm1'
    'modules/OutlookUtils.psm1'
    'modules/MigrationUtils.psm1'
    'modules/GuiUtils.psm1'
    'modules/LoggingUtils.psm1'
)

$ASSEMBLIES = @('System.Windows.Forms', 'System.Drawing')
$DATE_RANGES = @(
    'All emails'
    'Last 12 months'
    'Last 2 years'
    'Last 5 years'
    'Custom range'
)

$LOG_EXTENSION = '.log'
$LOG_PREFIX = 'OutlookMigration'
$TIMESTAMP_FORMAT = 'yyyy-MM-dd HH:mm:ss'
$FILENAME_FORMAT = 'yyyyMMdd-HHmmss-fff'


# ==================================================
# CONFIGURATION READING AND VALIDATION
# ==================================================

function Read-ApplicationConfig {
    param([string]$Path)
    return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop |
        ConvertFrom-Json -ErrorAction Stop
}


function Test-ApplicationConfig {
    param($Config)
    foreach ($section in @('window', 'fonts', 'colours', 'layout', 'outlook', 'backup', 'logging', 'migration')) {
        if ($null -eq $Config.$section) {
            throw "Missing configuration section: $section"
        }
    }
    if ($Config.window.minimum_width -le 0 -or
        $Config.window.minimum_height -le 0 -or
        $Config.window.width -lt $Config.window.minimum_width -or
        $Config.window.height -lt $Config.window.minimum_height) {
        throw 'Invalid window dimensions.'
    }
    if ($Config.layout.source_width_percent -le 0 -or
        $Config.layout.destination_width_percent -le 0 -or
        ($Config.layout.source_width_percent + $Config.layout.destination_width_percent) -ne 100) {
        throw 'Invalid panel percentages.'
    }
    if ($Config.outlook.account_types.imap -ne 2 -or
        $Config.outlook.account_types.pop3 -ne 1 -or
        $Config.outlook.account_types.exchange -ne 0) {
        throw 'Incorrect Outlook account type constants.'
    }
    if ($Config.layout.folder_height_percent -le 0 -or
        $Config.layout.log_height_percent -le 0 -or
        ($Config.layout.folder_height_percent + $Config.layout.log_height_percent) -ne 100) {
        throw 'Invalid folder and log percentages.'
    }
    foreach ($name in @('padding', 'spacing', 'button_padding', 'button_height', 'heading_height', 'actions_height', 'status_height')) {
        if ($null -eq $Config.layout.$name -or $Config.layout.$name -lt 0) {
            throw "Invalid layout setting: $name"
        }
    }
    if ($Config.migration.date_range -notin $DATE_RANGES -or
        $Config.migration.skip_duplicates -isnot [bool] -or
        $Config.migration.preserve_folder_structure -isnot [bool]) {
        throw 'Invalid migration settings.'
    }
    if ([string]::IsNullOrWhiteSpace($Config.backup.location) -or
        [string]::IsNullOrWhiteSpace($Config.backup.working_location) -or
        [string]::IsNullOrWhiteSpace($Config.logging.location)) {
        throw 'Invalid backup, working or logging location.'
    }
    if ($Config.outlook.profile_switch_timeout_seconds -le 0 -or
        $Config.outlook.shutdown_timeout_seconds -le 0 -or
        $Config.outlook.poll_interval_ms -le 0) {
        throw 'Invalid Outlook timeout settings.'
    }
    if ($Config.backup.buffer_size_bytes -le 0) {
        throw 'Invalid backup buffer size.'
    }
    if ($Config.outlook.pst_extension -ne '.pst' -or
        $Config.outlook.pst_store_type -ne 3) {
        throw 'Invalid Outlook PST settings.'
    }
    if (@($Config.migration.destination_account_types).Count -eq 0) {
        throw 'No destination account types configured.'
    }
    foreach ($type in $Config.migration.destination_account_types) {
        if ($type -notin @('imap', 'exchange')) {
            throw "Unsupported destination account type: $type"
        }
    }
}


# ==================================================
# APPLICATION INTERFACE
# ==================================================

function New-ApplicationControls {
    param($Config, $Fonts, $Colours, $Form)
    $layout = $Config.layout
    $labelArgs = @{
        Font = $Fonts.Heading
        Foreground = $Colours.foreground
        Spacing = $layout.spacing
    }
    $buttonArgs = @{
        Font = $Fonts.Normal
        Background = $Colours.button_background
        Foreground = $Colours.button_foreground
        Height = $layout.button_height
        Padding = $layout.button_padding
        Spacing = $layout.spacing
    }
    $textArgs = @{
        Font = $Fonts.Normal
        Background = $Colours.list_background
        Foreground = $Colours.list_foreground
        Spacing = $layout.spacing
    }
    $rows = @(
        @{ Type = 'Absolute'; Height = ($layout.heading_height + 3 * $layout.actions_height) }
        @{ Type = 'Absolute'; Height = $layout.heading_height }
        @{ Type = 'Percent'; Height = $layout.folder_height_percent }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = ($layout.heading_height + 2 * $layout.actions_height) }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = $layout.status_height }
        @{ Type = 'Percent'; Height = $layout.log_height_percent }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = $layout.status_height }
    )
    $main = New-GuiLayout -Rows $rows -ColumnPercentages @(100) -Padding $layout.padding
    # SOURCE AND DESTINATION
    $body = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(
            $layout.source_width_percent
            $layout.destination_width_percent
        )
    $main.Controls.Add($body, 0, 0)
    $profileRows = @(
        @{ Type = 'Absolute'; Height = $layout.heading_height }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
    )
    $left = New-GuiLayout -Rows $profileRows -ColumnPercentages @(100) -Spacing $layout.spacing
    $right = New-GuiLayout -Rows $profileRows -ColumnPercentages @(100) -Spacing $layout.spacing
    $body.Controls.Add($left, 0, 0)
    $body.Controls.Add($right, 1, 0)
    $sourceLabel = New-GuiLabel -Text 'Source Outlook profile' @labelArgs
    $destinationLabel = New-GuiLabel -Text 'Destination Outlook profile' @labelArgs
    $left.Controls.Add($sourceLabel, 0, 0)
    $right.Controls.Add($destinationLabel, 0, 0)
    $sourceProfile = New-Object System.Windows.Forms.ComboBox
    $sourceStore = New-Object System.Windows.Forms.ComboBox
    $destinationProfile = New-Object System.Windows.Forms.ComboBox
    $destinationStore = New-Object System.Windows.Forms.ComboBox
    foreach ($combo in @($sourceProfile, $sourceStore, $destinationProfile, $destinationStore)) {
        $combo.Dock = 'Fill'
        $combo.DropDownStyle = 'DropDownList'
        $combo.Font = $Fonts.Normal
        $combo.BackColor = $Colours.list_background
        $combo.ForeColor = $Colours.list_foreground
    }
    $left.Controls.Add($sourceProfile, 0, 1)
    $left.Controls.Add($sourceStore, 0, 2)
    $right.Controls.Add($destinationProfile, 0, 1)
    $right.Controls.Add($destinationStore, 0, 2)
    $createProfile = New-GuiButton -Text 'Create New Profile...' @buttonArgs
    $left.Controls.Add($createProfile, 0, 3)
    $accountType = New-GuiLabel `
        -Text 'Destination account not selected' `
        -Font $Fonts.Normal `
        -Foreground $Colours.foreground `
        -Spacing $layout.spacing
    $right.Controls.Add($accountType, 0, 3)
    # EMAIL FOLDERS
    $folderLabel = New-GuiLabel -Text 'Email folders' @labelArgs
    $main.Controls.Add($folderLabel, 0, 1)
    $folders = New-Object System.Windows.Forms.ListView
    $folders.Dock = 'Fill'
    $folders.View = 'Details'
    $folders.CheckBoxes = $true
    $folders.FullRowSelect = $true
    $folders.HideSelection = $false
    $folders.Font = $Fonts.Normal
    $folders.BackColor = $Colours.list_background
    $folders.ForeColor = $Colours.list_foreground
    [void]$folders.Columns.Add('Folder name')
    [void]$folders.Columns.Add('Emails')
    [void]$folders.Columns.Add('Size')
    $folders.Add_SizeChanged({
        param($sender, $eventArgs)
        $width = $sender.ClientSize.Width -
            [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth
        if ($width -gt 0) {
            $sender.Columns[0].Width = [int]($width * 0.60)
            $sender.Columns[1].Width = [int]($width * 0.20)
            $sender.Columns[2].Width = [int]($width * 0.20)
        }
    })
    $main.Controls.Add($folders, 0, 2)
    # SELECTION ACTIONS
    $selectionActions = New-GuiFlowPanel -Spacing $layout.spacing
    $selectAll = New-GuiButton -Text 'Select All' @buttonArgs
    $clearAll = New-GuiButton -Text 'Clear All' @buttonArgs
    $selectionStatus = New-GuiLabel `
        -Text '0 folders selected' `
        -Font $Fonts.Normal `
        -Foreground $Colours.foreground `
        -Spacing $layout.spacing
    $selectionStatus.Dock = 'None'
    $selectionStatus.AutoSize = $true
    $selectionActions.Controls.Add($selectAll)
    $selectionActions.Controls.Add($clearAll)
    $selectionActions.Controls.Add($selectionStatus)
    $main.Controls.Add($selectionActions, 0, 3)
    # DATE RANGE AND BACKUP LOCATION
    $settings = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(
            $layout.source_width_percent
            $layout.destination_width_percent
        )
    $main.Controls.Add($settings, 0, 4)
    $settingsRows = @(
        @{ Type = 'Absolute'; Height = $layout.heading_height }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
        @{ Type = 'Absolute'; Height = $layout.actions_height }
    )
    $datePanel = New-GuiLayout -Rows $settingsRows -ColumnPercentages @(100)
    $backupPanel = New-GuiLayout -Rows $settingsRows -ColumnPercentages @(100)
    $settings.Controls.Add($datePanel, 0, 0)
    $settings.Controls.Add($backupPanel, 1, 0)
    $dateLabel = New-GuiLabel -Text 'Email date range' @labelArgs
    $backupLabel = New-GuiLabel -Text 'Backup location' @labelArgs
    $datePanel.Controls.Add($dateLabel, 0, 0)
    $backupPanel.Controls.Add($backupLabel, 0, 0)
    $dateRange = New-Object System.Windows.Forms.ComboBox
    $dateRange.Dock = 'Fill'
    $dateRange.DropDownStyle = 'DropDownList'
    $dateRange.Items.AddRange([object[]]$DATE_RANGES)
    $dateRange.SelectedItem = $Config.migration.date_range
    $datePanel.Controls.Add($dateRange, 0, 1)
    $dateRow = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(50, 50)
    $dateFrom = New-Object System.Windows.Forms.DateTimePicker
    $dateTo = New-Object System.Windows.Forms.DateTimePicker
    foreach ($picker in @($dateFrom, $dateTo)) {
        $picker.Dock = 'Fill'
        $picker.Format = 'Short'
        $picker.Enabled = ($dateRange.SelectedItem -eq 'Custom range')
    }
    $dateFrom.Value = (Get-Date).AddYears(-1)
    $dateTo.Value = Get-Date
    $dateRow.Controls.Add($dateFrom, 0, 0)
    $dateRow.Controls.Add($dateTo, 1, 0)
    $datePanel.Controls.Add($dateRow, 0, 2)
    $backupRow = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(75, 25)
    $backup = New-GuiTextBox @textArgs
    $backupBrowse = New-GuiButton -Text 'Browse...' @buttonArgs
    $backupRow.Controls.Add($backup, 0, 0)
    $backupRow.Controls.Add($backupBrowse, 1, 0)
    $backupPanel.Controls.Add($backupRow, 0, 1)
    # MIGRATION OPTIONS
    $options = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(50, 50)
    $skipDuplicates = New-GuiCheckBox `
        -Text 'Skip duplicates' `
        -Font $Fonts.Normal `
        -Foreground $Colours.foreground `
        -Height $layout.button_height `
        -Spacing $layout.spacing
    $preserveStructure = New-GuiCheckBox `
        -Text 'Preserve folder structure' `
        -Font $Fonts.Normal `
        -Foreground $Colours.foreground `
        -Height $layout.button_height `
        -Spacing $layout.spacing
    $skipDuplicates.Checked = $Config.migration.skip_duplicates
    $preserveStructure.Checked = $Config.migration.preserve_folder_structure
    $options.Controls.Add($skipDuplicates, 0, 0)
    $options.Controls.Add($preserveStructure, 1, 0)
    $main.Controls.Add($options, 0, 5)
    # PROGRESS AND LOG
    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Dock = 'Fill'
    $main.Controls.Add($progress, 0, 6)
    $log = New-Object System.Windows.Forms.TextBox
    $log.Multiline = $true
    $log.ReadOnly = $true
    $log.ScrollBars = 'Vertical'
    $log.Dock = 'Fill'
    $log.Font = $Fonts.Normal
    $log.BackColor = $Colours.list_background
    $log.ForeColor = $Colours.list_foreground
    $main.Controls.Add($log, 0, 7)
    # APPLICATION ACTIONS
    $actions = New-GuiFlowPanel -Spacing $layout.spacing
    $openLog = New-GuiButton -Text 'Open Log' @buttonArgs
    $start = New-GuiButton -Text 'Start Migration' @buttonArgs
    $cancel = New-GuiButton -Text 'Cancel' @buttonArgs
    $close = New-GuiButton -Text 'Close' @buttonArgs
    foreach ($button in @($openLog, $start, $cancel, $close)) {
        $actions.Controls.Add($button)
    }
    $start.Enabled = $false
    $cancel.Enabled = $false
    $createProfile.Enabled = $false
    $main.Controls.Add($actions, 0, 8)
    $status = New-GuiLabel `
        -Text 'Ready' `
        -Font $Fonts.Normal `
        -Foreground $Colours.foreground `
        -Spacing $layout.spacing
    $main.Controls.Add($status, 0, 9)
    $Form.Controls.Add($main)
    return @{
        Body = $body
        SourceProfile = $sourceProfile
        SourceStore = $sourceStore
        DestinationProfile = $destinationProfile
        DestinationStore = $destinationStore
        CreateProfile = $createProfile
        AccountType = $accountType
        Folders = $folders
        SelectAll = $selectAll
        ClearAll = $clearAll
        SelectionStatus = $selectionStatus
        DateRange = $dateRange
        DateFrom = $dateFrom
        DateTo = $dateTo
        Backup = $backup
        BackupBrowse = $backupBrowse
        SkipDuplicates = $skipDuplicates
        PreserveStructure = $preserveStructure
        Progress = $progress
        Log = $log
        OpenLog = $openLog
        Start = $start
        Cancel = $cancel
        Close = $close
        Status = $status
    }
}


# ==================================================
# APPLICATION OPERATIONS
# ==================================================

function Show-FolderDialog {
    param($Owner, [string]$Path, [bool]$AllowNew)
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    try {
        $dialog.ShowNewFolderButton = $AllowNew
        if ([IO.Directory]::Exists($Path)) {
            $dialog.SelectedPath = $Path
        }
        if ($dialog.ShowDialog($Owner) -eq 'OK') {
            return $dialog.SelectedPath
        }
    }
    finally {
        $dialog.Dispose()
    }
}


function Resolve-ApplicationPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'A directory path must be supplied.'
    }
    $desktop = [Environment]::GetFolderPath('DesktopDirectory')
    $resolved = $Path.Trim().Replace('%DESKTOP%', $desktop)
    $resolved = [Environment]::ExpandEnvironmentVariables($resolved)
    if ($resolved -notmatch '^(?:[a-zA-Z]:[\\/]|\\\\[^\\]+\\[^\\]+)') {
        throw 'Select an absolute directory path.'
    }
    return [IO.Path]::GetFullPath($resolved)
}


function Write-ApplicationLog {
    param($Context, [string]$Message)
    $line = Format-LogMessage `
        -Message $Message `
        -TimestampFormat $TIMESTAMP_FORMAT
    Write-LogMessage -Writer $Context.LogWriter -Message $line
    $Context.Controls.Log.AppendText(
        $line + [Environment]::NewLine
    )
    $Context.Controls.Log.SelectionStart = $Context.Controls.Log.TextLength
    $Context.Controls.Log.SelectionLength = 0
    $Context.Controls.Log.ScrollToCaret()
    $Context.Controls.Status.Text = $Message
    $Context.Controls.Status.Refresh()
    $Context.Controls.Log.Refresh()
}


# ==================================================
# APPLICATION STATE
# ==================================================

function Confirm-ApplicationAction {
    param($Context, [string]$Message)
    return (
        [System.Windows.Forms.MessageBox]::Show(
            $Context.Form,
            $Message,
            'Outlook Migration Tool',
            'YesNo',
            'Warning',
            'Button2'
        ) -eq 'Yes'
    )
}


function Update-ApplicationSelection {
    param($Context)
    $controls = $Context.Controls
    $totals = Get-TreeSelectionTotals -List $controls.Folders
    $controls.SelectionStatus.Text = '{0} folders | {1} emails | {2}' -f `
        $totals.Folders,
        $totals.Emails,
        $totals.FormattedSize
    $controls.Start.Enabled = (
        -not $Context.Busy -and
        $null -ne $controls.SourceProfile.SelectedItem -and
        $null -ne $controls.SourceStore.SelectedItem -and
        $null -ne $controls.DestinationProfile.SelectedItem -and
        $null -ne $controls.DestinationStore.SelectedItem -and
        $totals.Folders -gt 0
    )
}


function Set-ApplicationBusy {
    param(
        $Context,
        [bool]$Busy,
        [bool]$Cancellable = $false
    )
    $Context.Busy = $Busy
    $controls = $Context.Controls
    foreach ($name in @(
        'SourceProfile'
        'SourceStore'
        'DestinationProfile'
        'DestinationStore'
        'CreateProfile'
        'Folders'
        'SelectAll'
        'ClearAll'
        'DateRange'
        'Backup'
        'BackupBrowse'
        'SkipDuplicates'
        'PreserveStructure'
        'OpenLog'
        'Close'
    )) {
        $controls[$name].Enabled = -not $Busy
    }
    $controls.SourceStore.Enabled = (
        -not $Busy -and $controls.SourceStore.Items.Count -gt 0
    )
    $controls.DestinationStore.Enabled = (
        -not $Busy -and $controls.DestinationStore.Items.Count -gt 0
    )
    $controls.SelectAll.Enabled = (
        -not $Busy -and $controls.Folders.Items.Count -gt 0
    )
    $controls.ClearAll.Enabled = $controls.SelectAll.Enabled
    $controls.DateFrom.Enabled = (
        -not $Busy -and
        $controls.DateRange.SelectedItem -eq 'Custom range'
    )
    $controls.DateTo.Enabled = $controls.DateFrom.Enabled
    $controls.Cancel.Enabled = (
        $Busy -and $Cancellable -and -not $Context.CancelRequested
    )
    Update-ApplicationSelection -Context $Context
    $Context.Form.Refresh()
}


# ==================================================
# OUTLOOK PROFILE MANAGEMENT
# ==================================================

function Open-ApplicationProfile {
    param($Context, [string]$Profile)
    $settings = $Context.Config.outlook
    if ([string]::IsNullOrWhiteSpace($Profile)) {
        throw 'Select an Outlook profile.'
    }
    if ($null -ne $Context.Connection) {
        $current = $null
        if (Test-OutlookRunning -ProcessName $settings.process_name) {
            try {
                $current = [string]$Context.Connection.Namespace.CurrentProfileName
            }
            catch {
                $current = $null
            }
        }
        if ([string]::IsNullOrWhiteSpace($current)) {
            Disconnect-Outlook -Connection $Context.Connection
            $Context.Connection = $null
        }
        elseif ($current -eq $Profile) {
            return
        }
    }
    if (Test-OutlookRunning -ProcessName $settings.process_name) {
        if ($null -eq $Context.Connection) {
            try {
                $Context.Connection = Connect-Outlook `
                    -Profile '' `
                    -ComObject $settings.com_object `
                    -NamespaceName $settings.namespace
            }
            catch {
                $Context.Connection = $null
            }
        }
        if ($null -ne $Context.Connection -and
            $Context.Connection.Profile -eq $Profile) {
            return
        }
        if (-not (Confirm-ApplicationAction `
            -Context $Context `
            -Message "Save any open Outlook work. Close Outlook and open profile '$Profile'?")) {
            throw 'Profile change cancelled.'
        }
        Close-ApplicationOutlook -Context $Context
    }
    Write-ApplicationLog `
        -Context $Context `
        -Message "Opening Outlook profile: $Profile"
    $Context.Connection = Switch-OutlookProfile `
        -Connection $Context.Connection `
        -Profile $Profile `
        -OutlookPath $Context.OutlookPath `
        -Settings $settings
    Write-ApplicationLog `
        -Context $Context `
        -Message "Connected to Outlook profile: $Profile"
}


function Close-ApplicationOutlook {
    param($Context)
    $settings = $Context.Config.outlook
    Write-ApplicationLog `
        -Context $Context `
        -Message 'Waiting for Outlook to close.'
    try {
        if (Test-OutlookRunning -ProcessName $settings.process_name) {
            if ($null -eq $Context.Connection) {
                try {
                    $Context.Connection = Connect-Outlook `
                        -Profile '' `
                        -ComObject $settings.com_object `
                        -NamespaceName $settings.namespace
                }
                catch {
                    $Context.Connection = $null
                }
            }
            if ($null -eq $Context.Connection) {
                [void][System.Windows.Forms.MessageBox]::Show(
                    $Context.Form,
                    'Close Outlook manually, then click OK.',
                    'Close Outlook',
                    'OK',
                    'Information'
                )
            }
        }
        Close-Outlook `
            -Connection $Context.Connection `
            -ProcessName $settings.process_name `
            -TimeoutSeconds $settings.shutdown_timeout_seconds `
            -PollIntervalMs $settings.poll_interval_ms
    }
    finally {
        Disconnect-Outlook -Connection $Context.Connection
        $Context.Connection = $null
    }
    Write-ApplicationLog -Context $Context -Message 'Outlook is closed.'
}


function Update-ApplicationProfiles {
    param($Context)
    $controls = $Context.Controls
    $profiles = Get-OutlookProfiles `
        -RegistryPath $Context.Config.outlook.registry_paths
    $controls.SourceProfile.Items.Clear()
    $controls.DestinationProfile.Items.Clear()
    $controls.SourceStore.Items.Clear()
    $controls.DestinationStore.Items.Clear()
    $controls.Folders.Items.Clear()
    $controls.AccountType.Text = 'Destination account not selected'
    $controls.Progress.Value = 0
    foreach ($profile in $profiles) {
        [void]$controls.SourceProfile.Items.Add($profile)
        [void]$controls.DestinationProfile.Items.Add($profile)
    }
    Update-ApplicationSelection -Context $Context
    Write-ApplicationLog `
        -Context $Context `
        -Message ('Discovered {0} Outlook profiles.' -f $profiles.Count)
}


function Update-ApplicationStores {
    param($Context, [bool]$Source)
    $controls = $Context.Controls
    $settings = $Context.Config.outlook
    if ($Source) {
        $controls.SourceStore.Items.Clear()
        $controls.Folders.Items.Clear()
        $profileControl = $controls.SourceProfile
    }
    else {
        $controls.DestinationStore.Items.Clear()
        $controls.AccountType.Text = 'Destination account not selected'
        $profileControl = $controls.DestinationProfile
    }
    $profile = [string]$profileControl.SelectedItem
    if ([string]::IsNullOrWhiteSpace($profile)) {
        return
    }
    try {
        Open-ApplicationProfile -Context $Context -Profile $profile
        if ($Source) {
            $stores = Get-OutlookPstStores `
                -Namespace $Context.Connection.Namespace `
                -Extension $settings.pst_extension
            $controls.SourceStore.DisplayMember = 'DisplayName'
            foreach ($store in $stores) {
                $store | Add-Member `
                    -NotePropertyName DisplayName `
                    -NotePropertyValue ('{0} - {1}' -f $store.Name, $store.FilePath)
                [void]$controls.SourceStore.Items.Add($store)
            }
            Write-ApplicationLog `
                -Context $Context `
                -Message ('Found {0} PST data files.' -f $stores.Count)
        }
        else {
            $accounts = Get-OutlookDestinationAccounts `
                -Namespace $Context.Connection.Namespace `
                -AccountTypes $settings.account_types `
                -AllowedTypes $Context.Config.migration.destination_account_types
            $controls.DestinationStore.DisplayMember = 'DisplayName'
            foreach ($account in $accounts) {
                [void]$controls.DestinationStore.Items.Add($account)
            }
            Write-ApplicationLog `
                -Context $Context `
                -Message ('Found {0} IMAP or Exchange accounts.' -f $accounts.Count)
        }
    }
    catch {
        $profileControl.SelectedIndex = -1
        if ($Source) {
            $controls.SourceStore.Items.Clear()
            $controls.Folders.Items.Clear()
        }
        else {
            $controls.DestinationStore.Items.Clear()
        }
        throw
    }
}


function Update-ApplicationFolders {
    param($Context)
    $controls = $Context.Controls
    $settings = $Context.Config.outlook
    $controls.Folders.Items.Clear()
    $store = $controls.SourceStore.SelectedItem
    if ($null -eq $store) {
        return
    }
    try {
        Open-ApplicationProfile `
            -Context $Context `
            -Profile $controls.SourceProfile.SelectedItem
        $currentStore = Get-OutlookStoreByPath `
            -Namespace $Context.Connection.Namespace `
            -Path $store.FilePath
        if ($null -eq $currentStore) {
            throw 'The selected source PST is no longer attached.'
        }
        try {
            $store.StoreId = [string]$currentStore.StoreID
        }
        finally {
            Release-OutlookObject -Object $currentStore
        }
        Write-ApplicationLog `
            -Context $Context `
            -Message 'Reading email folders, counts and sizes.'
        $folders = Get-OutlookFolderTree `
            -Namespace $Context.Connection.Namespace `
            -StoreId $store.StoreId `
            -DefaultFolders $settings.default_folders `
            -ExcludedFolders $Context.Config.migration.excluded_default_folders `
            -MailItemClass $settings.mail_item_class `
            -MailFolderItemType $settings.mail_folder_item_type
        Set-TreeFolderList `
            -List $controls.Folders `
            -Folders $folders
        Write-ApplicationLog `
            -Context $Context `
            -Message ('Loaded {0} email folders.' -f $folders.Count)
    }
    catch {
        $controls.SourceStore.SelectedIndex = -1
        $controls.Folders.Items.Clear()
        throw
    }
}


# ==================================================
# MIGRATION CONTROLLER
# ==================================================

function Invoke-ApplicationMigration {
    param($Context)
    $controls = $Context.Controls
    $config = $Context.Config
    $settings = $config.outlook
    $source = $controls.SourceStore.SelectedItem
    $account = $controls.DestinationStore.SelectedItem
    $profile = [string]$controls.DestinationProfile.SelectedItem
    $selected = Get-TreeSelection -List $controls.Folders
    $skipDuplicates = $controls.SkipDuplicates.Checked
    $preserveStructure = $controls.PreserveStructure.Checked
    if ($null -eq $source -or
        $null -eq $account -or
        [string]::IsNullOrWhiteSpace($profile) -or
        $selected.Count -eq 0) {
        throw 'Select source PST, email folders and destination mailbox.'
    }
    if ($controls.SourceProfile.SelectedItem -eq $profile) {
        throw 'Select a separate destination Outlook profile.'
    }
    $range = Get-MigrationDateRange `
        -Range $controls.DateRange.SelectedItem `
        -From $controls.DateFrom.Value `
        -To $controls.DateTo.Value
    $backupDirectory = Resolve-ApplicationPath -Path $controls.Backup.Text
    $workingDirectory = Resolve-ApplicationPath -Path $config.backup.working_location
    if ($backupDirectory.TrimEnd('\') -eq $workingDirectory.TrimEnd('\')) {
        throw 'Backup and working directories must be different.'
    }
    $drive = New-Object System.IO.DriveInfo(
        [IO.Path]::GetPathRoot($workingDirectory)
    )
    if ($drive.DriveType -ne [IO.DriveType]::Fixed) {
        throw 'The working PST must be located on a local fixed drive.'
    }
    foreach ($cloudPath in @($env:OneDrive, $env:OneDriveConsumer, $env:OneDriveCommercial)) {
        if (-not [string]::IsNullOrWhiteSpace($cloudPath)) {
            $cloudRoot = [IO.Path]::GetFullPath($cloudPath).TrimEnd('\') + '\'
            $workingPrefix = $workingDirectory.TrimEnd('\') + '\'
            if ($workingPrefix.StartsWith($cloudRoot, [StringComparison]::OrdinalIgnoreCase)) {
                throw 'The working PST cannot be stored in a OneDrive directory.'
            }
        }
    }
    Assert-SafePath -Path $workingDirectory
    $paths = New-MigrationPaths `
        -Source $source.FilePath `
        -BackupDirectory $backupDirectory `
        -WorkingDirectory $workingDirectory `
        -Settings $config.backup `
        -Extension $settings.pst_extension
    $confirmation = @(
        "Source PST: $($paths.Source)"
        "Destination profile: $profile"
        "Destination mailbox: $($account.DisplayName)"
        "Selected folders: $($selected.Count)"
        "Date range: $($controls.DateRange.SelectedItem)"
        "Skip duplicates: $skipDuplicates"
        "Preserve folder structure: $preserveStructure"
        ''
        "Backup: $($paths.Backup)"
        "Working copy: $($paths.Working)"
        ''
        'Outlook will close to create the backup.'
        'Save any open Outlook work before continuing.'
        ''
        'Prepare migration?'
    ) -join [Environment]::NewLine
    if (-not (Confirm-ApplicationAction -Context $Context -Message $confirmation)) {
        return
    }
    $Context.CancelRequested = $false
    $controls.Progress.Value = 0
    $stats = New-MigrationStatistics
    $workingId = $null
    $mountAttempted = $false
    $backup = $null
    $namespace = $null
    $migrationError = $null
    $cleanupError = $null
    $plans = New-Object 'System.Collections.Generic.List[object]'
    $destinations = @{}
    Set-ApplicationBusy `
        -Context $Context `
        -Busy $true `
        -Cancellable $true
    try {
        Write-ApplicationLog -Context $Context -Message 'Migration preparation started.'
        Write-ApplicationLog -Context $Context -Message "Source PST: $($paths.Source)"
        Write-ApplicationLog -Context $Context -Message "Destination: $($account.DisplayName)"
        Write-ApplicationLog -Context $Context -Message "Backup path: $($paths.Backup)"
        Write-ApplicationLog -Context $Context -Message "Working path: $($paths.Working)"
        Close-ApplicationOutlook -Context $Context
        [System.Windows.Forms.Application]::DoEvents()
        if ($Context.CancelRequested) {
            return
        }
        [void][IO.Directory]::CreateDirectory($workingDirectory)
        Assert-SafePath -Path $workingDirectory
        Write-ApplicationLog `
            -Context $Context `
            -Message 'Creating verified backup and working PST. Please wait.'
        $backup = New-MigrationBackup `
            -Paths $paths `
            -Settings $config.backup `
            -Extension $settings.pst_extension
        if (-not $backup.Verified) {
            throw 'Migration backup verification failed.'
        }
        Write-ApplicationLog `
            -Context $Context `
            -Message "Verified backup: $($paths.Backup)"
        Write-ApplicationLog `
            -Context $Context `
            -Message "Backup SHA256: $($backup.Backup.Hash)"
        Write-ApplicationLog `
            -Context $Context `
            -Message "Verified working PST: $($paths.Working)"
        [System.Windows.Forms.Application]::DoEvents()
        if ($Context.CancelRequested) {
            return
        }
        Open-ApplicationProfile -Context $Context -Profile $profile
        $namespace = $Context.Connection.Namespace
        $verifiedAccount = Assert-OutlookDestinationAccount `
            -Namespace $namespace `
            -StoreId $account.StoreId `
            -Address $account.Address `
            -AccountTypes $settings.account_types `
            -AllowedTypes $config.migration.destination_account_types
        if ($verifiedAccount.AccountType -ne $account.AccountType) {
            throw 'The destination account type has changed.'
        }
        foreach ($protectedPath in @($paths.Source, $paths.Backup)) {
            $protectedStore = Get-OutlookStoreByPath `
                -Namespace $namespace `
                -Path $protectedPath
            if ($null -ne $protectedStore) {
                Release-OutlookObject -Object $protectedStore
                throw "A protected PST is attached to the destination profile: $protectedPath"
            }
        }
        [System.Windows.Forms.Application]::DoEvents()
        if ($Context.CancelRequested) {
            return
        }
        Write-ApplicationLog `
            -Context $Context `
            -Message 'Attaching the working PST.'
        $existing = Get-OutlookStoreByPath `
            -Namespace $namespace `
            -Path $paths.Working
        if ($null -ne $existing) {
            Release-OutlookObject -Object $existing
            throw 'The working PST is already attached.'
        }
        $mountAttempted = $true
        $store = Mount-OutlookStore `
            -Namespace $namespace `
            -Path $paths.Working `
            -Extension $settings.pst_extension `
            -StoreType $settings.pst_store_type
        try {
            $workingId = [string]$store.StoreID
        }
        finally {
            Release-OutlookObject -Object $store
        }
        if ([string]::IsNullOrWhiteSpace($workingId) -or
            $workingId -eq $verifiedAccount.StoreId) {
            throw 'Invalid working PST store identifier.'
        }
        # PREPARE SELECTED EMAILS
        foreach ($folder in $selected) {
            [System.Windows.Forms.Application]::DoEvents()
            if ($Context.CancelRequested) {
                return
            }
            Write-ApplicationLog `
                -Context $Context `
                -Message "Preparing folder: $($folder.DisplayPath)"
            $sourceFolder = Resolve-TreeFolder `
                -Namespace $namespace `
                -StoreId $workingId `
                -RelativePath $folder.RelativePath
            try {
                $defaultFolder = $folder.DefaultFolder
                if ([string]::IsNullOrWhiteSpace($defaultFolder)) {
                    $defaultFolder = $folder.DefaultAncestor
                }
                $items = Get-MigrationItems `
                    -Folder $sourceFolder `
                    -From $range.From `
                    -To $range.To `
                    -MailItemClass $settings.mail_item_class `
                    -DefaultFolder $defaultFolder `
                    -AllEmails $range.AllEmails
            }
            finally {
                Release-OutlookObject -Object $sourceFolder
            }
            $mapping = Get-MigrationFolderMapping `
                -Folder $folder `
                -PreserveStructure $preserveStructure `
                -DefaultFolders $settings.default_folders
            $plans.Add([PSCustomObject]@{
                Folder = $folder.DisplayPath
                Items = $items
                Mapping = $mapping
                DestinationId = $null
            })
            $stats.Total += $items.Count
            foreach ($item in $items) {
                $stats.TotalSize += [long]$item.Size
            }
        }
        [System.Windows.Forms.Application]::DoEvents()
        if ($Context.CancelRequested) {
            return
        }
        # CONFIRM BEFORE CREATING DESTINATION FOLDERS
        $confirmation = @(
            "Destination: $($verifiedAccount.DisplayName)"
            "Selected folders: $($plans.Count)"
            "Matching emails: $($stats.Total)"
            "Email size: $(Format-TreeSize -Size $stats.TotalSize)"
            ''
            'The backup and working PST have been verified.'
            'Destination folders will now be created where required.'
            ''
            'Start copying emails?'
        ) -join [Environment]::NewLine
        if (-not (Confirm-ApplicationAction -Context $Context -Message $confirmation)) {
            $Context.CancelRequested = $true
            return
        }
        # RESOLVE DESTINATION FOLDERS
        foreach ($plan in $plans) {
            [System.Windows.Forms.Application]::DoEvents()
            if ($Context.CancelRequested) {
                return
            }
            $destination = Resolve-MigrationDestination `
                -Namespace $namespace `
                -DestinationStoreId $verifiedAccount.StoreId `
                -Mapping $plan.Mapping `
                -MailFolderItemType $settings.mail_folder_item_type
            try {
                $id = [string]$destination.EntryID
                if ([string]::IsNullOrWhiteSpace($id)) {
                    throw 'Unable to identify the destination folder.'
                }
                if ($destinations.ContainsKey($id)) {
                    throw "Multiple source folders map to the same destination: $($plan.Folder)"
                }
                $destinations[$id] = $true
                $plan.DestinationId = $id
            }
            finally {
                Release-OutlookObject -Object $destination
            }
        }
        $stats.PreparationComplete = $true
        Write-ApplicationLog `
            -Context $Context `
            -Message "Preparation complete. Matching emails: $($stats.Total)"
        # COPY EMAILS
        foreach ($plan in $plans) {
            [System.Windows.Forms.Application]::DoEvents()
            if ($Context.CancelRequested) {
                break
            }
            if ($plan.Items.Count -eq 0) {
                Write-ApplicationLog `
                    -Context $Context `
                    -Message "No matching emails: $($plan.Folder)"
                continue
            }
            $destination = Get-OutlookFolder `
                -Namespace $namespace `
                -EntryId $plan.DestinationId `
                -StoreId $verifiedAccount.StoreId
            try {
                $identifiers = @{}
                Write-ApplicationLog `
                    -Context $Context `
                    -Message "Migrating folder: $($plan.Folder)"
                if ($skipDuplicates) {
                    Write-ApplicationLog `
                        -Context $Context `
                        -Message 'Checking existing destination emails.'
                    $identifiers = Get-MigrationIdentifiers `
                        -Folder $destination `
                        -MessageIdProperty $settings.message_id_property `
                        -MailItemClass $settings.mail_item_class
                }
                foreach ($item in $plan.Items) {
                    [System.Windows.Forms.Application]::DoEvents()
                    if ($Context.CancelRequested) {
                        break
                    }
                    $result = Invoke-MigrationItem `
                        -Namespace $namespace `
                        -SourceItem $item `
                        -Destination $destination `
                        -WorkingStoreId $workingId `
                        -DestinationStoreId $verifiedAccount.StoreId `
                        -Identifiers $identifiers `
                        -SkipDuplicates $skipDuplicates `
                        -MessageIdProperty $settings.message_id_property `
                        -MailItemClass $settings.mail_item_class
                    Update-MigrationStatistics `
                        -Statistics $stats `
                        -Result $result
                    $progress = Get-MigrationProgress -Statistics $stats
                    $controls.Progress.Value = $progress.Percent
                    $message = '{0}/{1}: {2}' -f `
                        $progress.Processed,
                        $progress.Total,
                        $result.Status
                    if ($result.Status -eq 'Failed') {
                        $message = '{0} - {1} - {2}' -f `
                            $message,
                            $plan.Folder,
                            $result.Error
                    }
                    Write-ApplicationLog `
                        -Context $Context `
                        -Message $message
                }
            }
            finally {
                Release-OutlookObject -Object $destination
            }
        }
    }
    catch {
        $migrationError = $_.Exception.Message
        Write-ApplicationLog `
            -Context $Context `
            -Message "Migration error: $migrationError"
    }
    finally {
        # DETACH WORKING PST
        $controls.Cancel.Enabled = $false
        try {
            if ($mountAttempted) {
                if ($null -eq $namespace) {
                    throw 'The Outlook connection is unavailable for PST cleanup.'
                }
                Write-ApplicationLog `
                    -Context $Context `
                    -Message 'Detaching the working PST.'
                Dismount-OutlookStore `
                    -Namespace $namespace `
                    -StoreId $workingId `
                    -Path $paths.Working `
                    -Extension $settings.pst_extension
                Write-ApplicationLog `
                    -Context $Context `
                    -Message 'Working PST detached.'
            }
        }
        catch {
            $cleanupError = $_.Exception.Message
            Write-ApplicationLog `
                -Context $Context `
                -Message "Cleanup error: $cleanupError"
        }
        finally {
            try {
                # MIGRATION RESULTS
                $summary = Complete-MigrationStatistics `
                    -Statistics $stats `
                    -Cancelled $Context.CancelRequested
                $successful = (
                    $summary.Successful -and
                    [string]::IsNullOrWhiteSpace($migrationError) -and
                    [string]::IsNullOrWhiteSpace($cleanupError)
                )
                if ($migrationError -or $cleanupError) {
                    $status = 'Migration failed or incomplete.'
                    $icon = 'Error'
                }
                elseif ($summary.Cancelled) {
                    $status = 'Migration cancelled.'
                    $icon = 'Warning'
                }
                elseif ($successful) {
                    $status = 'Migration completed locally.'
                    $icon = 'Information'
                    $controls.Progress.Value = 100
                }
                else {
                    $status = 'Migration completed with errors or incomplete results.'
                    $icon = 'Warning'
                }
                $messages = @(
                    $status
                    "Matching emails: $($summary.Total)"
                    "Processed: $($summary.Processed)"
                    "Copied: $($summary.Copied)"
                    "Skipped: $($summary.Skipped)"
                    "Failed: $($summary.Failed)"
                    "Verified copies: $($summary.Verified)"
                    "Remaining: $($summary.Remaining)"
                    "Duration: $($summary.Duration)"
                )
                if ($null -ne $backup) {
                    $messages += "Verified backup: $($paths.Backup)"
                    $messages += "Working PST retained: $($paths.Working)"
                }
                elseif ([IO.File]::Exists($paths.Backup)) {
                    $messages += "Backup file retained: $($paths.Backup)"
                }
                if ($migrationError) {
                    $messages += "Migration error: $migrationError"
                }
                if ($cleanupError) {
                    $messages += "Cleanup error: $cleanupError"
                    $messages += 'The working PST may remain attached to Outlook.'
                }
                if ($summary.Copied -gt 0 -or $summary.Failed -gt 0) {
                    $messages += 'Check destination webmail to confirm server synchronisation.'
                }
                foreach ($message in $messages) {
                    Write-ApplicationLog `
                        -Context $Context `
                        -Message $message
                }
                $controls.Status.Text = $status
                [void][System.Windows.Forms.MessageBox]::Show(
                    $Context.Form,
                    ($messages -join [Environment]::NewLine),
                    'Migration Results',
                    'OK',
                    $icon
                )
            }
            finally {
                Set-ApplicationBusy -Context $Context -Busy $false
            }
        }
    }
}


# ==================================================
# APPLICATION ACTION HANDLING
# ==================================================

function Invoke-ApplicationAction {
    param($Context, [scriptblock]$Action)
    if ($Context.Busy) {
        return
    }
    Set-ApplicationBusy -Context $Context -Busy $true
    try {
        & $Action $Context
    }
    catch {
        Write-ApplicationLog `
            -Context $Context `
            -Message $_.Exception.Message
        [void][System.Windows.Forms.MessageBox]::Show(
            $Context.Form,
            $_.Exception.Message,
            'Application Error',
            'OK',
            'Error'
        )
    }
    finally {
        Set-ApplicationBusy -Context $Context -Busy $false
    }
}


# ==================================================
# MAIN APPLICATION
# ==================================================

function Main {
    $ErrorActionPreference = 'Stop'
    $form = $null
    $fonts = $null
    $writer = $null
    $ctx = $null
    try {
        # INITIALISE APPLICATION
        foreach ($assembly in $ASSEMBLIES) {
            Add-Type -AssemblyName $assembly -ErrorAction Stop
        }
        foreach ($module in $MODULES) {
            Import-Module (Join-Path $ROOT $module) -Force -ErrorAction Stop
        }
        [System.Windows.Forms.Application]::EnableVisualStyles()
        $config = Read-ApplicationConfig -Path $CONFIG_PATH
        Test-ApplicationConfig -Config $config
        $fonts = New-GuiFonts -Settings $config.fonts
        $colours = ConvertTo-GuiColours -Settings $config.colours
        $form = New-GuiForm `
            -Settings $config.window `
            -Font $fonts.Normal `
            -Background $colours.background `
            -Foreground $colours.foreground
        $controls = New-ApplicationControls `
            -Config $config `
            -Fonts $fonts `
            -Colours $colours `
            -Form $form
        # INITIALISE LOGGING
        $logDirectory = Resolve-ApplicationPath -Path $config.logging.location
        $logName = '{0}-{1}{2}' -f `
            $LOG_PREFIX,
            (Get-Date -Format $FILENAME_FORMAT),
            $LOG_EXTENSION
        $logPath = Join-Path $logDirectory $logName
        $logPath = Test-LogFilePath `
            -Path $logPath `
            -ExcludedDirectories @() `
            -Extension $LOG_EXTENSION
        $writer = Open-LogFile -Path $logPath
        # APPLICATION CONTEXT
        $ctx = @{
            Config = $config
            Form = $form
            Controls = $controls
            LogPath = $logPath
            LogWriter = $writer
            Busy = $true
            Connection = $null
            CancelRequested = $false
            OutlookPath = $null
        }
        $form.Tag = $ctx
        $controls.Backup.Text = Resolve-ApplicationPath -Path $config.backup.location
        Write-ApplicationLog `
            -Context $ctx `
            -Message 'Outlook Migration Tool started. Runtime untested.'
        Write-ApplicationLog `
            -Context $ctx `
            -Message 'Configuration and modules loaded.'
        Write-ApplicationLog `
            -Context $ctx `
            -Message 'Persistent logging initialised.'
        $ctx.OutlookPath = Get-OutlookExecutable `
            -Executable $config.outlook.executable
        # BACKUP LOCATION
        $controls.BackupBrowse.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Invoke-ApplicationAction -Context $context -Action {
                param($context)
                $path = Show-FolderDialog `
                    -Owner $context.Form `
                    -Path $context.Controls.Backup.Text `
                    -AllowNew $true
                if ($path) {
                    $context.Controls.Backup.Text = $path
                    Write-ApplicationLog `
                        -Context $context `
                        -Message 'Backup location updated.'
                }
            }
        })
        # DATE RANGE
        $controls.DateRange.Add_SelectedIndexChanged({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            $custom = (
                -not $context.Busy -and
                $sender.SelectedItem -eq 'Custom range'
            )
            $context.Controls.DateFrom.Enabled = $custom
            $context.Controls.DateTo.Enabled = $custom
        })
        # FOLDER SELECTION
        $controls.SelectAll.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Set-TreeSelection `
                -List $context.Controls.Folders `
                -Checked $true
            Update-ApplicationSelection -Context $context
        })
        $controls.ClearAll.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Set-TreeSelection `
                -List $context.Controls.Folders `
                -Checked $false
            Update-ApplicationSelection -Context $context
        })
        $controls.Folders.Add_ItemChecked({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Update-ApplicationSelection -Context $context
        })
        # OPEN LOG
        $controls.OpenLog.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            try {
                Start-Process `
                    -FilePath $context.LogPath `
                    -ErrorAction Stop
            }
            catch {
                $context.Controls.Status.Text = $_.Exception.Message
            }
        })
        # CLOSE APPLICATION
        $controls.Close.Add_Click({
            param($sender, $eventArgs)
            $sender.FindForm().Close()
        })
        $form.Add_FormClosing({
            param($sender, $eventArgs)
            if ($sender.Tag.Busy) {
                $eventArgs.Cancel = $true
            }
        })
        # SOURCE PROFILE
        $controls.SourceProfile.Add_SelectedIndexChanged({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Invoke-ApplicationAction -Context $context -Action {
                param($context)
                Update-ApplicationStores `
                    -Context $context `
                    -Source $true
            }
        })
        # DESTINATION PROFILE
        $controls.DestinationProfile.Add_SelectedIndexChanged({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Invoke-ApplicationAction -Context $context -Action {
                param($context)
                Update-ApplicationStores `
                    -Context $context `
                    -Source $false
            }
        })
        # SOURCE PST
        $controls.SourceStore.Add_SelectedIndexChanged({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Invoke-ApplicationAction -Context $context -Action {
                param($context)
                Update-ApplicationFolders -Context $context
            }
        })
        # DESTINATION MAILBOX
        $controls.DestinationStore.Add_SelectedIndexChanged({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            if ($null -ne $sender.SelectedItem) {
                $context.Controls.AccountType.Text = (
                    'Destination account: {0}' -f
                    $sender.SelectedItem.TypeName.ToUpperInvariant()
                )
            }
            else {
                $context.Controls.AccountType.Text = 'Destination account not selected'
            }
            Update-ApplicationSelection -Context $context
        })
        # CREATE OUTLOOK PROFILE
        $controls.CreateProfile.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            Invoke-ApplicationAction -Context $context -Action {
                param($context)
                if (Test-OutlookRunning `
                    -ProcessName $context.Config.outlook.process_name) {
                    if (-not (Confirm-ApplicationAction `
                        -Context $context `
                        -Message 'Save any open Outlook work. Close Outlook to manage profiles?')) {
                        return
                    }
                    Close-ApplicationOutlook -Context $context
                }
                New-OutlookProfile `
                    -OutlookPath $context.OutlookPath `
                    -Arguments $context.Config.outlook.profile_management_arguments
                [void][System.Windows.Forms.MessageBox]::Show(
                    $context.Form,
                    'Finish creating the Outlook profile and configuring its email account. Close the profile management window, then click OK to refresh.',
                    'Outlook Profiles',
                    'OK',
                    'Information'
                )
                Update-ApplicationProfiles -Context $context
            }
        })
        # START MIGRATION
        $controls.Start.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            if ($context.Busy) {
                return
            }
            try {
                Invoke-ApplicationMigration -Context $context
            }
            catch {
                Write-ApplicationLog `
                    -Context $context `
                    -Message $_.Exception.Message
                [void][System.Windows.Forms.MessageBox]::Show(
                    $context.Form,
                    $_.Exception.Message,
                    'Migration Error',
                    'OK',
                    'Error'
                )
            }
        })
        # CANCEL MIGRATION
        $controls.Cancel.Add_Click({
            param($sender, $eventArgs)
            $context = $sender.FindForm().Tag
            $context.CancelRequested = $true
            $sender.Enabled = $false
            Write-ApplicationLog `
                -Context $context `
                -Message 'Cancellation requested. Waiting for the current operation.'
        })
        # INITIALISE PROFILE SELECTION
        Update-ApplicationProfiles -Context $ctx
        Set-ApplicationBusy -Context $ctx -Busy $false
        Write-ApplicationLog `
            -Context $ctx `
            -Message 'Application interface ready.'
        # DISPLAY APPLICATION
        [void]$form.ShowDialog()
    }
    catch {
        $message = $_.Exception.Message
        if ($null -ne $writer) {
            try {
                $line = Format-LogMessage `
                    -Message "Application error: $message" `
                    -TimestampFormat $TIMESTAMP_FORMAT
                Write-LogMessage -Writer $writer -Message $line
            }
            catch {
                Write-Warning $_.Exception.Message
            }
        }
        if ('System.Windows.Forms.MessageBox' -as [type]) {
            [void][System.Windows.Forms.MessageBox]::Show(
                $message,
                'Application Error',
                'OK',
                'Error'
            )
        }
        else {
            Write-Error -Message $message -ErrorAction Continue
        }
    }
    finally {
        try {
            if ($null -ne $ctx) {
                Disconnect-Outlook -Connection $ctx.Connection
                $ctx.Connection = $null
            }
        }
        finally {
            try {
                if ($null -ne $writer) {
                    try {
                        $line = Format-LogMessage `
                            -Message 'Outlook Migration Tool closed.' `
                            -TimestampFormat $TIMESTAMP_FORMAT
                        Write-LogMessage -Writer $writer -Message $line
                    }
                    finally {
                        Close-LogFile -Writer $writer
                    }
                }
            }
            finally {
                if ($null -ne $form) {
                    $form.Tag = $null
                    $form.Dispose()
                }
                if ($null -ne $fonts) {
                    foreach ($font in $fonts.Values) {
                        $font.Dispose()
                    }
                }
            }
        }
    }
}


# ==================================================
# EXECUTION
# ==================================================

Main