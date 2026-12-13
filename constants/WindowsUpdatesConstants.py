
#!/usr/bin/env python3
"""
WindowsUpdatesConstants.py
"""

from platform import node

from modules.display_utils import (
    select_from_list,
    print_dict_table,
    format_status_summary,
    display_config_doc,
)

from modules.file_utils import (
    build_directory_path,
    initialize_directory,
    assert_directory,
    assert_nonempty_file,
    get_timestamped_file_path,
    get_backup_files,
    open_directory,
)

from modules.data_utils import compare_values

from modules.json_utils import (
    new_configuration_backup,
    read_configuration_backup,
)

from modules.registry_utils import (
    get_registry_properties,
    get_registry_configuration,
    test_registry_snapshot_structure,
    remove_registry_properties,
    test_registry_properties_removed,
    set_registry_value,
    restore_registry_snapshot,
    test_registry_snapshot,
)

from modules.service_utils import (
    get_service_status,
    get_service_configuration,
    get_service_startup_mode,
    get_service_startup_status,
    set_service_startup,
    start_service,
    stop_service,
    restart_service,
    wait_for_service_status,
    assert_service_status,
    test_service_configuration,
    verify_service_configuration,
)

from modules.system_utils import open_system_settings

from modules.printers_utils import get_printer_names

from modules.windows_updates_utils import (
    get_windows_build,
    get_execution_policies,
    get_effective_execution_policy,
    get_windows_update_status,
    get_windows_update_menu_status,
    get_windows_update_configuration,
)


# ---------------------------------------------------------------------
# TOOL DEFINITION
# ---------------------------------------------------------------------

TOOL_TYPE = "WINDOWS UPDATE CONFIGURATION"
DESCRIPTION = "Manage Windows Update settings, automatic updates, services and configuration backups."

CONFIG_PATH = "config/WindowsUpdatesConfig.json"
CONFIG_DOC = "doc/WindowsUpdatesDoc.json"

REQUIRES_ADMIN = True


# ---------------------------------------------------------------------
# REGISTRY CONFIGURATION
# ---------------------------------------------------------------------

UX_PATH = r"HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings"
AU_PATH = r"HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU"
SERVICE_PATH = r"HKLM:\SYSTEM\CurrentControlSet\Services\wuauserv"

REGISTRY_PROPERTIES = {
    UX_PATH: [
        "FlightSettingsMaxPauseDays",
        "PauseFeatureUpdatesStartTime",
        "PauseFeatureUpdatesEndTime",
        "PauseQualityUpdatesStartTime",
        "PauseQualityUpdatesEndTime",
        "PauseUpdatesExpiryTime",
    ],
    AU_PATH: [
        "NoAutoUpdate",
        "NoAutoRebootWithLoggedOnUsers",
    ],
}


# ---------------------------------------------------------------------
# VALIDATION CONFIGURATION
# ---------------------------------------------------------------------

VALIDATION_CONFIG = {
    "required_job_fields": {
        "general": dict,
        "service": dict,
        "configuration_backup": dict,
    },
}


# ---------------------------------------------------------------------
# SECONDARY VALIDATION
# ---------------------------------------------------------------------

SECONDARY_VALIDATION = {
    "general": {
        "required_job_fields": {
            "backup_location": str,
            "backup_folder": str,
            "menu_width": int,
        },
    },
    "service": {
        "required_job_fields": {
            "timeout": int,
        },
    },
    "configuration_backup": {
        "required_job_fields": {
            "backup_prefix": str,
            "extension": str,
            "filter": str,
        },
    },
}


# ---------------------------------------------------------------------
# DEPENDENCIES
# ---------------------------------------------------------------------

DEPENDENCIES = {
    "powershell.exe": None,
    "sc.exe": None,
}


# ---------------------------------------------------------------------
# PLAN CONFIGURATION
# ---------------------------------------------------------------------

PLAN_COLUMN_ORDER = [
    "general",
]

OPTIONAL_PLAN_COLUMNS = {}


# ---------------------------------------------------------------------
# MENU ACTIONS
# ---------------------------------------------------------------------

