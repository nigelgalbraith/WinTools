
#!/usr/bin/env python3
"""
PrintersConstants.py
"""

from modules.display_utils import (
    select_from_list,
    print_dict_table,
    display_config_doc,
)

from modules.file_utils import (
    build_directory_path,
    initialize_directory,
    assert_directory,
    assert_regular_file,
    assert_nonempty_file,
    get_directory_files,
    get_timestamped_file_path,
    get_backup_files,
    remove_files,
    open_directory,
)

from modules.data_utils import compare_values

from modules.system_utils import expand_path

from modules.service_utils import (
    get_service_status,
    get_service_startup_status,
    assert_service_status,
    wait_for_service_status,
    start_service,
    stop_service,
    restart_service,
    set_service_startup,
)

from modules.zip_utils import (
    new_zip_archive,
    test_zip_archive,
    assert_zip_archive,
    expand_zip_archive,
)

from modules.printers_utils import (
    get_printers,
    get_printer_drivers,
    get_printer_names,
    get_selected_printers,
    get_selected_printer_drivers,
    get_unused_printer_drivers,
    get_printer_status,
    get_print_jobs,
    remove_print_jobs,
    verify_print_queue_empty,
    verify_spool_queue_empty,
    backup_printer_configuration,
    restore_printer_configuration,
    remove_printers,
    verify_removed_printers,
    remove_printer_drivers,
)


# ---------------------------------------------------------------------
# TOOL DEFINITION
# ---------------------------------------------------------------------

TOOL_TYPE = "PRINTER MANAGEMENT UTILITY"
DESCRIPTION = "Manage printers, printer drivers, print queues, spooler services and printing system resets."

CONFIG_PATH = "config/PrintersConfig.json"
CONFIG_DOC = "doc/PrintersDoc.json"

REQUIRES_ADMIN = True


# ---------------------------------------------------------------------
# VALIDATION CONFIGURATION
# ---------------------------------------------------------------------

