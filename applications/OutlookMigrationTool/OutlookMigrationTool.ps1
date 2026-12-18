#requires -Version 5.1

# ==================================================
# APPLICATION CONSTANTS
# ==================================================

$ROOT = $PSScriptRoot
$CONFIG_PATH = Join-Path $ROOT 'config\OutlookMigrationConfig.json'
$MODULES = @(
    'modules\FileUtils.psm1'
    'modules\GuiUtils.psm1'
    'modules\LoggingUtils.psm1'
    'modules\OutlookUtils.psm1'
    'modules\TreeUtils.psm1'
    'modules\ManifestUtils.psm1'
    'modules\MigrationUtils.psm1'
    'modules\RecoveryUtils.psm1'
)
$ASSEMBLIES = @(
    'System.Windows.Forms'
    'System.Drawing'
)
$LOG_EXTENSION = '.log'
$LOG_PREFIX = 'OutlookMigration'
$TIMESTAMP_FORMAT = 'yyyy-MM-dd HH:mm:ss'
$FILENAME_FORMAT = 'yyyyMMdd-HHmmss-fff'


# ==================================================
# APPLICATION CONFIGURATION
# ==================================================

function Read-ApplicationConfig {
    param([string]$Path)
    return Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop |
        ConvertFrom-Json -ErrorAction Stop
}


function Test-ApplicationConfig {
    param($Config)
    foreach ($section in @(
        'window'
        'fonts'
        'colours'
        'layout'
        'wizard'
        'outlook'
        'backup'
        'logging'
        'migration'
        'reconciliation'
        'manifest'
    )) {
        if ($null -eq $Config.$section) {
            throw "Missing configuration section: $section"
        }
    }
    if ($Config.window.width -lt $Config.window.minimum_width -or
        $Config.window.height -lt $Config.window.minimum_height) {
        throw 'Invalid application window dimensions.'
    }
    if ($Config.outlook.pst_extension -ne '.pst' -or
        $Config.outlook.pst_store_type -ne 3) {
        throw 'Invalid Outlook PST configuration.'
    }
    if ($Config.backup.hash_algorithm -ne 'SHA256') {
        throw 'SHA256 backup verification is required.'
    }
    if ($Config.backup.buffer_size_bytes -le 0) {
        throw 'Invalid backup buffer size.'
    }
    if ($Config.manifest.schema_version -ne 1) {
        throw 'Unsupported migration manifest schema.'
    }
    if (@($Config.wizard.steps).Count -ne 6) {
        throw 'The migration wizard requires six steps.'
    }
    if ($Config.outlook.profile_switch_timeout_seconds -le 0 -or
        $Config.outlook.shutdown_timeout_seconds -le 0 -or
        $Config.outlook.poll_interval_ms -le 0) {
        throw 'Invalid Outlook timeout configuration.'
    }
}


function Resolve-ApplicationPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw 'A directory path is required.'
    }
    $desktop = [Environment]::GetFolderPath(
        [Environment+SpecialFolder]::DesktopDirectory
    )
    $expanded = $Path.Trim().Replace('%DESKTOP%', $desktop)
    $expanded = [Environment]::ExpandEnvironmentVariables($expanded)
    if ($expanded -match '%[^%]+%') {
        throw "Unresolved environment variable: $expanded"
    }
    if ($expanded -notmatch '^(?:[a-zA-Z]:\\|\\\\)') {
        throw "An absolute Windows path is required: $expanded"
    }
    return [IO.Path]::GetFullPath($expanded)
}


# ==================================================
# APPLICATION LOGGING
# ==================================================

function Write-ApplicationLog {
    param(
        $Context,
        [string]$Message
    )
    $line = Format-LogMessage `
        -Message $Message `
        -TimestampFormat $TIMESTAMP_FORMAT
    Write-LogMessage `
        -Writer $Context.LogWriter `
        -Message $line
    if ($null -ne $Context.Controls.Log) {
        $Context.Controls.Log.AppendText(
            $line + [Environment]::NewLine
        )
        $Context.Controls.Log.SelectionStart =
            $Context.Controls.Log.TextLength
        $Context.Controls.Log.ScrollToCaret()
        $Context.Controls.Log.Refresh()
    }
}


function Set-ApplicationStatus {
    param(
        $Context,
        [string]$Message
    )
    $Context.Controls.Status.Text = $Message
    $Context.Controls.Status.Refresh()
}


function Show-ApplicationError {
    param(
        $Context,
        [string]$Message
    )
    Write-ApplicationLog `
        -Context $Context `
        -Message "ERROR: $Message"
    Set-ApplicationStatus `
        -Context $Context `
        -Message $Message
    [void][System.Windows.Forms.MessageBox]::Show(
        $Context.Form,
        $Message,
        $Context.Config.window.title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    )
}


function Confirm-ApplicationAction {
    param(
        $Context,
        [string]$Message
    )
    $result = [System.Windows.Forms.MessageBox]::Show(
        $Context.Form,
        $Message,
        $Context.Config.window.title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Warning,
        [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    )
    return (
        $result -eq [System.Windows.Forms.DialogResult]::Yes
    )
}


# ==================================================
# APPLICATION CONTROL CONSTRUCTION
# ==================================================

function New-ApplicationButton {
    param(
        $Context,
        [string]$Text
    )
    return New-GuiButton `
        -Text $Text `
        -Font $Context.Fonts.Normal `
        -Background $Context.Colours.button_background `
        -Foreground $Context.Colours.button_foreground `
        -Height $Context.Config.layout.button_height `
        -Padding $Context.Config.layout.button_padding `
        -Spacing $Context.Config.layout.spacing
}


function New-ApplicationLabel {
    param(
        $Context,
        [string]$Text
    )
    return New-GuiLabel `
        -Text $Text `
        -Font $Context.Fonts.Normal `
        -Foreground $Context.Colours.foreground `
        -Spacing $Context.Config.layout.spacing
}


function New-ApplicationComboBox {
    $control = New-Object System.Windows.Forms.ComboBox
    $control.Dock = 'Fill'
    $control.DropDownStyle = 'DropDownList'
    return ,$control
}


function New-ApplicationTextBox {
    param(
        [bool]$Multiline = $false,
        [bool]$ReadOnly = $false
    )
    $control = New-Object System.Windows.Forms.TextBox
    $control.Dock = 'Fill'
    $control.Multiline = $Multiline
    $control.ReadOnly = $ReadOnly
    if ($Multiline) {
        $control.ScrollBars = 'Both'
        $control.WordWrap = $false
    }
    return ,$control
}


function New-ApplicationCheckBox {
    param(
        $Context,
        [string]$Text,
        [bool]$Checked = $false
    )
    $control = New-GuiCheckBox `
        -Text $Text `
        -Font $Context.Fonts.Normal `
        -Foreground $Context.Colours.foreground `
        -Height $Context.Config.layout.button_height `
        -Spacing $Context.Config.layout.spacing
    $control.Checked = $Checked
    return ,$control
}


function New-ApplicationDatePicker {
    $control = New-Object System.Windows.Forms.DateTimePicker
    $control.Format = 'Short'
    $control.Dock = 'Fill'
    return ,$control
}


function New-ApplicationPage {
    param(
        $Context,
        $Rows
    )
    return New-GuiLayout `
        -Rows $Rows `
        -ColumnPercentages @(100) `
        -Padding $Context.Config.layout.padding `
        -Spacing $Context.Config.layout.spacing
}


# ==================================================
# MAIN MENU
# ==================================================

function New-ApplicationMenu {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 55 }
            @{ Type = 'Absolute'; Height = 55 }
            @{ Type = 'Absolute'; Height = 55 }
            @{ Type = 'Absolute'; Height = 55 }
            @{ Type = 'Percent'; Height = 100 }
        )
    $newMigration = New-ApplicationButton `
        -Context $Context `
        -Text 'New Migration'
    $history = New-ApplicationButton `
        -Context $Context `
        -Text 'Migration History'
    $undo = New-ApplicationButton `
        -Context $Context `
        -Text 'Undo Migration'
    $exit = New-ApplicationButton `
        -Context $Context `
        -Text 'Exit'
    $page.Controls.Add($newMigration, 0, 0)
    $page.Controls.Add($history, 0, 1)
    $page.Controls.Add($undo, 0, 2)
    $page.Controls.Add($exit, 0, 3)
    $Context.Controls.NewMigration = $newMigration
    $Context.Controls.History = $history
    $Context.Controls.Undo = $undo
    $Context.Controls.Exit = $exit
    return ,$page
}


# ==================================================
# WIZARD PAGE: SOURCE
# ==================================================

function New-ApplicationSourcePage {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 28 }
            @{ Type = 'Absolute'; Height = 38 }
            @{ Type = 'Absolute'; Height = 28 }
            @{ Type = 'Absolute'; Height = 38 }
            @{ Type = 'Absolute'; Height = 40 }
            @{ Type = 'Percent'; Height = 100 }
        )
    $profile = New-ApplicationComboBox
    $store = New-ApplicationComboBox
    $store.DisplayMember = 'DisplayName'
    $refresh = New-ApplicationButton `
        -Context $Context `
        -Text 'Refresh Profiles'
    $information = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $information.Text = @'
Select the Outlook profile containing the original POP email data.

Select the PST file to migrate.

The original PST will not be used as the migration working file.
A verified backup and a separate working copy will be created.

Classic Outlook is required.
'@
    $page.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Source Outlook profile'),
        0, 0
    )
    $page.Controls.Add($profile, 0, 1)
    $page.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Source PST data file'),
        0, 2
    )
    $page.Controls.Add($store, 0, 3)
    $page.Controls.Add($refresh, 0, 4)
    $page.Controls.Add($information, 0, 5)
    $Context.Controls.SourceProfile = $profile
    $Context.Controls.SourceStore = $store
    $Context.Controls.RefreshProfiles = $refresh
    return ,$page
}


