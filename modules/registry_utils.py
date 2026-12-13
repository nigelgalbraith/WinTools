
#!/usr/bin/env python3
"""
registry_utils.py

Windows registry information, modification, validation and restoration utilities.
"""

from __future__ import annotations

import winreg

from typing import Any, Dict, List


# ---------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------

REGISTRY_HIVES = {
    "HKLM": winreg.HKEY_LOCAL_MACHINE,
    "HKCU": winreg.HKEY_CURRENT_USER,
    "HKCR": winreg.HKEY_CLASSES_ROOT,
    "HKU": winreg.HKEY_USERS,
    "HKCC": winreg.HKEY_CURRENT_CONFIG,
}

REGISTRY_TYPES = {
    "DWord": winreg.REG_DWORD,
    "QWord": winreg.REG_QWORD,
    "Binary": winreg.REG_BINARY,
    "MultiString": winreg.REG_MULTI_SZ,
    "String": winreg.REG_SZ,
    "ExpandString": winreg.REG_EXPAND_SZ,
}

REGISTRY_TYPE_NAMES = {
    value: name
    for name, value in REGISTRY_TYPES.items()
}


# ---------------------------------------------------------------------
# PATH FUNCTIONS
# ---------------------------------------------------------------------

def resolve_registry_path(path: str) -> tuple:
    """Resolve a registry path into its hive and subkey."""
    if not isinstance(path, str) or not path.strip():
        raise ValueError("Registry path cannot be empty.")
    hive, separator, subkey = path.partition(":\\")
    hive = hive.upper()
    if not separator or hive not in REGISTRY_HIVES:
        raise ValueError(f"Unsupported registry path: {path}")
    if not subkey.strip():
        raise ValueError(f"Registry subkey cannot be empty: {path}")
    return REGISTRY_HIVES[hive], subkey


# ---------------------------------------------------------------------
# REGISTRY INFORMATION FUNCTIONS
# ---------------------------------------------------------------------

def get_registry_properties(path: str) -> Dict[str, Any] | None:
    """Return all values from a registry key, or None if the key is missing."""
    hive, subkey = resolve_registry_path(path)
    try:
        key = winreg.OpenKey(hive, subkey, 0, winreg.KEY_READ)
    except FileNotFoundError:
        return None
    properties = {}
    with key:
        _, count, _ = winreg.QueryInfoKey(key)
        for index in range(count):
            name, value, value_type = winreg.EnumValue(key, index)
            if value_type == winreg.REG_BINARY:
                value = list(value)
            properties[name] = value
    return properties


def get_registry_snapshot(
    path: str,
    properties: List[str],
) -> List[Dict[str, Any]]:
    """Return registry values, types and presence information."""
    hive, subkey = resolve_registry_path(path)
    snapshot = []
    try:
        key = winreg.OpenKey(hive, subkey, 0, winreg.KEY_READ)
    except FileNotFoundError:
        for name in properties:
            snapshot.append({
                "Path": path,
                "Name": name,
                "KeyPresent": False,
                "Present": False,
                "Value": None,
                "Type": None,
            })
        return snapshot
    with key:
        for name in properties:
            try:
                value, value_type = winreg.QueryValueEx(key, name)
            except FileNotFoundError:
                present = False
                value = None
                kind = None
            else:
                present = True
                kind = REGISTRY_TYPE_NAMES.get(value_type)
                if kind is None:
                    raise ValueError(f"Unsupported registry value type: {value_type}")
                if value_type == winreg.REG_BINARY:
                    value = list(value)
            snapshot.append({
                "Path": path,
                "Name": name,
                "KeyPresent": True,
                "Present": present,
                "Value": value,
                "Type": kind,
            })
    return snapshot


def get_registry_configuration(
    registry_properties: Dict[str, List[str]],
) -> List[Dict[str, Any]]:
    """Return snapshots for the supplied registry keys and properties."""
    snapshot = []
    for path, properties in registry_properties.items():
        snapshot.extend(get_registry_snapshot(path, properties))
    return snapshot


# ---------------------------------------------------------------------
# REGISTRY VALUE FUNCTIONS
# ---------------------------------------------------------------------

def convert_registry_value(
    value: Any,
    value_type: str,
) -> Any:
    """Convert a value into the required native registry type."""
    if value_type == "DWord":
        number = int(value)
        if not -(2 ** 31) <= number < 2 ** 32:
            raise ValueError(f"Invalid DWord value: {value}")
        return number & 0xFFFFFFFF
    if value_type == "QWord":
        number = int(value)
        if not -(2 ** 63) <= number < 2 ** 64:
            raise ValueError(f"Invalid QWord value: {value}")
        return number & 0xFFFFFFFFFFFFFFFF
    if value_type == "Binary":
        if not isinstance(value, (bytes, bytearray, list, tuple)):
            raise ValueError("Binary registry value must contain bytes.")
        return bytes(value)
    if value_type == "MultiString":
        if not isinstance(value, (list, tuple)):
            raise ValueError("MultiString registry value must be a list.")
        if not all(isinstance(item, str) for item in value):
            raise ValueError("MultiString registry values must contain strings.")
        return list(value)
    if value_type in ("String", "ExpandString"):
        if value is None:
            raise ValueError("Registry string value cannot be null.")
        return str(value)
    raise ValueError(f"Unsupported registry value type: {value_type}")