VALIDATION_CONFIG = {
    "required_job_fields": {
        "general": dict,
        "service": dict,
        "queue_backup": dict,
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
    "queue_backup": {
        "required_job_fields": {
            "prefixes": list,
            "extension": str,
            "filter": str,
            "compression_level": str,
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
    "View Print Spooler status": {
        "execute_state": "VIEW",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View printer information": {
        "execute_state": "VIEW_PRINTERS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View printer drivers": {
        "execute_state": "VIEW_DRIVERS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View pending print jobs": {
        "execute_state": "VIEW_JOBS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View ALL printer information": {
        "execute_state": "VIEW_ALL",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Enable Print Spooler": {
        "execute_state": "ENABLE",
        "verb": "enable",
        "prompt": "Enable and start the Print Spooler? [y/n]: ",
    },
    "Disable Print Spooler": {
        "execute_state": "DISABLE",
        "verb": "disable",
        "prompt": "Stop and disable the Print Spooler? [y/n]: ",
    },
    "Start Print Spooler": {
        "execute_state": "START",
        "verb": "start",
        "prompt": "Start the Print Spooler? [y/n]: ",
    },
    "Stop Print Spooler": {
        "execute_state": "STOP",
        "verb": "stop",
        "prompt": "Stop the Print Spooler? [y/n]: ",
    },
    "Restart Print Spooler": {
        "execute_state": "RESTART",
        "verb": "restart",
        "prompt": "Restart the Print Spooler? [y/n]: ",
    },
    "Back up print queue": {
        "execute_state": "BACKUP_QUEUE",
        "verb": "backup",
        "prompt": "Back up the current print queue? [y/n]: ",
    },
    "Restore print queue": {
        "execute_state": "RESTORE_QUEUE",
        "verb": "restore",
        "prompt": "Restore this trusted backup? Pending jobs may print again. [y/n]: ",
    },
    "Back up printer configuration": {
        "execute_state": "BACKUP_CONFIGURATION",
        "verb": "backup",
        "prompt": "Back up installed printers, drivers and ports? [y/n]: ",
    },
    "Restore printer configuration": {
        "execute_state": "RESTORE_CONFIGURATION",
        "verb": "restore",
        "prompt": "Restore the selected printer configuration backup? [y/n]: ",
    },
    "Back up and clear all spool files": {
        "execute_state": "CLEAR_QUEUE",
        "verb": "clear",
        "prompt": "Back up and clear all pending print jobs? [y/n]: ",
    },
    "Reset printer queues": {
        "execute_state": "RESET_PRINTER_QUEUES",
        "verb": "reset",
        "prompt": "Cancel pending print jobs for the selected printers without backing up the jobs? [y/n]: ",
    },
    "Remove printers": {
        "execute_state": "REMOVE_PRINTERS",
        "verb": "remove",
        "prompt": "Back up the printer configuration and remove the selected printers? [y/n]: ",
    },
    "Remove unused printer drivers": {
        "execute_state": "REMOVE_DRIVERS",
        "verb": "remove",
        "prompt": "Back up the printer configuration and remove unused printer drivers? [y/n]: ",
    },
    "Reset Printing System": {
        "execute_state": "RESET_SYSTEM",
        "verb": "reset",
        "prompt": "Back up and clear pending jobs, enable and start the Print Spooler? [y/n]: ",
    },
    "Full Printer Reset - Remove Printers and Drivers": {
        "execute_state": "FULL_RESET",
        "verb": "reset",
        "prompt": "Back up the printing system and remove installed printers, pending jobs and removable drivers? [y/n]: ",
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
    {
        "phase": "pre",
        "fn": expand_path,
        "args": [r"%SystemRoot%\System32\spool\PRINTERS"],
        "result": "spooler_path",
    },
]

PREPARE_PRINTBRM_PRE = [
    {
        "phase": "pre",
        "fn": expand_path,
        "args": [
            r"%SystemRoot%\System32\spool\tools\PrintBrm.exe",
        ],
        "result": "printbrm_path",
    },
    {
        "phase": "pre",
        "fn": assert_regular_file,
        "args": ["ctx.printbrm_path"],
        "result": "printbrm_valid",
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
# SERVICE STATUS STEPS
# ---------------------------------------------------------------------

GET_SERVICE_STATUS_PRE = [
    {
        "phase": "pre",
        "fn": get_service_status,
        "args": ["Spooler"],
        "result": "service_status",
    },
    {
        "phase": "pre",
        "fn": get_service_startup_status,
        "args": ["Spooler"],
        "result": "service_startup_status",
    },
    {
        "phase": "pre",
        "fn": compare_values,
        "args": [
            "ctx.service_status",
            "Running",
        ],
        "result": "service_was_running",
    },
]

GET_SERVICE_STATUS_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "result": "current_service_status",
    },
    {
        "phase": "exec",
        "fn": get_service_startup_status,
        "args": ["Spooler"],
        "result": "current_startup_status",
    },
    {
        "phase": "exec",
        "fn": compare_values,
        "args": [
            "ctx.current_service_status",
            "Running",
        ],
        "result": "service_running",
    },
]

SHOW_SERVICE_STATUS_EXEC = [
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "result": "final_service_status",
    },
    {
        "phase": "exec",
        "fn": get_service_startup_status,
        "args": ["Spooler"],
        "result": "final_startup_status",
    },
]


# ---------------------------------------------------------------------
# PRINTER DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_PRINTERS_PRE = [
    {
        "phase": "pre",
        "fn": get_printers,
        "args": [],
        "when": "service_was_running",
        "result": "installed_printers",
    },
]

GET_DRIVERS_PRE = [
    {
        "phase": "pre",
        "fn": get_printer_drivers,
        "args": [],
        "when": "service_was_running",
        "result": "installed_drivers",
    },
]

GET_PRINTERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printers,
        "args": [],
        "when": "service_running",
        "result": "current_printers",
    },
]

GET_DRIVERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printer_drivers,
        "args": [],
        "when": "service_running",
        "result": "current_drivers",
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
            "meta.queue_backup.filter",
            "meta.queue_backup.prefixes",
        ],
        "result": "queue_backups",
    },
    {
        "phase": "pre",
        "fn": get_backup_files,
        "args": [
            "ctx.backup_path",
            "meta.configuration_backup.filter",
            "meta.configuration_backup.backup_prefix",
        ],
        "result": "configuration_backups",
    },
]

GET_SPOOL_FILES_PRE = [
    {
        "phase": "pre",
        "fn": get_directory_files,
        "args": [
            "ctx.spooler_path",
            [".spl", ".shd"],
            None,
            True,
            False,
        ],
        "result": "spool_files",
    },
]


# ---------------------------------------------------------------------
# STATUS FUNCTION CONFIGURATION
# ---------------------------------------------------------------------

ACTIVE_LABEL = "Available"
INACTIVE_LABEL = "Unavailable"

