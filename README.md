# WinPowershellTools

Menu-driven PowerShell toolkit for Windows administration, maintenance and automation.

The toolkit uses a configuration-driven architecture with reusable execution steps, grouped pipelines, explicit result passing and shared utility modules.

## Development and Testing Status

> **Work in progress — not comprehensively tested.**
>
> This toolkit is under active development. Individual operations have been exercised, but comprehensive Windows PowerShell 5.1 runtime and end-to-end testing of the toolkit remains outstanding. Passing structural pipeline validation does not establish production readiness.
>
> The Outlook Migration Tool is experimental. End-to-end migration, recovery and server synchronisation remain unverified.

Test administrative operations in a disposable Windows virtual machine or against non-production data before using them on client or production computers. Retain verified backups and independently check results before removing original data.

The features described below represent the implementation, not a certification that every operation has passed runtime testing.

## Requirements

- Windows 11.
- Windows PowerShell 5.1.
- Administrator privileges for administrative tools.
- Microsoft Defender for Windows Security management.
- PrintManagement components for printer management.
- PrintBRM for printer configuration backup and restoration.
- WinGet for application search, download and installation.
- Classic Outlook for Windows for the Outlook Migration Tool (New Outlook is not supported).
- Access to the Windows AppX inventory and MDM WMI Bridge Provider for Application Update Management.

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

Spool file clearing requires a verified backup before deletion.

The current spool files are checked against the verified backup before removal.

Selected queue backups are validated before restoration.

Queue restoration attempts to recover the original queue following a failed extraction.

Automatic spooler restart is suppressed when safe queue recovery cannot be established.

Resetting individual printer queues cancels pending jobs without backing them up.

Service timeouts, backup filename prefixes and timestamp formats are configurable.

Service restart operations reuse the existing stop and start execution steps.

Queue backup selection includes regular queue backups and pre-restore queue backups matching the configured filename prefixes.

### Windows Security

- View Microsoft Defender status.
- View SmartScreen status.
- View combined security information.
- Enable Windows SmartScreen.
- Enable Edge SmartScreen.
- Enable all configured SmartScreen protections, including Edge PUA protection.
- Manage protection through Windows Security settings.
- Back up security configuration.
- Open the backup folder.

Automated antivirus and SmartScreen disabling are not included.

Security configuration backups contain selected Defender preferences and SmartScreen registry settings.

Configuration backups are created before supported SmartScreen policy changes.

Registry policy values do not necessarily represent effective protection.

Backup filename prefixes and timestamp formats are configurable.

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

Selected configuration backups are validated before restoration.

A backup of the current configuration is created before restoration.

Registry and service restoration are defined as separate execution steps.

Restoration completion is reported after the configured verification steps succeed.

Windows may restart the update service when required.

Install Windows security updates regularly.

Service timeouts, backup filename prefixes and timestamp formats are configurable.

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

### Application Update Management

- View installed AppX/MSIX applications.
- View the current application-specific automatic update policy.
- Select individual eligible applications or all eligible applications.
- Display the current update status in enable and disable selection menus.
- Disable automatic Microsoft Store updates for selected applications.
- Remove application-specific update restrictions.
- Avoid rewriting policies that already match the requested setting.
- Retrieve policies again after changes and display verification results.

The tool discovers installed main application packages locally using Get-AppxPackage and matches package family names against Microsoft Store policy instances exposed by the Windows MDM WMI Bridge Provider. Framework and resource packages are excluded from selection. Applications without a matching Store policy are not presented as eligible targets.

The DoNotUpdate setting is managed through Get-CimInstance and Set-CimInstance.

| Policy value | Displayed status | Meaning |
|---|---|---|
| 0 | Enabled | Application-specific automatic update restriction is not set |
| 1 | Disabled | Application-specific automatic Store update restriction is set |
| Other or unavailable | Unknown | Policy cannot be interpreted |

Enabled does not establish that global Store update settings or other policies allow updates. Disabled refers to automatic Store updates, not a guarantee against every means of installing a newer version.

| Result | Meaning |
|---|---|
| Verified | Requested policy value was read back successfully after a submitted change |
| AlreadyConfigured | Existing policy matched the requested value and was verified without rewriting it |
| Failed | Policy modification or verification failed |

The ALL option applies to every eligible application across all selection pages. Both update actions require confirmation. Blocking updates can also prevent application security fixes.

ApplicationUpdatesConfig.json contains the menu width. Update policies are maintained by Windows rather than a separate application list. No standalone GUI, background monitoring service or scheduled task is required by this implementation.

The native DoNotUpdate mechanism was exercised directly on a Windows machine using Microsoft Photos. Complete pipeline testing, persistence after restart and actual prevention of a subsequent Store update remain to be verified.

WinGet pins, independent desktop application updaters, application package backups and version restoration are outside the current implementation.

### File Management

Provides a separate menu-driven utility for filesystem operations defined by FileManagementConstants.psd1.

### Email Management

Provides menu access to the standalone Outlook Migration Tool through EmailManagementConstants.psd1.

The migration application runs in its own Windows PowerShell process and manages its own configuration, graphical interface and utility modules.

