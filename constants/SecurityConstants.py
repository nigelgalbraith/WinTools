
#!/usr/bin/env python3
"""
SecurityConstants.py
"""

from platform import node

from modules.display_utils import display_config_doc

from modules.file_utils import (
    build_directory_path,
    initialize_directory,
    assert_directory,
    assert_nonempty_file,
    get_timestamped_file_path,
    get_backup_files,
    open_directory,
)

from modules.json_utils import new_configuration_backup

from modules.registry_utils import (
    get_registry_properties,
    get_registry_configuration,
    test_registry_snapshot_structure,
    set_registry_value,
)

from modules.system_utils import open_system_settings

from modules.security_utils import (
    get_defender_preferences,
    get_defender_computer_status,
    get_defender_status,
    get_smartscreen_status,
    get_security_menu_status,
    get_security_configuration,
)


# ---------------------------------------------------------------------
# TOOL DEFINITION
# ---------------------------------------------------------------------

TOOL_TYPE = "WINDOWS SECURITY CONFIGURATION"
DESCRIPTION = "Manage SmartScreen, view Defender status and access Windows Security settings."

CONFIG_PATH = "config/SecurityConfig.json"
CONFIG_DOC = "doc/SecurityDoc.json"

REQUIRES_ADMIN = True


# ---------------------------------------------------------------------
# REGISTRY CONFIGURATION
# ---------------------------------------------------------------------

WINDOWS_PATH = r"HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"
EDGE_PATH = r"HKLM:\SOFTWARE\Policies\Microsoft\Edge"

REGISTRY_PROPERTIES = {
    WINDOWS_PATH: [
        "EnableSmartScreen",
    ],
    EDGE_PATH: [
        "SmartScreenEnabled",
        "SmartScreenPuaEnabled",
    ],
}


# ---------------------------------------------------------------------
# VALIDATION CONFIGURATION
# ---------------------------------------------------------------------

VALIDATION_CONFIG = {
    "required_job_fields": {
        "general": dict,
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
    "View Microsoft Defender status": {
        "execute_state": "DEFENDER",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View SmartScreen status": {
        "execute_state": "SMARTSCREEN",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View ALL security status": {
        "execute_state": "STATUS_ALL",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Enable Windows SmartScreen": {
        "execute_state": "ENABLE_WINDOWS_SMARTSCREEN",
        "verb": "enable",
        "prompt": "Enable Windows SmartScreen? [y/n]: ",
    },
    "Enable Edge SmartScreen": {
        "execute_state": "ENABLE_EDGE_SMARTSCREEN",
        "verb": "enable",
        "prompt": "Enable Edge SmartScreen? [y/n]: ",
    },
    "Enable ALL SmartScreen protections": {
        "execute_state": "ENABLE_ALL",
        "verb": "enable",
        "prompt": "Back up current settings and enable all SmartScreen protections? [y/n]: ",
    },
    "Manage Windows SmartScreen settings": {
        "execute_state": "DISABLE_WINDOWS_SMARTSCREEN",
        "verb": "configure",
        "prompt": "Back up current settings and open Windows Security? [y/n]: ",
    },
    "Manage Edge SmartScreen settings": {
        "execute_state": "DISABLE_EDGE_SMARTSCREEN",
        "verb": "configure",
        "prompt": "Back up current settings and show Edge security settings information? [y/n]: ",
    },
    "Manage ALL SmartScreen settings": {
        "execute_state": "DISABLE_ALL",
        "verb": "configure",
        "prompt": "Back up current settings and access SmartScreen settings? [y/n]: ",
    },
    "Back up security configuration": {
        "execute_state": "BACKUP",
        "verb": "backup",
        "skip_confirm": True,
    },
    "Manage Windows Security protections (incl. Smart App Control)": {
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
# DEFENDER DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_DEFENDER_STATUS_PRE = [
    {
        "phase": "pre",
        "fn": get_defender_computer_status,
        "args": [],
        "result": "defender_status",
    },
]

GET_DEFENDER_INFORMATION_EXEC = [
    {
        "phase": "exec",
        "fn": get_defender_preferences,
        "args": [],
        "result": "defender_preferences",
    },
    {
        "phase": "exec",
        "fn": get_defender_computer_status,
        "args": [],
        "result": "defender_status",
    },
]


# ---------------------------------------------------------------------
# SMARTSCREEN DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_SMARTSCREEN_PRE = [
    {
        "phase": "pre",
        "fn": get_registry_properties,
        "args": [WINDOWS_PATH],
        "result": "windows_policy",
    },
    {
        "phase": "pre",
        "fn": get_registry_properties,
        "args": [EDGE_PATH],
        "result": "edge_policy",
    },
]

GET_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [WINDOWS_PATH],
        "result": "current_windows_policy",
    },
    {
        "phase": "exec",
        "fn": get_registry_properties,
        "args": [EDGE_PATH],
        "result": "current_edge_policy",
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

ACTIVE_LABEL = "Available"
INACTIVE_LABEL = "Unavailable"

STATUS_FN_CONFIG = {
    "fn": get_security_menu_status,
    "pipeline": [
        *PREPARE_PATHS_PRE,
        *GET_DEFENDER_STATUS_PRE,
        *GET_SMARTSCREEN_PRE,
        *GET_BACKUPS_PRE,
    ],
    "args": [
        "ctx.defender_status",
        "ctx.windows_policy",
        "ctx.edge_policy",
        "ctx.backups",
        "ctx.backup_path",
    ],
}


# ---------------------------------------------------------------------
# DEFENDER INFORMATION STEPS
# ---------------------------------------------------------------------

SHOW_DEFENDER_EXEC = [
    {
        "phase": "exec",
        "fn": get_defender_status,
        "args": [
            "ctx.defender_preferences",
            "ctx.defender_status",
        ],
        "when": [
            "defender_preferences",
            "defender_status",
        ],
        "result": "formatted_defender_status",
    },
    {
        "phase": "exec",
        "fn": print,
        "args": ["ctx.formatted_defender_status"],
        "when": "formatted_defender_status",
        "result": "defender_displayed",
    },
]


# ---------------------------------------------------------------------
# SMARTSCREEN INFORMATION STEPS
# ---------------------------------------------------------------------

SHOW_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": get_smartscreen_status,
        "args": [
            "ctx.current_windows_policy",
            "ctx.current_edge_policy",
        ],
        "result": "smartscreen_status",
    },
    {
        "phase": "exec",
        "fn": print,
        "args": ["ctx.smartscreen_status"],
        "when": "smartscreen_status",
        "result": "smartscreen_displayed",
    },
]

