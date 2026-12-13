
#!/usr/bin/env python3
"""
DownloadsConstants.py
"""

from modules.display_utils import (
    select_from_list,
    print_dict_table,
    display_config_doc,
)

from modules.file_utils import (
    get_files_by_extension,
    assert_directory,
    assert_regular_file,
    read_text_lines,
    open_directory,
)

from modules.system_utils import (
    expand_path,
    run_batch_file,
)

from modules.downloads_utils import (
    get_downloads_status,
    get_winget_version,
    get_installed_applications,
    search_applications,
    download_applications,
    install_applications,
    get_application_results,
)


# ---------------------------------------------------------------------
# TOOL DEFINITION
# ---------------------------------------------------------------------

TOOL_TYPE = "APPLICATION DOWNLOAD AND INSTALLATION"
DESCRIPTION = "Search, download, install and manage application lists using WinGet."

CONFIG_PATH = "config/DownloadsConfig.json"
CONFIG_DOC = "doc/DownloadsDoc.json"

REQUIRES_ADMIN = True


# ---------------------------------------------------------------------
# COMMAND CONFIGURATION
# ---------------------------------------------------------------------

GENERATE_SOFTWARE_LIST_WINGET_SCRIPT = "applications/GenerateSoftwareListWinGet/GenerateSoftwareListWinGet.bat"
GENERATE_SOFTWARE_LIST_HTML_SCRIPT = "applications/GenerateSoftwareListHTML/GenerateSoftwareListHTML.bat"


# ---------------------------------------------------------------------
# DISPLAY CONFIGURATION
# ---------------------------------------------------------------------

OPERATION_RESULT_COLUMNS = [
    "Application",
    "Operation",
    "Result",
    "ExitCode",
]


# ---------------------------------------------------------------------
# VALIDATION CONFIGURATION
# ---------------------------------------------------------------------

VALIDATION_CONFIG = {
    "required_job_fields": {
        "general": dict,
        "software_lists": dict,
        "winget": dict,
    },
}


# ---------------------------------------------------------------------
# SECONDARY VALIDATION
# ---------------------------------------------------------------------

SECONDARY_VALIDATION = {
    "general": {
        "required_job_fields": {
            "download_path": str,
            "software_list_location": str,
            "menu_width": int,
            "install": bool,
            "silent_install": bool,
        },
    },
    "software_lists": {
        "required_job_fields": {
            "file_extension": str,
            "comment_prefix": str,
        },
    },
    "winget": {
        "required_job_fields": {
            "source": str,
        },
    },
}


# ---------------------------------------------------------------------
# DEPENDENCIES
# ---------------------------------------------------------------------

DEPENDENCIES = {
    "winget.exe": None,
}


# ---------------------------------------------------------------------
# STATUS FUNCTION CONFIGURATION
# ---------------------------------------------------------------------

ACTIVE_LABEL = "Available"
INACTIVE_LABEL = "Unavailable"

STATUS_FN_CONFIG = {
    "fn": get_downloads_status,
    "pipeline": [
        {
            "phase": "pre",
            "fn": get_winget_version,
            "args": [],
            "result": "winget_version",
        },
        {
            "phase": "pre",
            "fn": get_files_by_extension,
            "args": [
                "meta.general.software_list_location",
                "meta.software_lists.file_extension",
            ],
            "result": "software_lists",
        },
    ],
    "args": [
        "ctx.winget_version",
        "meta.general.software_list_location",
        "ctx.software_lists",
        "meta.general.download_path",
        "meta.general.install",
        "meta.general.silent_install",
    ],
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
    "Generate software list from WinGet": {
        "execute_state": "GENERATE_SOFTWARE_LIST_WINGET",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Generate software list from HTML": {
        "execute_state": "GENERATE_SOFTWARE_LIST_HTML",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View WinGet version": {
        "execute_state": "WINGET_VERSION",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View installed applications": {
        "execute_state": "INSTALLED_APPLICATIONS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "View configured applications": {
        "execute_state": "CONFIGURED_APPLICATIONS",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Search applications": {
        "execute_state": "SEARCH",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Download applications": {
        "execute_state": "DOWNLOAD",
        "verb": "download",
        "prompt": "Download the selected applications? [y/n]: ",
    },
    "Open download folder": {
        "execute_state": "FOLDER",
        "skip_confirm": True,
        "skip_prepare_plan": True,
    },
    "Install applications": {
        "execute_state": "INSTALL",
        "verb": "install",
        "prompt": "Install the selected applications? [y/n]: ",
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
# SOFTWARE LIST DISCOVERY STEPS
# ---------------------------------------------------------------------

SOFTWARE_LIST_DISCOVERY_PRE = [
    {
        "phase": "pre",
        "fn": get_files_by_extension,
        "args": [
            "meta.general.software_list_location",
            "meta.software_lists.file_extension",
        ],
        "result": "software_lists",
    },
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT SOFTWARE LIST",
            "ctx.software_lists",
        ],
        "when": "software_lists",
        "result": "selected_software_list",
    },
    {
        "phase": "pre",
        "fn": assert_regular_file,
        "args": ["ctx.selected_software_list"],
        "when": "selected_software_list",
        "result": "software_list_valid",
    },
    {
        "phase": "pre",
        "fn": read_text_lines,
        "args": [
            "ctx.selected_software_list",
            True,
            True,
            "meta.software_lists.comment_prefix",
            True,
        ],
        "when": "software_list_valid",
        "result": "configured_applications",
    },
]