# ==================================================
# WIZARD PAGE: DESTINATION
# ==================================================

function New-ApplicationDestinationPage {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 28 }
            @{ Type = 'Absolute'; Height = 38 }
            @{ Type = 'Absolute'; Height = 28 }
            @{ Type = 'Absolute'; Height = 38 }
            @{ Type = 'Absolute'; Height = 40 }
            @{ Type = 'Percent'; Height = 100 }
        )
    $profile = New-ApplicationComboBox
    $account = New-ApplicationComboBox
    $account.DisplayMember = 'DisplayName'
    $actions = New-GuiFlowPanel `
        -Spacing $Context.Config.layout.spacing
    $create = New-ApplicationButton `
        -Context $Context `
        -Text 'Create / Manage Outlook Profiles'
    $refresh = New-ApplicationButton `
        -Context $Context `
        -Text 'Refresh Profiles'
    $actions.Controls.Add($create)
    $actions.Controls.Add($refresh)
    $information = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $information.Text = @'
Select the destination Outlook profile and IMAP or Exchange account.

The source and destination may use the same Outlook profile.

For POP to IMAP migration, create and configure the IMAP account
using Outlook before selecting the destination mailbox.

Existing destination emails will be analysed before migration.
'@
    $page.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Destination Outlook profile'),
        0, 0
    )
    $page.Controls.Add($profile, 0, 1)
    $page.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Destination email account'),
        0, 2
    )
    $page.Controls.Add($account, 0, 3)
    $page.Controls.Add($actions, 0, 4)
    $page.Controls.Add($information, 0, 5)
    $Context.Controls.DestinationProfile = $profile
    $Context.Controls.DestinationAccount = $account
    $Context.Controls.CreateProfile = $create
    $Context.Controls.RefreshDestinationProfiles = $refresh
    return ,$page
}


# ==================================================
# WIZARD PAGE: MIGRATION OPTIONS
# ==================================================

function New-ApplicationOptionsPage {
    param($Context)
    $config = $Context.Config
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 28 }
            @{ Type = 'Percent'; Height = 100 }
            @{ Type = 'Absolute'; Height = 40 }
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 42 }
        )
    $folders = New-GuiCatalogueList `
        -Font $Context.Fonts.Normal `
        -Background $Context.Colours.list_background `
        -Foreground $Context.Colours.list_foreground `
        -Columns @('Email Folder', 'Emails', 'Size') `
        -Spacing $config.layout.spacing
    $folders.Columns[0].Width = 500
    $folders.Columns[1].Width = 120
    $folders.Columns[2].Width = 140
    $selection = New-GuiFlowPanel -Spacing $config.layout.spacing
    $selectAll = New-ApplicationButton `
        -Context $Context `
        -Text 'Select All'
    $clearAll = New-ApplicationButton `
        -Context $Context `
        -Text 'Clear All'
    $selection.Controls.Add($selectAll)
    $selection.Controls.Add($clearAll)
    $dates = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(40, 30, 30)
    $range = New-ApplicationComboBox
    foreach ($value in $config.migration.date_ranges) {
        [void]$range.Items.Add([string]$value)
    }
    $range.SelectedItem = $config.migration.date_range
    $from = New-ApplicationDatePicker
    $to = New-ApplicationDatePicker
    $from.Value = [DateTime]::Today.AddYears(-1)
    $to.Value = [DateTime]::Today
    $from.Enabled = $false
    $to.Enabled = $false
    $dates.Controls.Add($range, 0, 0)
    $dates.Controls.Add($from, 1, 0)
    $dates.Controls.Add($to, 2, 0)
    $skip = New-ApplicationCheckBox `
        -Context $Context `
        -Text 'Skip matching emails already in the destination' `
        -Checked $config.migration.skip_duplicates
    $preserve = New-ApplicationCheckBox `
        -Context $Context `
        -Text 'Preserve source folder structure' `
        -Checked $config.migration.preserve_folder_structure
    $move = New-ApplicationCheckBox `
        -Context $Context `
        -Text 'Move existing matching emails into their correct folders' `
        -Checked $config.reconciliation.move_existing_matches
    $archive = New-ApplicationCheckBox `
        -Context $Context `
        -Text 'Archive older destination emails absent from the source' `
        -Checked $config.reconciliation.archive_unmatched
    $archiveOptions = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(65, 35)
    $cutoff = New-ApplicationDatePicker
    $cutoff.Value = [DateTime]::Today
    $cutoff.Enabled = $archive.Checked
    $archiveOptions.Controls.Add($archive, 0, 0)
    $archiveOptions.Controls.Add($cutoff, 1, 0)
    $backupOptions = New-GuiLayout `
        -Rows @(@{ Type = 'Percent'; Height = 100 }) `
        -ColumnPercentages @(20, 65, 15)
    $backup = New-ApplicationTextBox
    $backup.Text = Resolve-ApplicationPath -Path $config.backup.location
    $browse = New-ApplicationButton `
        -Context $Context `
        -Text 'Browse'
    $backupOptions.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Backup location'),
        0, 0
    )
    $backupOptions.Controls.Add($backup, 1, 0)
    $backupOptions.Controls.Add($browse, 2, 0)
    $page.Controls.Add(
        (New-ApplicationLabel -Context $Context -Text 'Select email folders to migrate'),
        0, 0
    )
    $page.Controls.Add($folders, 0, 1)
    $page.Controls.Add($selection, 0, 2)
    $page.Controls.Add($dates, 0, 3)
    $page.Controls.Add($skip, 0, 4)
    $page.Controls.Add($preserve, 0, 5)
    $page.Controls.Add($move, 0, 6)
    $page.Controls.Add($archiveOptions, 0, 7)
    $page.Controls.Add($backupOptions, 0, 8)
    $Context.Controls.Folders = $folders
    $Context.Controls.SelectAll = $selectAll
    $Context.Controls.ClearAll = $clearAll
    $Context.Controls.DateRange = $range
    $Context.Controls.DateFrom = $from
    $Context.Controls.DateTo = $to
    $Context.Controls.SkipDuplicates = $skip
    $Context.Controls.PreserveStructure = $preserve
    $Context.Controls.MoveMatches = $move
    $Context.Controls.ArchiveUnmatched = $archive
    $Context.Controls.ArchiveCutoff = $cutoff
    $Context.Controls.Backup = $backup
    $Context.Controls.BackupBrowse = $browse
    return ,$page
}


# ==================================================
# WIZARD PAGE: ANALYSIS
# ==================================================

function New-ApplicationAnalysisPage {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Percent'; Height = 35 }
            @{ Type = 'Percent'; Height = 65 }
        )
    $analyse = New-ApplicationButton `
        -Context $Context `
        -Text 'Analyse Source and Destination'
    $summary = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $operations = New-Object System.Windows.Forms.ListView
    $operations.Dock = 'Fill'
    $operations.View = 'Details'
    $operations.FullRowSelect = $true
    $operations.GridLines = $true
    [void]$operations.Columns.Add('Operation', 140)
    [void]$operations.Columns.Add('Folder', 320)
    [void]$operations.Columns.Add('Reason', 550)
    $page.Controls.Add($analyse, 0, 0)
    $page.Controls.Add($summary, 0, 1)
    $page.Controls.Add($operations, 0, 2)
    $Context.Controls.Analyse = $analyse
    $Context.Controls.AnalysisSummary = $summary
    $Context.Controls.AnalysisOperations = $operations
    return ,$page
}


# ==================================================
# WIZARD PAGE: MIGRATION
# ==================================================

function New-ApplicationMigrationPage {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Absolute'; Height = 42 }
            @{ Type = 'Absolute'; Height = 35 }
            @{ Type = 'Absolute'; Height = 32 }
            @{ Type = 'Percent'; Height = 100 }
        )
    $start = New-ApplicationButton `
        -Context $Context `
        -Text 'Start Migration'
    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Dock = 'Fill'
    $progress.Minimum = 0
    $progress.Maximum = 100
    $status = New-ApplicationLabel `
        -Context $Context `
        -Text 'Awaiting migration confirmation.'
    $details = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $page.Controls.Add($start, 0, 0)
    $page.Controls.Add($progress, 0, 1)
    $page.Controls.Add($status, 0, 2)
    $page.Controls.Add($details, 0, 3)
    $Context.Controls.StartMigration = $start
    $Context.Controls.Progress = $progress
    $Context.Controls.MigrationStatus = $status
    $Context.Controls.MigrationDetails = $details
    return ,$page
}


# ==================================================
# WIZARD PAGE: RESULTS
# ==================================================

