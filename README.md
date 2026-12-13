
# WinPowershellTools

Menu-driven PowerShell toolkit for Windows administration, maintenance and automation.

The toolkit uses a configuration-driven architecture with reusable execution steps, grouped pipelines, explicit result passing and shared utility modules.

## Requirements

- Windows 11.
- Windows PowerShell 5.1.
- Administrator privileges for administrative tools.
- Microsoft Defender for Windows Security management.
- PrintManagement components for printer management.
- PrintBRM for printer configuration backup and restoration.
- WinGet for application search, download and installation.

Run the toolkit from a trusted local repository.

## Running the Toolkit

Double-click:

```text
Start-Tools.bat
```

Alternatively, from Windows PowerShell in the repository root:

```powershell
.\ToolLoader.ps1
```

The loader requests administrator privileges through Windows UAC when required.

## Available Tools

### Printer Management

- View Print Spooler status.
- View installed printers.
- View installed printer drivers.
- View pending print jobs.
- Select individual printers or all printers.
- Enable and disable the Print Spooler.
- Start, stop and restart the Print Spooler.
- Back up print queues.
- Back up and clear print queues.
- Restore print queues.
- Reset selected printer queues.
- Remove installed printers.
- Remove unused printer drivers.
- Reset the printing system.
- Perform a full printer reset.
- Back up and restore printer configuration.
- Open the backup folder.

The standard printing system reset retains installed printers and drivers.

The full printer reset removes installed printer queues and attempts to remove unused printer drivers.

Spool file clearing requires a verified backup of the selected files before deletion.

Queue backup, clearing and restoration attempt to recover the original running service state when an operation fails.

Resetting individual printer queues cancels pending jobs without backing them up.

### Windows Security

- View Microsoft Defender status.
- View SmartScreen status.
- View combined security information.
- Enable Windows SmartScreen.
- Enable Edge SmartScreen.
- Enable configured SmartScreen protections.
- Manage protection through Windows Security settings.
- Back up security configuration.
- Open the backup folder.

Automated antivirus and SmartScreen disabling are not included.

Security configuration backups contain selected Defender preferences and SmartScreen registry settings.

Registry policy values do not necessarily represent effective protection.

### Windows Updates

- View Windows Update status.
- Enable automatic Windows Updates.
- Disable automatic Windows Updates.
- Enable the Windows Update service.
- Start, stop and restart the Windows Update service.
- Remove legacy Windows Update overrides.
- Pause updates through Windows Settings.
- Enable all configured update controls.
- Disable automatic updates and stop the update service.
- View Windows build information.
- View PowerShell execution policies.
- Back up and restore Windows Update configuration.
- Open Windows Update settings.
- Open the backup folder.

Windows may restart the update service when required.

Install Windows security updates regularly.

### Application Downloads and Installation

- Generate software lists from WinGet.
- Generate software lists from HTML.
- View WinGet version.
- View installed applications.
- View configured applications.
- Select software lists.
- Select individual applications or all configured applications.
- Search for applications.
- Download application installers.
- Install applications.
- Display operation results.
- Open the download folder.

Software lists contain one exact WinGet package ID per line.

Blank lines, duplicate entries and lines beginning with `#` are ignored.

Application installation can be disabled through configuration without disabling search or download operations.

Silent installation is configurable and depends on installer support.

### File Management

Provides a separate menu-driven utility for filesystem operations defined by FileManagementConstants.psd1.

### Function Analysis

- Discover functions defined in PowerShell modules.
- Select individual modules or all configured modules.
- Analyse internal and external function references.
- Identify functions with no detected references.
- Display function source locations.
- Display function parameters.
- Display available comment-based documentation.

Function analysis uses the PowerShell abstract syntax tree (AST).

Source directories, individual source files and source extensions are configurable.

Static analysis does not establish actual runtime usage.

### Pipeline Tests

- Select individual tool definitions or all configured definitions.
- Load tool constants.
- Validate application configuration.
- Load required utility modules.
- Validate pipeline structures.
- Display individual validation results.
- Display passed and failed totals.

