# WinPowershellTools

Menu-driven PowerShell toolkit for Windows administration, maintenance and automation.

The toolkit uses a configuration-driven architecture with reusable execution steps, grouped pipelines and shared utility modules.

## Requirements

- Windows 11.
- Windows PowerShell 5.1.
- Administrator privileges for tools that require elevation.
- WinGet (Windows Package Manager) for application download and installation.
- Windows Forms and System.Drawing for standalone graphical applications.
- Microsoft Defender and PrintManagement components for their respective tools.
- PrintBRM for printer configuration backup and restoration.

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
- Enable and disable the Print Spooler.
- Start, stop and restart the Print Spooler.
- Back up and clear print queues.
- Restore print queues.
- Remove installed printers.
- Remove unused printer drivers.
- Reset the printing system.
- Perform a full printer reset.
- Back up and restore printer configuration.
- Open the backup folder.

The standard printing system reset retains installed printers and drivers.

The full printer reset removes installed printer queues and attempts to remove unused printer drivers.

### Windows Security

- View Microsoft Defender status.
- View SmartScreen status.
- Enable Windows SmartScreen.
- Enable Edge SmartScreen.
- Enable all configured SmartScreen protections.
- Disable Windows SmartScreen.
- Disable Edge SmartScreen.
- Disable all configured SmartScreen protections.
- Manage protection through Windows Security settings.
- Back up security configuration.
- Open the backup folder.

Automated antivirus disabling is not included.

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

### Application Download and Installation

- Generate software lists from the WinGet catalogue.
- Generate software lists from supported HTML software reports.
- View WinGet version, installed applications and configured applications.
- Search for selected or all configured applications.
- Download selected or all configured applications.
- Install selected or all configured applications.
- Open the download folder.

Software lists and download locations are configurable. The WinGet
and HTML software list generators are standalone graphical applications
accessible from the tool menu.

### File Management

#### Duplicate Removal Tool

- Scan files for duplicates using file size and content hashes.
- Review and select duplicate files before removal.
- Move selected duplicates to a configured backup location.
- Optionally compress duplicate backups into ZIP archives.
- Restore files using supported restore manifests, archives or legacy backup folders.
- Retain existing files during restoration rather than overwrite them.

#### File Copy Tool

- Browse to a source directory and select files and folders using a checkbox tree.
- Browse to a destination directory or create a folder within the Browse dialog.
- Select all files and folders or clear the selection.
- Preview selected files, destination paths and total size.
- Preserve the directory structure relative to the source location.
- Skip existing files, overwrite existing files or copy newer files.
- Optionally verify copied files using SHA-256.
- View copy progress, cancel copying and review the results.
- Open the destination folder.

Copying between different directories on the same drive is supported.
Path validation checks the selected source items and planned destination
paths to prevent copying onto selected source files or into selected
source directories. Linked and offline paths are excluded.

Copies are staged in temporary files and size-checked before completion.
Cancellation retains completed copies. Source files are not intentionally
modified or deleted.

The default source location is `%USERPROFILE%`. The default destination
is empty and is selected using Browse. These generic defaults do not
require a separate public configuration template.

## Menu Navigation

Each tool provides the following standard options:

- `H` - View configuration help.
- `0` - Return to the main menu.

Option `0` in the main menu exits the toolkit.

## Repository Structure