ACTIONS = {
    "View Windows Update status": {
        "execute_state": "VIEW",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View Windows build information": {
        "execute_state": "BUILD",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View PowerShell execution policy": {
        "execute_state": "POLICY",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View ALL Windows Update information": {
        "execute_state": "VIEW_ALL",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Enable automatic Windows Updates": {
        "execute_state": "ENABLE_AUTOMATIC",
        "verb": "enable",
        "prompt": "Back up configuration and enable automatic Windows Updates? [y/n]: ",
    },
    "Enable Windows Update service": {
        "execute_state": "ENABLE_SERVICE",
        "verb": "enable",
        "prompt": "Back up configuration and enable the Windows Update service? [y/n]: ",
    },
    "Remove legacy Windows Update overrides": {
        "execute_state": "REMOVE_OVERRIDES",
        "verb": "remove",
        "prompt": "Back up and remove legacy update overrides? Only proceed on a computer you manage. [y/n]: ",
    },
    "Enable ALL Windows Update settings": {
        "execute_state": "ENABLE_ALL",
        "verb": "enable",
        "prompt": "Back up configuration and restore normal Windows Update operation? [y/n]: ",
    },
    "Disable automatic Windows Updates": {
        "execute_state": "DISABLE_AUTOMATIC",
        "verb": "disable",
        "prompt": "Back up configuration and disable automatic Windows Updates? Security updates must be installed manually. [y/n]: ",
    },
    "Disable automatic updates and stop Windows Update service": {
        "execute_state": "DISABLE_ALL",
        "verb": "disable",
        "prompt": "Back up configuration, disable automatic updates and stop the Windows Update service? Do not proceed during an active update installation. [y/n]: ",
    },
    "Start Windows Update service": {
        "execute_state": "START_SERVICE",
        "verb": "start",
        "prompt": "Start the Windows Update service? [y/n]: ",
    },
    "Stop Windows Update service": {
        "execute_state": "STOP_SERVICE",
        "verb": "stop",
        "prompt": "Temporarily stop the Windows Update service? Do not proceed during an active update installation. [y/n]: ",
    },
    "Restart Windows Update service": {
        "execute_state": "RESTART_SERVICE",
        "verb": "restart",
        "prompt": "Restart the Windows Update service? Do not proceed during an active update installation. [y/n]: ",
    },
    "Pause Windows Updates in Settings": {
        "execute_state": "PAUSE",
        "verb": "pause",
        "prompt": "Back up configuration and open Windows Settings to temporarily pause updates? [y/n]: ",
    },
    "Back up Windows Update configuration": {
        "execute_state": "BACKUP",
        "verb": "backup",
        "skip_confirm": True,
    },
    "Restore Windows Update configuration": {
        "execute_state": "RESTORE",
        "verb": "restore",
        "prompt": "Back up current configuration and restore the selected trusted Windows Update backup? Do not proceed during an active update installation. [y/n]: ",
    },
    "Open Windows Update settings": {
        "execute_state": "SETTINGS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Open backup folder": {
        "execute_state": "FOLDER",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Show config help": {
        "verb": "help",
        "prompt": "Show config help now? [y/n]: ",
        "execute_state": "SHOW_CONFIG_DOC",
        "post_state": "MENU_SELECTION",
        "skip_prepare_plan": True,
        "skip_confirm": True,
    },
    "Cancel": {
        "execute_state": "FINALIZE",
    },
}


# ---------------------------------------------------------------------
# PATH PREPARATION STEPS
# ---------------------------------------------------------------------

PREPARE_PATHS_PRE = [
    {
        "phase": "pre",
        "fn": build_directory_path,
        "args": [
            "meta.general.backup_location",
            "meta.general.backup_folder",
        ],
        "result": "backup_path",
    },
]

INITIALIZE_BACKUP_EXEC = [
    {
        "phase": "exec",
        "fn": initialize_directory,
        "args": ["ctx.backup_path"],
        "result": "backup_initialized",
    },
    {
        "phase": "exec",
        "fn": assert_directory,
        "args": ["ctx.backup_path"],
        "result": "backup_directory_valid",
    },
]


# ---------------------------------------------------------------------
# COMPUTER INFORMATION STEPS
# ---------------------------------------------------------------------

GET_COMPUTER_NAME_PRE = [
    {
        "phase": "pre",
        "fn": node,
        "args": [],
        "result": "computer_name",
    },
]


# ---------------------------------------------------------------------
# WINDOWS UPDATE DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_UPDATE_REGISTRY_PRE = [
    {
        "phase": "pre",
        "fn": get_registry_properties,
        "args": [UX_PATH],
        "result": "ux_settings",
    },
    {
        "phase": "pre",
        "fn": get_registry_properties,
        "args": [AU_PATH],
        "result": "au_settings",
    },
]

