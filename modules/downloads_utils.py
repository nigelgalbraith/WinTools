
#!/usr/bin/env python3
"""
downloads_utils.py

Windows Package Manager information and application utilities.
"""

from __future__ import annotations

from typing import Any, Dict, List

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------

WINGET_COMMAND = "winget.exe"


# ---------------------------------------------------------------------
# STATUS FUNCTIONS
# ---------------------------------------------------------------------

def get_downloads_status(
    version: str,
    software_list_location: str,
    software_lists: List[str],
    download_path: str,
    install: bool,
    silent_install: bool,
) -> Dict[str, Any]:
    """Return download status from previously retrieved information."""
    return {
        "WinGet version": version,
        "Software list folder": software_list_location,
        "Available software lists": len(software_lists),
        "Download folder": download_path,
        "Installation enabled": install,
        "Silent installation": silent_install,
    }


# ---------------------------------------------------------------------
# WINGET INFORMATION FUNCTIONS
# ---------------------------------------------------------------------

def get_winget_version() -> str:
    """Return the installed WinGet version."""
    command = [
        WINGET_COMMAND,
        "--version",
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError("Unable to retrieve WinGet version.")
    return result.stdout.strip()


def get_installed_applications() -> str:
    """Return installed application information from WinGet."""
    command = [
        WINGET_COMMAND,
        "list",
        "--accept-source-agreements",
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError("Unable to retrieve installed applications.")
    return result.stdout.strip()


# ---------------------------------------------------------------------
# APPLICATION FUNCTIONS
# ---------------------------------------------------------------------

def search_applications(
    applications: str | List[str],
    source: str,
) -> list:
    """Search WinGet for the selected applications."""
    applications = [applications] if isinstance(applications, str) else applications
    results = []
    for application in applications:
        command = [
            WINGET_COMMAND,
            "search",
            "--id",
            application,
            "--exact",
            "--accept-source-agreements",
            "--source",
            source,
        ]
        results.append(run_cmd(command, check=False))
    return results


def download_applications(
    applications: str | List[str],
    destination: str,
    source: str,
) -> list:
    """Download the selected applications using WinGet."""
    applications = [applications] if isinstance(applications, str) else applications
    results = []
    for application in applications:
        command = [
            WINGET_COMMAND,
            "download",
            "--id",
            application,
            "--exact",
            "--accept-source-agreements",
            "--accept-package-agreements",
            "--source",
            source,
            "--download-directory",
            destination,
        ]
        results.append(run_cmd(command, check=False))
    return results


def install_applications(
    applications: str | List[str],
    silent: bool,
    source: str,
) -> list:
    """Install the selected applications using WinGet."""
    applications = [applications] if isinstance(applications, str) else applications
    results = []
    for application in applications:
        command = [
            WINGET_COMMAND,
            "install",
            "--id",
            application,
            "--exact",
            "--no-upgrade",
            "--accept-source-agreements",
            "--accept-package-agreements",
            "--source",
            source,
        ]
        if silent:
            command.extend([
                "--silent",
                "--disable-interactivity",
            ])
        results.append(run_cmd(command, check=False))
    return results


# ---------------------------------------------------------------------
# APPLICATION RESULT FUNCTIONS
# ---------------------------------------------------------------------

def get_application_results(
    applications: str | List[str],
    results: list,
    operation: str,
    success_label: str,
) -> List[Dict[str, Any]]:
    """Return application operation results from completed commands."""
    applications = [applications] if isinstance(applications, str) else applications
    if len(applications) != len(results):
        raise ValueError("Application and command result counts do not match.")
    rows = []
    for application, result in zip(applications, results):
        exit_code = result.returncode if result is not None else None
        rows.append({
            "Application": application,
            "Operation": operation,
            "Result": success_label if exit_code == 0 else "Failed",
            "ExitCode": exit_code,
        })
    return rows