```text
WinPowershellTools/
├── LICENSE
├── README.md
├── Start-Tools.bat
├── ToolLoader.ps1
├── applications/
│   ├── DuplicateRemovalTool/
│   │   ├── DuplicateRemovalTool.bat
│   │   ├── DuplicateRemovalTool.ps1
│   │   ├── config/
│   │   │   ├── FormLayout.json
│   │   │   ├── PowerShellDuplicateRemovalTool.json
│   │   │   └── ReviewFormLayout.json
│   │   └── modules/
│   │       ├── ArchiveUtils.psm1
│   │       ├── ConfigUtils.psm1
│   │       ├── DuplicateUtils.psm1
│   │       ├── FileUtils.psm1
│   │       ├── FormUtils.psm1
│   │       ├── LoggingUtils.psm1
│   │       ├── RestoreUtils.psm1
│   │       └── ReviewUtils.psm1
│   ├── FileCopyTool/
│   │   ├── FileCopyTool.bat
│   │   ├── FileCopyTool.ps1
│   │   ├── config/
│   │   │   └── FileCopyConfig.json
│   │   └── modules/
│   │       ├── CopyUtils.psm1
│   │       ├── FileUtils.psm1
│   │       ├── GuiUtils.psm1
│   │       └── TreeUtils.psm1
│   ├── GenerateSoftwareListHTML/
│   │   ├── GenerateSoftwareListHTML.bat
│   │   ├── GenerateSoftwareListHTML.ps1
│   │   ├── config/
│   │   │   └── SoftwareListConfig.json
│   │   └── modules/
│   │       ├── CatalogueUtils.psm1
│   │       ├── GuiUtils.psm1
│   │       ├── HtmlUtils.psm1
│   │       └── SoftwareListUtils.psm1
│   └── GenerateSoftwareListWinGet/
│       ├── GenerateSoftwareListWinGet.bat
│       ├── GenerateSoftwareListWinGet.ps1
│       ├── config/
│       │   └── SoftwareListConfig.json
│       └── modules/
│           ├── CatalogueUtils.psm1
│           ├── GuiUtils.psm1
│           └── SoftwareListUtils.psm1
├── config/
│   ├── DownloadsConfig.json
│   ├── FileManagementConfig.json
│   ├── PrintersConfig.json
│   ├── SecurityConfig.json
│   └── WindowsUpdatesConfig.json
├── constants/
│   ├── DownloadsConstants.psd1
│   ├── FileManagementConstants.psd1
│   ├── PrintersConstants.psd1
│   ├── SecurityConstants.psd1
│   └── WindowsUpdatesConstants.psd1
├── doc/
│   ├── DownloadsDoc.json
│   ├── FileManagementDoc.json
│   ├── PrintersDoc.json
│   ├── SecurityDoc.json
│   └── WindowsUpdatesDoc.json
└── modules/
    ├── DisplayUtils.psm1
    ├── DownloadsUtils.psm1
    ├── FileUtils.psm1
    ├── JsonUtils.psm1
    ├── PrintersUtils.psm1
    ├── RegistryUtils.psm1
    ├── SecurityUtils.psm1
    ├── ServiceUtils.psm1
    ├── StateMachineUtils.psm1
    ├── SystemUtils.psm1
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
- Tool selection and execution.

The loader contains no tool-specific execution logic or
hardcoded backup locations.

### Tool Constants

Each tool has a corresponding PowerShell data file in
the `constants` directory.

Tool constants files use the following common structure:

| Section | Purpose |
|---|---|
| TOOL_TYPE | Tool name |
| DESCRIPTION | Tool description |
| CONFIG_PATH | Editable configuration file |
| CONFIG_DOC | Configuration documentation |
| REQUIRES_ADMIN | Administrator requirement |
| MODULE | Specialist utility module, when required |
| VALIDATION_CONFIG | Configuration validation rules |
| CONFIG | Fixed configuration constants |
| DERIVED_PATHS | Constructed paths, when required |
| DEPENDENCIES | Required commands |
| STATUS_FN_CONFIG | Menu status function |
| ACTIONS | Menu actions and confirmations |
| PIPELINE_STEPS | Reusable execution steps |
| PIPELINE_STATES | Grouped execution steps |

### Configuration

JSON files in the `config` directory contain user-editable
application settings.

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

Common backup configuration fields:

| Field | Description |
|---|---|
| backup_location | Absolute filesystem directory path |
| backup_folder | Backup folder name within the configured location |
| menu_width | Console menu width, integer 40 to 160 |

Windows Updates also provides:

| Field | Description |
|---|---|
| service_timeout | Service operation timeout in seconds, integer 1 to 300 |

Application Download and Installation provides:

| Field | Description |
|---|---|
| download_location | Base download directory |
| download_folder | Application download folder |
| software_list_location | Directory containing software lists |
| menu_width | Console menu width |
| install | Enable installation |
| silent_install | Request silent installation |

File Management uses `menu_width` for its console menu.

Configuration values are validated and combined with the
fixed configuration constants before tool execution.

Supported validation types:

- DirectoryPath
- FolderName
- Integer
- Boolean

Directory paths support Windows environment variables,
local drives and accessible network shares.

Relative directory paths and unresolved environment
variables are rejected.

### Configuration Documentation

Each tool has a corresponding JSON documentation file in
the `doc` directory.

Documentation follows the TestingTools conventions:

- FIXED_FIELDS
- EDITABLE_FIELDS
- EXAMPLE
- DESCRIPTION

Configuration documentation is available through the
standard `H` menu option.

### Pipeline Steps

Each reusable execution step is defined in PIPELINE_STEPS.

```powershell
'PIPELINE_STEPS' = @{
    'STOP_SERVICE' = @{
        'Command' = 'Stop-Service'
        'Args' = @{
            'Name' = '@config.ServiceName'
        }
        'Output' = 'Host'
    }
    'START_SERVICE' = @{
        'Command' = 'Start-Service'
        'Args' = @{
            'Name' = '@config.ServiceName'
        }
        'Output' = 'Host'
    }
}
```

A step contains:

- Command: PowerShell command or utility function.
- Args: Named command arguments.
- Output: Output presentation mode.

Supported output modes:

- Host
- List
- Table
- Discard

Configuration references use:

```text
@config
@config.PropertyName
```

The first passes the complete configuration dictionary.
The second passes an individual configuration value.

### Pipeline States

Pipeline states group reusable execution steps into
individual or combined operations.

```powershell
'PIPELINE_STATES' = @{
    'STOP' = @(
        'STOP_SERVICE'
    )
    'START' = @(
        'START_SERVICE'
    )
    'RESTART' = @(
        'STOP_SERVICE'
        'START_SERVICE'
    )
}
```

Steps execute in their declared order.

Combined operations reuse existing steps rather than
duplicating execution logic in specialist functions.

### Utility Modules

Shared modules provide reusable Windows, filesystem,
registry, service, JSON and archive operations.

Specialist modules provide individual tool-specific
operations.

Utility functions receive configuration through explicit
parameters rather than accessing script-level configuration
constants.

Native PowerShell commands are preferred wherever practical.

### Standalone Applications

Standalone graphical applications are stored in the `applications`
directory. Each application has its own PowerShell entry point,
BAT launcher, JSON configuration and utility modules.

| Application | Purpose |
|---|---|
| DuplicateRemovalTool | Duplicate file detection, review, backup and restoration |
| FileCopyTool | Selective file and folder copying |
| GenerateSoftwareListWinGet | Generate software lists from the WinGet catalogue |
| GenerateSoftwareListHTML | Generate software lists from supported HTML reports |

Applications can be launched from their associated tool menu or
through their individual BAT launchers. Application-specific settings
are maintained within each application's `config` directory.

## Adding a New Tool

Add the following files:

```text
constants/NewToolConstants.psd1
config/NewToolConfig.json
doc/NewToolDoc.json
modules/NewToolUtils.psm1
```

Define the tool information, configuration validation,
dependencies, status function, menu actions, reusable
execution steps and pipeline states.

Implement any required specialist functions in the
corresponding utility module.

Follow the structure of an existing tool.

The loader discovers new tool definitions automatically.
No changes to ToolLoader.ps1 are required.

For a standalone application, follow the structure of an existing
application and register its launcher in the associated tool constants
and execution pipeline.

## Coding Conventions

- Windows PowerShell 5.1 compatibility.
- Four-space indentation.
- Consistent section comment separators.
- Uppercase script-level configuration constants.
- Uppercase pipeline step and state names.
- PowerShell Verb-Noun function names.
- Single quotes for static strings.
- Double quotes for interpolated strings.
- Explicit configuration parameter passing.
- No blank lines inside functions.
- Reusable execution steps.
- Grouped pipelines for combined operations.
- Native PowerShell commands wherever practical.
- Explicit module exports.
- Terminating errors for administrative operations.
- No credentials or private machine-specific information
  in public repository configuration.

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

Backup locations are configured independently for each
tool through its JSON configuration file.

The backup path is constructed by combining:

```text
backup_location + backup_folder
```

Default configuration:

| Tool | Backup location | Backup folder |
|---|---|---|
| Printers | %USERPROFILE%\Desktop | PrinterBackups |
| Security | %USERPROFILE%\Desktop | SecurityBackups |
| Windows Updates | %USERPROFILE%\Desktop | WindowsUpdateBackups |

The Desktop is the default configuration value, not a
hardcoded application requirement.

The configured location may be changed to another local
directory, drive or accessible network share.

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

Backup directories are created automatically when a tool
is opened, provided the location is accessible and the
required filesystem permissions are available.

Environment variables are expanded within the account
running the toolkit.

Redirected Desktop folders, including OneDrive-managed
Desktop folders, may require an explicitly configured
directory path.

Existing backups are retained. Changing the configured
location does not move existing backup files.

Printer backups include:

- ZIP archives containing print queue files.
- PrintBRM printer configuration exports.

Security backups contain selected Defender preferences
and SmartScreen registry settings.

Windows Update backups contain registry and service
configuration snapshots.

Only restore trusted backups.

Backup files may contain computer-specific information,
printer details or print job contents. Do not commit
generated backups to the public repository.

## Validation and Testing

Validate tool definitions and configuration:

```powershell
.\ToolLoader.ps1 -ValidateOnly
```

Definition validation checks:

- Tool discovery.
- Configuration loading.
- Configuration validation.
- Backup path validation.
- Required command availability.
- Pipeline step references.
- Pipeline state references.
- Configuration argument references.
- Supported output modes.
- Configuration documentation readability.

Validation does not execute administrative pipelines or
create backup directories.

Validation does not guarantee that every command
argument is valid or that administrative operations
will complete successfully.

Test administrative operations on a disposable Windows
virtual machine before using them on production computers.

Standalone graphical applications require separate runtime testing.
Test file copying, duplicate removal and restoration using disposable
files before operating on important data.

## Limitations

- Windows PowerShell 5.1 runtime testing is required.
- Automatic operation-wide rollback is not implemented.
- Concurrent toolkit instances are not prevented.
- Failed pipelines may leave earlier changes applied.
- Printer configuration backup requires PrintBRM.
- Printer configuration restoration may not recover
  every printer or driver.
- Windows may reject restored print queue files.
- Protected or in-use printer drivers may remain installed.
- Security configuration backups do not currently have
  a restore operation.
- SmartScreen registry policies do not necessarily
  represent effective protection.
- Tamper Protection and managed policies may prevent
  security configuration changes.
- Windows Update policies may be reapplied by Group Policy.
- Disabling automatic updates does not permanently disable
  the Windows Update service.
- Restoring Windows Update backups may reinstate previous
  update restrictions.
- Backup locations must be accessible to the elevated
  Windows user.
- Mapped network drives may not be available within an
  elevated PowerShell session.
- Filesystem reparse points are rejected by path validation.
- File Copy Tool excludes offline files and linked paths.
- File Copy Tool copies ordinary file contents and last-write timestamps,
  not NTFS permissions, alternate data streams or other backup metadata.
- Existing-file replacement in File Copy Tool requires filesystem support
  for Windows File.Replace.
- Large directory previews and optional hash verification may take time.
- WinGet operations depend on package availability and installer behaviour.
- HTML software list generation depends on the configured report format.
- Administrator elevation remains subject to the machine's
  PowerShell execution policy.

Install Windows security updates regularly.

## Repository Security

The toolkit executes administrative commands from trusted
local tool definitions.

Do not execute untrusted modules or definitions.

Do not include credentials, API keys, private network
information, generated backups or private machine-specific
configuration in the public repository.

The public Duplicate Removal Tool configuration should be populated
from the generic template rather than the private working configuration.
The File Copy Tool configuration can be published directly while its
source and destination defaults remain generic.