GET_UPDATE_REGISTRY_EXEC = [
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [UX_PATH],
        "result": "current_ux_settings",
    },
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [AU_PATH],
        "result": "current_au_settings",
    },
]


# ---------------------------------------------------------------------
# SERVICE DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_SERVICE_CONFIGURATION_PRE = [
    {
        "phase": "pre",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "result": "service_status",
    },
    {
        "phase": "pre",
        "fn": get_registry_properties,
        "args": [SERVICE_PATH],
        "result": "service_registry",
    },
    {
        "phase": "pre",
        "fn": get_service_configuration,
        "args": [
            "wuauserv",
            "ctx.computer_name",
            "ctx.service_status",
            "ctx.service_registry",
            False,
        ],
        "result": "service_configuration",
    },
    {
        "phase": "pre",
        "fn": get_service_startup_mode,
        "args": [
            "ctx.service_configuration.Start",
            "ctx.service_configuration.Delayed",
        ],
        "when": "service_configuration",
        "result": "service_startup_mode",
    },
]

GET_SERVICE_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "result": "current_service_status",
    },
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [SERVICE_PATH],
        "result": "current_service_registry",
    },
    {
        "phase": "exec",
        "fn": get_service_configuration,
        "args": [
            "wuauserv",
            "ctx.computer_name",
            "ctx.current_service_status",
            "ctx.current_service_registry",
            False,
        ],
        "result": "current_service_configuration",
    },
    {
        "phase": "exec",
        "fn": get_service_startup_mode,
        "args": [
            "ctx.current_service_configuration.Start",
            "ctx.current_service_configuration.Delayed",
        ],
        "when": "current_service_configuration",
        "result": "current_service_startup_mode",
    },
]


# ---------------------------------------------------------------------
# BACKUP DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_BACKUPS_PRE = [
    {
        "phase": "pre",
        "fn": get_backup_files,
        "args": [
            "ctx.backup_path",
            "meta.configuration_backup.filter",
            "meta.configuration_backup.backup_prefix",
        ],
        "result": "backups",
    },
]


# ---------------------------------------------------------------------
# STATUS FUNCTION CONFIGURATION
# ---------------------------------------------------------------------

GET_UPDATE_STATUS_PRE = [
    {
        "phase": "pre",
        "fn": get_windows_update_status,
        "args": [
            "ctx.ux_settings",
            "ctx.au_settings",
            "ctx.service_configuration",
            "ctx.service_startup_mode",
        ],
        "when": [
            "service_configuration",
            "service_startup_mode",
        ],
        "result": "update_status",
    },
]

ACTIVE_LABEL = "Available"
INACTIVE_LABEL = "Unavailable"

STATUS_FN_CONFIG = {
    "fn": get_windows_update_menu_status,
    "pipeline": [
        *PREPARE_PATHS_PRE,
        *GET_COMPUTER_NAME_PRE,
        *GET_UPDATE_REGISTRY_PRE,
        *GET_SERVICE_CONFIGURATION_PRE,
        *GET_UPDATE_STATUS_PRE,
        *GET_BACKUPS_PRE,
    ],
    "args": [
        "ctx.update_status",
        "ctx.backups",
        "ctx.backup_path",
    ],
}


# ---------------------------------------------------------------------
# WINDOWS UPDATE STATUS STEPS
# ---------------------------------------------------------------------