# ---------------------------------------------------------------------
# APPLICATION SELECTION STEPS
# ---------------------------------------------------------------------

SELECT_APPLICATIONS_PRE = [
    {
        "phase": "pre",
        "fn": select_from_list,
        "args": [
            "SELECT APPLICATIONS",
            "ctx.configured_applications",
            True,
        ],
        "when": "configured_applications",
        "result": "selected_applications",
    },
]


# ---------------------------------------------------------------------
# DOWNLOAD PATH VALIDATION STEPS
# ---------------------------------------------------------------------

DOWNLOAD_PATH_PRE = [
    {
        "phase": "pre",
        "fn": expand_path,
        "args": ["meta.general.download_path"],
        "result": "download_path",
    },
    {
        "phase": "pre",
        "fn": assert_directory,
        "args": ["ctx.download_path"],
        "when": "download_path",
        "result": "download_directory_valid",
    },
]


# ---------------------------------------------------------------------
# OPERATION RESULT STEPS
# ---------------------------------------------------------------------

SHOW_OPERATION_RESULTS_EXEC = [
    {
        "phase": "exec",
        "fn": print_dict_table,
        "args": [
            "ctx.operation_results",
            OPERATION_RESULT_COLUMNS,
            "Operation Results",
        ],
        "when": "operation_results",
        "result": "results_displayed",
    },
]



# ---------------------------------------------------------------------
# SOFTWARE LIST GENERATION PIPELINES
# ---------------------------------------------------------------------

GENERATE_SOFTWARE_LIST_WINGET_EXEC = [
    {
        "phase": "exec",
        "fn": run_batch_file,
        "args": [GENERATE_SOFTWARE_LIST_WINGET_SCRIPT],
        "result": "generator_result",
    },
]

GENERATE_SOFTWARE_LIST_HTML_EXEC = [
    {
        "phase": "exec",
        "fn": run_batch_file,
        "args": [GENERATE_SOFTWARE_LIST_HTML_SCRIPT],
        "result": "generator_result",
    },
]



# ---------------------------------------------------------------------
# STATUS PIPELINES
# ---------------------------------------------------------------------

WINGET_VERSION_EXEC = [
    {
        "phase": "exec",
        "fn": get_winget_version,
        "args": [],
        "result": "winget_version",
    },
]

INSTALLED_APPLICATIONS_EXEC = [
    {
        "phase": "exec",
        "fn": get_installed_applications,
        "args": [],
        "result": "installed_applications",
    },
]

CONFIGURED_APPLICATIONS_EXEC = [
    {
        "phase": "exec",
        "fn": print,
        "args": ["ctx.configured_applications"],
        "when": "configured_applications",
        "result": "applications_displayed",
    },
]


# ---------------------------------------------------------------------
# SEARCH PIPELINES
# ---------------------------------------------------------------------

SEARCH_EXEC = [
    {
        "phase": "exec",
        "fn": search_applications,
        "args": [
            "ctx.selected_applications",
            "meta.winget.source",
        ],
        "when": "selected_applications",
        "result": "command_results",
    },
    {
        "phase": "exec",
        "fn": get_application_results,
        "args": [
            "ctx.selected_applications",
            "ctx.command_results",
            "Search",
            "Found",
        ],
        "when": "command_results",
        "result": "operation_results",
    },
]


