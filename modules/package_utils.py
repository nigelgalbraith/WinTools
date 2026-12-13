
#!/usr/bin/env python3
"""
package_utils.py

Windows package management helpers.
"""

from shutil import which
from typing import List, Union

from modules.system_utils import run_cmd


# ---------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------

def check_package(pkg: str) -> bool:
    """Return True if the required executable is available."""
    return which(pkg) is not None


# ---------------------------------------------------------------------
# DEPENDENCIES
# ---------------------------------------------------------------------

def ensure_dependencies_installed(dependencies):
    """Install missing dependencies and return True if all are available."""
    success = True
    for executable, package in dependencies.items():
        if not check_package(executable):
            if not install_packages(package):
                success = False
            elif not check_package(executable):
                success = False
    return success


# ---------------------------------------------------------------------
# PACKAGE OPERATIONS
# ---------------------------------------------------------------------

def install_packages(packages: Union[str, List[str]]) -> bool:
    """Install one or more Windows packages and return True on success."""
    if not packages:
        return False
    if isinstance(packages, str):
        packages = [packages]
    success = True
    for package in packages:
        result = run_cmd([
            "winget.exe",
            "install",
            "--id",
            package,
            "--exact",
            "--accept-package-agreements",
            "--accept-source-agreements",
        ])
        if result is None:
            success = False
    return success