SHOW_UPDATE_STATUS_EXEC = [
    {
        "phase": "exec",
        "fn": get_windows_update_status,
        "args": [
            "ctx.current_ux_settings",
            "ctx.current_au_settings",
            "ctx.current_service_configuration",
            "ctx.current_service_startup_mode",
        ],
        "when": [
            "current_service_configuration",
            "current_service_startup_mode",
        ],
        "result": "current_update_status",
    },
    {
        "phase": "exec",
        "fn": format_status_summary,
        "args": [
            "ctx.current_update_status",
            "Windows Update",
        ],
        "when": "current_update_status",
        "result": "formatted_update_status",
    },
    {
        "phase": "exec",
        "fn": print,
        "args": ["ctx.formatted_update_status"],
        "when": "formatted_update_status",
        "result": "update_status_displayed",
    },
]

SHOW_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "result": "final_service_status",
    },
    {
        "phase": "exec",
        "fn": get_service_startup_status,
        "args": ["wuauserv"],
        "result": "final_service_startup_status",
    },
]


# ---------------------------------------------------------------------
# WINDOWS BUILD INFORMATION STEPS
# ---------------------------------------------------------------------

SHOW_WINDOWS_BUILD_EXEC = [
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [
            r"HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion",
        ],
        "result": "windows_version",
    },
    {
        "phase": "exec",
        "fn": get_windows_build,
        "args": ["ctx.windows_version"],
        "result": "windows_build",
    },
    {
        "phase": "exec",
        "fn": format_status_summary,
        "args": [
            "ctx.windows_build",
            "Windows Build",
        ],
        "when": "windows_build",
        "result": "formatted_windows_build",
    },
    {
        "phase": "exec",
        "fn": print,
        "args": ["ctx.formatted_windows_build"],
        "when": "formatted_windows_build",
        "result": "windows_build_displayed",
    },
]


# ---------------------------------------------------------------------
# POWERSHELL EXECUTION POLICY STEPS
# ---------------------------------------------------------------------

SHOW_EXECUTION_POLICIES_EXEC = [
    {
        "phase": "exec",
        "fn": get_execution_policies,
        "args": [],
        "result": "execution_policies",
    },
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.execution_policies",
            ["Scope", "ExecutionPolicy"],
            "PowerShell Execution Policies",
        ],
        "when": "execution_policies",
        "result": "execution_policies_displayed",
    },
    {
        "phase": "exec",
        "fn": get_effective_execution_policy,
        "args": [],
        "result": "effective_execution_policy",
    },
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Effective execution policy:",
            "ctx.effective_execution_policy",
        ],
        "when": "effective_execution_policy",
        "result": "effective_execution_policy_displayed",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION BACKUP STEPS
# ---------------------------------------------------------------------

GET_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "result": "backup_service_status",
    },
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [SERVICE_PATH],
        "result": "backup_service_registry",
    },
    {
        "phase": "exec",
        "fn": get_service_configuration,
        "args": [
            "wuauserv",
            "ctx.computer_name",
            "ctx.backup_service_status",
            "ctx.backup_service_registry",
        ],
        "result": "backup_service_configuration",
    },
    {
        "phase": "exec",
        "fn": get_registry_configuration,
        "args": [REGISTRY_PROPERTIES],
        "result": "registry_configuration",
    },
    {
        "phase": "exec",
        "fn": test_registry_snapshot_structure,
        "args": [
            "ctx.registry_configuration",
            REGISTRY_PROPERTIES,
        ],
        "result": "validated_registry_configuration",
    },
    {
        "phase": "exec",
        "fn": get_windows_update_configuration,
        "args": [
            "ctx.validated_registry_configuration",
            "ctx.backup_service_configuration",
        ],
        "when": [
            "validated_registry_configuration",
            "backup_service_configuration",
        ],
        "result": "update_configuration",
    },
]

GET_BACKUP_PATH_EXEC = [
    {
        "phase": "exec",
        "fn": get_timestamped_file_path,
        "args": [
            "ctx.backup_path",
            "meta.configuration_backup.backup_prefix",
            "meta.configuration_backup.extension",
        ],
        "when": "backup_directory_valid",
        "result": "backup_destination",
    },
]

