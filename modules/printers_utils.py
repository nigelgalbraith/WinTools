
#!/usr/bin/env python3
"""
printers_utils.py

Windows printer information, queue management and configuration utilities.
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any, Dict, List

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# PRINTER COMMAND FUNCTIONS
# ---------------------------------------------------------------------

def run_printer_command(
    script: str,
    check: bool = True,
):
    """Execute a PowerShell printer command."""
    command = [
        "powershell.exe",
        "-NoLogo",
        "-NoProfile",
        "-NonInteractive",
        "-Command",
        script,
    ]
    result = run_cmd(command, check=check)
    if check and result is None:
        raise RuntimeError("Printer command failed.")
    return result


# ---------------------------------------------------------------------
# PRINTER INFORMATION FUNCTIONS
# ---------------------------------------------------------------------

def get_printers() -> List[Dict[str, Any]]:
    """Return installed printers."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "ConvertTo-Json -InputObject @(Get-Printer) -Depth 10 -Compress"
    )
    result = run_printer_command(script)
    return json.loads(result.stdout.strip())


def get_printer_drivers() -> List[Dict[str, Any]]:
    """Return installed printer drivers."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "ConvertTo-Json -InputObject @(Get-PrinterDriver) -Depth 10 -Compress"
    )
    result = run_printer_command(script)
    return json.loads(result.stdout.strip())


def get_printer_names(
    printers: List[Dict[str, Any]],
) -> List[str]:
    """Return printer names for selection."""
    return sorted(
        [printer["Name"] for printer in printers],
        key=str.casefold,
    )


def get_selected_printers(
    printers: List[Dict[str, Any]],
    selected_names: str | List[str],
) -> List[Dict[str, Any]]:
    """Return printer records matching the selected printer names."""
    selected_names = (
        [selected_names]
        if isinstance(selected_names, str)
        else selected_names
    )
    names = {name.casefold() for name in selected_names}
    return [
        printer
        for printer in printers
        if printer["Name"].casefold() in names
    ]


def get_selected_printer_drivers(
    printers: List[Dict[str, Any]],
    drivers: List[Dict[str, Any]],
) -> List[Dict[str, Any]]:
    """Return drivers associated with the supplied printers."""
    driver_names = {
        printer["DriverName"].casefold()
        for printer in printers
    }
    selected = [
        driver
        for driver in drivers
        if driver["Name"].casefold() in driver_names
    ]
    return sorted(
        selected,
        key=lambda driver: driver["Name"].casefold(),
    )


def get_unused_printer_drivers(
    printers: List[Dict[str, Any]],
    drivers: List[Dict[str, Any]],
) -> List[str]:
    """Return names of drivers not associated with installed printers."""
    used_drivers = {
        printer["DriverName"].casefold()
        for printer in printers
    }
    return [
        driver["Name"]
        for driver in drivers
        if driver["Name"].casefold() not in used_drivers
    ]


# ---------------------------------------------------------------------
# STATUS FUNCTIONS
# ---------------------------------------------------------------------

def get_printer_status(
    service_status: str,
    startup_status: str,
    printers: List[Dict[str, Any]] | None,
    drivers: List[Dict[str, Any]] | None,
    files: List[Path],
    queue_backups: List[Dict[str, Any]],
    configuration_backups: List[Dict[str, Any]],
    backup_path: str,
) -> Dict[str, Any]:
    """Return printer status from previously retrieved information."""
    running = service_status == "Running"
    return {
        "Spooler status": service_status,
        "Startup type": startup_status,
        "Installed printers": len(printers) if running and printers is not None else "Unavailable",
        "Installed drivers": len(drivers) if running and drivers is not None else "Unavailable",
        "Spool files": len(files),
        "Queue backups": len(queue_backups),
        "Configuration backups": len(configuration_backups),
        "Backup folder": backup_path,
    }


# ---------------------------------------------------------------------
# PRINT JOB FUNCTIONS
# ---------------------------------------------------------------------

def get_print_jobs(
    printers: List[Dict[str, Any]],
) -> List[Dict[str, Any]]:
    """Return pending print jobs for the supplied printers."""
    jobs = []
    for printer in printers:
        name = printer["Name"]
        for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
            name = name.replace(quote, quote * 2)
        script = (
            "$ErrorActionPreference = 'Stop'; "
            "ConvertTo-Json -InputObject "
            f"@(Get-PrintJob -PrinterName '{name}') "
            "-Depth 10 -Compress"
        )
        result = run_printer_command(script)
        jobs.extend(json.loads(result.stdout.strip()))
    return jobs


def remove_print_jobs(
    jobs: List[Dict[str, Any]],
) -> list:
    """Remove the supplied print jobs."""
    for job in jobs:
        if type(job["ID"]) is not int or job["ID"] < 0:
            raise ValueError("Invalid print job ID.")
    results = []
    for job in jobs:
        name = job["PrinterName"]
        job_id = job["ID"]
        for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
            name = name.replace(quote, quote * 2)
        script = (
            "$ErrorActionPreference = 'Stop'; "
            "Remove-PrintJob "
            f"-PrinterName '{name}' "
            f"-ID {job_id} "
            "-Confirm:$false"
        )
        result = run_printer_command(script)
        results.append(result)
    return results


def verify_print_queue_empty(
    jobs: List[Dict[str, Any]],
) -> bool:
    """Verify that no pending print jobs remain."""
    if not isinstance(jobs, list):
        raise ValueError("Print job information unavailable.")
    if jobs:
        raise ValueError("Pending print jobs remain.")
    return True


# ---------------------------------------------------------------------
# PRINT QUEUE FUNCTIONS
# ---------------------------------------------------------------------

def verify_spool_queue_empty(
    files: List[Path],
) -> bool:
    """Verify that no spool files remain."""
    if not isinstance(files, list):
        raise ValueError("Spool file information unavailable.")
    if files:
        raise ValueError("Spool files remain.")
    return True


# ---------------------------------------------------------------------
# PRINTER CONFIGURATION FUNCTIONS
# ---------------------------------------------------------------------

def backup_printer_configuration(
    printbrm_path: str,
    backup_path: str,
) -> str:
    """Back up printer configuration using PrintBrm."""
    command = [
        printbrm_path,
        "-B",
        "-F",
        backup_path,
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError("Printer configuration backup failed.")
    return backup_path


def restore_printer_configuration(
    printbrm_path: str,
    backup_path: str,
) -> bool:
    """Restore printer configuration using PrintBrm."""
    command = [
        printbrm_path,
        "-R",
        "-F",
        backup_path,
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError("Printer configuration restore failed.")
    return True


# ---------------------------------------------------------------------
# PRINTER REMOVAL FUNCTIONS
# ---------------------------------------------------------------------

def remove_printers(
    printers: List[Dict[str, Any]],
) -> list:
    """Remove the supplied printers."""
    results = []
    for printer in printers:
        name = printer["Name"]
        for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
            name = name.replace(quote, quote * 2)
        script = (
            "$ErrorActionPreference = 'Stop'; "
            "Remove-Printer "
            f"-Name '{name}' "
            "-Confirm:$false"
        )
        result = run_printer_command(script)
        results.append(result)
    return results


def verify_removed_printers(
    printers: List[Dict[str, Any]],
    removed_names: str | List[str],
) -> bool:
    """Verify that the specified printers are no longer installed."""
    if not isinstance(printers, list):
        raise ValueError("Installed printer information unavailable.")
    remaining = get_selected_printers(
        printers,
        removed_names,
    )
    if remaining:
        names = get_printer_names(remaining)
        raise ValueError(
            f"Printers remain installed: {', '.join(names)}"
        )
    return True


# ---------------------------------------------------------------------
# PRINTER DRIVER REMOVAL FUNCTIONS
# ---------------------------------------------------------------------

def remove_printer_drivers(
    drivers: List[str],
) -> list:
    """Remove the supplied printer drivers."""
    results = []
    for name in drivers:
        for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
            name = name.replace(quote, quote * 2)
        script = (
            "$ErrorActionPreference = 'Stop'; "
            "Remove-PrinterDriver "
            f"-Name '{name}' "
            "-Confirm:$false"
        )
        result = run_printer_command(
            script,
            False,
        )
        results.append(result)
    return results