Pipeline tests perform structural validation without executing administrative application pipelines.

## Menu Navigation

Each tool provides the following standard options:

- `H` - View configuration help.
- `0` - Return to the main menu.

Option `0` in the main menu exits the toolkit.

Tools supporting target selection may provide individual selections and an All option.

## Repository Structure

Main toolkit structure:

```text
WinPowershellTools/
├── Start-Tools.bat
├── ToolLoader.ps1
├── README.md
├── applications/
│   ├── GenerateSoftwareListWinGet/
│   └── GenerateSoftwareListHTML/
├── config/
│   ├── DownloadsConfig.json
│   ├── FileManagementConfig.json
│   ├── FunctionsConfig.json
│   ├── PrintersConfig.json
│   ├── SecurityConfig.json
│   ├── TestsConfig.json
│   └── WindowsUpdatesConfig.json
├── constants/
│   ├── DownloadsConstants.psd1
│   ├── FileManagementConstants.psd1
│   ├── FunctionConstants.psd1
│   ├── PrintersConstants.psd1
│   ├── SecurityConstants.psd1
│   ├── TestsConstants.psd1
│   └── WindowsUpdatesConstants.psd1
├── doc/
│   ├── DownloadsDoc.json
│   ├── FileManagementDoc.json
│   ├── FunctionDoc.json
│   ├── PrintersDoc.json
│   ├── SecurityDoc.json
│   ├── TestsDoc.json
│   └── WindowsUpdatesDoc.json
└── modules/
    ├── DisplayUtils.psm1
    ├── DownloadsUtils.psm1
    ├── FileUtils.psm1
    ├── FunctionUtils.psm1
    ├── JsonUtils.psm1
    ├── PrintersUtils.psm1
    ├── RegistryUtils.psm1
    ├── SecurityUtils.psm1
    ├── ServiceUtils.psm1
    ├── StateMachineUtils.psm1
    ├── SystemUtils.psm1
    ├── TestUtils.psm1
    ├── WindowsUpdatesUtils.psm1
    └── ZipUtils.psm1
```

## Architecture

### Tool Loader

`ToolLoader.ps1` provides:

- Automatic tool discovery.
- Administrator elevation.
- Shared module loading.
- Main menu generation.
- Configuration validation.
- Tool selection.
- Target selection coordination.
- Pipeline execution coordination.
- Error handling.

The loader does not define individual application pipelines.

Application workflow is defined in the corresponding constants file.

### Tool Constants

Each tool has a corresponding PowerShell data file in the `constants` directory.

| Section | Purpose |
|---|---|
| TOOL_TYPE | Tool name |
| DESCRIPTION | Tool description |
| CONFIG_PATH | Editable configuration file |
| CONFIG_DOC | Configuration documentation |
| REQUIRES_ADMIN | Administrator requirement |
| MODULE | Required utility modules |
| VALIDATION_CONFIG | Configuration validation rules |
| DERIVED_PATHS | Optional derived directory definitions |
| CONFIG | Fixed configuration and initial result values |
| DEPENDENCIES | Required commands |
| STATUS_FN_CONFIG | Optional menu status function |
| ACTIONS | Menu actions, confirmations and target selection |
| PIPELINE_STEPS | Reusable execution steps |
| PIPELINE_STATES | Grouped execution steps |

`MODULE` may identify a single utility module, multiple utility modules or no additional module.

Constants files define application configuration, workflow and execution ordering.

### Configuration

JSON files in the `config` directory contain user-editable application settings.

Configuration files contain no executable code.

Example:

```json
{
    "general": {
        "backup_location": "%USERPROFILE%\\Desktop",
        "backup_folder": "PrinterBackups",
        "menu_width": 60
    }
}
```

Common configuration fields:

| Field | Description |
|---|---|
| backup_location | Absolute filesystem directory path |
| backup_folder | Backup folder name within the configured location |
| menu_width | Console menu width, integer 40 to 160 |

Windows Updates also provides:

| Field | Description |
|---|---|
| service_timeout | Service operation timeout in seconds, integer 1 to 300 |