SHOW_POLICY_VALUES_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Policy values: 1 = Enabled, 0 = Disabled, None = Not configured.",
        ],
        "result": "policy_values_displayed",
    },
]

SHOW_POLICY_WARNING_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Policy values do not necessarily represent effective protection.",
        ],
        "result": "policy_warning_displayed",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION BACKUP STEPS
# ---------------------------------------------------------------------

GET_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": node,
        "args": [],
        "result": "computer_name",
    },
    {
        "phase": "exec",
        "fn": get_registry_configuration,
        "args": [REGISTRY_PROPERTIES],
        "result": "registry_snapshot",
    },
    {
        "phase": "exec",
        "fn": test_registry_snapshot_structure,
        "args": [
            "ctx.registry_snapshot",
            REGISTRY_PROPERTIES,
        ],
        "when": "registry_snapshot",
        "result": "registry_configuration",
    },
    {
        "phase": "exec",
        "fn": get_security_configuration,
        "args": [
            "ctx.defender_preferences",
            "ctx.defender_status",
            "ctx.registry_configuration",
        ],
        "when": [
            "defender_preferences",
            "defender_status",
            "registry_configuration",
        ],
        "result": "security_configuration",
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
            "ctx.security_configuration",
            "ctx.backup_destination",
        ],
        "when": [
            "computer_name",
            "security_configuration",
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
# ENABLE SMARTSCREEN PROTECTION STEPS
# ---------------------------------------------------------------------

ENABLE_WINDOWS_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": set_registry_value,
        "args": [
            WINDOWS_PATH,
            "EnableSmartScreen",
            1,
            "DWord",
        ],
        "when": "configuration_backup_verified",
        "result": "windows_smartscreen_enabled",
    },
]

ENABLE_EDGE_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": set_registry_value,
        "args": [
            EDGE_PATH,
            "SmartScreenEnabled",
            1,
            "DWord",
        ],
        "when": "configuration_backup_verified",
        "result": "edge_smartscreen_enabled",
    },
]


