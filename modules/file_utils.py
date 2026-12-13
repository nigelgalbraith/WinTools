
#!/usr/bin/env python3
"""
file_utils.py
"""

from __future__ import annotations

import os
import re
import stat

from datetime import datetime
from fnmatch import fnmatch
from pathlib import Path
from typing import Any, Dict, List
from uuid import uuid4

from modules.system_utils import expand_path


# ---------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------

INVALID_PATH_CHARACTERS = (
    "\n",
    "\r",
    "\0",
)

INVALID_DIRECTORY_NAMES = (
    "",
    ".",
    "..",
)

TIMESTAMP_FORMAT = "%Y-%m-%d_%H-%M-%S-%f"
IDENTIFIER_LENGTH = 8


# ---------------------------------------------------------------------
# FILE OPERATIONS
# ---------------------------------------------------------------------

def get_directory_status(
    directory: str | Dict[str, Any],
    path_key: str | None = None,
) -> List[Dict[str, Any]]:
    """Return directory or file status rows for ToolLoader."""
    rows = []
    if isinstance(directory, dict):
        locations = [
            (name, entry.get(path_key))
            for name, entry in directory.items()
            if isinstance(entry, dict) and path_key
        ]
    else:
        locations = [(directory, directory)]
    for name, location in locations:
        try:
            if not location:
                raise ValueError("Missing path")
            path = Path(expand_path(location))
            if path_key:
                has_files = path.is_file()
            else:
                has_files = path.is_dir() and any(
                    item.is_file() for item in path.iterdir()
                )
            rows.append({
                "location": str(name),
                "state": "data_present" if has_files else "no_data",
            })
        except Exception:
            rows.append({
                "location": str(name),
                "state": "no_data",
            })
    return rows


def get_files_by_extension(directory: str, extension: str | list[str]) -> List[str]:
    """Return files matching one or more extensions."""
    try:
        path = Path(expand_path(directory))
        if not path.is_dir():
            return []
        extensions = [extension] if isinstance(extension, str) else extension
        extensions = {ext.lower() for ext in extensions}
        return sorted(str(item) for item in path.iterdir() if item.is_file() and item.suffix.lower() in extensions)
    except Exception:
        return []


def read_text_lines(
    path: str | Path,
    strip_lines: bool = False,
    ignore_empty: bool = False,
    comment_prefix: str | None = None,
    unique: bool = False,
) -> List[str]:
    """Read text lines with optional filtering and duplicate removal."""
    lines = Path(expand_path(path)).read_text(
        encoding="utf-8-sig",
    ).splitlines()
    if strip_lines:
        lines = [line.strip() for line in lines]
    if ignore_empty:
        lines = [line for line in lines if line]
    if comment_prefix:
        lines = [
            line for line in lines
            if not line.startswith(comment_prefix)
        ]
    if unique:
        lines = list(dict.fromkeys(lines))
    return lines


# ---------------------------------------------------------------------
# PATH RESOLUTION
# ---------------------------------------------------------------------

def get_full_filesystem_path(value: str | Path) -> Path:
    """Return an absolute filesystem path without following symbolic links."""
    if not str(value).strip():
        raise ValueError("Path cannot be empty.")
    expanded = expand_path(str(value))
    for character in INVALID_PATH_CHARACTERS:
        if character in expanded:
            raise ValueError("Path contains unsupported characters.")
    path = Path(expanded)
    if os.name == "nt":
        if expanded.startswith(("\\\\?\\", "\\\\.\\")):
            raise ValueError(f"Unsupported device path: {expanded}")
        for part in path.parts:
            if part == path.anchor or part in (".", ".."):
                continue
            assert_safe_filename(part)
    return Path(os.path.abspath(path))


def build_directory_path(
    location: str | Path,
    folder: str,
) -> str:
    """Build a directory path from a location and folder name."""
    assert_safe_filename(folder)
    return str(
        get_full_filesystem_path(location) / folder
    )


# ---------------------------------------------------------------------
# VALIDATION FUNCTIONS
# ---------------------------------------------------------------------