Application Downloads provides:

| Field | Description |
|---|---|
| download_location | Parent directory for downloads |
| download_folder | Download folder name |
| software_list_location | Directory containing software lists |
| install | Enables application installation |
| silent_install | Enables silent installation where supported |

Function Analysis provides:

| Field | Description |
|---|---|
| modules | Available PowerShell modules |
| module_folder | Directory containing modules |
| check_folders | Additional directories to scan |
| check_files | Additional individual files to scan |
| source_extensions | Source extensions included in directory scans |

Pipeline Tests provides:

| Field | Description |
|---|---|
| constants_modules | Tool definitions available for validation |

Configuration values are validated and combined with fixed configuration constants before tool execution.

Supported validation types:

- DirectoryPath
- FilePath
- FolderName
- Integer
- Boolean
- StringArray

Directory paths support Windows environment variables, local drives and accessible network shares.

Relative paths are used only where the corresponding configuration field permits them.

### Configuration Documentation

Each tool has a corresponding JSON documentation file in the `doc` directory.

Documentation uses a consistent nested structure:

```json
{
    "DESCRIPTION": {
        "general": {
            "menu_width": "Width of the utility menu. Must be an integer between 40 and 160."
        }
    },
    "EXAMPLE": {
        "general": {
            "menu_width": 60
        }
    }
}
```

- DESCRIPTION documents the available configuration fields.
- EXAMPLE provides valid example configuration values.

Configuration documentation is available through the standard `H` menu option.

### Pipeline Steps

Each reusable execution step is defined in PIPELINE_STEPS.

Example:

```powershell
'PIPELINE_STEPS' = @{
    'GET_PRINTERS' = @{
        'Command' = 'Get-Printer'
        'Args' = @{}
        'Output' = 'Store'
        'Result' = 'InstalledPrinters'
    }
    'SHOW_PRINTERS' = @{
        'Command' = 'Write-Output'
        'Args' = @{
            'InputObject' = '@config.InstalledPrinters'
        }
        'Output' = 'Table'
    }
}
```

A step contains:

| Field | Purpose |
|---|---|
| Command | PowerShell command or utility function |
| Args | Named command arguments |
| Output | Output handling mode |
| Result | Configuration key receiving stored results |
| StopOnEmpty | Optional early termination when stored output is empty |

`Result` is required when the output mode is Store.

Supported output modes:

- Host
- List
- Table
- Discard
- Store

Configuration references use:

```text
@config
@config.PropertyName
```

The first passes the complete configuration dictionary.

The second passes an individual configuration value or previously stored result.

### Pipeline States

Pipeline states group reusable execution steps into individual or combined operations.

Example:

```powershell
'PIPELINE_STATES' = @{
    'VIEW_PRINTERS' = @(
        'GET_PRINTERS'
        'SHOW_PRINTERS'
    )
}
```

Steps execute in their declared order.

Functions return values that are stored and passed explicitly to subsequent steps.

Combined operations reuse existing pipeline steps wherever practical.

### Target Selection

Menu actions may define a TargetSelection configuration.

Example:

```powershell
'TargetSelection' = @{
    'Title' = 'SELECT PRINTER'
    'Command' = 'Get-Printer'
    'Args' = @{}
    'ConfigKey' = 'SelectedPrinters'
    'DisplayProperty' = 'Name'
    'AllLabel' = 'ALL printers'
}
```

Target selection supports:

- Explicit target discovery commands.
- Named discovery arguments.
- Configurable display properties.
- Individual target selection.
- Optional All selection.
- Optional discovery pipelines.
- Storage of selected targets in configuration.

The loader coordinates target selection using shared display functions.

### Utility Modules

Shared modules provide reusable operations for:

- Windows system information.
- Console menus and presentation.
- Filesystem operations and validation.
- JSON configuration and backups.
- ZIP archive creation and extraction.
- Windows service management.
- Registry management.
- Pipeline validation and execution.

Specialist modules provide individual tool-specific operations.

Utility functions receive configuration through explicit parameters rather than importing application constants.