STATUS_FN_CONFIG = {
    "fn": get_printer_status,
    "pipeline": [
        *PREPARE_PATHS_PRE,
        *GET_SERVICE_STATUS_PRE,
        *GET_PRINTERS_PRE,
        *GET_DRIVERS_PRE,
        *GET_SPOOL_FILES_PRE,
        *GET_BACKUPS_PRE,
    ],
    "args": [
        "ctx.service_status",
        "ctx.service_startup_status",
        "ctx.installed_printers",
        "ctx.installed_drivers",
        "ctx.spool_files",
        "ctx.queue_backups",
        "ctx.configuration_backups",
        "ctx.backup_path",
    ],
}


# ---------------------------------------------------------------------
# PRINTER SELECTION STEPS
# ---------------------------------------------------------------------

SELECT_PRINTERS_PRE = [
    {
        "phase": "pre",
        "fn": get_printer_names,
        "args": ["ctx.installed_printers"],
        "when": "installed_printers",
        "result": "printer_names",
    },
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT PRINTER",
            "ctx.printer_names",
            True,
        ],
        "when": "printer_names",
        "result": "selected_printer_names",
    },
    {
        "phase": "pre",
        "fn": get_selected_printers,
        "args": [
            "ctx.installed_printers",
            "ctx.selected_printer_names",
        ],
        "when": "selected_printer_names",
        "result": "selected_printers",
    },
]


# ---------------------------------------------------------------------
# BACKUP SELECTION STEPS
# ---------------------------------------------------------------------

SELECT_QUEUE_BACKUP_PRE = [
    {
        "phase": "pre",
        "fn": get_printer_names,
        "args": ["ctx.queue_backups"],
        "when": "queue_backups",
        "result": "queue_backup_names",
    },
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT PRINT QUEUE BACKUP",
            "ctx.queue_backup_names",
        ],
        "when": "queue_backup_names",
        "result": "selected_queue_backup",
    },
    {
        "phase": "pre",
        "fn": build_directory_path,
        "args": [
            "ctx.backup_path",
            "ctx.selected_queue_backup",
        ],
        "when": "selected_queue_backup",
        "result": "selected_queue_backup_path",
    },
    {
        "phase": "pre",
        "fn": assert_regular_file,
        "args": ["ctx.selected_queue_backup_path"],
        "when": "selected_queue_backup_path",
        "result": "selected_queue_backup_valid",
    },
    {
        "phase": "pre",
        "fn": assert_zip_archive,
        "args": [
            "ctx.selected_queue_backup_path",
            [".spl", ".shd"],
        ],
        "when": "selected_queue_backup_valid",
        "result": "validated_restore_archive",
    },
]

SELECT_CONFIGURATION_BACKUP_PRE = [
    {
        "phase": "pre",
        "fn": get_printer_names,
        "args": ["ctx.configuration_backups"],
        "when": "configuration_backups",
        "result": "configuration_backup_names",
    },
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT PRINTER CONFIGURATION BACKUP",
            "ctx.configuration_backup_names",
        ],
        "when": "configuration_backup_names",
        "result": "selected_configuration_backup",
    },
    {
        "phase": "pre",
        "fn": build_directory_path,
        "args": [
            "ctx.backup_path",
            "ctx.selected_configuration_backup",
        ],
        "when": "selected_configuration_backup",
        "result": "selected_configuration_backup_path",
    },
    {
        "phase": "pre",
        "fn": assert_nonempty_file,
        "args": ["ctx.selected_configuration_backup_path"],
        "when": "selected_configuration_backup_path",
        "result": "selected_configuration_backup_valid",
    },
]


# ---------------------------------------------------------------------
# SELECTED PRINTER INFORMATION STEPS
# ---------------------------------------------------------------------

SHOW_SELECTED_PRINTERS_EXEC = [
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.selected_printers",
            ["Name", "DriverName", "PortName", "PrinterStatus"],
            "Selected Printers",
        ],
        "when": "selected_printers",
        "result": "printers_displayed",
    },
]

SHOW_SELECTED_DRIVERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_selected_printer_drivers,
        "args": [
            "ctx.selected_printers",
            "ctx.installed_drivers",
        ],
        "when": [
            "selected_printers",
            "installed_drivers",
        ],
        "result": "selected_drivers",
    },
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.selected_drivers",
            ["Name", "Manufacturer", "PrinterEnvironment", "MajorVersion"],
            "Selected Printer Drivers",
        ],
        "when": "selected_drivers",
        "result": "drivers_displayed",
    },
]


# ---------------------------------------------------------------------
# PRINT JOB DISCOVERY STEPS
# ---------------------------------------------------------------------

GET_SELECTED_JOBS_EXEC = [
    {
        "phase": "exec",
        "fn": get_print_jobs,
        "args": ["ctx.selected_printers"],
        "when": "selected_printers",
        "result": "print_jobs",
    },
]