BACKUP_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": new_configuration_backup,
        "args": [
            "ctx.computer_name",
            "ctx.update_configuration",
            "ctx.backup_destination",
        ],
        "when": [
            "computer_name",
            "update_configuration",
            "backup_destination",
        ],
        "result": "configuration_backup",
    },
    {
        "phase": "exec",
        "fn": assert_nonempty_file,
        "args": ["ctx.configuration_backup"],
        "when": "configuration_backup",
        "result": "configuration_backup_verified",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION BACKUP SELECTION STEPS
# ---------------------------------------------------------------------

SELECT_CONFIGURATION_BACKUP_PRE = [
    {
        "phase": "pre",
        "fn": get_printer_names,
        "args": ["ctx.backups"],
        "when": "backups",
        "result": "backup_names",
    },
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT WINDOWS UPDATE CONFIGURATION BACKUP",
            "ctx.backup_names",
        ],
        "when": "backup_names",
        "result": "selected_backup",
    },
    {
        "phase": "pre",
        "fn": build_directory_path,
        "args": [
            "ctx.backup_path",
            "ctx.selected_backup",
        ],
        "when": "selected_backup",
        "result": "selected_backup_path",
    },
    {
        "phase": "pre",
        "fn": assert_nonempty_file,
        "args": ["ctx.selected_backup_path"],
        "when": "selected_backup_path",
        "result": "selected_backup_valid",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION RESTORATION VALIDATION STEPS
# ---------------------------------------------------------------------

VALIDATE_RESTORE_CONFIGURATION_PRE = [
    {
        "phase": "pre",
        "fn": read_configuration_backup,
        "args": [
            "ctx.selected_backup_path",
            "ctx.computer_name",
            ["Computer", "Created", "Registry", "Service"],
        ],
        "when": "selected_backup_valid",
        "result": "restore_configuration",
    },
    {
        "phase": "pre",
        "fn": test_registry_snapshot_structure,
        "args": [
            "ctx.restore_configuration.Registry",
            REGISTRY_PROPERTIES,
        ],
        "when": "restore_configuration",
        "result": "restore_registry_configuration",
    },
    {
        "phase": "pre",
        "fn": test_service_configuration,
        "args": [
            "ctx.restore_configuration.Service",
            "wuauserv",
            "ctx.computer_name",
        ],
        "when": "restore_configuration",
        "result": "restore_service_configuration",
    },
    {
        "phase": "pre",
        "fn": get_service_startup_mode,
        "args": [
            "ctx.restore_service_configuration.Start",
            "ctx.restore_service_configuration.Delayed",
        ],
        "when": "restore_service_configuration",
        "result": "restore_service_startup_mode",
    },
    {
        "phase": "pre",
        "fn": compare_values,
        "args": [
            "ctx.restore_service_configuration.Running",
            False,
        ],
        "when": "restore_service_configuration",
        "result": "restore_service_stopped",
    },
]


# ---------------------------------------------------------------------
# REGISTRY RESTORATION STEPS
# ---------------------------------------------------------------------

RESTORE_REGISTRY_EXEC = [
    {
        "phase": "exec",
        "fn": restore_registry_snapshot,
        "args": ["ctx.restore_registry_configuration"],
        "when": [
            "configuration_backup_verified",
            "restore_registry_configuration",
            "restore_service_configuration",
            "restore_service_startup_mode",
        ],
        "result": "registry_restored",
    },
    {
        "phase": "exec",
        "fn": get_registry_configuration,
        "args": [REGISTRY_PROPERTIES],
        "when": [
            "configuration_backup_verified",
            "restore_registry_configuration",
            "restore_service_configuration",
        ],
        "result": "restored_registry_configuration",
    },
    {
        "phase": "exec",
        "fn": test_registry_snapshot,
        "args": [
            "ctx.restore_registry_configuration",
            "ctx.restored_registry_configuration",
        ],
        "when": "restored_registry_configuration",
        "result": "registry_restore_verified",
    },
]


# ---------------------------------------------------------------------
# SERVICE RESTORATION STEPS
# ---------------------------------------------------------------------

RESTORE_SERVICE_STARTUP_EXEC = [
    {
        "phase": "exec",
        "fn": set_service_startup,
        "args": [
            "wuauserv",
            "ctx.restore_service_startup_mode",
        ],
        "when": [
            "configuration_backup_verified",
            "registry_restore_verified",
            "restore_service_configuration",
            "restore_service_startup_mode",
        ],
        "result": "service_startup_restored",
    },
]

RESTORE_SERVICE_RUNNING_EXEC = [
    {
        "phase": "exec",
        "fn": start_service,
        "args": ["wuauserv"],
        "when": [
            "service_startup_restored",
            "ctx.restore_service_configuration.Running",
        ],
        "result": "restore_service_started",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "wuauserv",
            "Running",
            "meta.service.timeout",
        ],
        "when": "restore_service_started",
        "result": "restore_service_start_waited",
    },
]

