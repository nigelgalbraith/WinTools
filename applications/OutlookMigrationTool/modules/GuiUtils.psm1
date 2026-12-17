#requires -Version 5.1

# ==================================================
# FONT CONSTRUCTION
# ==================================================

function New-GuiFonts {
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Settings
    )
    return @{
        Normal = New-Object System.Drawing.Font(
            $Settings.family,
            [float]$Settings.normal_size
        )
        Heading = New-Object System.Drawing.Font(
            $Settings.family,
            [float]$Settings.heading_size,
            [System.Drawing.FontStyle]$Settings.heading_style
        )
    }
}


# ==================================================
# COLOUR CONVERSION
# ==================================================

function ConvertTo-GuiColours {
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Settings
    )
    $colours = @{}
    foreach ($property in $Settings.PSObject.Properties) {
        $colours[$property.Name] = [System.Drawing.ColorTranslator]::FromHtml(
            [string]$property.Value
        )
    }
    return $colours
}


# ==================================================
# WINDOW CONSTRUCTION
# ==================================================

function New-GuiForm {
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Settings,
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Background,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground
    )
    $form = New-Object System.Windows.Forms.Form
    $form.Text = $Settings.title
    $form.Size = New-Object System.Drawing.Size(
        [int]$Settings.width,
        [int]$Settings.height
    )
    $form.MinimumSize = New-Object System.Drawing.Size(
        [int]$Settings.minimum_width,
        [int]$Settings.minimum_height
    )
    $form.StartPosition = $Settings.start_position
    $form.AutoScaleMode = 'Font'
    $form.Font = $Font
    $form.BackColor = $Background
    $form.ForeColor = $Foreground
    $form.WindowState = [System.Windows.Forms.FormWindowState]$Settings.window_state
    return $form
}


# ==================================================
# TABLE LAYOUT CONSTRUCTION
# ==================================================

function New-GuiLayout {
    param(
        [Parameter(Mandatory)]
        [object[]]$Rows,
        [Parameter(Mandatory)]
        [float[]]$ColumnPercentages,
        [int]$Padding = 0,
        [int]$Spacing = 0
    )
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.Dock = 'Fill'
    $layout.RowCount = $Rows.Count
    $layout.ColumnCount = $ColumnPercentages.Count
    $layout.Padding = New-Object System.Windows.Forms.Padding($Padding)
    $layout.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    $layout.GrowStyle = 'FixedSize'
    foreach ($row in $Rows) {
        $style = New-Object System.Windows.Forms.RowStyle
        $style.SizeType = [System.Windows.Forms.SizeType]$row.Type
        $style.Height = [float]$row.Height
        [void]$layout.RowStyles.Add($style)
    }
    foreach ($percentage in $ColumnPercentages) {
        $style = New-Object System.Windows.Forms.ColumnStyle
        $style.SizeType = 'Percent'
        $style.Width = $percentage
        [void]$layout.ColumnStyles.Add($style)
    }
    return ,$layout
}


# ==================================================
# FLOW LAYOUT CONSTRUCTION
# ==================================================

function New-GuiFlowPanel {
    param(
        [int]$Spacing = 0
    )
    $panel = New-Object System.Windows.Forms.FlowLayoutPanel
    $panel.Dock = 'Fill'
    $panel.FlowDirection = 'LeftToRight'
    $panel.WrapContents = $false
    $panel.AutoScroll = $false
    $panel.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    return ,$panel
}


# ==================================================
# LABEL CONSTRUCTION
# ==================================================

function New-GuiLabel {
    param(
        [AllowEmptyString()]
        [string]$Text,
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [int]$Spacing = 0
    )
    $label = New-Object System.Windows.Forms.Label
    $label.Text = $Text
    $label.Font = $Font
    $label.ForeColor = $Foreground
    $label.AutoSize = $false
    $label.AutoEllipsis = $true
    $label.Dock = 'Fill'
    $label.TextAlign = 'MiddleLeft'
    $label.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    return $label
}


# ==================================================
# BUTTON CONSTRUCTION
# ==================================================

function New-GuiButton {
    param(
        [Parameter(Mandatory)]
        [string]$Text,
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Background,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [Parameter(Mandatory)]
        [int]$Height,
        [Parameter(Mandatory)]
        [int]$Padding,
        [Parameter(Mandatory)]
        [int]$Spacing
    )
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.Font = $Font
    $button.BackColor = $Background
    $button.ForeColor = $Foreground
    $button.AutoSize = $false
    $button.UseVisualStyleBackColor = $false
    $button.FlatStyle = 'Standard'
    $button.TextAlign = 'MiddleCenter'
    $button.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    $button.Padding = New-Object System.Windows.Forms.Padding($Padding, 0, $Padding, 0)
    $preferred = $button.GetPreferredSize(
        [System.Drawing.Size]::Empty
    )
    $button.Size = New-Object System.Drawing.Size(
        $preferred.Width,
        $Height
    )
    return $button
}