SHOW_SELECTED_JOBS_EXEC = [
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.print_jobs",
            ["ID", "PrinterName", "DocumentName", "UserName", "JobStatus", "SubmittedTime"],
            "Pending Print Jobs",
        ],
        "when": "print_jobs",
        "result": "jobs_displayed",
    },
]


# ---------------------------------------------------------------------
# SERVICE MANAGEMENT STEPS
# ---------------------------------------------------------------------

ENABLE_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": set_service_startup,
        "args": [
            "Spooler",
            "Automatic",
        ],
        "result": "service_enabled",
    },
]

DISABLE_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": set_service_startup,
        "args": [
            "Spooler",
            "Disabled",
        ],
        "when": "service_stopped",
        "result": "service_disabled",
    },
]

START_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": start_service,
        "args": ["Spooler"],
        "result": "service_started",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Running",
            "meta.service.timeout",
        ],
        "when": "service_started",
        "result": "service_start_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "service_start_waited",
        "result": "started_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.started_service_status",
            "Running",
        ],
        "when": "started_service_status",
        "result": "service_start_verified",
    },
]

STOP_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": stop_service,
        "args": ["Spooler"],
        "result": "service_stop_requested",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Stopped",
            "meta.service.timeout",
        ],
        "when": "service_stop_requested",
        "result": "service_stop_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "service_stop_waited",
        "result": "stopped_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.stopped_service_status",
            "Stopped",
        ],
        "when": "stopped_service_status",
        "result": "service_stopped",
    },
]

RESTART_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": restart_service,
        "args": ["Spooler"],
        "result": "service_restarted",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Running",
            "meta.service.timeout",
        ],
        "when": "service_restarted",
        "result": "service_restart_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "service_restart_waited",
        "result": "restarted_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.restarted_service_status",
            "Running",
        ],
        "when": "restarted_service_status",
        "result": "service_restart_verified",
    },
]


# ---------------------------------------------------------------------
# SERVICE RECOVERY STEPS
# ---------------------------------------------------------------------

RECOVER_SPOOLER_EXEC = [
    {
        "phase": "exec",
        "fn": start_service,
        "args": ["Spooler"],
        "when": [
            "service_stop_requested",
            "service_was_running",
        ],
        "result": "recovery_started",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Running",
            "meta.service.timeout",
        ],
        "when": "recovery_started",
        "result": "recovery_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "recovery_waited",
        "result": "recovered_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.recovered_service_status",
            "Running",
        ],
        "when": "recovered_service_status",
        "result": "service_recovery_verified",
    },
]


# ---------------------------------------------------------------------
# PRINT QUEUE BACKUP STEPS
# ---------------------------------------------------------------------

GET_CURRENT_SPOOL_FILES_EXEC = [
    {
        "phase": "exec",
        "fn": get_directory_files,
        "args": [
            "ctx.spooler_path",
            [".spl", ".shd"],
        ],
        "when": "service_stopped",
        "result": "current_spool_files",
    },
    {
        "phase": "exec",
        "fn": compare_values,
        "args": [
            "ctx.current_spool_files",
            [],
        ],
        "when": "service_stopped",
        "result": "spool_already_empty",
    },
]

BACKUP_QUEUE_EXEC = [
    {
        "phase": "exec",
        "fn": get_timestamped_file_path,
        "args": [
            "ctx.backup_path",
            "meta.queue_backup.prefixes.0",
            "meta.queue_backup.extension",
        ],
        "when": [
            "backup_directory_valid",
            "current_spool_files",
        ],
        "result": "queue_backup_path",
    },
]

CREATE_QUEUE_ARCHIVE_EXEC = [
    {
        "phase": "exec",
        "fn": new_zip_archive,
        "args": [
            "ctx.current_spool_files",
            "ctx.queue_backup_path",
            "meta.queue_backup.compression_level",
        ],
        "when": [
            "service_stopped",
            "queue_backup_path",
            "current_spool_files",
        ],
        "result": "queue_archive",
    },
    {
        "phase": "exec",
        "fn": test_zip_archive,
        "args": [
            "ctx.current_spool_files",
            "ctx.queue_archive",
        ],
        "when": "queue_archive",
        "result": "verified_queue_backup",
    },
]


# ---------------------------------------------------------------------
# PRINT QUEUE CLEARING STEPS
# ---------------------------------------------------------------------