# ---------------------------------------------------------------------
# SMARTSCREEN SETTINGS STEPS
# ---------------------------------------------------------------------

DISABLE_WINDOWS_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": open_system_settings,
        "args": ["windowsdefender:"],
        "when": "configuration_backup_verified",
        "result": "security_settings_opened",
    },
]

DISABLE_EDGE_SMARTSCREEN_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": [
            "Manage Edge SmartScreen through Microsoft Edge security settings.",
        ],
        "when": "configuration_backup_verified",
        "result": "edge_settings_information_displayed",
    },
]


# ---------------------------------------------------------------------
# SYSTEM SETTINGS STEPS
# ---------------------------------------------------------------------

OPEN_SECURITY_SETTINGS_EXEC = [
    {
        "phase": "exec",
        "fn": open_system_settings,
        "args": ["windowsdefender:"],
        "result": "security_settings_opened",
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
    "DEFENDER": {
        "pipeline": [
            *GET_DEFENDER_INFORMATION_EXEC,
            *SHOW_DEFENDER_EXEC,
        ],
        "label": "DEFENDER_COMPLETE",
    },
    "SMARTSCREEN": {
        "pipeline": [
            *GET_SMARTSCREEN_EXEC,
            *SHOW_SMARTSCREEN_EXEC,
            *SHOW_POLICY_VALUES_EXEC,
            *SHOW_POLICY_WARNING_EXEC,
        ],
        "label": "SMARTSCREEN_COMPLETE",
    },
    "STATUS_ALL": {
        "pipeline": [
            *GET_DEFENDER_INFORMATION_EXEC,
            *SHOW_DEFENDER_EXEC,
            *GET_SMARTSCREEN_EXEC,
            *SHOW_SMARTSCREEN_EXEC,
            *SHOW_POLICY_VALUES_EXEC,
            *SHOW_POLICY_WARNING_EXEC,
        ],
        "label": "STATUS_ALL_COMPLETE",
    },
    "ENABLE_WINDOWS_SMARTSCREEN": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *ENABLE_WINDOWS_SMARTSCREEN_EXEC,
            *GET_SMARTSCREEN_EXEC,
            *SHOW_SMARTSCREEN_EXEC,
        ],
        "label": "ENABLE_WINDOWS_SMARTSCREEN_COMPLETE",
    },
    "ENABLE_EDGE_SMARTSCREEN": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *ENABLE_EDGE_SMARTSCREEN_EXEC,
            *GET_SMARTSCREEN_EXEC,
            *SHOW_SMARTSCREEN_EXEC,
        ],
        "label": "ENABLE_EDGE_SMARTSCREEN_COMPLETE",
    },
    "ENABLE_ALL": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *ENABLE_WINDOWS_SMARTSCREEN_EXEC,
            *ENABLE_EDGE_SMARTSCREEN_EXEC,
            *GET_SMARTSCREEN_EXEC,
            *SHOW_SMARTSCREEN_EXEC,
            *SHOW_POLICY_VALUES_EXEC,
            *SHOW_POLICY_WARNING_EXEC,
        ],
        "label": "ENABLE_ALL_COMPLETE",
    },
    "DISABLE_WINDOWS_SMARTSCREEN": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *DISABLE_WINDOWS_SMARTSCREEN_EXEC,
        ],
        "label": "SECURITY_SETTINGS_COMPLETE",
    },
    "DISABLE_EDGE_SMARTSCREEN": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *DISABLE_EDGE_SMARTSCREEN_EXEC,
        ],
        "label": "SECURITY_SETTINGS_COMPLETE",
    },
    "DISABLE_ALL": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *DISABLE_WINDOWS_SMARTSCREEN_EXEC,
            *DISABLE_EDGE_SMARTSCREEN_EXEC,
        ],
        "label": "SECURITY_SETTINGS_COMPLETE",
    },
    "BACKUP": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *GET_DEFENDER_INFORMATION_EXEC,
            *GET_CONFIGURATION_EXEC,
            *GET_BACKUP_PATH_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
        ],
        "label": "BACKUP_COMPLETE",
    },
    "SETTINGS": {
        "pipeline": [
            *OPEN_SECURITY_SETTINGS_EXEC,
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
