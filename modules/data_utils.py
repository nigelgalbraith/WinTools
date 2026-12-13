
#!/usr/bin/env python3
"""
data_utils.py

Helpers for constructing, merging, selecting and comparing data.
"""

from __future__ import annotations

from typing import Any, Dict


# ---------------------------------------------------------------------
# DICTIONARY FUNCTIONS
# ---------------------------------------------------------------------

def build_dict(keys: list[str], values: list[Any]) -> Dict[str, Any]:
    """Construct a dictionary from a list of keys and values."""
    if len(keys) != len(values):
        raise ValueError("Number of keys and values must match.")
    if len(set(keys)) != len(keys):
        raise ValueError("Duplicate dictionary keys.")
    return dict(zip(keys, values))


def merge_dicts(*dictionaries: Dict[str, Any]) -> Dict[str, Any]:
    """Merge dictionaries without modifying the original dictionaries."""
    merged = {}
    for dictionary in dictionaries:
        for key, value in dictionary.items():
            if key in merged:
                raise ValueError(f"Duplicate dictionary key: {key}")
            merged[key] = value
    return merged


def select_dict_keys(
    data: Dict[str, Any],
    keys: list[str] | Dict[str, Any],
    allow_none: bool = False,
) -> Dict[str, Any]:
    """Return selected dictionary keys and validate their values."""
    selected = {}
    for key in keys:
        if key not in data:
            raise ValueError(f"Missing dictionary key: {key}")
        if data[key] is None and not allow_none:
            raise ValueError(f"Unavailable dictionary value: {key}")
        selected[key] = data[key]
    return selected


# ---------------------------------------------------------------------
# COMPARISON FUNCTIONS
# ---------------------------------------------------------------------

def compare_values(
    expected: Any,
    actual: Any,
    case_sensitive: bool = True,
) -> bool:
    """Compare two values with optional case-insensitive string comparison."""
    if not case_sensitive:
        if isinstance(expected, str) and isinstance(actual, str):
            return expected.casefold() == actual.casefold()
    return expected == actual