CLEAR_QUEUE_EXEC = [
    {
        "phase": "exec",
        "fn": assert_regular_file,
        "args": ["ctx.verified_queue_backup"],
        "when": "verified_queue_backup",
        "result": "queue_backup_valid",
    },
    {
        "phase": "exec",
        "fn": remove_files,
        "args": [
            "ctx.current_spool_files",
            "ctx.spooler_path",
        ],
        "when": [
            "service_stopped",
            "queue_backup_valid",
            "current_spool_files",
        ],
        "result": "removed_spool_files",
    },
    {
        "phase": "exec",
        "fn": get_directory_files,
        "args": [
            "ctx.spooler_path",
            [".spl", ".shd"],
        ],
        "when": [
            "service_stopped",
            "removed_spool_files or spool_already_empty",
        ],
        "result": "remaining_spool_files",
    },
    {
        "phase": "exec",
        "fn": verify_spool_queue_empty,
        "args": ["ctx.remaining_spool_files"],
        "when": [
            "service_stopped",
            "removed_spool_files or spool_already_empty",
        ],
        "result": "spool_queue_empty",
    },
]


# ---------------------------------------------------------------------
# PRINT QUEUE RESTORATION STEPS
# ---------------------------------------------------------------------

STOP_FOR_QUEUE_RESTORE_EXEC = [
    {
        "phase": "exec",
        "fn": stop_service,
        "args": ["Spooler"],
        "when": [
            "validated_restore_archive",
            "backup_directory_valid",
        ],
        "result": "service_stop_requested",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Stopped",
            "meta.service.timeout",
        ],
        "when": "service_stop_requested",
        "result": "service_stop_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "service_stop_waited",
        "result": "stopped_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.stopped_service_status",
            "Stopped",
        ],
        "when": "stopped_service_status",
        "result": "service_stopped",
    },
]

BACKUP_BEFORE_RESTORE_EXEC = [
    {
        "phase": "exec",
        "fn": get_timestamped_file_path,
        "args": [
            "ctx.backup_path",
            "meta.queue_backup.prefixes.1",
            "meta.queue_backup.extension",
        ],
        "when": [
            "backup_directory_valid",
            "current_spool_files",
            "validated_restore_archive",
        ],
        "result": "queue_backup_path",
    },
]

RESTORE_QUEUE_EXEC = [
    {
        "phase": "exec",
        "fn": assert_zip_archive,
        "args": [
            "ctx.validated_restore_archive",
            [".spl", ".shd"],
        ],
        "when": [
            "service_stopped",
            "spool_queue_empty",
            "validated_restore_archive",
        ],
        "result": "restore_archive_verified",
    },
    {
        "phase": "exec",
        "fn": expand_zip_archive,
        "args": [
            "ctx.restore_archive_verified",
            "ctx.spooler_path",
            [".spl", ".shd"],
        ],
        "when": [
            "service_stopped",
            "spool_queue_empty",
            "restore_archive_verified",
            "verified_queue_backup or spool_already_empty",
        ],
        "result": "restored_spool_files",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION BACKUP STEPS
# ---------------------------------------------------------------------

BACKUP_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": get_timestamped_file_path,
        "args": [
            "ctx.backup_path",
            "meta.configuration_backup.backup_prefix",
            "meta.configuration_backup.extension",
        ],
        "when": "backup_directory_valid",
        "result": "configuration_backup_path",
    },
    {
        "phase": "exec",
        "fn": backup_printer_configuration,
        "args": [
            "ctx.printbrm_path",
            "ctx.configuration_backup_path",
        ],
        "when": [
            "printbrm_valid",
            "configuration_backup_path",
            "service_running",
        ],
        "result": "configuration_backup_result",
    },
    {
        "phase": "exec",
        "fn": assert_nonempty_file,
        "args": ["ctx.configuration_backup_result"],
        "when": "configuration_backup_result",
        "result": "configuration_backup_verified",
    },
]


# ---------------------------------------------------------------------
# CONFIGURATION RESTORATION STEPS
# ---------------------------------------------------------------------

RESTORE_CONFIGURATION_EXEC = [
    {
        "phase": "exec",
        "fn": assert_nonempty_file,
        "args": ["ctx.selected_configuration_backup_path"],
        "when": "selected_configuration_backup_valid",
        "result": "restore_configuration_valid",
    },
    {
        "phase": "exec",
        "fn": restore_printer_configuration,
        "args": [
            "ctx.printbrm_path",
            "ctx.selected_configuration_backup_path",
        ],
        "when": [
            "printbrm_valid",
            "restore_configuration_valid",
            "configuration_backup_verified",
            "service_running",
        ],
        "result": "configuration_restored",
    },
]