# ---------------------------------------------------------------------
# DOWNLOAD PIPELINES
# ---------------------------------------------------------------------

DOWNLOAD_EXEC = [
    {
        "phase": "exec",
        "fn": download_applications,
        "args": [
            "ctx.selected_applications",
            "ctx.download_path",
            "meta.winget.source",
        ],
        "when": [
            "selected_applications",
            "download_directory_valid",
        ],
        "result": "command_results",
    },
    {
        "phase": "exec",
        "fn": get_application_results,
        "args": [
            "ctx.selected_applications",
            "ctx.command_results",
            "Download",
            "Downloaded",
        ],
        "when": "command_results",
        "result": "operation_results",
    },
]

FOLDER_EXEC = [
    {
        "phase": "exec",
        "fn": open_directory,
        "args": ["ctx.download_path"],
        "when": "download_directory_valid",
        "result": "folder_opened",
    },
]


# ---------------------------------------------------------------------
# INSTALLATION PIPELINES
# ---------------------------------------------------------------------

INSTALL_EXEC = [
    {
        "phase": "exec",
        "fn": install_applications,
        "args": [
            "ctx.selected_applications",
            "meta.general.silent_install",
            "meta.winget.source",
        ],
        "when": [
            "meta.general.install",
            "selected_applications",
        ],
        "result": "command_results",
    },
    {
        "phase": "exec",
        "fn": get_application_results,
        "args": [
            "ctx.selected_applications",
            "ctx.command_results",
            "Install",
            "Success",
        ],
        "when": "command_results",
        "result": "operation_results",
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
    "GENERATE_SOFTWARE_LIST_WINGET": {
        "pipeline": [
            *GENERATE_SOFTWARE_LIST_WINGET_EXEC,
        ],
        "label": "GENERATE_SOFTWARE_LIST_WINGET_COMPLETE",
    },
    "GENERATE_SOFTWARE_LIST_HTML": {
        "pipeline": [
            *GENERATE_SOFTWARE_LIST_HTML_EXEC,
        ],
        "label": "GENERATE_SOFTWARE_LIST_HTML_COMPLETE",
    },
    "WINGET_VERSION": {
        "pipeline": [
            *WINGET_VERSION_EXEC,
        ],
        "label": "WINGET_VERSION_COMPLETE",
    },
    "INSTALLED_APPLICATIONS": {
        "pipeline": [
            *INSTALLED_APPLICATIONS_EXEC,
        ],
        "label": "INSTALLED_APPLICATIONS_COMPLETE",
    },
    "CONFIGURED_APPLICATIONS": {
        "pipeline": [
            *SOFTWARE_LIST_DISCOVERY_PRE,
            *CONFIGURED_APPLICATIONS_EXEC,
        ],
        "label": "CONFIGURED_APPLICATIONS_COMPLETE",
    },
    "SEARCH": {
        "pipeline": [
            *SOFTWARE_LIST_DISCOVERY_PRE,
            *SELECT_APPLICATIONS_PRE,
            *SEARCH_EXEC,
            *SHOW_OPERATION_RESULTS_EXEC,
        ],
        "label": "SEARCH_COMPLETE",
    },
    "DOWNLOAD": {
        "pipeline": [
            *SOFTWARE_LIST_DISCOVERY_PRE,
            *SELECT_APPLICATIONS_PRE,
            *DOWNLOAD_PATH_PRE,
            *DOWNLOAD_EXEC,
            *SHOW_OPERATION_RESULTS_EXEC,
        ],
        "label": "DOWNLOAD_COMPLETE",
    },
    "FOLDER": {
        "pipeline": [
            *DOWNLOAD_PATH_PRE,
            *FOLDER_EXEC,
        ],
        "label": "FOLDER_COMPLETE",
    },
    "INSTALL": {
        "pipeline": [
            *SOFTWARE_LIST_DISCOVERY_PRE,
            *SELECT_APPLICATIONS_PRE,
            *INSTALL_EXEC,
            *SHOW_OPERATION_RESULTS_EXEC,
        ],
        "label": "INSTALL_COMPLETE",
    },
    "SHOW_CONFIG_DOC": {
        "pipeline": [
            *SHOW_CONFIG_DOC_EXEC,
        ],
        "label": "DONE",
    },
}