**Experimental — not fully tested.** The availability of the migration menu does not establish that email migration, backup recovery or server synchronisation works reliably in production. See Outlook Migration Tool and the runtime testing requirements below.

### Function Analysis

- Discover functions defined in PowerShell modules.
- Select individual modules or all configured modules.
- Analyse internal and external function references.
- Identify possible quoted function references.
- Identify functions with no detected references.
- Display function source locations.
- Display function parameters.
- Display available comment-based documentation.

Function analysis uses the PowerShell abstract syntax tree (AST).

Source directories, individual source files and source extensions are configurable.

Function usage classifications:

| Status | Description |
|---|---|
| EXTERNAL | A matching command or pipeline reference was detected outside the defining source file |
| INTERNAL | A matching command or pipeline reference was detected within the defining source file |
| POSSIBLE | An unconfirmed quoted reference was detected |
| UNUSED | No matching reference was detected |

Module export declarations are excluded from usage analysis.

Possible references are displayed separately from detected command and pipeline references.

Static analysis does not establish actual runtime usage.

An UNUSED result does not establish that a function can safely be removed.

### Pipeline Tests

- Select individual tool definitions or all configured definitions.
- Automatically discover available pipeline states.
- Select an individual pipeline or all available pipelines.
- Load tool constants.
- Validate application configuration.
- Load required utility modules.
- Validate tool definitions.
- Validate reusable pipeline steps.
- Validate selected pipeline states.
- Display individual validation results.
- Display definition, pipeline and failure totals.
- Report skipped pipeline states when preparation fails.
- Preserve individual tool discovery failures without stopping discovery of remaining tools.

The Pipeline Tests utility provides a single Run tests action.

The existing target selection functionality provides individual and ALL selections for both tool definitions and pipeline states.

Pipeline names are discovered automatically from the selected constants files.

Each discovered pipeline retains its associated tool definition so that identically named pipeline states remain distinguishable.

Tool definitions that cannot be loaded during pipeline discovery produce selectable DEFINITION ERROR entries.

Selecting ALL pipelines includes these definition errors in the validation results.

Discovery failures do not prevent remaining valid tool definitions from being discovered.

Selecting every pipeline belonging to a tool also independently validates all reusable pipeline steps belonging to that tool.

Selecting an individual pipeline validates its associated execution steps without independently validating unrelated reusable steps, unless that pipeline represents the tool's entire pipeline collection.

General tool-definition validation is performed for each tool whose pipelines are selected.

New pipeline states do not require changes to the testing utility or testing configuration.

Pipeline tests perform structural validation without executing administrative application pipelines.

Individual pipeline states are reported separately.

Validation statuses:

| Status | Description |
|---|---|
| PASS | Structural validation completed successfully |
| FAIL | A discovery, validation or preparation error was detected |
| SKIPPED | Validation could not proceed because a prerequisite failed |

Failed or skipped validation results prevent a successful overall test result.

## Standalone Applications

Standalone applications are maintained separately from the main menu-driven toolkit.

The applications directory includes:

- FileCopyTool.
- DuplicateRemovalTool.
- GenerateSoftwareListWinGet.
- GenerateSoftwareListHTML.
- OutlookMigrationTool.

Standalone application configuration and execution are managed within their respective application directories.

### Outlook Migration Tool (Experimental / Not Fully Tested)

> **Do not use for production email migration until the migration and recovery workflow has been validated using disposable PST files and a test mailbox.**
>
> The feature list describes the implementation, not confirmed end-to-end migration results. Retain the original PST, a separate verified backup and the original Outlook profile until destination mailbox contents and server synchronisation have been checked independently.

Graphical email migration utility for copying messages from an Outlook PST into a configured IMAP or Exchange mailbox, including Microsoft 365.

- Discover Classic Outlook profiles and attached PST files.
- Open native Outlook profile management to create a destination profile.
- Select a source profile, PST, destination profile and mailbox.
- Display email folders, message counts and sizes.
- Select individual folders or all folders.
- Filter emails by date range.
- Create a complete SHA256-verified PST backup and separate working copy.
- Map standard mail folders to destination standard folders and optionally preserve custom folder hierarchy.
- Optionally skip detected duplicate emails.
- Display migration progress, persistent logs and completion results.
- Request cancellation between operations.

Run from Email Management in the main menu or launch:

```text
applications/OutlookMigrationTool/OutlookMigrationTool.bat
```

Classic Outlook for Windows must be installed and configured. The application uses the Outlook COM Object Model and MAPI; it does not connect directly to IMAP or Exchange servers.

The current implementation requires separate source and destination profiles. The source PST must be attached to the source profile, and the destination profile must contain a configured IMAP or Exchange account. Same-profile migration and PST-to-PST migration are not currently supported.

Outlook must close before the PST backup is created. Only the working PST is attached for migration; the original PST and verified backup are not used as migration working files. The working PST must reside on a local fixed drive outside recognised OneDrive directories.

The application migrates email only. Contacts, calendars, tasks and other non-mail data are not migrated. Duplicate detection is not exhaustive. Cancellation does not interrupt an active backup or COM operation, and previously copied messages and created folders are not automatically rolled back.