# ---------------------------------------------------------------------
# PRINT JOB REMOVAL STEPS
# ---------------------------------------------------------------------

REMOVE_PRINT_JOBS_EXEC = [
    {
        "phase": "exec",
        "fn": remove_print_jobs,
        "args": ["ctx.print_jobs"],
        "when": "print_jobs",
        "result": "removed_job_results",
    },
]

VERIFY_PRINT_JOBS_EXEC = [
    {
        "phase": "exec",
        "fn": get_print_jobs,
        "args": ["ctx.selected_printers"],
        "when": "selected_printers",
        "result": "remaining_print_jobs",
    },
    {
        "phase": "exec",
        "fn": verify_print_queue_empty,
        "args": ["ctx.remaining_print_jobs"],
        "when": "selected_printers",
        "result": "print_queue_empty",
    },
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.remaining_print_jobs",
            ["ID", "PrinterName", "DocumentName", "UserName", "JobStatus", "SubmittedTime"],
            "Remaining Print Jobs",
        ],
        "when": "remaining_print_jobs",
        "result": "remaining_jobs_displayed",
    },
]


# ---------------------------------------------------------------------
# PRINTER REMOVAL STEPS
# ---------------------------------------------------------------------

REMOVE_PRINTERS_EXEC = [
    {
        "phase": "exec",
        "fn": remove_printers,
        "args": ["ctx.selected_printers"],
        "when": [
            "configuration_backup_verified",
            "selected_printers",
            "service_running",
        ],
        "result": "removed_printer_results",
    },
]

VERIFY_REMOVED_PRINTERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printers,
        "args": [],
        "when": "removed_printer_results",
        "result": "remaining_printers",
    },
    {
        "phase": "exec",
        "fn": verify_removed_printers,
        "args": [
            "ctx.remaining_printers",
            "ctx.selected_printer_names",
        ],
        "when": "removed_printer_results",
        "result": "printer_removal_verified",
    },
]


# ---------------------------------------------------------------------
# UNUSED DRIVER REMOVAL STEPS
# ---------------------------------------------------------------------

REMOVE_DRIVERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_unused_printer_drivers,
        "args": [
            "ctx.current_printers",
            "ctx.current_drivers",
        ],
        "when": [
            "configuration_backup_verified",
            "service_running",
        ],
        "result": "unused_drivers",
    },
    {
        "phase": "exec",
        "fn": remove_printer_drivers,
        "args": ["ctx.unused_drivers"],
        "when": [
            "configuration_backup_verified",
            "unused_drivers",
            "service_running",
        ],
        "result": "removed_driver_results",
    },
]

SHOW_DRIVERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printer_drivers,
        "args": [],
        "when": "service_running",
        "result": "remaining_drivers",
    },
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.remaining_drivers",
            ["Name", "Manufacturer", "PrinterEnvironment", "MajorVersion"],
            "Installed Printer Drivers",
        ],
        "when": "remaining_drivers",
        "result": "current_drivers_displayed",
    },
]


# ---------------------------------------------------------------------
# FULL PRINTER RESET STEPS
# ---------------------------------------------------------------------

STOP_FOR_FULL_RESET_EXEC = [
    {
        "phase": "exec",
        "fn": stop_service,
        "args": ["Spooler"],
        "when": "configuration_backup_verified",
        "result": "service_stop_requested",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Stopped",
            "meta.service.timeout",
        ],
        "when": "service_stop_requested",
        "result": "service_stop_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "service_stop_waited",
        "result": "stopped_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.stopped_service_status",
            "Stopped",
        ],
        "when": "stopped_service_status",
        "result": "service_stopped",
    },
]

START_AFTER_QUEUE_EXEC = [
    {
        "phase": "exec",
        "fn": start_service,
        "args": ["Spooler"],
        "when": "service_stop_requested",
        "result": "queue_service_started",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Running",
            "meta.service.timeout",
        ],
        "when": "queue_service_started",
        "result": "queue_service_waited",
    },
    {
        "phase": "exec",
        "fn": get_service_status,
        "args": ["Spooler"],
        "when": "queue_service_waited",
        "result": "queue_service_status",
    },
    {
        "phase": "exec",
        "fn": assert_service_status,
        "args": [
            "Spooler",
            "ctx.queue_service_status",
            "Running",
        ],
        "when": "queue_service_status",
        "result": "queue_service_verified",
    },
]