RESTORE_SERVICE_STOPPED_EXEC = [
    {
        "phase": "exec",
        "fn": stop_service,
        "args": ["wuauserv"],
        "when": [
            "service_startup_restored",
            "restore_service_stopped",
        ],
        "result": "restore_service_stop_requested",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "wuauserv",
            "Stopped",
            "meta.service.timeout",
        ],
        "when": "restore_service_stop_requested",
        "result": "restore_service_stop_waited",
    },
]

VERIFY_RESTORED_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "when": "service_startup_restored",
        "result": "restored_service_status",
    },
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [SERVICE_PATH],
        "when": "service_startup_restored",
        "result": "restored_service_registry",
    },
    {
        "phase": "exec",
        "fn": get_service_configuration,
        "args": [
            "wuauserv",
            "ctx.computer_name",
            "ctx.restored_service_status",
            "ctx.restored_service_registry",
        ],
        "when": "service_startup_restored",
        "result": "restored_service_configuration",
    },
    {
        "phase": "exec",
        "fn": verify_service_configuration,
        "args": [
            "ctx.restore_service_configuration",
            "ctx.restored_service_configuration",
        ],
        "when": "service_startup_restored",
        "result": "service_restore_verified",
    },
]


# ---------------------------------------------------------------------
# UPDATE CONFIGURATION STEPS
# ---------------------------------------------------------------------

ENABLE_AUTOMATIC_UPDATES_EXEC = [
    {
        "phase": "exec",
        "fn": set_registry_value,
        "args": [
            AU_PATH,
            "NoAutoUpdate",
            0,
            "DWord",
        ],
        "when": "configuration_backup_verified",
        "result": "automatic_updates_enabled",
    },
]

DISABLE_AUTOMATIC_UPDATES_EXEC = [
    {
        "phase": "exec",
        "fn": set_registry_value,
        "args": [
            AU_PATH,
            "NoAutoUpdate",
            1,
            "DWord",
        ],
        "when": "configuration_backup_verified",
        "result": "automatic_updates_disabled",
    },
]

REMOVE_UPDATE_OVERRIDES_EXEC = [
    {
        "phase": "exec",
        "fn": remove_registry_properties,
        "args": [
            UX_PATH,
            REGISTRY_PROPERTIES[UX_PATH],
        ],
        "when": "configuration_backup_verified",
        "result": "ux_overrides_removed",
    },
    {
        "phase": "exec",
        "fn": remove_registry_properties,
        "args": [
            AU_PATH,
            REGISTRY_PROPERTIES[AU_PATH],
        ],
        "when": "configuration_backup_verified",
        "result": "au_overrides_removed",
    },
    {
        "phase": "exec",
        "fn": get_registry_configuration,
        "args": [REGISTRY_PROPERTIES],
        "when": "configuration_backup_verified",
        "result": "remaining_registry_configuration",
    },
    {
        "phase": "exec",
        "fn": test_registry_properties_removed,
        "args": ["ctx.remaining_registry_configuration"],
        "when": "configuration_backup_verified",
        "result": "update_overrides_removed",
    },
]


# ---------------------------------------------------------------------
# SERVICE MANAGEMENT STEPS
# ---------------------------------------------------------------------

ENABLE_UPDATE_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": set_service_startup,
        "args": [
            "wuauserv",
            "Manual",
        ],
        "when": "configuration_backup_verified",
        "result": "update_service_enabled",
    },
]

START_UPDATE_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": start_service,
        "args": ["wuauserv"],
        "when": "configuration_backup_verified",
        "result": "update_service_started",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "wuauserv",
            "Running",
            "meta.service.timeout",
        ],
        "when": "update_service_started",
        "result": "update_service_start_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "when": "update_service_start_waited",
        "result": "started_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "wuauserv",
            "ctx.started_service_status",
            "Running",
        ],
        "when": "started_service_status",
        "result": "update_service_start_verified",
    },
]