# ==================================================
# TEXT BOX CONSTRUCTION
# ==================================================

function New-GuiTextBox {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Background,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [Parameter(Mandatory)]
        [int]$Spacing
    )
    $textBox = New-Object System.Windows.Forms.TextBox
    $textBox.Anchor = 'Left, Right'
    $textBox.Font = $Font
    $textBox.BackColor = $Background
    $textBox.ForeColor = $Foreground
    $textBox.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    return $textBox
}


# ==================================================
# CHECK BOX CONSTRUCTION
# ==================================================

function New-GuiCheckBox {
    param(
        [Parameter(Mandatory)]
        [string]$Text,
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [Parameter(Mandatory)]
        [int]$Height,
        [Parameter(Mandatory)]
        [int]$Spacing
    )
    $checkBox = New-Object System.Windows.Forms.CheckBox
    $checkBox.Text = $Text
    $checkBox.Font = $Font
    $checkBox.ForeColor = $Foreground
    $checkBox.AutoSize = $false
    $checkBox.TextAlign = 'MiddleLeft'
    $checkBox.CheckAlign = 'MiddleLeft'
    $checkBox.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    $preferred = $checkBox.GetPreferredSize(
        [System.Drawing.Size]::Empty
    )
    $checkBox.Size = New-Object System.Drawing.Size(
        $preferred.Width,
        $Height
    )
    return $checkBox
}


# ==================================================
# CATALOGUE LIST CONSTRUCTION
# ==================================================

function New-GuiCatalogueList {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Background,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [Parameter(Mandatory)]
        [string[]]$Columns,
        [Parameter(Mandatory)]
        [int]$Spacing
    )
    $list = New-Object System.Windows.Forms.ListView
    $list.Dock = 'Fill'
    $list.View = 'Details'
    $list.CheckBoxes = $true
    $list.FullRowSelect = $true
    $list.GridLines = $true
    $list.HideSelection = $false
    $list.Font = $Font
    $list.BackColor = $Background
    $list.ForeColor = $Foreground
    $list.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    foreach ($column in $Columns) {
        [void]$list.Columns.Add($column)
    }
    return $list
}


# ==================================================
# SELECTED LIST CONSTRUCTION
# ==================================================

function New-GuiSelectedList {
    param(
        [Parameter(Mandatory)]
        [System.Drawing.Font]$Font,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Background,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Foreground,
        [Parameter(Mandatory)]
        [int]$Spacing
    )
    $list = New-Object System.Windows.Forms.ListBox
    $list.Dock = 'Fill'
    $list.Font = $Font
    $list.BackColor = $Background
    $list.ForeColor = $Foreground
    $list.SelectionMode = 'MultiExtended'
    $list.HorizontalScrollbar = $true
    $list.IntegralHeight = $false
    $list.Margin = New-Object System.Windows.Forms.Padding($Spacing)
    return $list
}


# ==================================================
# COLUMN WIDTH CALCULATION
# ==================================================

function Get-GuiColumnWidths {
    param(
        [Parameter(Mandatory)]
        [int]$AvailableWidth,
        [Parameter(Mandatory)]
        [float[]]$Percentages
    )
    if ($AvailableWidth -lt 0) {
        throw 'Invalid available column width.'
    }
    foreach ($percentage in $Percentages) {
        if ($percentage -le 0 -or $percentage -gt 100) {
            throw 'Invalid column percentage.'
        }
    }
    $total = ($Percentages | Measure-Object -Sum).Sum
    if ([Math]::Abs($total - 100) -gt 0.0001) {
        throw 'Column percentages must total 100.'
    }
    $remaining = $AvailableWidth
    for ($index = 0; $index -lt $Percentages.Count; $index++) {
        if ($index -eq $Percentages.Count - 1) {
            $width = $remaining
        }
        else {
            $width = [int][Math]::Floor(
                $AvailableWidth * $Percentages[$index] / 100
            )
            $width = [Math]::Min($width, $remaining)
        }
        $remaining -= $width
        $width
    }
}


# ==================================================
# COLUMN WIDTH APPLICATION
# ==================================================

function Set-GuiColumnWidths {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.ListView]$List,
        [Parameter(Mandatory)]
        [int[]]$Widths
    )
    if ($List.Columns.Count -ne $Widths.Count) {
        throw 'Column count does not match calculated widths.'
    }
    for ($index = 0; $index -lt $Widths.Count; $index++) {
        $List.Columns[$index].Width = $Widths[$index]
    }
}


# ==================================================
# CATALOGUE ITEM CONSTRUCTION
# ==================================================