def assert_safe_path(
    path: str | Path,
    allow_missing: bool = False,
) -> None:
    """Reject symbolic links and reparse points in a filesystem path."""
    current = get_full_filesystem_path(path)
    first = True
    while True:
        try:
            info = current.lstat()
        except FileNotFoundError:
            if first and not allow_missing:
                raise FileNotFoundError(f"Path not found: {current}")
        else:
            attributes = getattr(info, "st_file_attributes", 0)
            if attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                raise ValueError(f"Reparse point detected: {current}")
            if stat.S_ISLNK(info.st_mode):
                raise ValueError(f"Symbolic link detected: {current}")
        parent = current.parent
        if parent == current:
            break
        current = parent
        first = False


def assert_directory(path: str | Path) -> bool:
    """Validate that a path is a safe directory."""
    directory = get_full_filesystem_path(path)
    assert_safe_path(directory)
    if not directory.is_dir():
        raise NotADirectoryError(f"Not a directory: {directory}")
    return True


def assert_regular_file(path: str | Path) -> bool:
    """Validate that a path is a safe regular file."""
    file_path = get_full_filesystem_path(path)
    assert_safe_path(file_path)
    if not stat.S_ISREG(file_path.lstat().st_mode):
        raise ValueError(f"Not a regular file: {file_path}")
    return True


def assert_nonempty_file(path: str | Path) -> bool:
    """Validate that a regular file exists and is not empty."""
    file_path = get_full_filesystem_path(path)
    assert_regular_file(file_path)
    if file_path.stat().st_size == 0:
        raise ValueError(f"File is empty: {file_path}")
    return True


def assert_safe_filename(name: str) -> None:
    """Reject invalid and reserved Windows filenames."""
    if not isinstance(name, str) or not name.strip():
        raise ValueError("Filename cannot be empty.")
    if name in INVALID_DIRECTORY_NAMES:
        raise ValueError(f"Invalid filename: {name}")
    if "\\" in name or "/" in name:
        raise ValueError(f"Invalid filename: {name}")
    if os.path.isreserved(name):
        raise ValueError(f"Invalid or reserved Windows filename: {name}")


def test_allowed_filename(
    name: str,
    extensions: list[str] | None = None,
    name_pattern: str | None = None,
) -> bool:
    """Determine whether a filename matches permitted extensions and patterns."""
    assert_safe_filename(name)
    if extensions:
        allowed = {extension.lower() for extension in extensions}
        if Path(name).suffix.lower() not in allowed:
            return False
    if name_pattern and not re.search(name_pattern, name, re.IGNORECASE):
        return False
    return True


# ---------------------------------------------------------------------
# DIRECTORY FUNCTIONS
# ---------------------------------------------------------------------

def open_directory(path: str | Path) -> bool:
    """Open a validated directory in Windows File Explorer."""
    directory = get_full_filesystem_path(path)
    assert_directory(directory)
    os.startfile(str(directory))
    return True


def initialize_directory(path: str | Path) -> None:
    """Create a directory after validating its filesystem path."""
    directory = get_full_filesystem_path(path)
    assert_safe_path(directory, allow_missing=True)
    directory.mkdir(parents=True, exist_ok=True)
    assert_directory(directory)


def get_directory_items(
    path: str | Path,
    recurse: bool = False,
) -> list[Path]:
    """Return directory entries while rejecting unsafe filesystem items."""
    directory = get_full_filesystem_path(path)
    assert_directory(directory)
    items = []
    for item in directory.iterdir():
        assert_safe_path(item)
        info = item.lstat()
        if not stat.S_ISREG(info.st_mode) and not stat.S_ISDIR(info.st_mode):
            raise ValueError(f"Unsupported filesystem item: {item}")
        items.append(item)
        if recurse and stat.S_ISDIR(info.st_mode):
            items.extend(get_directory_items(item, recurse=True))
    return items