Native PowerShell commands are preferred wherever practical.

Functions may retain internal validation, error handling and transaction protection when necessary to preserve operation safety.

Application workflow should remain explicit in the pipeline.

### Error Handling

Administrative operations use terminating errors wherever practical.

Failed pipeline steps stop subsequent execution.

Errors do not automatically reverse earlier successful operations.

Operations requiring a protected filesystem or service transaction may use internal try/finally blocks to attempt cleanup and service recovery.

## Adding a New Tool

Add the following files:

```text
constants/NewToolConstants.psd1
config/NewToolConfig.json
doc/NewToolDoc.json
modules/NewToolUtils.psm1
```

Define:

- Tool information.
- Required utility modules.
- Configuration validation.
- Dependencies.
- Optional status function.
- Menu actions.
- Target selection where required.
- Reusable execution steps.
- Pipeline states.
- Initial result values.

Implement any required specialist functions in the corresponding utility module.

Reuse existing shared functions before creating additional implementations.

Follow the structure of an existing tool.

The loader discovers new tool definitions automatically.

No application-specific changes to ToolLoader.ps1 should be required.

To include the new tool in Pipeline Tests, add its constants filename to TestsConfig.json.

To include its specialist module in Function Analysis, add its module filename to FunctionsConfig.json.

## Coding Conventions

- Windows PowerShell 5.1 compatibility.
- Four-space indentation.
- Consistent section comment separators.
- Uppercase script-level configuration constants.
- Uppercase pipeline step and state names.
- PowerShell Verb-Noun function names.
- Lowercase local variable names.
- Consistent named parameters.
- Single quotes for static strings.
- Double quotes for interpolated strings.
- Explicit configuration parameter passing.
- Explicit return values where required.
- No blank lines inside functions.
- Reusable execution steps.
- Grouped pipelines for combined operations.
- Native PowerShell commands wherever practical.
- Explicit module exports.
- Shared functions in shared utility modules.
- Specialist functions in specialist utility modules.
- Terminating errors for administrative operations.
- No unnecessary wrappers or duplicated implementations.
- No hidden application workflow where explicit pipeline steps are appropriate.
- No credentials or private machine-specific information in public repository configuration.

Standard section comments:

```powershell
# ==================================================
# SECTION NAME
# ==================================================
```

Standard subsection comments:

```powershell
# --------------------------------------------------
# SUBSECTION NAME
# --------------------------------------------------
```

## Backups

Backup locations are configured independently for each tool through its JSON configuration file.

The backup path is constructed by combining:

```text
backup_location + backup_folder
```

Example configuration values:

| Tool | Backup location | Backup folder |
|---|---|---|
| Printers | %USERPROFILE%\Desktop | PrinterBackups |
| Security | %USERPROFILE%\Desktop | SecurityBackups |
| Windows Updates | %USERPROFILE%\Desktop | WindowsUpdateBackups |

The Desktop is a configurable location, not a hardcoded application requirement.

The configured location may be changed to another local directory, drive or accessible network share.

Example using an alternative drive:

```json
{
    "general": {
        "backup_location": "D:\\Backups",
        "backup_folder": "PrinterBackups",
        "menu_width": 60
    }
}
```

Resulting backup directory:

```text
D:\Backups\PrinterBackups
```

Example using a network share:

```json
{
    "general": {
        "backup_location": "\\\\Server\\Share\\Backups",
        "backup_folder": "PrinterBackups",
        "menu_width": 60
    }
}
```

Resulting backup directory:

```text
\\Server\Share\Backups\PrinterBackups
```

Backup directories are created automatically when a tool is opened, provided the location is accessible and the required filesystem permissions are available.

Environment variables are expanded within the account running the toolkit.

Redirected Desktop folders, including OneDrive-managed Desktop folders, may require an explicitly configured directory path.

Existing backups are retained.

Changing the configured location does not move existing backup files.

### Printer Backups

Printer backups include:

- ZIP archives containing print queue files.
- Pre-restore print queue backups.
- PrintBRM printer configuration exports.

Spool file deletion uses the selected file list supplied to the verified backup operation.