function New-GuiCatalogueItems {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Applications,
        [AllowEmptyCollection()]
        [string[]]$SelectedApplications = @()
    )
    $selected = @{}
    foreach ($packageId in $SelectedApplications) {
        $selected[$packageId] = $true
    }
    foreach ($application in $Applications) {
        $item = New-Object System.Windows.Forms.ListViewItem(
            [string]$application.Name
        )
        [void]$item.SubItems.Add([string]$application.PackageId)
        [void]$item.SubItems.Add([string]$application.Version)
        $item.Tag = [string]$application.PackageId
        $item.Checked = $selected.ContainsKey($application.PackageId)
        $item
    }
}


# ==================================================
# CATALOGUE DISPLAY
# ==================================================

function Show-GuiCatalogue {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.ListView]$List,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [System.Windows.Forms.ListViewItem[]]$Items
    )
    $List.BeginUpdate()
    try {
        $List.Items.Clear()
        if ($Items.Count -gt 0) {
            $List.Items.AddRange($Items)
        }
    }
    finally {
        $List.EndUpdate()
    }
}


# ==================================================
# SELECTED APPLICATIONS DISPLAY
# ==================================================

function Show-GuiSelectedApplications {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.ListBox]$List,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Applications
    )
    $List.BeginUpdate()
    try {
        $List.Items.Clear()
        if ($Applications.Count -gt 0) {
            $List.Items.AddRange(
                [object[]]$Applications
            )
        }
    }
    finally {
        $List.EndUpdate()
    }
}


# ==================================================
# STATUS DISPLAY
# ==================================================

function Set-GuiStatus {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Label]$Label,
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Message,
        [Parameter(Mandatory)]
        [System.Drawing.Color]$Colour
    )
    $Label.Text = $Message
    $Label.ForeColor = $Colour
    $Label.Refresh()
}


# ==================================================
# OPEN FILE DIALOG
# ==================================================

function Show-GuiOpenFileDialog {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Owner,
        [string]$Title,
        [string]$Directory,
        [string]$Filename,
        [string]$Filter
    )
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = $Title
    $dialog.InitialDirectory = $Directory
    $dialog.FileName = $Filename
    $dialog.Filter = $Filter
    $dialog.CheckFileExists = $true
    $dialog.Multiselect = $false
    try {
        if ($dialog.ShowDialog($Owner) -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dialog.FileName
        }
    }
    finally {
        $dialog.Dispose()
    }
}


# ==================================================
# SAVE FILE DIALOG
# ==================================================

function Show-GuiSaveFileDialog {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Owner,
        [string]$Title,
        [string]$Directory,
        [string]$Filename,
        [string]$Filter,
        [string]$Extension
    )
    $dialog = New-Object System.Windows.Forms.SaveFileDialog
    $dialog.Title = $Title
    $dialog.InitialDirectory = $Directory
    $dialog.FileName = $Filename
    $dialog.Filter = $Filter
    $dialog.DefaultExt = $Extension
    $dialog.AddExtension = $true
    $dialog.OverwritePrompt = $true
    try {
        if ($dialog.ShowDialog($Owner) -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dialog.FileName
        }
    }
    finally {
        $dialog.Dispose()
    }
}


# ==================================================
# MESSAGE DIALOG
# ==================================================

function Show-GuiMessage {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Owner,
        [string]$Title,
        [string]$Message,
        [System.Windows.Forms.MessageBoxIcon]$Icon
    )
    [void][System.Windows.Forms.MessageBox]::Show(
        $Owner,
        $Message,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        $Icon
    )
}


# ==================================================
# CONFIRMATION DIALOG
# ==================================================

function Confirm-GuiOperation {
    param(
        [Parameter(Mandatory)]
        [System.Windows.Forms.Form]$Owner,
        [string]$Title,
        [string]$Message
    )
    $response = [System.Windows.Forms.MessageBox]::Show(
        $Owner,
        $Message,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    return ($response -eq [System.Windows.Forms.DialogResult]::Yes)
}


# ==================================================
# MODULE EXPORTS
# ==================================================

Export-ModuleMember -Function @(
    'New-GuiFonts'
    'ConvertTo-GuiColours'
    'New-GuiForm'
    'New-GuiLayout'
    'New-GuiFlowPanel'
    'New-GuiLabel'
    'New-GuiButton'
    'New-GuiTextBox'
    'New-GuiCheckBox'
    'New-GuiCatalogueList'
    'New-GuiSelectedList'
    'Get-GuiColumnWidths'
    'Set-GuiColumnWidths'
    'New-GuiCatalogueItems'
    'Show-GuiCatalogue'
    'Show-GuiSelectedApplications'
    'Set-GuiStatus'
    'Show-GuiOpenFileDialog'
    'Show-GuiSaveFileDialog'
    'Show-GuiMessage'
    'Confirm-GuiOperation'
)