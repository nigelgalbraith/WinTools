
#!/usr/bin/env python3
"""
FileManagementConstants.py
"""

from modules.display_utils import display_config_doc

from modules.system_utils import run_batch_file


# ---------------------------------------------------------------------
# TOOL DEFINITION
# ---------------------------------------------------------------------

TOOL_TYPE = "FILE MANAGEMENT"
DESCRIPTION = "Copy files and remove duplicate files."

CONFIG_PATH = "config/FileManagementConfig.json"
CONFIG_DOC = "doc/FileManagementDoc.json"

REQUIRES_ADMIN = False


# ---------------------------------------------------------------------
# COMMAND CONFIGURATION
# ---------------------------------------------------------------------

DUPLICATE_REMOVAL_SCRIPT = "applications/DuplicateRemovalTool/DuplicateRemovalTool.bat"
FILE_COPY_SCRIPT = "applications/FileCopyTool/FileCopyTool.bat"


# ---------------------------------------------------------------------
# VALIDATION CONFIGURATION
# ---------------------------------------------------------------------

VALIDATION_CONFIG = {
    "required_job_fields": {
        "menu_width": int,
    },
}


# ---------------------------------------------------------------------
# SECONDARY VALIDATION
# ---------------------------------------------------------------------

SECONDARY_VALIDATION = {}


# ---------------------------------------------------------------------
# DEPENDENCIES
# ---------------------------------------------------------------------

DEPENDENCIES = {}


# ---------------------------------------------------------------------
# STATUS FUNCTION CONFIGURATION
# ---------------------------------------------------------------------

ACTIVE_LABEL = "Available"
INACTIVE_LABEL = "Unavailable"

STATUS_FN_CONFIG = {}


# ---------------------------------------------------------------------
# PLAN CONFIGURATION
# ---------------------------------------------------------------------

PLAN_COLUMN_ORDER = []

OPTIONAL_PLAN_COLUMNS = {}


# ---------------------------------------------------------------------
# MENU ACTIONS
# ---------------------------------------------------------------------

ACTIONS = {
    "Duplicate removal tool": {
        "execute_state": "DUPLICATE_REMOVAL",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "File copy tool": {
        "execute_state": "FILE_COPY",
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
# FILE MANAGEMENT PIPELINES
# ---------------------------------------------------------------------

DUPLICATE_REMOVAL_EXEC = [
    {
        "phase": "exec",
        "fn": run_batch_file,
        "args": [DUPLICATE_REMOVAL_SCRIPT],
        "result": "duplicate_removal_result",
    },
]

FILE_COPY_EXEC = [
    {
        "phase": "exec",
        "fn": run_batch_file,
        "args": [FILE_COPY_SCRIPT],
        "result": "file_copy_result",
    },
]


# ---------------------------------------------------------------------
# PIPELINE - CONFIGURATION HELP
# ---------------------------------------------------------------------

SHOW_CONFIG_DOC_EXEC = [
    {
        "phase": "exec",
        "fn": display_config_doc,
        "args": [
            CONFIG_DOC,
        ],
        "result": "display_config_doc_result",
    },
]


# ---------------------------------------------------------------------
# PIPELINE STATES
# ---------------------------------------------------------------------

PIPELINE_STATES = {
    "DUPLICATE_REMOVAL": {
        "pipeline": [
            *DUPLICATE_REMOVAL_EXEC,
        ],
        "label": "DUPLICATE_REMOVAL_COMPLETE",
    },
    "FILE_COPY": {
        "pipeline": [
            *FILE_COPY_EXEC,
        ],
        "label": "FILE_COPY_COMPLETE",
    },
    "SHOW_CONFIG_DOC": {
        "pipeline": [
            *SHOW_CONFIG_DOC_EXEC,
        ],
        "label": "DONE",
    },
}