def set_registry_value(
    path: str,
    name: str,
    value: Any,
    value_type: str,
) -> None:
    """Create or update the specified registry value."""
    hive, subkey = resolve_registry_path(path)
    converted = convert_registry_value(value, value_type)
    kind = REGISTRY_TYPES[value_type]
    with winreg.CreateKeyEx(hive, subkey, 0, winreg.KEY_SET_VALUE) as key:
        winreg.SetValueEx(key, name, 0, kind, converted)


def remove_registry_properties(
    path: str,
    properties: List[str],
) -> None:
    """Remove the specified registry values without deleting the registry key."""
    hive, subkey = resolve_registry_path(path)
    try:
        key = winreg.OpenKey(hive, subkey, 0, winreg.KEY_SET_VALUE)
    except FileNotFoundError:
        return
    with key:
        for name in properties:
            try:
                winreg.DeleteValue(key, name)
            except FileNotFoundError:
                continue


# ---------------------------------------------------------------------
# REGISTRY VALIDATION FUNCTIONS
# ---------------------------------------------------------------------

def test_registry_properties_removed(
    snapshot: List[Dict[str, Any]],
) -> bool:
    """Verify that the supplied registry snapshot contains no present values."""
    for entry in snapshot:
        if entry["Present"]:
            raise ValueError(
                f"Registry property still exists: {entry['Path']}\\{entry['Name']}"
            )
    return True


def test_registry_snapshot_structure(
    snapshot: List[Dict[str, Any]],
    registry_properties: Dict[str, List[str]],
) -> List[Dict[str, Any]]:
    """Validate registry snapshot structure and permitted registry properties."""
    if not isinstance(snapshot, list):
        raise ValueError("Registry snapshot must be a list.")
    expected = {
        (path.casefold(), name.casefold())
        for path, properties in registry_properties.items()
        for name in properties
    }
    seen = set()
    for entry in snapshot:
        if not isinstance(entry, dict):
            raise ValueError("Invalid registry snapshot entry.")
        path = entry.get("Path")
        name = entry.get("Name")
        present = entry.get("Present")
        if not isinstance(path, str) or not path.strip():
            raise ValueError("Invalid registry snapshot path.")
        if not isinstance(name, str) or not name.strip():
            raise ValueError("Invalid registry snapshot name.")
        if not isinstance(present, bool):
            raise ValueError("Invalid registry snapshot presence value.")
        resolve_registry_path(path)
        identity = (path.casefold(), name.casefold())
        if identity in seen:
            raise ValueError(f"Duplicate registry snapshot entry: {path}\\{name}")
        if identity not in expected:
            raise ValueError(f"Unexpected registry snapshot entry: {path}\\{name}")
        seen.add(identity)
        if present:
            if "Value" not in entry or "Type" not in entry:
                raise ValueError(f"Incomplete registry snapshot entry: {path}\\{name}")
            convert_registry_value(entry["Value"], entry["Type"])
    if seen != expected:
        raise ValueError("Registry snapshot does not contain all required properties.")
    return snapshot


def test_registry_snapshot(
    expected: List[Dict[str, Any]],
    actual: List[Dict[str, Any]],
) -> bool:
    """Compare expected and actual registry snapshots."""
    actual_entries = {
        (entry["Path"].casefold(), entry["Name"].casefold()): entry
        for entry in actual
    }
    if len(expected) != len(actual) or len(actual_entries) != len(actual):
        raise ValueError("Registry snapshot count mismatch.")
    for entry in expected:
        identity = (
            entry["Path"].casefold(),
            entry["Name"].casefold(),
        )
        current = actual_entries.get(identity)
        if current is None:
            raise ValueError(f"Registry snapshot entry missing: {entry['Name']}")
        if current["Present"] != entry["Present"]:
            raise ValueError(f"Registry property presence mismatch: {entry['Name']}")
        if not entry["Present"]:
            continue
        if current["Type"] != entry["Type"]:
            raise ValueError(f"Registry property type mismatch: {entry['Name']}")
        expected_value = convert_registry_value(
            entry["Value"],
            entry["Type"],
        )
        actual_value = convert_registry_value(
            current["Value"],
            current["Type"],
        )
        if expected_value != actual_value:
            raise ValueError(f"Registry property value mismatch: {entry['Name']}")
    return True


# ---------------------------------------------------------------------
# REGISTRY RESTORATION FUNCTIONS
# ---------------------------------------------------------------------

def restore_registry_snapshot(
    snapshot: List[Dict[str, Any]],
) -> None:
    """Restore previously validated registry snapshot entries."""
    for entry in snapshot:
        if entry["Present"]:
            set_registry_value(
                entry["Path"],
                entry["Name"],
                entry["Value"],
                entry["Type"],
            )
        else:
            remove_registry_properties(
                entry["Path"],
                [entry["Name"]],
            )