function New-ApplicationResultsPage {
    param($Context)
    $page = New-ApplicationPage `
        -Context $Context `
        -Rows @(
            @{ Type = 'Percent'; Height = 100 }
            @{ Type = 'Absolute'; Height = 42 }
        )
    $results = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $actions = New-GuiFlowPanel `
        -Spacing $Context.Config.layout.spacing
    $openBackup = New-ApplicationButton `
        -Context $Context `
        -Text 'Open Backup Folder'
    $openManifest = New-ApplicationButton `
        -Context $Context `
        -Text 'Open Migration Records'
    $actions.Controls.Add($openBackup)
    $actions.Controls.Add($openManifest)
    $page.Controls.Add($results, 0, 0)
    $page.Controls.Add($actions, 0, 1)
    $Context.Controls.Results = $results
    $Context.Controls.OpenBackup = $openBackup
    $Context.Controls.OpenManifest = $openManifest
    return ,$page
}


# ==================================================
# APPLICATION INTERFACE
# ==================================================

function New-ApplicationControls {
    param($Context)
    $layout = $Context.Config.layout
    $main = New-GuiLayout `
        -Rows @(
            @{ Type = 'Absolute'; Height = 60 }
            @{ Type = 'Percent'; Height = 72 }
            @{ Type = 'Absolute'; Height = 48 }
            @{ Type = 'Percent'; Height = 28 }
            @{ Type = 'Absolute'; Height = 28 }
        ) `
        -ColumnPercentages @(100) `
        -Padding $layout.padding
    $heading = New-ApplicationLabel `
        -Context $Context `
        -Text 'Outlook Migration Tool'
    $heading.Font = $Context.Fonts.Heading
    $hostPanel = New-Object System.Windows.Forms.Panel
    $hostPanel.Dock = 'Fill'
    $navigation = New-GuiFlowPanel `
        -Spacing $layout.spacing
    $navigation.FlowDirection = 'RightToLeft'
    $cancel = New-ApplicationButton `
        -Context $Context `
        -Text 'Cancel'
    $next = New-ApplicationButton `
        -Context $Context `
        -Text 'Next'
    $back = New-ApplicationButton `
        -Context $Context `
        -Text 'Back'
    $openLog = New-ApplicationButton `
        -Context $Context `
        -Text 'Open Log'
    $navigation.Controls.Add($cancel)
    $navigation.Controls.Add($next)
    $navigation.Controls.Add($back)
    $navigation.Controls.Add($openLog)
    $log = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $status = New-ApplicationLabel `
        -Context $Context `
        -Text 'Ready'
    $main.Controls.Add($heading, 0, 0)
    $main.Controls.Add($hostPanel, 0, 1)
    $main.Controls.Add($navigation, 0, 2)
    $main.Controls.Add($log, 0, 3)
    $main.Controls.Add($status, 0, 4)
    $Context.Controls.Heading = $heading
    $Context.Controls.HostPanel = $hostPanel
    $Context.Controls.Navigation = $navigation
    $Context.Controls.Back = $back
    $Context.Controls.Next = $next
    $Context.Controls.Cancel = $cancel
    $Context.Controls.OpenLog = $openLog
    $Context.Controls.Log = $log
    $Context.Controls.Status = $status
    $Context.Menu = New-ApplicationMenu -Context $Context
    $Context.Pages = @(
        (New-ApplicationSourcePage -Context $Context)
        (New-ApplicationDestinationPage -Context $Context)
        (New-ApplicationOptionsPage -Context $Context)
        (New-ApplicationAnalysisPage -Context $Context)
        (New-ApplicationMigrationPage -Context $Context)
        (New-ApplicationResultsPage -Context $Context)
    )
    $Context.Form.Controls.Add($main)
}


# ==================================================
# APPLICATION NAVIGATION
# ==================================================

function Update-ApplicationNavigation {
    param($Context)
    $controls = $Context.Controls
    $controls.Back.Enabled = (
        -not $Context.Busy -and
        $Context.Step -gt 0 -and
        $Context.Step -lt 4
    )
    $controls.Next.Enabled = -not $Context.Busy
    $controls.Next.Text = 'Next'
    $controls.Cancel.Text = 'Cancel'
    $controls.Cancel.Enabled = $true
    $controls.OpenLog.Enabled = -not $Context.Busy
    if ($Context.Step -lt 0) {
        $controls.Back.Visible = $false
        $controls.Next.Visible = $false
        $controls.Cancel.Visible = $Context.Busy
        return
    }
    $controls.Back.Visible = $true
    $controls.Next.Visible = $true
    $controls.Cancel.Visible = $true
    switch ($Context.Step) {
        0 {
            $controls.Next.Enabled = (
                -not $Context.Busy -and
                $null -ne $controls.SourceStore.SelectedItem
            )
        }
        1 {
            $controls.Next.Enabled = (
                -not $Context.Busy -and
                $null -ne $controls.DestinationAccount.SelectedItem
            )
        }
        2 {
            $controls.Next.Enabled = (
                -not $Context.Busy -and
                $controls.Folders.CheckedItems.Count -gt 0
            )
        }
        3 {
            $controls.Next.Enabled = (
                -not $Context.Busy -and
                $null -ne $Context.Plan
            )
        }
        4 {
            $controls.Next.Enabled = $false
        }
        5 {
            $controls.Next.Text = 'Finish'
            $controls.Cancel.Visible = $false
        }
    }
}


function Show-ApplicationPage {
    param(
        $Context,
        [int]$Step
    )
    $Context.Step = $Step
    $panel = $Context.Controls.HostPanel
    $panel.SuspendLayout()
    try {
        $panel.Controls.Clear()
        if ($Step -lt 0) {
            $panel.Controls.Add($Context.Menu)
            $Context.Controls.Heading.Text = 'Outlook Migration Tool'
        }
        else {
            $page = $Context.Pages[$Step]
            $panel.Controls.Add($page)
            $page.Dock = 'Fill'
            $definition = $Context.Config.wizard.steps[$Step]
            $Context.Controls.Heading.Text = (
                'Step {0} of 6 - {1}' -f ($Step + 1), $definition.title
            )
        }
    }
    finally {
        $panel.ResumeLayout()
    }
    Update-ApplicationNavigation -Context $Context
}


function Set-ApplicationBusy {
    param(
        $Context,
        [bool]$Busy
    )
    $Context.Busy = $Busy
    $Context.Controls.HostPanel.Enabled = -not $Busy
    Update-ApplicationNavigation -Context $Context
    $Context.Form.Refresh()
}


function Invoke-ApplicationAction {
    param(
        $Context,
        [scriptblock]$Action
    )
    if ($Context.Busy) {
        return
    }
    $Context.CancelRequested = $false
    Set-ApplicationBusy -Context $Context -Busy $true
    try {
        & $Action
    }
    catch [OperationCanceledException] {
        Write-ApplicationLog `
            -Context $Context `
            -Message 'Operation cancelled.'
        Set-ApplicationStatus `
            -Context $Context `
            -Message 'Cancelled'
    }
    catch {
        Show-ApplicationError `
            -Context $Context `
            -Message $_.Exception.Message
    }
    finally {
        Set-ApplicationBusy -Context $Context -Busy $false
    }
}


# ==================================================
# OUTLOOK CONNECTION MANAGEMENT
# ==================================================

function Close-ApplicationOutlook {
    param($Context)
    $settings = $Context.Config.outlook
    if (-not (Test-OutlookRunning -ProcessName $settings.process_name)) {
        Disconnect-Outlook -Connection $Context.Connection
        $Context.Connection = $null
        return
    }
    if (-not (Confirm-ApplicationAction `
        -Context $Context `
        -Message 'Outlook must close temporarily. Save any open email drafts before continuing. Close Outlook now?')) {
        throw [OperationCanceledException]::new(
            'Outlook shutdown cancelled.'
        )
    }
    if ($null -eq $Context.Connection) {
        $Context.Connection = Connect-Outlook `
            -Profile '' `
            -ComObject $settings.com_object `
            -NamespaceName $settings.namespace
    }
    try {
        Close-Outlook `
            -Connection $Context.Connection `
            -ProcessName $settings.process_name `
            -TimeoutSeconds $settings.shutdown_timeout_seconds `
            -PollIntervalMs $settings.poll_interval_ms
    }
    finally {
        $Context.Connection = $null
    }
}


