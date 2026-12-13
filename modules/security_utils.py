
#!/usr/bin/env python3
"""
security_utils.py

Windows security status and configuration utilities.
"""

from __future__ import annotations

import json
from typing import Any, Dict, List

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# SECURITY COMMAND FUNCTIONS
# ---------------------------------------------------------------------

def run_security_command(script: str) -> str:
    """Execute a PowerShell security command and return its output."""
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
        raise RuntimeError("Security command failed.")
    return result.stdout.strip()


# ---------------------------------------------------------------------
# DEFENDER INFORMATION FUNCTIONS
# ---------------------------------------------------------------------

def get_defender_preferences() -> Dict[str, Any]:
    """Return Microsoft Defender preferences."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "Get-MpPreference | ConvertTo-Json -Depth 10 -Compress"
    )
    return json.loads(run_security_command(script))


def get_defender_computer_status() -> Dict[str, Any]:
    """Return Microsoft Defender computer status."""
    script = (
        "$ErrorActionPreference = 'Stop'; "
        "Get-MpComputerStatus | ConvertTo-Json -Depth 10 -Compress"
    )
    return json.loads(run_security_command(script))


# ---------------------------------------------------------------------
# STATUS FUNCTIONS
# ---------------------------------------------------------------------

def get_defender_status(
    preferences: Dict[str, Any],
    status: Dict[str, Any],
) -> Dict[str, Any]:
    """Return formatted Microsoft Defender status."""
    maps_states = {
        "0": "Disabled",
        "1": "Basic",
        "2": "Advanced",
    }
    sample_states = {
        "0": "Prompt",
        "1": "Send safe samples",
        "2": "Never send",
        "3": "Send all samples",
    }
    pua_states = {
        "0": "Disabled",
        "1": "Enabled",
        "2": "Audit mode",
    }
    return {
        "AntivirusEnabled": status.get("AntivirusEnabled"),
        "AntivirusService": status.get("AMServiceEnabled"),
        "RealtimeProtection": status.get("RealTimeProtectionEnabled"),
        "BehaviorMonitoring": status.get("BehaviorMonitorEnabled"),
        "IOAVProtection": status.get("IoavProtectionEnabled"),
        "ScriptScanningPreference": (
            not preferences["DisableScriptScanning"]
            if preferences.get("DisableScriptScanning") is not None
            else "Unknown"
        ),
        "BlockAtFirstSeenPreference": (
            not preferences["DisableBlockAtFirstSeen"]
            if preferences.get("DisableBlockAtFirstSeen") is not None
            else "Unknown"
        ),
        "ArchiveScanningPreference": (
            not preferences["DisableArchiveScanning"]
            if preferences.get("DisableArchiveScanning") is not None
            else "Unknown"
        ),
        "TamperProtection": status.get("IsTamperProtected"),
        "MAPSReporting": maps_states.get(
            str(preferences.get("MAPSReporting")),
            "Unknown",
        ),
        "SampleSubmission": sample_states.get(
            str(preferences.get("SubmitSamplesConsent")),
            "Unknown",
        ),
        "PUAProtection": pua_states.get(
            str(preferences.get("PUAProtection")),
            "Unknown",
        ),
        "SignatureVersion": status.get("AntivirusSignatureVersion"),
        "SignatureLastUpdated": status.get("AntivirusSignatureLastUpdated"),
        "SignaturesOutOfDate": status.get("DefenderSignaturesOutOfDate"),
    }


def get_smartscreen_status(
    windows: Dict[str, Any] | None,
    edge: Dict[str, Any] | None,
) -> Dict[str, Any]:
    """Return Windows and Edge SmartScreen policy status."""
    windows = windows or {}
    edge = edge or {}
    return {
        "WindowsSmartScreen": windows.get("EnableSmartScreen"),
        "EdgeSmartScreen": edge.get("SmartScreenEnabled"),
        "EdgePUABlocking": edge.get("SmartScreenPuaEnabled"),
    }


def get_security_menu_status(
    defender: Dict[str, Any],
    windows: Dict[str, Any] | None,
    edge: Dict[str, Any] | None,
    backups: List[Dict[str, Any]],
    backup_path: str,
) -> Dict[str, Any]:
    """Return security status and backup information."""
    windows = windows or {}
    edge = edge or {}
    return {
        "Antivirus": defender.get("AntivirusEnabled"),
        "Real-time": defender.get("RealTimeProtectionEnabled"),
        "Behaviour monitoring": defender.get("BehaviorMonitorEnabled"),
        "IOAV protection": defender.get("IoavProtectionEnabled"),
        "Tamper protection": defender.get("IsTamperProtected"),
        "Windows SmartScreen policy": windows.get("EnableSmartScreen"),
        "Edge SmartScreen policy": edge.get("SmartScreenEnabled"),
        "Edge PUA policy": edge.get("SmartScreenPuaEnabled"),
        "Backups found": len(backups),
        "Backup folder": backup_path,
    }


# ---------------------------------------------------------------------
# SECURITY CONFIGURATION FUNCTIONS
# ---------------------------------------------------------------------

def get_security_configuration(
    preferences: Dict[str, Any],
    status: Dict[str, Any],
    registry: List[Dict[str, Any]],
) -> Dict[str, Any]:
    """Return security configuration from previously retrieved information."""
    return {
        "DefenderPreferences": preferences,
        "DefenderStatus": status,
        "Registry": registry,
    }