STOP_UPDATE_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": stop_service,
        "args": ["wuauserv"],
        "when": "configuration_backup_verified",
        "result": "update_service_stop_requested",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "wuauserv",
            "Stopped",
            "meta.service.timeout",
        ],
        "when": "update_service_stop_requested",
        "result": "update_service_stop_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "when": "update_service_stop_waited",
        "result": "stopped_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "wuauserv",
            "ctx.stopped_service_status",
            "Stopped",
        ],
        "when": "stopped_service_status",
        "result": "update_service_stop_verified",
    },
]

RESTART_UPDATE_SERVICE_EXEC = [
    {
        "phase": "exec",
        "fn": restart_service,
        "args": ["wuauserv"],
        "when": "configuration_backup_verified",
        "result": "update_service_restarted",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "wuauserv",
            "Running",
            "meta.service.timeout",
        ],
        "when": "update_service_restarted",
        "result": "update_service_restart_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["wuauserv"],
        "when": "update_service_restart_waited",
        "result": "restarted_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "wuauserv",
            "ctx.restarted_service_status",
            "Running",
        ],
        "when": "restarted_service_status",
        "result": "update_service_restart_verified",
    },
]


# ---------------------------------------------------------------------
# SYSTEM SETTINGS STEPS
# ---------------------------------------------------------------------

SHOW_PAUSE_INSTRUCTIONS_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Select a temporary pause period in Windows Settings.",
        ],
        "when": "configuration_backup_verified",
        "result": "pause_instructions_displayed",
    },
]

SHOW_RESUME_INSTRUCTIONS_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Select Resume updates if updates remain paused.",
        ],
        "when": "configuration_backup_verified",
        "result": "resume_instructions_displayed",
    },
]

SHOW_MANUAL_UPDATE_WARNING_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "If automatic updates have been disabled, install security updates manually. Windows may restart the update service when required.",
        ],
        "when": "configuration_backup_verified",
        "result": "manual_update_warning_displayed",
    },
]

OPEN_UPDATE_SETTINGS_EXEC = [
    {
        "phase": "exec",
        "fn": open_system_settings,
        "args": ["ms-settings:windowsupdate"],
        "result": "update_settings_opened",
    },
]

OPEN_BACKED_UP_UPDATE_SETTINGS_EXEC = [
    {
        "phase": "exec",
        "fn": open_system_settings,
        "args": ["ms-settings:windowsupdate"],
        "when": "configuration_backup_verified",
        "result": "update_settings_opened",
    },
]


# ---------------------------------------------------------------------
# FILE MANAGEMENT STEPS
# ---------------------------------------------------------------------

FOLDER_EXEC = [
    {
        "phase": "exec",
        "fn": open_directory,
        "args": ["ctx.backup_path"],
        "when": "backup_directory_valid",
        "result": "folder_opened",
    },
]


# ---------------------------------------------------------------------
# PIPELINE - CONFIGURATION HELP
# ---------------------------------------------------------------------

SHOW_CONFIG_DOC_EXEC = [
    {
        "phase": "exec",
        "fn": display_config_doc,
        "args": [CONFIG_DOC],
        "result": "display_config_doc_result",
    },
]


# ---------------------------------------------------------------------
# PIPELINE STATES
# ---------------------------------------------------------------------