function Open-ApplicationProfile {
    param(
        $Context,
        [string]$Profile
    )
    if ([string]::IsNullOrWhiteSpace($Profile)) {
        throw 'Select an Outlook profile.'
    }
    $settings = $Context.Config.outlook
    if ($null -ne $Context.Connection) {
        try {
            if ([string]$Context.Connection.Namespace.CurrentProfileName -eq $Profile) {
                return
            }
        }
        catch {
            Disconnect-Outlook -Connection $Context.Connection
            $Context.Connection = $null
        }
    }
    if (Test-OutlookRunning -ProcessName $settings.process_name) {
        if ($null -eq $Context.Connection) {
            $Context.Connection = Wait-OutlookConnection `
                -Profile '' `
                -ComObject $settings.com_object `
                -NamespaceName $settings.namespace `
                -TimeoutSeconds $settings.profile_switch_timeout_seconds `
                -PollIntervalMs $settings.poll_interval_ms
        }
        if ([string]$Context.Connection.Namespace.CurrentProfileName -eq $Profile) {
            return
        }
        Close-ApplicationOutlook -Context $Context
    }
    Write-ApplicationLog `
        -Context $Context `
        -Message "Opening Outlook profile: $Profile"
    Start-OutlookProfile -OutlookPath $Context.OutlookPath -Profile $Profile -ProcessName $settings.process_name
    $Context.Connection = Wait-OutlookConnection -Profile $Profile -ComObject $settings.com_object -NamespaceName $settings.namespace -TimeoutSeconds $settings.profile_switch_timeout_seconds -PollIntervalMs $settings.poll_interval_ms
}


# ==================================================
# PROFILE AND STORE SELECTION
# ==================================================

function Update-ApplicationProfiles {
    param($Context)
    $profiles = Get-OutlookProfiles `
        -RegistryPath $Context.Config.outlook.registry_paths
    $sourceProfile = [string]$Context.Controls.SourceProfile.SelectedItem
    $destinationProfile = [string]$Context.Controls.DestinationProfile.SelectedItem
    $Context.Controls.SourceProfile.Items.Clear()
    $Context.Controls.DestinationProfile.Items.Clear()
    $Context.Controls.SourceStore.Items.Clear()
    $Context.Controls.DestinationAccount.Items.Clear()
    foreach ($profile in $profiles) {
        [void]$Context.Controls.SourceProfile.Items.Add($profile)
        [void]$Context.Controls.DestinationProfile.Items.Add($profile)
    }
    if ($sourceProfile -in $profiles) {
        $Context.Controls.SourceProfile.SelectedItem = $sourceProfile
        if ($Context.Step -eq 0) { Update-ApplicationSourceStores -Context $Context }
    }
    if ($destinationProfile -in $profiles) {
        $Context.Controls.DestinationProfile.SelectedItem = $destinationProfile
    }
    Write-ApplicationLog `
        -Context $Context `
        -Message "Found $($profiles.Count) Outlook profiles."
}


function Update-ApplicationSourceStores {
    param($Context)
    $Context.Controls.SourceStore.Items.Clear()
    $profile = [string]$Context.Controls.SourceProfile.SelectedItem
    if ([string]::IsNullOrWhiteSpace($profile)) {
        return
    }
    Open-ApplicationProfile -Context $Context -Profile $profile
    $stores = Get-OutlookPstStores `
        -Namespace $Context.Connection.Namespace `
        -Extension $Context.Config.outlook.pst_extension
    foreach ($store in $stores) {
        $record = [PSCustomObject]@{
            Profile = $profile
            Name = $store.Name
            StoreId = $store.StoreId
            FilePath = $store.FilePath
            DisplayName = (
                '{0} - {1}' -f $store.Name, $store.FilePath
            )
        }
        [void]$Context.Controls.SourceStore.Items.Add($record)
    }
    if ($Context.Controls.SourceStore.Items.Count -eq 1) {
        $Context.Controls.SourceStore.SelectedIndex = 0
    }
}


function Update-ApplicationDestinationAccounts {
    param($Context)
    $Context.Controls.DestinationAccount.Items.Clear()
    $profile = [string]$Context.Controls.DestinationProfile.SelectedItem
    if ([string]::IsNullOrWhiteSpace($profile)) {
        return
    }
    Open-ApplicationProfile -Context $Context -Profile $profile
    $accounts = Get-OutlookDestinationAccounts `
        -Namespace $Context.Connection.Namespace `
        -AccountTypes $Context.Config.outlook.account_types `
        -AllowedTypes $Context.Config.migration.destination_account_types
    foreach ($account in $accounts) {
        [void]$Context.Controls.DestinationAccount.Items.Add($account)
    }
    if ($Context.Controls.DestinationAccount.Items.Count -eq 1) {
        $Context.Controls.DestinationAccount.SelectedIndex = 0
    }
}


function New-ApplicationOutlookProfile {
    param($Context)
    Close-ApplicationOutlook -Context $Context
    New-OutlookProfile `
        -OutlookPath $Context.OutlookPath `
        -Arguments $Context.Config.outlook.profile_management_arguments
    [void][System.Windows.Forms.MessageBox]::Show(
        $Context.Form,
        'Complete the Outlook profile and email account configuration, then click OK.',
        'Outlook Profile Management'
    )
    Update-ApplicationProfiles -Context $Context
}


# ==================================================
# SOURCE FOLDER SELECTION
# ==================================================

function Update-ApplicationFolders {
    param($Context)
    $source = $Context.Source
    if ($null -eq $source) {
        throw 'Select a source PST first.'
    }
    Open-ApplicationProfile `
        -Context $Context `
        -Profile $source.Profile
    $store = $null
    try {
        $store = Get-OutlookStoreByPath `
            -Namespace $Context.Connection.Namespace `
            -Path $source.FilePath
        if ($null -eq $store) {
            throw 'The original source PST is not attached.'
        }
        $source.StoreId = [string]$store.StoreID
    }
    finally {
        Release-OutlookObject -Object $store
    }
    $settings = $Context.Config.outlook
    $folders = Get-OutlookFolderTree `
        -Namespace $Context.Connection.Namespace `
        -StoreId $source.StoreId `
        -DefaultFolders $settings.default_folders `
        -ExcludedFolders $Context.Config.migration.excluded_default_folders `
        -MailItemClass $settings.mail_item_class `
        -MailFolderItemType $settings.mail_folder_item_type `
        -ProtectedFolders $Context.Config.reconciliation.protected_default_folders
    $Context.SourceFolders = $folders
    Set-TreeFolderList `
        -List $Context.Controls.Folders `
        -Folders $folders
    Set-TreeSelection `
        -List $Context.Controls.Folders `
        -Checked $true
}


# ==================================================
# BACKUP DIRECTORY SELECTION
# ==================================================

function Select-ApplicationBackupDirectory {
    param($Context)
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    try {
        $dialog.Description = 'Select the migration backup directory.'
        $dialog.ShowNewFolderButton = $true
        if ([IO.Directory]::Exists($Context.Controls.Backup.Text)) {
            $dialog.SelectedPath = $Context.Controls.Backup.Text
        }
        if ($dialog.ShowDialog($Context.Form) -eq 'OK') {
            $Context.Controls.Backup.Text = $dialog.SelectedPath
        }
    }
    finally {
        $dialog.Dispose()
    }
}


# ==================================================
# MIGRATION OPTION CAPTURE
# ==================================================

function Get-ApplicationOptions {
    param($Context)
    $controls = $Context.Controls
    $folders = Get-TreeSelection -List $controls.Folders
    if ($folders.Count -eq 0) {
        throw 'Select at least one email folder.'
    }
    $range = Get-MigrationDateRange `
        -Range ([string]$controls.DateRange.SelectedItem) `
        -From $controls.DateFrom.Value `
        -To $controls.DateTo.Value
    if ($controls.MoveMatches.Checked -and
        -not $controls.SkipDuplicates.Checked) {
        throw 'Moving existing matches requires duplicate detection.'
    }
    $backup = Resolve-ApplicationPath -Path $controls.Backup.Text
    $working = Resolve-ApplicationPath `
        -Path $Context.Config.backup.working_location
    Assert-SafePath -Path $backup
    Assert-SafePath -Path $working
    if ($backup -eq $working) {
        throw 'Backup and working directories must be different.'
    }
    $cutoff = $null
    if ($controls.ArchiveUnmatched.Checked) {
        $cutoff = $controls.ArchiveCutoff.Value.Date
        $message = @"
Archive destination emails dated before $($cutoff.ToString('yyyy-MM-dd'))?

Only emails absent from the complete source comparison will be eligible.

Protected folders will be excluded.

Confirm this archive cutoff date.
"@
        if (-not (Confirm-ApplicationAction `
            -Context $Context `
            -Message $message)) {
            throw [OperationCanceledException]::new(
                'Archive confirmation cancelled.'
            )
        }
    }
    return [PSCustomObject]@{
        SelectedFolders = @($folders.ToArray())
        DateRange = $range
        PreserveStructure = $controls.PreserveStructure.Checked
        SkipDuplicates = $controls.SkipDuplicates.Checked
        MoveExistingMatches = $controls.MoveMatches.Checked
        ArchiveUnmatched = $controls.ArchiveUnmatched.Checked
        ArchiveCutoffDate = $cutoff
        BackupDirectory = $backup
        WorkingDirectory = $working
    }
}


# ==================================================
# DESTINATION VALIDATION
# ==================================================

function Assert-ApplicationDestination {
    param($Context)
    $destination = $Context.Destination
    $settings = $Context.Config.outlook
    [void](Assert-OutlookDestinationAccount `
        -Namespace $Context.Connection.Namespace `
        -StoreId $destination.StoreId `
        -Address $destination.Address `
        -AccountTypes $settings.account_types `
        -AllowedTypes $Context.Config.migration.destination_account_types `
        -Profile $destination.Profile `
        -SourceStoreId $Context.Source.StoreId `
        -SourcePath $Context.Source.FilePath)
}


# ==================================================
# MIGRATION ANALYSIS DISPLAY
# ==================================================

function Show-ApplicationAnalysis {
    param($Context)
    $plan = $Context.Plan
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add("Source: $($Context.Source.FilePath)")
    $lines.Add("Destination: $($Context.Destination.Address)")
    $lines.Add('')
    foreach ($property in $plan.Summary.PSObject.Properties) {
        $lines.Add(
            ('{0}: {1}' -f $property.Name, $property.Value)
        )
    }
    $Context.Controls.AnalysisSummary.Text = $lines -join "`r`n"
    $list = $Context.Controls.AnalysisOperations
    $list.BeginUpdate()
    try {
        $list.Items.Clear()
        foreach ($decision in $plan.Decisions) {
            $item = New-Object System.Windows.Forms.ListViewItem(
                [string]$decision.Decision
            )
            [void]$item.SubItems.Add([string]$decision.Folder)
            [void]$item.SubItems.Add([string]$decision.Reason)
            [void]$list.Items.Add($item)
        }
    }
    finally {
        $list.EndUpdate()
    }
}


# ==================================================
# READ-ONLY MIGRATION ANALYSIS
# ==================================================

function Invoke-ApplicationAnalysis {
    param($Context)
    $Context.Plan = $null
    $Context.Controls.AnalysisSummary.Clear()
    $Context.Controls.AnalysisOperations.Items.Clear()
    $config = $Context.Config
    $settings = $config.outlook
    $options = $Context.Options
    [void][IO.Directory]::CreateDirectory($options.WorkingDirectory)
    Assert-SafePath -Path $options.WorkingDirectory
    $progressAction = {
        param($folder, $position, $total)
        Set-ApplicationStatus `
            -Context $Context `
            -Message "Analysing $folder - $position of $total"
        [System.Windows.Forms.Application]::DoEvents()
    }
    $cancelAction = {
        [System.Windows.Forms.Application]::DoEvents()
        return $Context.CancelRequested
    }
    Open-ApplicationProfile `
        -Context $Context `
        -Profile $Context.Source.Profile
    $store = $null
    try {
        $store = Get-OutlookStoreByPath `
            -Namespace $Context.Connection.Namespace `
            -Path $Context.Source.FilePath
        if ($null -eq $store) {
            throw 'The source PST is no longer attached.'
        }
        if ([string]$store.StoreID -ne $Context.Source.StoreId) {
            throw 'The source store changed. Return to source selection.'
        }
    }
    finally {
        Release-OutlookObject -Object $store
    }
    Write-ApplicationLog `
        -Context $Context `
        -Message 'Analysing complete source mailbox.'
    $sourceFolders = Get-OutlookFolderTree `
        -Namespace $Context.Connection.Namespace `
        -StoreId $Context.Source.StoreId `
        -DefaultFolders $settings.default_folders `
        -ExcludedFolders @() `
        -MailItemClass $settings.mail_item_class `
        -MailFolderItemType $settings.mail_folder_item_type `
        -ProtectedFolders $config.reconciliation.protected_default_folders `
        -SkipStatistics
    $sourceIndex = New-MigrationMailboxIndex `
        -Namespace $Context.Connection.Namespace `
        -StoreId $Context.Source.StoreId `
        -Folders $sourceFolders `
        -MessageIdProperty $settings.message_id_property `
        -TemporaryDirectory $options.WorkingDirectory `
        -MailItemClass $settings.mail_item_class `
        -ProgressAction $progressAction `
        -CancelAction $cancelAction
    Open-ApplicationProfile `
        -Context $Context `
        -Profile $Context.Destination.Profile
    Assert-ApplicationDestination -Context $Context
    Write-ApplicationLog `
        -Context $Context `
        -Message 'Analysing complete destination mailbox.'
    $destinationFolders = Get-OutlookFolderTree `
        -Namespace $Context.Connection.Namespace `
        -StoreId $Context.Destination.StoreId `
        -DefaultFolders $settings.default_folders `
        -ExcludedFolders @() `
        -MailItemClass $settings.mail_item_class `
        -MailFolderItemType $settings.mail_folder_item_type `
        -ProtectedFolders $config.reconciliation.protected_default_folders `
        -SkipStatistics
    $destinationIndex = New-MigrationMailboxIndex `
        -Namespace $Context.Connection.Namespace `
        -StoreId $Context.Destination.StoreId `
        -Folders $destinationFolders `
        -MessageIdProperty $settings.message_id_property `
        -TemporaryDirectory $options.WorkingDirectory `
        -MailItemClass $settings.mail_item_class `
        -ProgressAction $progressAction `
        -CancelAction $cancelAction
    if ($Context.CancelRequested) {
        throw [OperationCanceledException]::new(
            'Migration analysis cancelled.'
        )
    }
    $Context.Plan = New-MigrationPlan `
        -SourceIndex $sourceIndex `
        -DestinationIndex $destinationIndex `
        -SelectedFolders $options.SelectedFolders `
        -DateRange $options.DateRange `
        -Config $config `
        -PreserveStructure $options.PreserveStructure `
        -SkipDuplicates $options.SkipDuplicates `
        -MoveExistingMatches $options.MoveExistingMatches `
        -ArchiveUnmatched $options.ArchiveUnmatched `
        -ArchiveCutoffDate $options.ArchiveCutoffDate
    Show-ApplicationAnalysis -Context $Context
    Write-ApplicationLog `
        -Context $Context `
        -Message "Analysis completed: $($Context.Plan.Operations.Count) proposed operations."
    Set-ApplicationStatus `
        -Context $Context `
        -Message 'Analysis completed. Review the proposed operations.'
}


# ==================================================
# MIGRATION PROGRESS
# ==================================================

function Update-ApplicationMigrationProgress {
    param(
        $Context,
        $Progress,
        $Result
    )
    $Context.Controls.Progress.Value = [Math]::Max(
        0,
        [Math]::Min(100, [int]$Progress.Percent)
    )
    $message = (
        'Processed {0}/{1} | Copied {2} | Moved {3} | Archived {4} | Failed {5} | Uncertain {6}' -f
        $Progress.Processed,
        $Progress.Total,
        $Progress.Copied,
        $Progress.Moved,
        $Progress.Archived,
        $Progress.Failed,
        $Progress.Uncertain
    )
    $Context.Controls.MigrationStatus.Text = $message
    $Context.Controls.MigrationStatus.Refresh()
    $line = (
        '{0}: {1} - {2}' -f
        $Result.Type,
        $Result.Status,
        $Result.OperationId
    )
    if (-not [string]::IsNullOrWhiteSpace($Result.Error)) {
        $line += " - $($Result.Error)"
    }
    $Context.Controls.MigrationDetails.AppendText(
        $line + [Environment]::NewLine
    )
    Write-ApplicationLog -Context $Context -Message $line
    [System.Windows.Forms.Application]::DoEvents()
}


# ==================================================
# MIGRATION EXECUTION
# ==================================================

function Invoke-ApplicationMigration {
    param($Context)
    if ($null -eq $Context.Plan) {
        throw 'A migration analysis is required.'
    }
    if ($Context.MigrationAttempted) {
        throw 'This migration has already been attempted. Start a new migration.'
    }
    $config = $Context.Config
    $options = $Context.Options
    $plan = $Context.Plan
    $message = @"
Execute the approved migration?

Destination: $($Context.Destination.Address)

Copy emails: $($plan.Summary.Copy)
Move existing emails: $($plan.Summary.Move)
Archive existing emails: $($plan.Summary.Archive)
Create folders: $($plan.Summary.CreateFolder)

Backup directory:
$($options.BackupDirectory)

The original source PST will be preserved.

Confirm that the destination mailbox is correct.
"@
    if (-not (Confirm-ApplicationAction `
        -Context $Context `
        -Message $message)) {
        return
    }
    $Context.MigrationAttempted = $true
    $session = $null
    $paths = $null
    $workingStore = $null
    $workingStoreId = ''
    $workingMounted = $false
    $result = $null
    $failure = ''
    $cleanupFailure = ''
    $Context.Controls.Progress.Value = 0
    $Context.Controls.MigrationDetails.Clear()
    $cancelAction = {
        [System.Windows.Forms.Application]::DoEvents()
        return $Context.CancelRequested
    }
    $progressAction = {
        param($progress, $operationResult)
        Update-ApplicationMigrationProgress `
            -Context $Context `
            -Progress $progress `
            -Result $operationResult
    }
    $backupProgress = {
        param($position, $total)
        Set-ApplicationStatus `
            -Context $Context `
            -Message "Backing up destination emails: $position of $total"
        [System.Windows.Forms.Application]::DoEvents()
    }
    try {
        $session = New-MigrationManifest `
            -Settings $config.manifest `
            -Source $Context.Source `
            -Destination $Context.Destination `
            -Options $options
        $Context.ManifestDirectory = $session.Paths.Directory
        Write-ApplicationLog `
            -Context $Context `
            -Message "Migration ID: $($session.MigrationId)"
        Save-MigrationPlan `
            -Session $session `
            -Operations @($plan.Operations) `
            -Summary $plan.Summary
        Approve-MigrationPlan -Session $session
        Set-MigrationManifestStatus `
            -Session $session `
            -Status 'BackingUp'
        $paths = New-MigrationPaths `
            -Source $Context.Source.FilePath `
            -BackupDirectory $options.BackupDirectory `
            -WorkingDirectory $options.WorkingDirectory `
            -Settings $config.backup `
            -Extension $config.outlook.pst_extension
        $Context.BackupDirectory = $paths.BackupDirectory
        Close-ApplicationOutlook -Context $Context
        Set-ApplicationStatus `
            -Context $Context `
            -Message 'Creating verified source PST backup.'
        $backup = New-MigrationBackup `
            -Paths $paths `
            -Settings $config.backup `
            -Extension $config.outlook.pst_extension
        if (-not $backup.Verified) {
            throw 'Source backup verification failed.'
        }
        Set-MigrationManifestBackup `
            -Session $session `
            -Type 'Source' `
            -Backup $backup.Backup
        Set-MigrationManifestBackup `
            -Session $session `
            -Type 'Working' `
            -Backup $backup.Working
        Write-ApplicationLog `
            -Context $Context `
            -Message "Verified source backup: $($paths.Backup)"
        Write-ApplicationLog `
            -Context $Context `
            -Message "Verified working PST: $($paths.Working)"
        if (& $cancelAction) {
            throw [OperationCanceledException]::new(
                'Migration cancelled during backup preparation.'
            )
        }
        Open-ApplicationProfile `
            -Context $Context `
            -Profile $Context.Destination.Profile
        Assert-ApplicationDestination -Context $Context
        $destinationBackup = New-MigrationDestinationBackup `
            -Namespace $Context.Connection.Namespace `
            -DestinationStoreId $Context.Destination.StoreId `
            -BackupPath $paths.Destination `
            -Operations $plan.Operations `
            -Config $config `
            -TemporaryDirectory $options.WorkingDirectory `
            -ProgressAction $backupProgress `
            -CancelAction $cancelAction
        if (-not $destinationBackup.Verified -or
            -not $destinationBackup.ContentVerified) {
            throw 'Destination backup verification failed.'
        }
        Set-MigrationManifestBackup `
            -Session $session `
            -Type 'Destination' `
            -Backup $destinationBackup
        Write-ApplicationLog `
            -Context $Context `
            -Message "Verified destination backup: $($paths.Destination)"
        Set-MigrationManifestStatus `
            -Session $session `
            -Status 'Ready'
        if (& $cancelAction) {
            throw [OperationCanceledException]::new(
                'Migration cancelled before execution.'
            )
        }
        if (-not (Test-MigrationBackup -Backup $backup.Working)) { throw 'Working PST verification failed.' }
        $workingStore = Mount-OutlookStore `
            -Namespace $Context.Connection.Namespace `
            -Path $paths.Working `
            -Extension $config.outlook.pst_extension `
            -StoreType $config.outlook.pst_store_type
        $workingMounted = $true
        $workingStoreId = [string]$workingStore.StoreID
        if ([string]::IsNullOrWhiteSpace($workingStoreId) -or
            $workingStoreId -eq $Context.Destination.StoreId -or
            $workingStoreId -eq $Context.Source.StoreId) {
            throw 'The working PST store could not be verified.'
        }
        Release-OutlookObject -Object $workingStore
        $workingStore = $null
        Write-ApplicationLog `
            -Context $Context `
            -Message 'Executing approved migration plan.'
        $result = Invoke-MigrationPlan `
            -Namespace $Context.Connection.Namespace `
            -Session $session `
            -WorkingStoreId $workingStoreId `
            -Config $config `
            -TemporaryDirectory $options.WorkingDirectory `
            -ProgressAction $progressAction `
            -CancelAction $cancelAction
    }
    catch [OperationCanceledException] {
        $failure = $_.Exception.Message
        if ($null -ne $session -and -not $session.Faulted) {
            if ($session.Manifest.Status -in @(
                'Created', 'Analysed', 'Approved', 'BackingUp', 'Ready', 'Running'
            )) {
                Set-MigrationManifestStatus `
                    -Session $session `
                    -Status 'Cancelled' `
                    -ErrorMessage $failure
            }
        }
    }
    catch {
        $failure = $_.Exception.Message
        if ($null -ne $session -and -not $session.Faulted) {
            try {
                $status = 'Failed'
                if ($session.Manifest.Status -eq 'Running') {
                    $status = 'Interrupted'
                }
                if ($session.Manifest.Status -in @(
                    'Created', 'Analysed', 'Approved', 'BackingUp', 'Ready', 'Running'
                )) {
                    Set-MigrationManifestStatus `
                        -Session $session `
                        -Status $status `
                        -ErrorMessage $failure
                }
            }
            catch {
                $failure += "`r`nManifest update failed: $($_.Exception.Message)"
            }
        }
    }
    finally {
        Release-OutlookObject -Object $workingStore
        if ($workingMounted -and
            $null -ne $paths -and
            $null -ne $Context.Connection) {
            try {
                Dismount-OutlookStore `
                    -Namespace $Context.Connection.Namespace `
                    -StoreId $workingStoreId `
                    -Path $paths.Working `
                    -Extension $config.outlook.pst_extension
            }
            catch {
                $cleanupFailure = $_.Exception.Message
            }
        }
        if ($null -ne $session) {
            try {
                Close-MigrationManifest -Session $session
            }
            catch {
                $cleanupFailure += "`r`n$($_.Exception.Message)"
            }
        }
    }
    $Context.MigrationResult = $result
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add('MIGRATION RESULTS')
    $lines.Add('')
    $lines.Add("Destination: $($Context.Destination.Address)")
    $lines.Add("Backup directory: $($Context.BackupDirectory)")
    $lines.Add("Migration records: $($Context.ManifestDirectory)")
    $lines.Add('')
    if ($null -ne $result) {
        foreach ($property in $result.Summary.PSObject.Properties) {
            $lines.Add(
                ('{0}: {1}' -f $property.Name, $property.Value)
            )
        }
        if (-not [string]::IsNullOrWhiteSpace($result.Error)) {
            $lines.Add("Migration error: $($result.Error)")
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($failure)) {
        $lines.Add("Migration error: $failure")
    }
    if (-not [string]::IsNullOrWhiteSpace($cleanupFailure)) {
        $lines.Add("Cleanup error: $cleanupFailure")
    }
    $successful = (
        $null -ne $result -and
        $result.Summary.Successful -and
        [string]::IsNullOrWhiteSpace($failure) -and
        [string]::IsNullOrWhiteSpace($cleanupFailure)
    )
    $lines.Add('')
    if ($successful) {
        $lines.Add('Migration completed successfully in Outlook.')
        $lines.Add('Verify server synchronisation using webmail.')
        $Context.Controls.Progress.Value = 100
    }
    else {
        $lines.Add('Migration did not complete successfully.')
        $lines.Add('Review the migration log and recovery records.')
    }
    $lines.Add('')
    $lines.Add('Retain all backup PST files and migration records.')
    $Context.Controls.Results.Text = $lines -join "`r`n"
    Write-ApplicationLog `
        -Context $Context `
        -Message ($lines -join "`r`n")
    Show-ApplicationPage -Context $Context -Step 5
}


# ==================================================
# MIGRATION HISTORY INTERFACE
# ==================================================

function Show-ApplicationHistory {
    param(
        $Context,
        [bool]$Recovery = $false
    )
    $history = Get-MigrationHistory -Settings $Context.Config.manifest
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Migration History'
    $dialog.StartPosition = 'CenterParent'
    $dialog.Size = New-Object System.Drawing.Size(1100, 650)
    $dialog.MinimumSize = New-Object System.Drawing.Size(800, 450)
    $dialog.Font = $Context.Fonts.Normal
    $layout = New-GuiLayout `
        -Rows @(
            @{ Type = 'Percent'; Height = 100 }
            @{ Type = 'Absolute'; Height = 45 }
        ) `
        -ColumnPercentages @(100) `
        -Padding 10
    $list = New-Object System.Windows.Forms.ListView
    $list.Dock = 'Fill'
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.MultiSelect = $false
    $list.GridLines = $true
    [void]$list.Columns.Add('Migration ID', 200)
    [void]$list.Columns.Add('Destination', 260)
    [void]$list.Columns.Add('Migration Status', 160)
    [void]$list.Columns.Add('Recovery Status', 160)
    [void]$list.Columns.Add('Profile', 160)
    foreach ($record in $history) {
        $item = New-Object System.Windows.Forms.ListViewItem(
            [string]$record.MigrationId
        )
        [void]$item.SubItems.Add([string]$record.DestinationAddress)
        [void]$item.SubItems.Add([string]$record.Status)
        [void]$item.SubItems.Add([string]$record.RecoveryStatus)
        [void]$item.SubItems.Add([string]$record.DestinationProfile)
        $item.Tag = $record
        [void]$list.Items.Add($item)
    }
    $actions = New-GuiFlowPanel -Spacing 4
    $select = New-ApplicationButton `
        -Context $Context `
        -Text 'Open Records'
    if ($Recovery) {
        $select.Text = 'Analyse Undo'
    }
    $close = New-ApplicationButton `
        -Context $Context `
        -Text 'Close'
    $actions.Controls.Add($select)
    $actions.Controls.Add($close)
    $layout.Controls.Add($list, 0, 0)
    $layout.Controls.Add($actions, 0, 1)
    $dialog.Controls.Add($layout)
    $dialog.Tag = @{
        List = $list
        Selected = $null
        Recovery = $Recovery
    }
    $select.Add_Click({
        $state = $this.FindForm().Tag
        if ($state.List.SelectedItems.Count -ne 1) {
            return
        }
        $record = $state.List.SelectedItems[0].Tag
        if ($state.Recovery) {
            if (-not $record.Valid) {
                [void][System.Windows.Forms.MessageBox]::Show(
                    'The selected migration record is invalid.'
                )
                return
            }
            $state.Selected = $record
            $this.FindForm().DialogResult = 'OK'
            $this.FindForm().Close()
        }
        else {
            Start-Process -FilePath 'explorer.exe' `
                -ArgumentList ('"{0}"' -f $record.Directory)
        }
    })
    $close.Add_Click({
        $this.FindForm().Close()
    })
    try {
        [void]$dialog.ShowDialog($Context.Form)
        return $dialog.Tag.Selected
    }
    finally {
        $dialog.Dispose()
    }
}