REMOVE_ALL_PRINTERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printers,
        "args": [],
        "when": [
            "configuration_backup_verified",
            "spool_queue_empty",
            "queue_service_verified",
        ],
        "result": "reset_printers",
    },
    {
        "phase": "exec",
        "fn": remove_printers,
        "args": ["ctx.reset_printers"],
        "when": [
            "configuration_backup_verified",
            "spool_queue_empty",
            "queue_service_verified",
            "reset_printers",
        ],
        "result": "removed_reset_printer_results",
    },
    {
        "phase": "exec",
        "fn": get_printers,
        "args": [],
        "when": [
            "configuration_backup_verified",
            "spool_queue_empty",
            "queue_service_verified",
        ],
        "result": "remaining_reset_printers",
    },
    {
        "phase": "exec",
        "fn": compare_values,
        "args": [
            "ctx.remaining_reset_printers",
            [],
        ],
        "when": [
            "configuration_backup_verified",
            "spool_queue_empty",
            "queue_service_verified",
        ],
        "result": "all_printers_removed",
    },
]

REMOVE_ALL_DRIVERS_EXEC = [
    {
        "phase": "exec",
        "fn": get_printer_drivers,
        "args": [],
        "when": [
            "configuration_backup_verified",
            "queue_service_verified",
            "all_printers_removed",
        ],
        "result": "reset_drivers",
    },
    {
        "phase": "exec",
        "fn": get_unused_printer_drivers,
        "args": [
            "ctx.remaining_reset_printers",
            "ctx.reset_drivers",
        ],
        "when": [
            "configuration_backup_verified",
            "queue_service_verified",
            "all_printers_removed",
        ],
        "result": "reset_unused_drivers",
    },
    {
        "phase": "exec",
        "fn": remove_printer_drivers,
        "args": ["ctx.reset_unused_drivers"],
        "when": [
            "configuration_backup_verified",
            "queue_service_verified",
            "all_printers_removed",
            "reset_unused_drivers",
        ],
        "result": "removed_reset_driver_results",
    },
    {
        "phase": "exec",
        "fn": restart_service,
        "args": ["Spooler"],
        "when": [
            "configuration_backup_verified",
            "queue_service_verified",
            "all_printers_removed",
        ],
        "result": "reset_service_restarted",
    },
    {
        "phase": "exec",
        "fn": wait_for_service_status,
        "args": [
            "Spooler",
            "Running",
            "meta.service.timeout",
        ],
        "when": "reset_service_restarted",
        "result": "reset_service_waited",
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
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "VIEW_COMPLETE",
    },
    "VIEW_PRINTERS": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *SELECT_PRINTERS_PRE,
            *SHOW_SELECTED_PRINTERS_EXEC,
        ],
        "label": "VIEW_PRINTERS_COMPLETE",
    },
    "VIEW_DRIVERS": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *GET_DRIVERS_PRE,
            *SELECT_PRINTERS_PRE,
            *SHOW_SELECTED_DRIVERS_EXEC,
        ],
        "label": "VIEW_DRIVERS_COMPLETE",
    },
    "VIEW_JOBS": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *SELECT_PRINTERS_PRE,
            *GET_SELECTED_JOBS_EXEC,
            *SHOW_SELECTED_JOBS_EXEC,
        ],
        "label": "VIEW_JOBS_COMPLETE",
    },
    "VIEW_ALL": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *GET_DRIVERS_PRE,
            *SELECT_PRINTERS_PRE,
            *SHOW_SELECTED_PRINTERS_EXEC,
            *SHOW_SELECTED_DRIVERS_EXEC,
            *GET_SELECTED_JOBS_EXEC,
            *SHOW_SELECTED_JOBS_EXEC,
        ],
        "label": "VIEW_ALL_COMPLETE",
    },
    "ENABLE": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *ENABLE_SPOOLER_EXEC,
            *START_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "ENABLE_COMPLETE",
    },
    "DISABLE": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *STOP_SPOOLER_EXEC,
            *DISABLE_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "DISABLE_COMPLETE",
    },
    "START": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *START_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "START_COMPLETE",
    },
    "STOP": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *STOP_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "STOP_COMPLETE",
    },
    "RESTART": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *RESTART_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "RESTART_COMPLETE",
    },
    "BACKUP_QUEUE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_SERVICE_STATUS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *STOP_SPOOLER_EXEC,
            *GET_CURRENT_SPOOL_FILES_EXEC,
            *BACKUP_QUEUE_EXEC,
            *CREATE_QUEUE_ARCHIVE_EXEC,
            *RECOVER_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "BACKUP_QUEUE_COMPLETE",
    },
    "RESTORE_QUEUE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_SERVICE_STATUS_PRE,
            *GET_BACKUPS_PRE,
            *SELECT_QUEUE_BACKUP_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *STOP_FOR_QUEUE_RESTORE_EXEC,
            *GET_CURRENT_SPOOL_FILES_EXEC,
            *BACKUP_BEFORE_RESTORE_EXEC,
            *CREATE_QUEUE_ARCHIVE_EXEC,
            *CLEAR_QUEUE_EXEC,
            *RESTORE_QUEUE_EXEC,
            *RECOVER_SPOOLER_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "RESTORE_QUEUE_COMPLETE",
    },
    "CLEAR_QUEUE": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_SERVICE_STATUS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *STOP_SPOOLER_EXEC,
            *GET_CURRENT_SPOOL_FILES_EXEC,
            *BACKUP_QUEUE_EXEC,
            *CREATE_QUEUE_ARCHIVE_EXEC,
            *CLEAR_QUEUE_EXEC,
            *START_AFTER_QUEUE_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "CLEAR_QUEUE_COMPLETE",
    },
    "BACKUP_CONFIGURATION": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *PREPARE_PRINTBRM_PRE,
            *GET_SERVICE_STATUS_EXEC,
            *INITIALIZE_BACKUP_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
        ],
        "label": "BACKUP_CONFIGURATION_COMPLETE",
    },
    "RESTORE_CONFIGURATION": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *PREPARE_PRINTBRM_PRE,
            *GET_BACKUPS_PRE,
            *SELECT_CONFIGURATION_BACKUP_PRE,
            *GET_SERVICE_STATUS_EXEC,
            *INITIALIZE_BACKUP_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *RESTORE_CONFIGURATION_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "RESTORE_CONFIGURATION_COMPLETE",
    },
    "RESET_PRINTER_QUEUES": {
        "pipeline": [
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *SELECT_PRINTERS_PRE,
            *GET_SELECTED_JOBS_EXEC,
            *REMOVE_PRINT_JOBS_EXEC,
            *VERIFY_PRINT_JOBS_EXEC,
        ],
        "label": "RESET_PRINTER_QUEUES_COMPLETE",
    },
    "REMOVE_PRINTERS": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *PREPARE_PRINTBRM_PRE,
            *GET_SERVICE_STATUS_PRE,
            *GET_PRINTERS_PRE,
            *SELECT_PRINTERS_PRE,
            *GET_SERVICE_STATUS_EXEC,
            *INITIALIZE_BACKUP_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *REMOVE_PRINTERS_EXEC,
            *VERIFY_REMOVED_PRINTERS_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "REMOVE_PRINTERS_COMPLETE",
    },
    "REMOVE_DRIVERS": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *PREPARE_PRINTBRM_PRE,
            *GET_SERVICE_STATUS_EXEC,
            *INITIALIZE_BACKUP_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *GET_PRINTERS_EXEC,
            *GET_DRIVERS_EXEC,
            *REMOVE_DRIVERS_EXEC,
            *SHOW_DRIVERS_EXEC,
        ],
        "label": "REMOVE_DRIVERS_COMPLETE",
    },
    "RESET_SYSTEM": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *GET_SERVICE_STATUS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *STOP_SPOOLER_EXEC,
            *GET_CURRENT_SPOOL_FILES_EXEC,
            *BACKUP_QUEUE_EXEC,
            *CREATE_QUEUE_ARCHIVE_EXEC,
            *CLEAR_QUEUE_EXEC,
            *ENABLE_SPOOLER_EXEC,
            *START_AFTER_QUEUE_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "RESET_SYSTEM_COMPLETE",
    },
    "FULL_RESET": {
        "pipeline": [
            *PREPARE_PATHS_PRE,
            *PREPARE_PRINTBRM_PRE,
            *GET_SERVICE_STATUS_PRE,
            *INITIALIZE_BACKUP_EXEC,
            *ENABLE_SPOOLER_EXEC,
            *START_SPOOLER_EXEC,
            *GET_SERVICE_STATUS_EXEC,
            *BACKUP_CONFIGURATION_EXEC,
            *STOP_FOR_FULL_RESET_EXEC,
            *GET_CURRENT_SPOOL_FILES_EXEC,
            *BACKUP_QUEUE_EXEC,
            *CREATE_QUEUE_ARCHIVE_EXEC,
            *CLEAR_QUEUE_EXEC,
            *START_AFTER_QUEUE_EXEC,
            *REMOVE_ALL_PRINTERS_EXEC,
            *REMOVE_ALL_DRIVERS_EXEC,
            *SHOW_SERVICE_STATUS_EXEC,
        ],
        "label": "FULL_RESET_COMPLETE",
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