def get_directory_files(
    path: str | Path,
    extensions: list[str] | None = None,
    name_pattern: str | None = None,
    allow_directories: bool = False,
    reject_unexpected_files: bool = True,
) -> list[Path]:
    """Return validated files matching the permitted filename rules."""
    items = get_directory_items(path)
    files = []
    for item in items:
        if item.is_dir():
            if not allow_directories:
                raise ValueError(f"Unexpected directory: {item}")
            continue
        allowed = test_allowed_filename(
            item.name,
            extensions,
            name_pattern,
        )
        if not allowed:
            if reject_unexpected_files:
                raise ValueError(f"Unexpected file: {item}")
            continue
        files.append(item)
    return files


# ---------------------------------------------------------------------
# BACKUP FILE FUNCTIONS
# ---------------------------------------------------------------------

def get_timestamped_file_path(
    path: str | Path,
    prefix: str,
    extension: str,
    timestamp_format: str = TIMESTAMP_FORMAT,
) -> str:
    """Return a unique timestamped backup filename."""
    directory = get_full_filesystem_path(path)
    assert_directory(directory)
    now = datetime.now()
    timestamp = now.strftime(timestamp_format)
    if timestamp_format.endswith("%f"):
        timestamp = timestamp[:-3]
    identifier = uuid4().hex[:IDENTIFIER_LENGTH]
    filename = f"{prefix}_{timestamp}_{identifier}{extension}"
    assert_safe_filename(filename)
    destination = directory / filename
    if os.path.lexists(destination):
        raise FileExistsError(f"File already exists: {destination}")
    return str(destination)


def get_backup_files(
    path: str | Path,
    file_filter: str,
    prefixes: str | list[str] | None = None,
) -> list[dict[str, Any]]:
    """Return matching backup files ordered by modification time."""
    directory = get_full_filesystem_path(path)
    assert_safe_path(directory, allow_missing=True)
    if not directory.is_dir():
        return []
    prefixes = [prefixes] if isinstance(prefixes, str) else prefixes
    allowed_prefixes = tuple(prefix.lower() for prefix in (prefixes or []))
    files = []
    for item in directory.iterdir():
        info = item.lstat()
        attributes = getattr(info, "st_file_attributes", 0)
        if attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            continue
        if not stat.S_ISREG(info.st_mode):
            continue
        if not fnmatch(item.name.lower(), file_filter.lower()):
            continue
        if allowed_prefixes and not item.name.lower().startswith(allowed_prefixes):
            continue
        files.append({
            "Name": item.name,
            "FullName": str(item),
            "Length": info.st_size,
            "LastWriteTime": info.st_mtime,
        })
    return sorted(
        files,
        key=lambda item: item["LastWriteTime"],
        reverse=True,
    )


# ---------------------------------------------------------------------
# FILE MANAGEMENT FUNCTIONS
# ---------------------------------------------------------------------

def publish_file(
    source: str | Path,
    destination: str | Path,
) -> None:
    """Publish a completed file without overwriting an existing destination."""
    source_path = get_full_filesystem_path(source)
    destination_path = get_full_filesystem_path(destination)
    assert_regular_file(source_path)
    assert_safe_path(destination_path, allow_missing=True)
    assert_directory(destination_path.parent)
    if os.path.lexists(destination_path):
        raise FileExistsError(f"Destination already exists: {destination_path}")
    if os.name == "nt":
        os.rename(source_path, destination_path)
    else:
        os.link(source_path, destination_path)
        source_path.unlink()


def remove_files(
    files: List[str | Path],
    directory: str | Path,
) -> List[Path]:
    """Remove the supplied files from the specified directory."""
    directory = get_full_filesystem_path(directory)
    assert_directory(directory)
    validated = []
    for file in files:
        file_path = get_full_filesystem_path(file)
        assert_regular_file(file_path)
        if file_path.parent != directory:
            raise ValueError(f"File is outside the specified directory: {file_path}")
        validated.append(file_path)
    removed = []
    for file_path in validated:
        assert_regular_file(file_path)
        file_path.unlink()
        removed.append(file_path)
    return removed
