#!/usr/bin/env python3
"""Validate and metadata-scrub DOCX/XLSX OOXML packages without extracting them."""

import os
import stat
import sys
import tempfile
import zipfile
from pathlib import Path

from defusedxml import ElementTree
from defusedxml.common import DefusedXmlException


MAX_ENTRIES = 4096
MAX_UNCOMPRESSED = 200 * 1024 * 1024
MAX_XML = 2 * 1024 * 1024
ALLOWED_COMPRESSION = {
    zipfile.ZIP_STORED,
    zipfile.ZIP_DEFLATED,
    zipfile.ZIP_BZIP2,
    zipfile.ZIP_LZMA,
}
REQUIRED = {
    "docx": ("word/document.xml",),
    "xlsx": ("xl/workbook.xml",),
}
METADATA_PARTS = {
    "docprops/core.xml",
    "docprops/app.xml",
    "docprops/custom.xml",
}
MACRO_MARKERS = ("vbaproject", "macroenabled")


class PackageError(ValueError):
    pass


def _safe_name(name):
    if not name or "\\" in name or name.startswith("/") or "\x00" in name:
        return False
    parts = name.rstrip("/").split("/")
    return all(part not in ("", ".", "..") for part in parts)


def _xml_bytes(data, member):
    if len(data) > MAX_XML:
        raise PackageError(f"OOXML control part too large: {member}")
    try:
        return ElementTree.fromstring(
            data,
            forbid_dtd=True,
            forbid_entities=True,
            forbid_external=True,
        )
    except (ValueError, ElementTree.ParseError, DefusedXmlException) as exc:
        raise PackageError(f"Invalid OOXML control part: {member}") from exc


def _scrub_xml(data, member):
    root = _xml_bytes(data, member)
    root.attrib.clear()
    root.text = None
    root.tail = None
    for child in list(root):
        root.remove(child)
    return ElementTree.tostring(root, encoding="utf-8", xml_declaration=True)


def sanitize_file(path, kind):
    if kind not in REQUIRED:
        raise PackageError("Unsupported OOXML document type")

    source = Path(path)
    temp_path = None
    try:
        with zipfile.ZipFile(source, "r") as archive:
            infos = archive.infolist()
            if not infos or len(infos) > MAX_ENTRIES:
                raise PackageError("Invalid OOXML package entry count")

            names = set()
            total_size = 0
            for info in infos:
                name = info.filename
                folded = name.casefold()
                if not _safe_name(name) or folded in names:
                    raise PackageError("Unsafe or duplicate OOXML package path")
                names.add(folded)
                if info.flag_bits & 0x1:
                    raise PackageError("Encrypted OOXML package rejected")
                if info.compress_type not in ALLOWED_COMPRESSION:
                    raise PackageError("Unsupported OOXML compression method")
                mode = info.external_attr >> 16
                if stat.S_ISLNK(mode):
                    raise PackageError("Symbolic link in OOXML package rejected")
                total_size += info.file_size
                if total_size > MAX_UNCOMPRESSED:
                    raise PackageError("OOXML package exceeds uncompressed size limit")

            if not {"[content_types].xml", "_rels/.rels", *REQUIRED[kind]}.issubset(names):
                raise PackageError("Required OOXML package parts are missing")
            if any("_xmlsignatures/" in name for name in names):
                raise PackageError("Digitally signed OOXML package rejected")

            # Read and validate all members to force CRC checks before replacing the source.
            control_xml = {}
            for info in infos:
                data = archive.read(info)
                low_name = info.filename.casefold()
                if low_name.endswith((".xml", ".rels")):
                    if low_name in ("[content_types].xml", "_rels/.rels") or low_name.endswith(".rels"):
                        control_xml[low_name] = data
                if any(marker in low_name for marker in MACRO_MARKERS):
                    raise PackageError("Macro-enabled OOXML package rejected")

            for member, data in control_xml.items():
                root = _xml_bytes(data, member)
                normalized = ElementTree.tostring(root, encoding="unicode").casefold()
                if any(marker in normalized for marker in MACRO_MARKERS):
                    raise PackageError("Macro-enabled OOXML package rejected")

            fd, temp_path = tempfile.mkstemp(prefix=f".{source.name}.", suffix=".tmp", dir=source.parent)
            os.close(fd)
            with zipfile.ZipFile(temp_path, "w") as output:
                for info in infos:
                    data = archive.read(info)
                    low_name = info.filename.casefold()
                    if low_name in METADATA_PARTS:
                        data = _scrub_xml(data, info.filename)
                    clean_info = zipfile.ZipInfo(info.filename, date_time=(1980, 1, 1, 0, 0, 0))
                    clean_info.compress_type = info.compress_type
                    clean_info.external_attr = info.external_attr & 0xFFFF0000
                    clean_info.create_system = info.create_system
                    output.writestr(clean_info, data)
                output.comment = b""

        # Confirm the rewritten archive is readable before atomically replacing the upload.
        with zipfile.ZipFile(temp_path, "r") as rewritten:
            if rewritten.testzip() is not None:
                raise PackageError("Rewritten OOXML package failed integrity check")
        os.chmod(temp_path, stat.S_IMODE(source.stat().st_mode))
        os.replace(temp_path, source)
        temp_path = None
        return True
    except (OSError, zipfile.BadZipFile, RuntimeError) as exc:
        raise PackageError(f"Invalid or unreadable OOXML package: {exc.__class__.__name__}") from exc
    finally:
        if temp_path and os.path.exists(temp_path):
            os.unlink(temp_path)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("usage: sanitize_ooxml.py <docx|xlsx> <file>", file=sys.stderr)
        sys.exit(2)
    try:
        sanitize_file(sys.argv[2], sys.argv[1])
    except PackageError as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