Printer configuration backups are created before supported printer removal and restoration operations.

### Security Backups

Security backups contain:

- Selected Microsoft Defender preferences.
- SmartScreen registry settings.
- Computer identification.
- Backup creation information.

Security configuration backups are provided for inspection and record keeping.

Automatic security configuration restoration is not implemented.

### Windows Update Backups

Windows Update backups contain:

- Registry configuration snapshots.
- Service configuration snapshots.
- Computer identification.
- Backup creation information.

Selected backups are validated before restoration.

A backup of the current configuration is created before supported restoration operations.

### Backup Security

Only restore trusted backups.

Backup files may contain computer-specific information, printer details or print job contents.

Do not commit generated backups to the public repository.

## Validation and Testing

### Loader Validation

Validate tool definitions and configuration:

```powershell
.\ToolLoader.ps1 -ValidateOnly
```

Definition validation checks include:

- Tool discovery.
- Required constants.
- Configuration loading.
- Configuration validation.
- Derived path validation.
- Required command availability.
- Required module loading.
- Menu action references.
- Target selection references.
- Pipeline step references.
- Pipeline state references.
- Configuration argument references.
- Recognised command parameter names.
- Required command parameters.
- Compatible parameter sets.
- Supported output modes.
- Stored result destinations.
- Configuration documentation readability.

Validation does not execute administrative pipelines or create backup directories.

Command argument validation does not guarantee valid runtime argument values, dynamic parameters or successful administrative operations.

### Pipeline Tests

The Pipeline Tests utility allows individual or combined structural validation of configured tool definitions.

Results are displayed separately from the validation operation.

Failed structural validation produces a failure result.

### Function Analysis

The Function Analysis utility provides static source inspection.

It distinguishes internal and external references and displays functions with no detected usage.

Quoted references may produce false positives.

Dynamic command invocation may not be detected.

An UNUSED result is not sufficient evidence that a function can safely be removed.

### Runtime Testing

Structural validation is not a substitute for Windows runtime testing.

Test administrative operations on a disposable Windows virtual machine before using them on production computers.

Runtime testing should include:

- Tool loading and menu navigation.
- Configuration help.
- Target selection and cancellation.
- Pipeline result passing.
- Backup creation and verification.
- Service control and recovery.
- Registry configuration changes.
- Backup restoration.
- Error handling.
- Application search, download and installation.
- Function analysis and documentation extraction.

## Limitations

- Windows PowerShell 5.1 runtime testing is required.
- Automatic operation-wide rollback is not implemented.
- Concurrent toolkit instances are not prevented.
- Failed pipelines may leave earlier changes applied.
- Service recovery is attempted but cannot be guaranteed.
- Printer configuration backup requires PrintBRM.
- Printer configuration restoration may not recover every printer or driver.
- Windows may reject restored print queue files.
- Failed print queue restoration may require manual recovery from a backup.
- Protected or in-use printer drivers may remain installed.
- Security configuration backups do not currently have a restore operation.
- SmartScreen registry policies do not necessarily represent effective protection.
- Tamper Protection and managed policies may prevent security configuration changes.
- Windows Update policies may be reapplied by Group Policy.
- Disabling automatic updates does not permanently disable the Windows Update service.
- Restoring Windows Update backups may reinstate previous update restrictions.
- Backup locations must be accessible to the elevated Windows user.
- Mapped network drives may not be available within an elevated PowerShell session.
- Filesystem reparse points are rejected by applicable path validation.
- Administrator elevation remains subject to the machine's PowerShell execution policy.
- WinGet operations depend on source availability and installer support.
- Static function analysis cannot detect every runtime invocation.
- Comment-based function documentation depends on available source documentation.
- Structural validation does not guarantee successful runtime execution.

Install Windows security updates regularly.

## Repository Security

The toolkit executes administrative commands from trusted local tool definitions.

Do not execute untrusted modules or definitions.

Do not include credentials, API keys, private network information, generated backups or private machine-specific configuration in the public repository.

Review configuration and confirmation messages before executing administrative operations.