Outlook handles server synchronisation. Local copy verification does not establish that all messages have reached the server. Check destination webmail before retiring the original profile or deleting retained files. New Outlook may be used after successful server synchronisation.

The complete application has not been verified through end-to-end Windows PowerShell 5.1 and Classic Outlook runtime testing. Use disposable test data and a test mailbox before production use. Do not treat a successful local copy or backup check as proof of successful server-side migration.

Application structure:

```text
applications/OutlookMigrationTool/
├── OutlookMigrationTool.bat
├── OutlookMigrationTool.ps1
├── config/
│   └── OutlookMigrationConfig.json
└── modules/
    ├── FileUtils.psm1
    ├── GuiUtils.psm1
    ├── LoggingUtils.psm1
    ├── ManifestUtils.psm1
    ├── MigrationUtils.psm1
    ├── OutlookUtils.psm1
    ├── RecoveryUtils.psm1
    └── TreeUtils.psm1
```


## Menu Navigation

Each tool provides the following standard options at its top-level menu:

- `H` - View configuration help.
- `0` - Return to the main menu.

Option `0` in a grouped submenu returns to the previous menu.

Option `0` in the main menu exits the toolkit.

Tools supporting target selection may provide individual selections and an All option.

Target selection menus and pipeline Table and List output support pagination using the shared module-level MAX_MENU_ROWS value in DisplayUtils.psm1 (default: 20 records).

- `N` - Next page, when available.
- `P` - Previous page, when available.
- `0` - Cancel target selection or finish viewing paginated output.

Target numbers continue across pages. The ALL option appears as the final numbered selection and includes targets on every page. Short selections and formatted outputs do not require page navigation.

The page limit applies to records, not physical console lines. List records and wrapped output can occupy multiple lines. Finishing a paginated table or list returns control to the pipeline; it does not cancel subsequent steps.

Cancelling target selection prevents the associated operation from executing.

Cancelling the second selection in the Pipeline Tests utility stops the current testing pipeline and returns through the standard return prompt.

## Repository Structure

Main toolkit structure:

```text
WinPowershellTools/
├── Start-Tools.bat
├── ToolLoader.ps1
├── README.md
├── applications/
│   ├── DuplicateRemovalTool/
│   ├── FileCopyTool/
│   ├── GenerateSoftwareListWinGet/
│   ├── GenerateSoftwareListHTML/
│   └── OutlookMigrationTool/
├── config/
│   ├── ApplicationUpdatesConfig.json
│   ├── DownloadsConfig.json
│   ├── EmailManagementConfig.json
│   ├── FileManagementConfig.json
│   ├── FunctionsConfig.json
│   ├── PrintersConfig.json
│   ├── SecurityConfig.json
│   ├── TestsConfig.json
│   └── WindowsUpdatesConfig.json
├── constants/
│   ├── ApplicationUpdatesConstants.psd1
│   ├── DownloadsConstants.psd1
│   ├── EmailManagementConstants.psd1
│   ├── FileManagementConstants.psd1
│   ├── FunctionConstants.psd1
│   ├── PrintersConstants.psd1
│   ├── SecurityConstants.psd1
│   ├── TestsConstants.psd1
│   └── WindowsUpdatesConstants.psd1
├── doc/
│   ├── ApplicationUpdatesDoc.json
│   ├── DownloadsDoc.json
│   ├── EmailManagementDoc.json
│   ├── FileManagementDoc.json
│   ├── FunctionDoc.json
│   ├── PrintersDoc.json
│   ├── SecurityDoc.json
│   ├── TestsDoc.json
│   └── WindowsUpdatesDoc.json
└── modules/
    ├── ApplicationUpdatesUtils.psm1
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

Additional application-specific selections may be defined as explicit pipeline steps using shared selection functions.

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

Constants files define fixed application configuration, workflow and execution ordering.

User-editable settings are defined in JSON configuration files.

### Configuration

JSON files in the `config` directory contain user-editable application settings.

Configuration files contain no executable code.

Example printer configuration:

```json
{
    "general": {
        "backup_location": "%USERPROFILE%\\Desktop",
        "backup_folder": "PrinterBackups",
        "menu_width": 60,
        "service_timeout": 30,
        "backup_prefix": "PrinterSpoolBackup",
        "restore_prefix": "PreRestoreBackup",
        "configuration_backup_prefix": "PrinterConfigurationBackup",
        "timestamp_format": "yyyy-MM-dd_HH-mm-ss-fff"
    }
}
```

Common administrative configuration fields:

| Field | Description |
|---|---|
| backup_location | Absolute filesystem directory path |
| backup_folder | Backup folder name within the configured location |
| menu_width | Console menu width, integer 40 to 160 |
| backup_prefix | Filename prefix for generated backups |
| timestamp_format | Date and time format appended to backup filenames |

Printer Management and Windows Updates also provide:

| Field | Description |
|---|---|
| service_timeout | Service operation timeout in seconds, integer 1 to 300 |

Printer Management also provides:

| Field | Description |
|---|---|
| restore_prefix | Filename prefix for pre-restore print queue backups |
| configuration_backup_prefix | Filename prefix for printer configuration backups |

Backup prefixes must be valid single filesystem names.

Timestamp formats must use permitted date and time format characters and produce valid filenames.

Use sufficient timestamp precision to avoid filename collisions.

Application Downloads provides:

| Field | Description |
|---|---|
| download_location | Parent directory for downloads |
| download_folder | Download folder name |
| software_list_location | Directory containing software lists |
| install | Enables application installation |
| silent_install | Enables silent installation where supported |

Application Update Management provides:

| Field | Description |
|---|---|
| menu_width | Console menu width, integer 40 to 160 (default 100) |

Application update policy values are retrieved from Windows and are not stored in the JSON configuration.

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

Individual pipeline names are discovered from the selected tool definitions and are not stored in TestsConfig.json.

Configuration values are validated and combined with fixed configuration constants before tool execution.

Supported validation types:

- DirectoryPath
- FilePath
- FolderName
- Integer
- Boolean
- String
- StringArray

String and StringArray validation rules may include a regular expression pattern.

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

Configuration documentation must be updated whenever configuration fields or validation requirements change.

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

`StopOnEmpty` applies only to Store output.

Supported output modes:

- Host
- List
- Table
- Discard
- Store

Table and List output are collected and presented through Show-PagedOutput in DisplayUtils.psm1. The shared MAX_MENU_ROWS limit controls records per page. Host, Store and Discard handling are unchanged; direct host output is not automatically paginated.

### Configuration References

Pipeline arguments support literal values and configuration references.

Supported reference forms:

| Reference | Description |
|---|---|
| @config | Complete configuration dictionary |
| @config.PropertyName | Individual configuration value or stored result |
| @config.PropertyName.ChildProperty | Nested configuration property |

Example passing the complete configuration:

```powershell
'Args' = @{
    'Config' = '@config'
}
```

Example passing individual configuration values:

```powershell
'Args' = @{
    'Name' = '@config.ServiceName'
    'Timeout' = '@config.ServiceTimeout'
}
```

Example passing nested configuration properties:

```powershell
'Args' = @{
    'Snapshot' = '@config.RestoreConfiguration.Registry'
    'RegistryProperties' = '@config.RegistryProperties'
}
```

Array arguments may contain multiple configuration references.

Example:

```powershell
'Args' = @{
    'Path' = '@config.BackupPath'
    'Filter' = '@config.BackupFilter'
    'Prefixes' = @(
        '@config.BackupPrefix'
        '@config.RestorePrefix'
    )
}
```

Array arguments may also contain a combination of literal values and configuration references.

Configuration references are resolved before command execution.

Nested references support dictionary entries and properties of PowerShell custom objects.

Unknown configuration keys are rejected.

Nested references whose parent values have not yet been populated may be deferred during structural validation.

Nested property availability is checked during runtime argument resolution.

Stored results replace the previous value of their destination configuration key.

Store does not append values to existing configuration collections.

Initial result values determine whether stored results are treated as collections or individual values.

Array result destinations should be initialised with `@()`.

Single result destinations may be initialised with `$null`.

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

Independent application operations should be coordinated through pipeline states rather than application-specific orchestration functions.

Validation, backup preparation, destructive operations and completion reporting must occur in the required order.

Example service restart pipeline:

```powershell
'RESTART' = @(
    'STOP_SPOOLER'
    'START_SPOOLER'
    'SHOW_SERVICE'
)
```

Existing service operation steps are reused rather than defining an additional application-specific restart operation.

### Target Selection

Menu actions may define a TargetSelection configuration.

Example using object targets:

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

Example using string targets:

```powershell
'TargetSelection' = @{
    'Title' = 'SELECT MODULE'
    'Command' = 'Write-Output'
    'Args' = @{
        'InputObject' = '@config.Modules'
    }
    'ConfigKey' = 'SelectedModules'
    'AllLabel' = 'All'
}
```

Target selection supports:

- Explicit target discovery commands.
- Named discovery arguments.
- Configurable display properties.
- String and object targets.
- Individual target selection.
- Optional All selection.
- Optional discovery pipelines.
- Storage of selected targets in configuration.

The loader coordinates initial target selection using shared display functions.

The existing AllLabel field enables selection of all available targets without requiring a separate menu action or execution pipeline.

Select-ToolTargets paginates long selections using MAX_MENU_ROWS while preserving the existing target objects and return conventions. The display property may contain additional information such as an application's current update status. Selection returns the original target, not its display string.

Additional target preparation functions are unnecessary when existing commands can provide the required targets directly.

### Additional Pipeline Selections

Additional selections may be implemented as execution steps within an application pipeline.

The Pipeline Tests utility uses this approach to select pipeline states after selecting one or all tool definitions.

The first step discovers the available pipeline targets:

```powershell
'GET_PIPELINE_NAMES' = @{
    'Command' = 'Get-TestPipelineNames'
    'Args' = @{
        'Tools' = '@config.SelectedTools'
        'Root' = '@config.Root'
        'RequiredConstants' = '@config.RequiredConstants'
    }
    'Output' = 'Store'
    'Result' = 'AvailablePipelines'
    'StopOnEmpty' = $true
}
```

Each discovered target contains:

| Property | Purpose |
|---|---|
| Tool | Associated constants filename |
| Pipeline | Pipeline state name, or null when discovery fails |
| Name | Combined display name |
| DiscoveryError | Discovery failure details, or null when discovery succeeds |

When an individual tool definition cannot be loaded, a DEFINITION ERROR target is returned instead of its pipeline states.

Discovery continues for the remaining selected tool definitions.

The next step uses the existing shared target selection function:

```powershell
'SELECT_PIPELINES' = @{
    'Command' = 'Select-ToolTargets'
    'Args' = @{
        'Targets' = '@config.AvailablePipelines'
        'Title' = '@config.PipelineSelectionTitle'
        'Width' = '@config.MenuWidth'
        'Prompt' = '@config.PipelineSelectionPrompt'
        'DisplayProperty' = 'Name'
        'AllLabel' = '@config.PipelineAllLabel'
    }
    'Output' = 'Store'
    'Result' = 'SelectedPipelines'
    'StopOnEmpty' = $true
}
```

The existing AllLabel functionality handles selection of all discovered targets, including definition errors.

The selected values are passed explicitly to the validation step:

```powershell
'TEST_PIPELINE_STRUCTURES' = @{
    'Command' = 'Test-PipelineStructures'
    'Args' = @{
        'Tools' = '@config.SelectedTools'
        'Root' = '@config.Root'
        'RequiredConstants' = '@config.RequiredConstants'
        'ComputerName' = '@config.ComputerName'
        'Pipelines' = '@config.SelectedPipelines'
    }
    'Output' = 'Store'
    'Result' = 'TestResults'
}
```

The complete testing workflow is:

```powershell
'RUN_TESTS' = @(
    'GET_PIPELINE_NAMES'
    'SELECT_PIPELINES'
    'TEST_PIPELINE_STRUCTURES'
    'SHOW_TEST_RESULTS'
    'CHECK_TEST_RESULTS'
)
```

Individual and ALL selections use the same pipeline state.

Cancelling pipeline selection produces an empty selection and stops subsequent execution.

Selected discovery errors are converted into failed definition results by the existing validation function.

The existing loader, selection functions and state machine are reused without introducing testing-specific menu logic or duplicate execution pipelines.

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

Steps configured with StopOnEmpty may stop execution without reporting an operation failure when no result is returned.

Errors do not automatically reverse earlier successful operations.

Operations requiring a protected filesystem or service transaction may use internal try/catch/finally blocks to attempt cleanup and service recovery.

Recovery failures must be reported rather than presented as successful operations.

Successful structural validation does not establish that all runtime argument values or operating system conditions will be valid.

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

All pipeline states belonging to the configured tool definition are discovered automatically.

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
- User-editable settings belong in JSON configuration files.
- Fixed application constants belong in the corresponding constants file.
- Verified backups must precede supported destructive filesystem operations.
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

Default configuration values:

| Tool | Backup location | Backup folder |
|---|---|---|
| Printers | %USERPROFILE%\Desktop | PrinterBackups |
| Security | %USERPROFILE%\Desktop | SecurityBackups |
| Windows Updates | %USERPROFILE%\Desktop | WindowsUpdateBackups |

Default backup filename prefixes:

| Backup type | Prefix |
|---|---|
| Print queue | PrinterSpoolBackup |
| Print queue before restoration | PreRestoreBackup |
| Printer configuration | PrinterConfigurationBackup |
| Windows Security | WindowsSecurityState |
| Windows Update | WindowsUpdateState |

Default timestamp format:

```text
yyyy-MM-dd_HH-mm-ss-fff
```

Backup filename prefixes and timestamp formats are configurable.

Changing a backup prefix may prevent previously generated backups from appearing in the corresponding backup selection menu.

Existing backup files are not automatically renamed.

The Desktop is a configurable location, not a hardcoded application requirement.

The configured location may be changed to another local directory, drive or accessible network share.

Example using an alternative drive:

```json
{
    "general": {
        "backup_location": "D:\\Backups",
        "backup_folder": "PrinterBackups",
        "menu_width": 60,
        "service_timeout": 30,
        "backup_prefix": "PrinterSpoolBackup",
        "restore_prefix": "PreRestoreBackup",
        "configuration_backup_prefix": "PrinterConfigurationBackup",
        "timestamp_format": "yyyy-MM-dd_HH-mm-ss-fff"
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
        "menu_width": 60,
        "service_timeout": 30,
        "backup_prefix": "PrinterSpoolBackup",
        "restore_prefix": "PreRestoreBackup",
        "configuration_backup_prefix": "PrinterConfigurationBackup",
        "timestamp_format": "yyyy-MM-dd_HH-mm-ss-fff"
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

### ZIP Backup Verification

Verified ZIP backups are created using a temporary pending filename.

Verification checks:

- Archive entry count.
- Duplicate archive filenames.
- Archive entry filenames.
- Source file lengths.
- Archive entry lengths.
- SHA256 hashes of source files and archived contents.

A verified archive is published to its final backup destination after verification succeeds.

Archive restoration validates supported filenames, permitted extensions and duplicate entries.

Archive entries are decompressed and their resulting lengths are checked.

Extraction does not overwrite existing destination files.

Failed extraction attempts to remove files created during that extraction operation.

Cleanup failures are reported where supported.

Archive validation does not authenticate the origin of a selected backup.

### Printer Backups

Printer backups include:

- ZIP archives containing print queue files.
- Pre-restore print queue backups.
- PrintBRM printer configuration exports.

Spool file deletion uses the selected file list supplied to the verified backup operation.

The backup is checked against the selected spool files again before deletion.

Changes to the spool file list after backup preparation are detected.

The existing print queue is backed up before restoration when spool files are present.

Queue restoration selection includes backups matching either the configured queue backup prefix or the configured pre-restore backup prefix.

Failed restoration attempts to recover the original queue when recovery can proceed safely.

If recovery cannot be verified, automatic spooler restart is suppressed.

Partial deletion or unsuccessful recovery may require manual intervention.

Printer configuration backups are created before supported printer removal and restoration operations.

PrintBRM configuration exports are checked for successful command completion and non-empty output files.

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

Validation includes the expected computer, required backup properties, registry snapshot structure and service configuration.

A backup of the current configuration is created before restoration.

Registry and service restoration are separate pipeline operations.

Nested configuration references pass the corresponding backup sections to the shared restoration functions.

Restoration verification occurs before completion reporting.

Automatic rollback of the entire restoration operation is not implemented.

### Outlook PST Backups

The Outlook Migration Tool uses its own backup configuration rather than the administrative backup_location and backup_folder settings.

| Setting | Default |
|---|---|
| Backup location | %DESKTOP%\OutlookBackup |
| Working location | %LOCALAPPDATA%\OutlookMigrationTool\Working |
| Logging location | %DESKTOP%\OutlookMigrationLogs |
| Hash algorithm | SHA256 |
| Backup suffix | _Backup |
| Working suffix | _Working |
| Timestamp format | yyyyMMdd-HHmmss-fff |

The complete source PST is backed up regardless of selected folders or date range. A separate working copy is created from the verified backup. Both files are retained for inspection and recovery. Allow sufficient disk space for both copies.

PST files and migration logs may contain private information and must not be committed to the repository.

### Backup Security

Only restore trusted backups.

Backup files may contain computer-specific information, printer details or print job contents.

Do not commit generated backups to the public repository.

Backup integrity verification does not establish that an externally supplied backup is trustworthy.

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

Configuration reference validation includes references supplied within array arguments.

Nested configuration reference validation may defer property availability checks when the parent result has not yet been populated.

Command argument validation does not guarantee valid runtime argument values, dynamic parameters or successful administrative operations.

### Pipeline Tests

The Pipeline Tests utility provides structural validation of configured tool definitions and selected pipeline states.

A single Run tests action provides both individual and comprehensive validation through the existing target selection functionality.

#### Testing Workflow

1. Select Run tests.
2. Select an individual tool definition or ALL tools.
3. Discover available pipeline targets from the selected definitions.
4. Preserve any discovery failures as DEFINITION ERROR targets.
5. Select an individual target or ALL pipelines.
6. Report selected discovery failures and validate the associated loadable tool definitions.
7. Validate the selected pipeline states and their execution steps.
8. Independently validate all reusable steps for tools whose complete pipeline selection is included.
9. Display results and summary.
10. Check the overall validation result.

Available selection combinations:

| Tool Selection | Pipeline Selection | Validation |
|---|---|---|
| Individual tool | Individual pipeline | Selected pipeline and associated tool definition |
| Individual tool | ALL pipelines | Comprehensive validation of the selected tool |
| ALL tools | Individual pipeline | Selected pipeline and its associated tool definition |
| ALL tools | ALL pipelines | Comprehensive validation of all configured tools |
| Individual or ALL tools | DEFINITION ERROR | Report the selected tool discovery failure |

All selection combinations use the same RUN_TESTS pipeline state.

The existing Select-ToolTargets function handles individual and ALL selections.

No separate menu action or validation pipeline is required for comprehensive testing.

Unrelated reusable pipeline steps are not independently validated when only part of a tool's pipeline collection is selected.

#### Pipeline Discovery

Pipeline names are obtained automatically from the PIPELINE_STATES section of each selected constants file.

Each discovered pipeline is associated with its originating constants filename.

Example printer pipeline targets:

```text
PrintersConstants.psd1 - BACKUP_CONFIGURATION
PrintersConstants.psd1 - BACKUP_QUEUE
PrintersConstants.psd1 - CLEAR_QUEUE
PrintersConstants.psd1 - DISABLE
PrintersConstants.psd1 - ENABLE
PrintersConstants.psd1 - FOLDER
PrintersConstants.psd1 - FULL_RESET
PrintersConstants.psd1 - REMOVE_DRIVERS
PrintersConstants.psd1 - REMOVE_PRINTERS
PrintersConstants.psd1 - RESET_PRINTER_QUEUES
PrintersConstants.psd1 - RESET_SYSTEM
PrintersConstants.psd1 - RESTART
PrintersConstants.psd1 - RESTORE_CONFIGURATION
PrintersConstants.psd1 - RESTORE_QUEUE
PrintersConstants.psd1 - START
PrintersConstants.psd1 - STOP
PrintersConstants.psd1 - VIEW
PrintersConstants.psd1 - VIEW_ALL
PrintersConstants.psd1 - VIEW_DRIVERS
PrintersConstants.psd1 - VIEW_JOBS
PrintersConstants.psd1 - VIEW_PRINTERS
```

Pipeline targets are sorted by tool and pipeline name for presentation.

When multiple tools are selected, their pipeline targets appear in the same selection menu.

The originating constants filename distinguishes pipelines with identical state names.

The existing ALL selection returns all available pipeline targets.

Adding or removing pipeline states does not require changes to TestsConstants.psd1 or TestsConfig.json.

#### Pipeline Discovery Failures

Individual tool definitions may fail pipeline discovery because of:

- Missing constants files.
- Invalid PowerShell data file syntax.
- Missing required constants.
- Invalid PIPELINE_STATES definitions.
- Empty pipeline state collections.
- Other errors encountered while loading a tool definition.

Discovery errors are handled independently for each selected tool.

A failed definition produces a selectable DEFINITION ERROR target containing the original discovery error message.

Example discovery results:

```text
PrintersConstants.psd1 - BACKUP_QUEUE
PrintersConstants.psd1 - CLEAR_QUEUE
SecurityConstants.psd1 - DEFINITION ERROR
WindowsUpdatesConstants.psd1 - VIEW
```

The failure does not prevent discovery of the remaining selected tools.

Selecting a DEFINITION ERROR target reports the corresponding discovery failure.

Selecting ALL pipelines includes all discovered pipelines and definition error targets.

Definition errors are recorded as FAIL results and included in the normal validation summary.

Remaining selected valid tool definitions and pipelines continue to be validated.

Pipeline states that could not be discovered are not included in pipeline totals because their names and quantities cannot be established.

Discovery errors belonging to unselected targets are not included in the validation results.

This error handling applies to pipeline discovery within the Pipeline Tests utility.

Initial tool discovery performed by ToolLoader.ps1 is a separate operation and is not affected by this error-handling mechanism.

#### Validation Functions

| Function | Purpose |
|---|---|
| Get-TestPipelineNames | Discover pipeline targets and preserve individual tool discovery failures |
| Select-ToolTargets | Select individual or all available targets |
| Test-PipelineStructures | Validate selected pipelines and associated tool definitions and report selected discovery failures |
| Test-ToolDefinition | Validate general tool definitions and configuration references |
| Test-PipelineStep | Validate an individual execution step |
| Test-PipelineState | Resolve and validate the steps in a named pipeline state |
| Show-TestResults | Display validation results and totals |
| Assert-TestResults | Reject failed, skipped or invalid validation results |

The testing utility reuses the existing state machine validation functions.

Application workflow remains defined in TestsConstants.psd1.

#### Validation Results

Tool definitions and individual pipeline states are validated separately.

Independent reusable pipeline step failures are reported when all pipeline states belonging to a tool are selected.

A discovery failure produces a failed definition result when its corresponding target is selected.

A preparation failure produces a failed definition result and skipped results for known selected pipeline states that could not be validated.

Each selected pipeline state receives its own validation result when its definition is available.

Results are displayed separately from the validation operation.

Example:

```text
PrintersConstants.psd1
------------------------------------------------------------
PASS     DEFINITION
PASS     BACKUP_QUEUE
PASS     CLEAR_QUEUE
PASS     RESTORE_QUEUE
SecurityConstants.psd1
------------------------------------------------------------
FAIL     DEFINITION
         PIPELINE_STATES must be a hashtable: SecurityConstants.psd1
WindowsUpdatesConstants.psd1
------------------------------------------------------------
PASS     DEFINITION
PASS     VIEW
```

The summary distinguishes:

- Tools checked.
- Tool definitions passed.
- Tool definitions failed.
- Reusable step failures.
- Pipelines selected.
- Pipelines checked.
- Pipelines passed.
- Pipelines failed.
- Pipelines skipped.

Failed tool definitions may limit the number of pipeline states that can be discovered and reported.

Failed or skipped results prevent successful overall test completion.

Structural validation does not execute the selected application pipelines.

General definition validation may report problems outside the individually selected pipeline.

A PASS result does not establish that the associated administrative operation will succeed.

### Function Analysis

The Function Analysis utility provides static source inspection.

It distinguishes:

- External command and pipeline references.
- Internal command and pipeline references.
- Possible quoted references.
- Functions with no detected references.

Function discovery and usage inspection use the PowerShell AST.

Module export declarations are not treated as function usage.

Quoted references are not treated as confirmed invocations.

Static pipeline command references indicate configured usage, not actual runtime execution.

Dynamic command invocation may not be detected.

An UNUSED result is not sufficient evidence that a function can safely be removed.

### Runtime Testing

Structural validation is not a substitute for Windows runtime testing.

Test administrative operations on a disposable Windows virtual machine before using them on production computers.

Runtime testing should include:

- Tool loading and menu navigation.
- Configuration help.
- Configuration field validation.
- Target selection and cancellation.
- Pipeline result passing.
- Nested configuration references.
- Array configuration references.
- Comprehensive pipeline validation.
- Individual tool validation.
- ALL tool selection.
- Individual pipeline discovery.
- Individual pipeline selection.
- ALL pipeline selection.
- Pipeline selection across multiple tools.
- Cancellation during additional pipeline selection.
- Individual pipeline validation reporting.
- Individual tool discovery failure reporting.
- Selection of DEFINITION ERROR targets.
- Continued validation of valid tools following a discovery failure.
- Overall validation failure when selected definition errors are present.
- Backup creation and verification.
- Backup prefix filtering.
- Configurable backup filenames.
- Service control and recovery.
- Service timeout handling.
- Registry configuration changes.
- Backup restoration.
- Failed ZIP extraction and cleanup.
- Failed print queue restoration and recovery.
- Error handling.
- Application search, download and installation.
- Application update policy discovery, status display, individual and ALL selection, enable and disable operations, unchanged policy handling, failure handling and read-back verification.
- Application update policy persistence after restart and actual automatic Store update behaviour.
- Target selection and Table and List pagination, including empty, single-page and multi-page results, boundary navigation, ALL selection and cancellation.
- Function analysis and documentation extraction.

### Outlook Migration Runtime Testing

**End-to-end testing remains outstanding.** The migration functionality must not be regarded as production-ready based on source inspection or pipeline validation.

Test the standalone application separately from structural pipeline validation using Classic Outlook, a disposable source PST and a configured test IMAP or Exchange mailbox in a separate profile.

Verify profile discovery, folder selection, date filtering, backup integrity, working PST attachment and detachment, standard and nested folder mapping, duplicate handling, attachments, cancellation, persistent logging and destination webmail synchronisation. Confirm that the original PST and backup remain intact.

## Limitations

- Comprehensive Windows PowerShell 5.1 runtime testing is outstanding; individual source reviews and operation checks are not evidence of complete toolkit reliability.
- Application Update Management currently controls automatic Microsoft Store updates only for eligible installed packages with a matching policy.
- A verified DoNotUpdate value does not confirm that Windows will honour that value indefinitely or prevent every kind of update.
- WinGet and independent application updaters are not controlled by Application Update Management.
- Pagination limits records rather than physical console lines and applies only to target selections and pipeline Table and List output.
- Outlook Migration Tool requires Classic Outlook for Windows and separate source and destination profiles.
- Outlook Migration Tool runtime compatibility and migration results remain unverified.
- Outlook Migration Tool does not verify server-side synchronisation or provide automatic migration rollback.
- Automatic operation-wide rollback is not implemented.
- Concurrent toolkit instances are not prevented.
- Failed pipelines may leave earlier changes applied.
- Service recovery is attempted but cannot be guaranteed.
- Printer configuration backup requires PrintBRM.
- Printer configuration restoration may not recover every printer or driver.
- Windows may reject restored print queue files.
- Failed print queue restoration may require manual recovery from a backup.
- Automatic spooler restart may be suppressed following unsuccessful queue recovery.
- Protected or in-use printer drivers may remain installed.
- ZIP validation does not authenticate backup origin.
- Security configuration backups do not currently have a restore operation.
- Automated SmartScreen disabling is not implemented.
- SmartScreen registry policies do not necessarily represent effective protection.
- Tamper Protection and managed policies may prevent security configuration changes.
- Windows Update policies may be reapplied by Group Policy.
- Disabling automatic updates does not permanently disable the Windows Update service.
- Restoring Windows Update backups may reinstate previous update restrictions.
- Backup locations must be accessible to the elevated Windows user.
- Mapped network drives may not be available within an elevated PowerShell session.
- Filesystem reparse points are rejected by applicable path validation.
- Changing backup prefixes may affect discovery of previously created backups.
- Administrator elevation remains subject to the machine's PowerShell execution policy.
- WinGet operations depend on source availability and installer support.
- Static function analysis cannot detect every runtime invocation.
- Comment-based function documentation depends on available source documentation.
- Partial pipeline selection does not independently validate unrelated reusable steps.
- Pipeline states cannot be individually discovered or validated when their tool definition cannot be loaded.
- Pipeline discovery failures are handled within the Pipeline Tests utility but do not change initial loader discovery behaviour.
- Initial loader discovery errors may prevent access to the Pipeline Tests utility.
- Structural validation does not establish complete pipeline data-flow correctness.
- Structural validation does not guarantee successful runtime execution.

Install Windows security updates regularly.

## Repository Security

The toolkit executes administrative commands from trusted local tool definitions.

Do not execute untrusted modules or definitions.

Do not include credentials, API keys, private network information, generated backups or private machine-specific configuration in the public repository.

Review configuration and confirmation messages before executing administrative operations.