# ==================================================
# RECOVERY PREVIEW
# ==================================================

function Confirm-ApplicationRecovery {
    param(
        $Context,
        $Plan
    )
    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = 'Undo Migration - Recovery Analysis'
    $dialog.StartPosition = 'CenterParent'
    $dialog.Size = New-Object System.Drawing.Size(1100, 750)
    $dialog.Font = $Context.Fonts.Normal
    $layout = New-GuiLayout `
        -Rows @(
            @{ Type = 'Absolute'; Height = 180 }
            @{ Type = 'Percent'; Height = 100 }
            @{ Type = 'Absolute'; Height = 45 }
        ) `
        -ColumnPercentages @(100) `
        -Padding 10
    $summary = New-ApplicationTextBox `
        -Multiline $true `
        -ReadOnly $true
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $lines.Add("Migration ID: $($Plan.MigrationId)")
    $lines.Add('')
    foreach ($property in $Plan.Summary.PSObject.Properties) {
        $lines.Add(
            ('{0}: {1}' -f $property.Name, $property.Value)
        )
    }
    $summary.Text = $lines -join "`r`n"
    $list = New-Object System.Windows.Forms.ListView
    $list.Dock = 'Fill'
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.GridLines = $true
    [void]$list.Columns.Add('Original Operation', 160)
    [void]$list.Columns.Add('Recovery Action', 180)
    [void]$list.Columns.Add('Reason', 650)
    foreach ($entry in $Plan.Entries) {
        $item = New-Object System.Windows.Forms.ListViewItem(
            [string]$entry.Type
        )
        [void]$item.SubItems.Add([string]$entry.Decision)
        [void]$item.SubItems.Add([string]$entry.Reason)
        [void]$list.Items.Add($item)
    }
    $actions = New-GuiFlowPanel -Spacing 4
    $execute = New-ApplicationButton `
        -Context $Context `
        -Text 'Execute Undo'
    $cancel = New-ApplicationButton `
        -Context $Context `
        -Text 'Cancel'
    $execute.DialogResult = 'OK'
    $cancel.DialogResult = 'Cancel'
    $actions.Controls.Add($execute)
    $actions.Controls.Add($cancel)
    $layout.Controls.Add($summary, 0, 0)
    $layout.Controls.Add($list, 0, 1)
    $layout.Controls.Add($actions, 0, 2)
    $dialog.Controls.Add($layout)
    $dialog.CancelButton = $cancel
    try {
        return ($dialog.ShowDialog($Context.Form) -eq 'OK')
    }
    finally {
        $dialog.Dispose()
    }
}


# ==================================================
# RECOVERY EXECUTION
# ==================================================

function Invoke-ApplicationRecovery {
    param($Context)
    $record = Show-ApplicationHistory `
        -Context $Context `
        -Recovery $true
    if ($null -eq $record) {
        return
    }
    $session = $null
    $config = $Context.Config
    $temporaryDirectory = Resolve-ApplicationPath `
        -Path $config.backup.working_location
    [void][IO.Directory]::CreateDirectory($temporaryDirectory)
    Assert-SafePath -Path $temporaryDirectory
    $cancelAction = {
        [System.Windows.Forms.Application]::DoEvents()
        return $Context.CancelRequested
    }
    $analysisProgress = {
        param($position, $total)
        Set-ApplicationStatus `
            -Context $Context `
            -Message "Analysing recovery: $position of $total"
        [System.Windows.Forms.Application]::DoEvents()
    }
    $recoveryProgress = {
        param($progress, $result)
        $message = (
            'Recovery {0}/{1}: {2} - {3}' -f
            $progress.Processed,
            $progress.Total,
            $result.Type,
            $result.Status
        )
        Write-ApplicationLog -Context $Context -Message $message
        Set-ApplicationStatus -Context $Context -Message $message
        [System.Windows.Forms.Application]::DoEvents()
    }
    try {
        $session = Open-MigrationManifest `
            -Directory $record.Directory `
            -Settings $config.manifest
        if (-not $session.Manifest.Plan.Saved) {
            throw 'The selected migration has no saved migration plan.'
        }
        Open-ApplicationProfile `
            -Context $Context `
            -Profile $session.Manifest.Destination.Profile
        Assert-RecoveryMailbox `
            -Namespace $Context.Connection.Namespace `
            -Manifest $session.Manifest `
            -Config $config
        $plan = New-RecoveryPlan `
            -Namespace $Context.Connection.Namespace `
            -Session $session `
            -Config $config `
            -TemporaryDirectory $temporaryDirectory `
            -ProgressAction $analysisProgress `
            -CancelAction $cancelAction
        if (-not (Confirm-ApplicationRecovery `
            -Context $Context `
            -Plan $plan)) {
            return
        }
        $message = @"
Undo the selected migration?

Destination: $($session.Manifest.Destination.Address)

Restore moved or archived emails: $($plan.Summary.RestoreEmail)
Recover migrated copies: $($plan.Summary.RecoverCopy)
Remove eligible empty folders: $($plan.Summary.RemoveFolder)

Migrated copies will be moved into Migration Recovery.

Conflicting and uncertain emails will not be modified.
"@
        if (-not (Confirm-ApplicationAction `
            -Context $Context `
            -Message $message)) {
            return
        }
        if ($plan.JournalSequence -ne $session.Sequence) {
            throw 'Recovery journal changed after analysis.'
        }
        $counts = [ordered]@{ Restored = 0; Recovered = 0; Removed = 0; Retried = 0; Conflicts = 0; Uncertain = 0; Failed = 0; Skipped = 0 }
        $status = 'Completed'
        $errorMessage = ''
        $position = 0
        Set-MigrationRecoveryStatus -Session $session -Status 'Running'
        try {
            foreach ($entry in $plan.Entries) {
                if (& $cancelAction) { $status = 'Cancelled'; break }
                $position++
                switch ($entry.Decision) {
                    'Conflict' {
                        Set-MigrationUndoConflict -Session $session -OperationId $entry.OperationId -Reason $entry.Reason
                        $counts.Conflicts++
                    }
                    'Uncertain' { $counts.Uncertain++ }
                    { $_ -in @('RestoreEmail', 'RecoverCopy', 'RemoveFolder', 'Retry') } {
                        try {
                            $undo = Invoke-RecoveryOperation -Namespace $Context.Connection.Namespace -Session $session -Entry $entry -Config $config -TemporaryDirectory $temporaryDirectory
                            if ($undo.Retained) { $counts.Conflicts++ }
                            else {
                                switch ($entry.Decision) {
                                    'RestoreEmail' { $counts.Restored++ }
                                    'RecoverCopy' { $counts.Recovered++ }
                                    'RemoveFolder' { $counts.Removed++ }
                                    'Retry' { $counts.Retried++ }
                                }
                            }
                        }
                        catch {
                            $counts.Failed++
                            $errorMessage = $_.Exception.Message
                            Write-ApplicationLog -Context $Context -Message "Recovery failed: $($entry.OperationId): $errorMessage"
                            $status = 'CompletedWithConflicts'
                        }
                    }
                    default { $counts.Skipped++ }
                }
                Set-ApplicationStatus -Context $Context -Message "Recovery: $position of $($plan.Entries.Count)"
                [System.Windows.Forms.Application]::DoEvents()
                if ($counts.Failed -gt 0 -or $session.Faulted) { break }
            }
            if ($status -eq 'Completed' -and ($counts.Conflicts -gt 0 -or $counts.Uncertain -gt 0 -or (Get-MigrationUndoOperations -Session $session).Count -gt 0 -or (Get-MigrationUncertainOperations -Session $session).Count -gt 0)) {
                $status = 'CompletedWithConflicts'
            }
            $result = [PSCustomObject]@{ Status = $status; Summary = [PSCustomObject]$counts; RecoveryFolder = "Migration Recovery\$($session.MigrationId)"; Error = $errorMessage }
            Save-MigrationRecoveryResults -Session $session -Results $result
            Set-MigrationRecoveryStatus -Session $session -Status $status
        }
        catch {
            if (-not $session.Faulted -and $session.Manifest.Recovery.Status -eq 'Running') {
                Set-MigrationRecoveryStatus -Session $session -Status 'Interrupted'
            }
            throw
        }
        $lines = New-Object 'System.Collections.Generic.List[string]'
        $lines.Add("Recovery status: $($result.Status)")
        $lines.Add('')
        foreach ($property in $result.Summary.PSObject.Properties) {
            $lines.Add(
                ('{0}: {1}' -f $property.Name, $property.Value)
            )
        }
        $lines.Add('')
        $lines.Add("Recovery folder: $($result.RecoveryFolder)")
        if (-not [string]::IsNullOrWhiteSpace($result.Error)) {
            $lines.Add("Error: $($result.Error)")
        }
        $message = $lines -join "`r`n"
        Write-ApplicationLog -Context $Context -Message $message
        [void][System.Windows.Forms.MessageBox]::Show(
            $Context.Form,
            $message,
            'Recovery Results'
        )
    }
    finally {
        Close-MigrationManifest -Session $session
    }
}


# ==================================================
# NEW MIGRATION INITIALISATION
# ==================================================

function Reset-ApplicationMigration {
    param($Context)
    $Context.Source = $null
    $Context.Destination = $null
    $Context.SourceFolders = $null
    $Context.Options = $null
    $Context.Plan = $null
    $Context.MigrationResult = $null
    $Context.ManifestDirectory = ''
    $Context.BackupDirectory = ''
    $Context.MigrationAttempted = $false
    $Context.CancelRequested = $false
    $controls = $Context.Controls
    $controls.SourceProfile.Items.Clear()
    $controls.SourceStore.Items.Clear()
    $controls.DestinationProfile.Items.Clear()
    $controls.DestinationAccount.Items.Clear()
    $controls.Folders.Items.Clear()
    $controls.AnalysisSummary.Clear()
    $controls.AnalysisOperations.Items.Clear()
    $controls.MigrationDetails.Clear()
    $controls.Results.Clear()
    $controls.Progress.Value = 0
    $controls.DateRange.SelectedItem =
        $Context.Config.migration.date_range
    $controls.SkipDuplicates.Checked =
        $Context.Config.migration.skip_duplicates
    $controls.PreserveStructure.Checked =
        $Context.Config.migration.preserve_folder_structure
    $controls.MoveMatches.Checked =
        $Context.Config.reconciliation.move_existing_matches
    $controls.ArchiveUnmatched.Checked =
        $Context.Config.reconciliation.archive_unmatched
    $controls.ArchiveCutoff.Value = [DateTime]::Today
    $controls.Backup.Text = Resolve-ApplicationPath `
        -Path $Context.Config.backup.location
    Update-ApplicationProfiles -Context $Context
    Show-ApplicationPage -Context $Context -Step 0
    Write-ApplicationLog `
        -Context $Context `
        -Message 'New migration wizard started.'
}


# ==================================================
# WIZARD NEXT ACTION
# ==================================================

function Move-ApplicationNext {
    param($Context)
    switch ($Context.Step) {
        0 {
            $source = $Context.Controls.SourceStore.SelectedItem
            if ($null -eq $source) {
                throw 'Select a source PST.'
            }
            $Context.Source = [PSCustomObject]@{
                Profile = $source.Profile
                Name = $source.Name
                StoreId = $source.StoreId
                FilePath = $source.FilePath
            }
            $Context.Plan = $null
            Show-ApplicationPage -Context $Context -Step 1
        }
        1 {
            $destination = $Context.Controls.DestinationAccount.SelectedItem
            if ($null -eq $destination) {
                throw 'Select a destination email account.'
            }
            $Context.Destination = [PSCustomObject]@{
                Profile = [string]$Context.Controls.DestinationProfile.SelectedItem
                Name = $destination.Name
                Address = $destination.Address
                StoreId = $destination.StoreId
                AccountType = $destination.AccountType
                TypeName = $destination.TypeName
            }
            if ($Context.Source.StoreId -eq $Context.Destination.StoreId) {
                throw 'Source and destination stores must be different.'
            }
            Open-ApplicationProfile `
                -Context $Context `
                -Profile $Context.Destination.Profile
            Assert-ApplicationDestination -Context $Context
            Update-ApplicationFolders -Context $Context
            $Context.Plan = $null
            Show-ApplicationPage -Context $Context -Step 2
        }
        2 {
            $Context.Options = Get-ApplicationOptions -Context $Context
            $Context.Plan = $null
            $Context.Controls.AnalysisSummary.Clear()
            $Context.Controls.AnalysisOperations.Items.Clear()
            Show-ApplicationPage -Context $Context -Step 3
        }
        3 {
            if ($null -eq $Context.Plan) {
                throw 'Complete migration analysis first.'
            }
            Show-ApplicationPage -Context $Context -Step 4
        }
        5 {
            Show-ApplicationPage -Context $Context -Step -1
        }
    }
}


function Move-ApplicationBack {
    param($Context)
    if ($Context.Step -gt 0 -and $Context.Step -lt 4) {
        $Context.Plan = $null
        Show-ApplicationPage `
            -Context $Context `
            -Step ($Context.Step - 1)
    }
}


# ==================================================
# APPLICATION EVENT REGISTRATION
# ==================================================

function Register-ApplicationEvents {
    param($Context)
    $script:APPLICATION_CONTEXT = $Context
    $controls = $Context.Controls
    $controls.NewMigration.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Reset-ApplicationMigration -Context $context
        }
    })
    $controls.History.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            [void](Show-ApplicationHistory -Context $context)
        }
    })
    $controls.Undo.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Invoke-ApplicationRecovery -Context $context
        }
    })
    $controls.Exit.Add_Click({
        $this.FindForm().Close()
    })
    $controls.SourceProfile.Add_SelectedIndexChanged({
        $context = $script:APPLICATION_CONTEXT
        if ($context.Busy) {
            return
        }
        Invoke-ApplicationAction -Context $context -Action {
            Update-ApplicationSourceStores -Context $context
        }
    })
    $controls.SourceStore.Add_SelectedIndexChanged({
        $context = $script:APPLICATION_CONTEXT
        Update-ApplicationNavigation -Context $context
    })
    $controls.DestinationProfile.Add_SelectedIndexChanged({
        $context = $script:APPLICATION_CONTEXT
        if ($context.Busy) {
            return
        }
        Invoke-ApplicationAction -Context $context -Action {
            Update-ApplicationDestinationAccounts -Context $context
        }
    })
    $controls.DestinationAccount.Add_SelectedIndexChanged({
        $context = $script:APPLICATION_CONTEXT
        Update-ApplicationNavigation -Context $context
    })
    $controls.RefreshProfiles.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Update-ApplicationProfiles -Context $context
        }
    })
    $controls.RefreshDestinationProfiles.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Update-ApplicationProfiles -Context $context
            Update-ApplicationDestinationAccounts -Context $context
        }
    })
    $controls.CreateProfile.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            New-ApplicationOutlookProfile -Context $context
            Update-ApplicationDestinationAccounts -Context $context
        }
    })
    $controls.SelectAll.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Set-TreeSelection `
            -List $context.Controls.Folders `
            -Checked $true
        Update-ApplicationNavigation -Context $context
    })
    $controls.ClearAll.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Set-TreeSelection `
            -List $context.Controls.Folders `
            -Checked $false
        Update-ApplicationNavigation -Context $context
    })
    $controls.Folders.Add_ItemChecked({
        $form = $this.FindForm()
        if ($null -ne $form) {
            Update-ApplicationNavigation -Context $form.Tag
        }
    })
    $controls.DateRange.Add_SelectedIndexChanged({
        $context = $script:APPLICATION_CONTEXT
        $custom = (
            $context.Controls.DateRange.SelectedItem -eq 'Custom range'
        )
        $context.Controls.DateFrom.Enabled = $custom
        $context.Controls.DateTo.Enabled = $custom
    })
    $controls.ArchiveUnmatched.Add_CheckedChanged({
        $context = $script:APPLICATION_CONTEXT
        $context.Controls.ArchiveCutoff.Enabled = $this.Checked
    })
    $controls.MoveMatches.Add_CheckedChanged({
        $context = $script:APPLICATION_CONTEXT
        if ($this.Checked) {
            $context.Controls.SkipDuplicates.Checked = $true
        }
    })
    $controls.SkipDuplicates.Add_CheckedChanged({
        $context = $script:APPLICATION_CONTEXT
        if (-not $this.Checked) {
            $context.Controls.MoveMatches.Checked = $false
        }
    })
    $controls.BackupBrowse.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Select-ApplicationBackupDirectory -Context $context
    })
    $controls.Analyse.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Invoke-ApplicationAnalysis -Context $context
        }
    })
    $controls.StartMigration.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Invoke-ApplicationMigration -Context $context
        }
    })
    $controls.Back.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Move-ApplicationBack -Context $context
    })
    $controls.Next.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Invoke-ApplicationAction -Context $context -Action {
            Move-ApplicationNext -Context $context
        }
    })
    $controls.Cancel.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        if ($context.Busy) {
            $context.CancelRequested = $true
            $context.Controls.Cancel.Enabled = $false
            Set-ApplicationStatus `
                -Context $context `
                -Message 'Cancellation requested. Waiting for current operation.'
            return
        }
        if (Confirm-ApplicationAction `
            -Context $context `
            -Message 'Cancel the current migration wizard?') {
            Show-ApplicationPage -Context $context -Step -1
        }
    })
    $controls.OpenLog.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        Start-Process -FilePath 'notepad.exe' `
            -ArgumentList ('"{0}"' -f $context.LogPath)
    })
    $controls.OpenBackup.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        if ([IO.Directory]::Exists($context.BackupDirectory)) {
            Start-Process -FilePath 'explorer.exe' `
                -ArgumentList ('"{0}"' -f $context.BackupDirectory)
        }
    })
    $controls.OpenManifest.Add_Click({
        $context = $script:APPLICATION_CONTEXT
        if ([IO.Directory]::Exists($context.ManifestDirectory)) {
            Start-Process -FilePath 'explorer.exe' `
                -ArgumentList ('"{0}"' -f $context.ManifestDirectory)
        }
    })
    $Context.Form.Add_FormClosing({
        param($sender, $eventArgs)
        $context = $sender.Tag
        if ($context.Busy) {
            $eventArgs.Cancel = $true
            $context.CancelRequested = $true
            Set-ApplicationStatus `
                -Context $context `
                -Message 'Waiting for the current operation to finish safely.'
        }
    })
}


# ==================================================
# APPLICATION ENTRY POINT
# ==================================================

function Main {
    $ErrorActionPreference = 'Stop'
    $context = $null
    $form = $null
    $fonts = $null
    $logWriter = $null
    $exitCode = 0
    try {
        foreach ($assembly in $ASSEMBLIES) {
            Add-Type -AssemblyName $assembly
        }
        [System.Windows.Forms.Application]::EnableVisualStyles()
        foreach ($module in $MODULES) {
            $path = Join-Path $ROOT $module
            if (-not [IO.File]::Exists($path)) {
                throw "Required module not found: $path"
            }
            Import-Module `
                -Name $path `
                -Force `
                -DisableNameChecking `
                -Global `
                -ErrorAction Stop
        }
        $config = Read-ApplicationConfig -Path $CONFIG_PATH
        Test-ApplicationConfig -Config $config
        $fonts = New-GuiFonts -Settings $config.fonts
        $colours = ConvertTo-GuiColours -Settings $config.colours
        $form = New-GuiForm `
            -Settings $config.window `
            -Font $fonts.Normal `
            -Background $colours.background `
            -Foreground $colours.foreground
        $logDirectory = Resolve-ApplicationPath `
            -Path $config.logging.location
        [void][IO.Directory]::CreateDirectory($logDirectory)
        $logName = '{0}-{1}{2}' -f `
            $LOG_PREFIX,
            (Get-Date -Format $FILENAME_FORMAT),
            $LOG_EXTENSION
        $logPath = Join-Path $logDirectory $logName
        $logPath = Test-LogFilePath `
            -Path $logPath `
            -ExcludedDirectories @() `
            -Extension $LOG_EXTENSION
        $logWriter = Open-LogFile -Path $logPath
        $context = @{
            Config = $config
            Fonts = $fonts
            Colours = $colours
            Form = $form
            Controls = @{}
            Pages = @()
            Menu = $null
            Step = -1
            Busy = $false
            CancelRequested = $false
            Connection = $null
            OutlookPath = $null
            Source = $null
            Destination = $null
            SourceFolders = $null
            Options = $null
            Plan = $null
            MigrationResult = $null
            MigrationAttempted = $false
            ManifestDirectory = ''
            BackupDirectory = ''
            LogPath = $logPath
            LogWriter = $logWriter
        }
        $form.Tag = $context
        $context.OutlookPath = Get-OutlookExecutable `
            -Executable $config.outlook.executable
        New-ApplicationControls -Context $context
        Register-ApplicationEvents -Context $context
        Show-ApplicationPage -Context $context -Step -1
        Write-ApplicationLog `
            -Context $context `
            -Message 'Outlook Migration Tool started.'
        Write-ApplicationLog `
            -Context $context `
            -Message "Classic Outlook: $($context.OutlookPath)"
        [void]$form.ShowDialog()
    }
    catch {
        $exitCode = 1
        $message = $_.Exception.Message
        if ($null -ne $context -and $null -ne $logWriter) {
            try {
                Write-ApplicationLog `
                    -Context $context `
                    -Message "FATAL ERROR: $message"
            }
            catch {
                Write-Warning $_.Exception.Message
            }
        }
        [void][System.Windows.Forms.MessageBox]::Show(
            $message,
            'Outlook Migration Tool - Error',
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
    }
    finally {
        if ($null -ne $context) {
            try {
                Disconnect-Outlook -Connection $context.Connection
            }
            catch {
                Write-Warning $_.Exception.Message
                $exitCode = 1
            }
        }
        if ($null -ne $logWriter) {
            try {
                Close-LogFile -Writer $logWriter
            }
            catch {
                Write-Warning $_.Exception.Message
                $exitCode = 1
            }
        }
        if ($null -ne $form) {
            $form.Dispose()
        }
        if ($null -ne $fonts) {
            if ($null -ne $fonts.Normal) {
                $fonts.Normal.Dispose()
            }
            if ($null -ne $fonts.Heading) {
                $fonts.Heading.Dispose()
            }
        }
    }
    return $exitCode
}


exit (Main)