PIPELINE_STATES = {
    "VIEW": {
        "pipeline": [
            *GET_COMPUTER_NAME_PRE,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
        ],
        "label": "VIEW_COMPLETE",
    },
    "BUILD": {
        "pipeline": [
            *SHOW_WINDOWS_BUILD_EXEC,
        ],
        "label": "BUILD_COMPLETE",
    },
    "POLICY": {
        "pipeline": [
            *SHOW_EXECUTION_POLICIES_EXEC,
        ],
        "label": "POLICY_COMPLETE",
    },
    "VIEW_ALL": {
        "pipeline": [
            *GET_COMPUTER_NAME_PRE,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
            *SHOW_WINDOWS_BUILD_EXEC,
            *SHOW_EXECUTION_POLICIES_EXEC,
        ],
        "label": "VIEW_ALL_COMPLETE",
    },
    "ENABLE_AUTOMATIC": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *ENABLE_AUTOMATIC_UPDATES_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
        ],
        "label": "ENABLE_AUTOMATIC_COMPLETE",
    },
    "ENABLE_SERVICE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *ENABLE_UPDATE_SERVICE_EXEC,
            *START_UPDATE_SERVICE_EXEC,
            *SHOW_SERVICE_EXEC,
        ],
        "label": "ENABLE_SERVICE_COMPLETE",
    },
    "REMOVE_OVERRIDES": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *REMOVE_UPDATE_OVERRIDES_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
        ],
        "label": "REMOVE_OVERRIDES_COMPLETE",
    },
    "ENABLE_ALL": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *REMOVE_UPDATE_OVERRIDES_EXEC,
            *ENABLE_AUTOMATIC_UPDATES_EXEC,
            *ENABLE_UPDATE_SERVICE_EXEC,
            *START_UPDATE_SERVICE_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
            *SHOW_RESUME_INSTRUCTIONS_EXEC,
            *OPEN_BACKED_UP_UPDATE_SETTINGS_EXEC,
        ],
        "label": "ENABLE_ALL_COMPLETE",
    },
    "DISABLE_AUTOMATIC": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *DISABLE_AUTOMATIC_UPDATES_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
            *SHOW_MANUAL_UPDATE_WARNING_EXEC,
        ],
        "label": "DISABLE_AUTOMATIC_COMPLETE",
    },
    "DISABLE_ALL": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *DISABLE_AUTOMATIC_UPDATES_EXEC,
            *STOP_UPDATE_SERVICE_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
            *SHOW_MANUAL_UPDATE_WARNING_EXEC,
        ],
        "label": "DISABLE_ALL_COMPLETE",
    },
    "START_SERVICE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *START_UPDATE_SERVICE_EXEC,
            *SHOW_SERVICE_EXEC,
        ],
        "label": "START_SERVICE_COMPLETE",
    },
    "STOP_SERVICE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *STOP_UPDATE_SERVICE_EXEC,
            *SHOW_SERVICE_EXEC,
        ],
        "label": "STOP_SERVICE_COMPLETE",
    },
    "RESTART_SERVICE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *RESTART_UPDATE_SERVICE_EXEC,
            *SHOW_SERVICE_EXEC,
        ],
        "label": "RESTART_SERVICE_COMPLETE",
    },
    "BACKUP": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
        ],
        "label": "BACKUP_COMPLETE",
    },
    "RESTORE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *GET_BACKUPS_PRE,
            *SELECT_CONFIGURATION_BACKUP_PRE,
            *VALIDATE_RESTORE_CONFIGURATION_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *RESTORE_REGISTRY_EXEC,
            *RESTORE_SERVICE_STARTUP_EXEC,
            *RESTORE_SERVICE_RUNNING_EXEC,
            *RESTORE_SERVICE_STOPPED_EXEC,
            *VERIFY_RESTORED_SERVICE_EXEC,
            *GET_UPDATE_REGISTRY_EXEC,
            *GET_SERVICE_CONFIGURATION_EXEC,
            *SHOW_UPDATE_STATUS_EXEC,
        ],
        "label": "RESTORE_COMPLETE",
    },
    "PAUSE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_COMPUTER_NAME_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *SHOW_PAUSE_INSTRUCTIONS_EXEC,
            *OPEN_BACKED_UP_UPDATE_SETTINGS_EXEC,
        ],
        "label": "PAUSE_COMPLETE",
    },
    "SETTINGS": {
        "pipeline": [
            *OPEN_UPDATE_SETTINGS_EXEC,
        ],
        "label": "SETTINGS_COMPLETE",
    },
    "FOLDER": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *FOLDER_EXEC,
        ],
        "label": "FOLDER_COMPLETE",
    },
    "SHOW_CONFIG_DOC": {
        "pipeline": [
            *SHOW_CONFIG_DOC_EXEC,
        ],
        "label": "DONE",
    },
}
