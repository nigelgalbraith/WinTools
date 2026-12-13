
#!/usr/bin/env python3
"""
service_utils.py

Windows service configuration and validation utilities.
"""

from __future__ import annotations

from typing import Any, Dict

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# SERVICE COMMAND FUNCTIONS
# ---------------------------------------------------------------------

def run_service_command(
    script: str,
) -> str:
    """Execute a PowerShell service command and return its output."""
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
        raise RuntimeError("Service command failed.")
    return result.stdout.strip()


# ---------------------------------------------------------------------
# SERVICE STATUS FUNCTIONS
# ---------------------------------------------------------------------

def get_service_status(name: str) -> str:
    """Return the current service status."""
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"(Get-Service -Name '{name}').Status.ToString()"
    )
    return run_service_command(script)


def get_service_startup_status(name: str) -> str:
    """Return the current service startup type."""
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"(Get-Service -Name '{name}').StartType.ToString()"
    )
    return run_service_command(script)


def assert_service_status(
    name: str,
    actual_status: str,
    expected_status: str,
) -> bool:
    """Verify that a service has the expected status."""
    if actual_status != expected_status:
        raise ValueError(f"Service {name} is not {expected_status}.")
    return True


def wait_for_service_status(
    name: str,
    status: str,
    timeout: int,
) -> bool:
    """Wait until a service reaches the requested status."""
    if status not in ("Running", "Stopped"):
        raise ValueError(f"Unsupported service status: {status}")
    if type(timeout) is not int or timeout <= 0:
        raise ValueError("Service timeout must be a positive integer.")
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"$service = Get-Service -Name '{name}'; "
        "$service.WaitForStatus("
        f"[System.ServiceProcess.ServiceControllerStatus]'{status}', "
        f"[TimeSpan]::FromSeconds({timeout}))"
    )
    run_service_command(script)
    return True


# ---------------------------------------------------------------------
# SERVICE CONTROL FUNCTIONS
# ---------------------------------------------------------------------

def start_service(name: str) -> bool:
    """Start the specified Windows service."""
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"Start-Service -Name '{name}'"
    )
    run_service_command(script)
    return True


def stop_service(name: str) -> bool:
    """Stop the specified Windows service."""
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"Stop-Service -Name '{name}'"
    )
    run_service_command(script)
    return True


def restart_service(name: str) -> bool:
    """Restart the specified Windows service."""
    for quote in ("'", "\u2018", "\u2019", "\u201a", "\u201b"):
        name = name.replace(quote, quote * 2)
    script = (
        "$ErrorActionPreference = 'Stop'; "
        f"Restart-Service -Name '{name}'"
    )
    run_service_command(script)
    return True


def set_service_startup(
    name: str,
    startup_type: str,
) -> bool:
    """Set the startup type of the specified Windows service."""
    startup_modes = {
        "Automatic": "auto",
        "AutomaticDelayedStart": "delayed-auto",
        "Manual": "demand",
        "Disabled": "disabled",
        "auto": "auto",
        "delayed-auto": "delayed-auto",
        "demand": "demand",
        "disabled": "disabled",
    }
    if startup_type not in startup_modes:
        raise ValueError(f"Unsupported service startup type: {startup_type}")
    command = [
        "sc.exe",
        "config",
        name,
        "start=",
        startup_modes[startup_type],
    ]
    result = run_cmd(command)
    if result is None:
        raise RuntimeError(
            f"Service startup configuration failed: {name}"
        )
    return True


# ---------------------------------------------------------------------
# SERVICE CONFIGURATION FUNCTIONS
# ---------------------------------------------------------------------

def get_service_configuration(
    name: str,
    computer_name: str,
    status: str,
    registry: Dict[str, Any],
    require_stable: bool = True,
) -> Dict[str, Any]:
    """Return service configuration from previously retrieved information."""
    if require_stable and status not in ("Running", "Stopped"):
        raise ValueError(f"Service is not in a stable state: {name}")
    if not isinstance(registry, dict):
        raise ValueError(f"Service registry configuration unavailable: {name}")
    start = registry.get("Start")
    delayed = registry.get("DelayedAutoStart", 0)
    if type(start) is not int or start not in (2, 3, 4):
        raise ValueError(f"Unsupported service startup type: {name}")
    if type(delayed) is not int or delayed not in (0, 1):
        raise ValueError(f"Unsupported delayed startup value: {name}")
    return {
        "Computer": computer_name,
        "ServiceName": name,
        "Start": start,
        "Delayed": delayed,
        "Running": status == "Running",
        "Status": status,
    }


def get_service_startup_mode(
    start: int,
    delayed: int,
) -> str:
    """Return the service control startup mode."""
    if start == 2:
        return "delayed-auto" if delayed == 1 else "auto"
    if start == 3:
        return "demand"
    if start == 4:
        return "disabled"
    raise ValueError(f"Unsupported service startup mode: {start}")


# ---------------------------------------------------------------------
# SERVICE VALIDATION FUNCTIONS
# ---------------------------------------------------------------------

def test_service_configuration(
    configuration: Dict[str, Any],
    name: str,
    computer_name: str,
) -> Dict[str, Any]:
    """Validate a saved service configuration."""
    if not isinstance(configuration, dict):
        raise ValueError("Invalid saved service configuration.")
    computer = configuration.get("Computer")
    service_name = configuration.get("ServiceName")
    if not isinstance(computer, str):
        raise ValueError("Invalid configuration computer name.")
    if computer.casefold() != computer_name.casefold():
        raise ValueError("Service configuration belongs to another computer.")
    if not isinstance(service_name, str):
        raise ValueError("Invalid configuration service name.")
    if service_name.casefold() != name.casefold():
        raise ValueError("Configuration belongs to another service.")
    start = configuration.get("Start")
    delayed = configuration.get("Delayed")
    running = configuration.get("Running")
    if type(start) is not int or start not in (2, 3, 4):
        raise ValueError("Invalid saved service startup type.")
    if type(delayed) is not int or delayed not in (0, 1):
        raise ValueError("Invalid saved delayed startup value.")
    if not isinstance(running, bool):
        raise ValueError("Invalid saved service running status.")
    return configuration


def compare_service_configurations(
    expected: Dict[str, Any],
    actual: Dict[str, Any],
) -> bool:
    """Compare expected and actual service configurations."""
    if not isinstance(expected, dict) or not isinstance(actual, dict):
        return False
    return (
        expected["Computer"].casefold() == actual["Computer"].casefold()
        and expected["ServiceName"].casefold() == actual["ServiceName"].casefold()
        and expected["Start"] == actual["Start"]
        and expected["Running"] == actual["Running"]
        and (
            expected["Start"] != 2
            or expected["Delayed"] == actual["Delayed"]
        )
    )


def verify_service_configuration(
    expected: Dict[str, Any],
    actual: Dict[str, Any],
) -> bool:
    """Verify that the restored service configuration matches the backup."""
    if not compare_service_configurations(expected, actual):
        raise ValueError(
            f"Service configuration verification failed: {expected['ServiceName']}"
        )
    return True
