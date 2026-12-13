
#!/usr/bin/env python3
"""
system_utils.py
"""

import ctypes
import os
import subprocess
from typing import List


# ---------------------------------------------------------------------
# ADMINISTRATOR FUNCTIONS
# ---------------------------------------------------------------------

def test_administrator() -> bool:
    """Return True if the current process has administrator privileges."""
    return bool(ctypes.windll.shell32.IsUserAnAdmin())


def restart_loader_elevated(cmd: List[str]) -> None:
    """Restart the loader with administrator privileges."""
    executable = cmd[0]
    arguments = subprocess.list2cmdline(cmd[1:])
    result = ctypes.windll.shell32.ShellExecuteW(
        None,
        "runas",
        executable,
        arguments,
        os.getcwd(),
        1,
    )
    if result <= 32:
        raise RuntimeError(
            f"Administrator elevation failed: {result}"
        )


# ---------------------------------------------------------------------
# SYSTEM OPERATIONS
# ---------------------------------------------------------------------

def expand_path(path):
    """Expand environment variables and home directory references."""
    expanded = os.path.expandvars(str(path))
    expanded = os.path.expanduser(expanded)
    return expanded

def run_cmd(
    cmd: List[str],
    *,
    check: bool = True,
    timeout: int | float | None = None
) -> subprocess.CompletedProcess | None:
    """Run a system command, print output, and return CompletedProcess (or None on failure)."""
    print(f"[CMD] {' '.join(cmd)}")
    try:
        result = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            check=False,
            timeout=timeout,
        )
        stdout = (result.stdout or "").strip()
        stderr = (result.stderr or "").strip()
        if stdout:
            print(stdout)
        if stderr:
            print(stderr)
        if check and result.returncode != 0:
            print(f"[ERROR] Command exited with code {result.returncode}")
            return None
        return result
    except subprocess.TimeoutExpired as e:
        print(f"[ERROR] Command timed out: {' '.join(cmd)}")
        return None
    except Exception as e:
        print(f"[ERROR] Unexpected failure: {e}")
        return None


# ---------------------------------------------------------------------
# SYSTEM SETTINGS FUNCTIONS
# ---------------------------------------------------------------------

def open_system_settings(uri: str) -> None:
    """Open the specified Windows system settings page."""
    os.startfile(uri)


def run_batch_file(path: str) -> subprocess.CompletedProcess | None:
    """Execute the specified Windows batch file."""
    return run_cmd([
        "cmd.exe",
        "/c",
        path,
    ])
