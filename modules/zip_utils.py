
#!/usr/bin/env python3
"""
zip_utils.py

ZIP archive creation, verification and extraction.
"""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import stat
import zipfile

from pathlib import Path
from typing import List


# ---------------------------------------------------------------------
# CONSTANTS
# ---------------------------------------------------------------------

HASH_ALGORITHM = "sha256"
COMPRESSION_LEVEL = "Optimal"

COMPRESSION_LEVELS = {
    "Optimal": (zipfile.ZIP_DEFLATED, 6),
    "Fastest": (zipfile.ZIP_DEFLATED, 1),
    "NoCompression": (zipfile.ZIP_STORED, None),
}


# ---------------------------------------------------------------------
# ARCHIVE CREATION
# ---------------------------------------------------------------------

def new_zip_archive(
    files: List[Path],
    destination: str | Path,
    compression_level: str = COMPRESSION_LEVEL,
) -> Path:
    """Create a ZIP archive without overwriting an existing file."""
    archive = Path(destination)
    if compression_level not in COMPRESSION_LEVELS:
        raise ValueError(f"Unsupported compression level: {compression_level}")
    compression, level = COMPRESSION_LEVELS[compression_level]
    names = set()
    for path in files:
        path = Path(path)
        name = path.name.casefold()
        if name in names:
            raise ValueError(f"Duplicate archive filename: {path.name}")
        names.add(name)
    print(f"[INFO] Creating archive: {archive}", flush=True)
    with archive.open("xb") as handle:
        try:
            with zipfile.ZipFile(
                handle,
                "w",
                compression=compression,
                compresslevel=level,
            ) as zip_file:
                for path in files:
                    path = Path(path)
                    zip_file.write(path, arcname=path.name)
            handle.flush()
            os.fsync(handle.fileno())
        except BaseException:
            handle.close()
            archive.unlink()
            raise
    print(f"[OK] Archive created: {archive}", flush=True)
    return archive


# ---------------------------------------------------------------------
# ARCHIVE VALIDATION
# ---------------------------------------------------------------------

def test_zip_entries(
    entries: List[zipfile.ZipInfo],
    extensions: List[str] | None = None,
    name_pattern: str | None = None,
) -> bool:
    """Validate archive entries and reject unsupported or duplicate filenames."""
    allowed_extensions = {
        extension.lower() for extension in (extensions or [])
    }
    names = set()
    for entry in entries:
        name = entry.filename
        if entry.is_dir() or "/" in name or "\\" in name:
            raise ValueError(f"Unsupported archive path: {name}")
        if entry.orig_filename != name:
            raise ValueError(f"Invalid archive filename: {entry.orig_filename}")
        if not name.strip() or name in (".", "..") or os.path.isreserved(name):
            raise ValueError(f"Invalid archive filename: {name}")
        mode = entry.external_attr >> 16
        file_type = stat.S_IFMT(mode)
        if file_type not in (0, stat.S_IFREG):
            raise ValueError(f"Unsupported archive entry: {name}")
        if entry.create_system == 0:
            if entry.external_attr & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                raise ValueError(f"Reparse point archive entry: {name}")
        if allowed_extensions and Path(name).suffix.lower() not in allowed_extensions:
            raise ValueError(f"Unexpected archive filename: {name}")
        if name_pattern and not re.search(name_pattern, name, re.IGNORECASE):
            raise ValueError(f"Unexpected archive filename: {name}")
        key = name.casefold()
        if key in names:
            raise ValueError(f"Duplicate archive filename: {name}")
        names.add(key)
    return True


def assert_zip_archive(
    archive_path: str | Path,
    extensions: List[str] | None = None,
    name_pattern: str | None = None,
) -> Path:
    """Validate an existing archive before extraction."""
    archive = Path(archive_path)
    print(f"[INFO] Validating archive: {archive}", flush=True)
    with zipfile.ZipFile(archive, "r") as zip_file:
        entries = zip_file.infolist()
        if not entries:
            raise zipfile.BadZipFile("Archive contains no files.")
        test_zip_entries(entries, extensions, name_pattern)
        bad_member = zip_file.testzip()
        if bad_member is not None:
            raise zipfile.BadZipFile(f"Archive integrity check failed at: {bad_member}")
    print(f"[OK] Archive validated: {archive}", flush=True)
    return archive


def test_zip_archive(
    files: List[Path],
    archive_path: str | Path,
    algorithm: str = HASH_ALGORITHM,
) -> Path:
    """Verify archive integrity and compare archived contents with the source files."""
    archive = Path(archive_path)
    print(f"[INFO] Verifying archive: {archive}", flush=True)
    with zipfile.ZipFile(archive, "r") as zip_file:
        entries = zip_file.infolist()
        test_zip_entries(entries)
        if len(entries) != len(files):
            raise zipfile.BadZipFile("Archive file count does not match source file count.")
        bad_member = zip_file.testzip()
        if bad_member is not None:
            raise zipfile.BadZipFile(f"Archive integrity check failed at: {bad_member}")
        names = set()
        for path in files:
            path = Path(path)
            name = path.name.casefold()
            if name in names:
                raise ValueError(f"Duplicate source filename: {path.name}")
            names.add(name)
            try:
                entry = zip_file.getinfo(path.name)
            except KeyError:
                raise zipfile.BadZipFile(f"Archive entry missing: {path.name}") from None
            if entry.file_size != path.stat().st_size:
                raise zipfile.BadZipFile(f"Archive file size mismatch: {path.name}")
            with path.open("rb") as original, zip_file.open(entry) as member:
                if hashlib.file_digest(original, algorithm).digest() != hashlib.file_digest(member, algorithm).digest():
                    raise zipfile.BadZipFile(f"Archive verification failed for: {path.name}")
    print(f"[OK] Archive verified: {archive}", flush=True)
    return archive


# ---------------------------------------------------------------------
# ARCHIVE EXTRACTION
# ---------------------------------------------------------------------

def expand_zip_archive(
    archive_path: str | Path,
    destination: str | Path,
    extensions: List[str] | None = None,
    name_pattern: str | None = None,
) -> List[Path]:
    """Extract validated archive entries without overwriting existing files."""
    archive = Path(archive_path)
    directory = Path(destination)
    extracted = []
    print(f"[INFO] Extracting archive: {archive}", flush=True)
    with zipfile.ZipFile(archive, "r") as zip_file:
        entries = zip_file.infolist()
        test_zip_entries(entries, extensions, name_pattern)
        bad_member = zip_file.testzip()
        if bad_member is not None:
            raise zipfile.BadZipFile(f"Archive integrity check failed at: {bad_member}")
        for entry in entries:
            target = directory / entry.filename
            if os.path.lexists(target):
                raise FileExistsError(f"Extraction destination already exists: {target}")
        for entry in entries:
            target = directory / entry.filename
            with target.open("xb") as output:
                try:
                    with zip_file.open(entry) as input_file:
                        shutil.copyfileobj(input_file, output)
                except BaseException:
                    output.close()
                    target.unlink()
                    raise
            extracted.append(target)
            print(f"[OK] Extracted: {target}", flush=True)
    print(f"[OK] Total files extracted: {len(extracted)}", flush=True)
    return extracted
