
#!/usr/bin/env python3
"""
windows_updates_utils.py

Windows Update status and configuration utilities.
"""

from __future__ import annotations

import json
from datetime import datetime, timezone
from typing import Any, Dict, List

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# WINDOWS UPDATE COMMAND FUNCTIONS
# ---------------------------------------------------------------------

def run_windows_update_command(script: str) -> str:
    """Execute a PowerShell Windows Update information command."""
    command = [
        "powershell.exe",
        "-NoLogo",
        "-NoProfile",
        "-NonInteractive",
        "-Command",
        script,
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError("Windows Update command failed.")
    return result.stdout.strip()


# ---------------------------------------------------------------------
# WINDOWS INFORMATION FUNCTIONS
# ---------------------------------------------------------------------

def get_windows_build(
    version: Dict[str, Any] | None,
) -> Dict[str, Any]:
    """Return Windows build information."""
    if version is None:
        raise RuntimeError("Windows build information unavailable.")
    return {
        "ProductName": version.get("ProductName"),
        "EditionID": version.get("EditionID"),
        "DisplayVersion": version.get("DisplayVersion"),
        "CurrentBuild": version.get("CurrentBuild"),
        "UBR": version.get("UBR"),
        "BuildLabEx": version.get("BuildLabEx"),
        "InstallationType": version.get("InstallationType"),
    }


def get_execution_policies() -> List[Dict[str, Any]]:
    """Return PowerShell execution policies for all scopes."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "ConvertTo-Json -InputObject "
        "@(Get-ExecutionPolicy -List | "
        "Select-Object Scope, ExecutionPolicy) "
        "-Depth 10 -Compress"
    )
    return json.loads(run_windows_update_command(script))


def get_effective_execution_policy() -> str:
    """Return the effective PowerShell execution policy."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "Get-ExecutionPolicy"
    )
    return run_windows_update_command(script)


# ---------------------------------------------------------------------
# STATUS FUNCTIONS
# ---------------------------------------------------------------------

def get_windows_update_status(
    ux: Dict[str, Any] | None,
    au: Dict[str, Any] | None,
    service: Dict[str, Any],
    startup_mode: str,
) -> Dict[str, Any]:
    """Return Windows Update status from previously retrieved information."""
    startup_labels = {
        "auto": "Automatic",
        "delayed-auto": "Automatic (Delayed)",
        "demand": "Manual",
        "disabled": "Disabled",
    }
    ux = ux or {}
    au = au or {}
    pause_expiry = ux.get("PauseUpdatesExpiryTime")
    is_paused = False
    if pause_expiry:
        try:
            expiry = datetime.fromisoformat(str(pause_expiry))
            is_paused = expiry.astimezone(timezone.utc) > datetime.now(timezone.utc)
        except ValueError:
            pass
    if au.get("NoAutoUpdate") == 1:
        configuration = "Automatic updates disabled by registry policy"
    elif service["Start"] == 4:
        configuration = "Windows Update service disabled"
    elif is_paused:
        configuration = "Active pause expiry detected"
    else:
        configuration = "No detected pause or disabling override"
    return {
        "Configuration": configuration,
        "FeaturePauseEnd": ux.get("PauseFeatureUpdatesEndTime"),
        "QualityPauseEnd": ux.get("PauseQualityUpdatesEndTime"),
        "PauseExpiry": pause_expiry,
        "MaxPauseDays": ux.get("FlightSettingsMaxPauseDays"),
        "NoAutoUpdate": au.get("NoAutoUpdate"),
        "NoAutoReboot": au.get("NoAutoRebootWithLoggedOnUsers"),
        "ServiceStatus": service["Status"],
        "ServiceStartMode": startup_labels[startup_mode],
    }


def get_windows_update_menu_status(
    status: Dict[str, Any],
    backups: List[Dict[str, Any]],
    backup_path: str,
) -> Dict[str, Any]:
    """Return Windows Update status and backup information for the menu."""
    return {
        "Configuration": status["Configuration"],
        "Service": status["ServiceStatus"],
        "Startup type": status["ServiceStartMode"],
        "Backups found": len(backups),
        "Backup folder": backup_path,
    }


# ---------------------------------------------------------------------
# CONFIGURATION BACKUP FUNCTIONS
# ---------------------------------------------------------------------

def get_windows_update_configuration(
    registry: List[Dict[str, Any]],
    service: Dict[str, Any],
) -> Dict[str, Any]:
    """Return Windows Update configuration from previously retrieved information."""
    return {
        "Registry": registry,
        "Service": service,
    }
