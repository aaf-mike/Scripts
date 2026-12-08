#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
CompareQualysCSVs - compare two monthly Qualys scan CSV files and build an Excel workbook.

Python version of the CompareQualysCSVs PowerShell script. It needs Python 3.9 or newer and ONE extra package:

    pip install xlsxwriter

Microsoft Excel is NOT needed (the workbook is written directly), and neither are any other packages (the window uses tkinter,
which comes with the python.org installer for Windows).

How to run
----------
  python CompareQualysCSVs.py        (the folder you start it from is where it looks for the newest CSV, and where the workbook is saved by default)
  Windows: or double-click it; to hide the console window rename it to .pyw (the console shows progress and warnings, so keep it while testing).

What it does
------------
  * One window: current month CSV, prior month CSV, output XLSX, each with Browse; From Qualys... downloads the CSVs.
  * The default output name is  Results_<launch date of the current CSV>-<date and time the script was run>.xlsx,
    for example Results_20261104-20261207_1903.xlsx. The date follows the "UTC dates" box; the run time is local time.
    The name updates when a current CSV is typed, browsed to or downloaded, until the name is edited by hand.
  * Nothing is read when the window first opens. A file is checked when it is typed, browsed to or downloaded: its box turns green
    with a check mark (red when missing), and shows size, scan launch date/time, and internal/external network type.
  * Scan launch date/time (not the file creation date) is used to check that the prior month CSV is older than the current one and to
    name the worksheets (yyyyMMdd). It comes from the Qualys scan list (files this script downloaded), a launch/start line in the CSV
    header, or the earliest "Start time" in the Host Scan Time results (marked approximate). All launch times are exact UTC instants;
    the "UTC dates" box only decides whether DATES in names are the local date or the UTC date.
  * Internal / external detection of the IP addresses; a mismatch between the two files is reported before the workbook is built.
  * Qualys download: scan-results CSV (same as Download > CSV in Qualys), or HTML, XML and PDF reports from a report template.
    Basic authentication over https only; the password is never saved; redirects are never followed; XML is read without DTDs; sizes
    of in-memory answers and unzipped HTML reports are limited.
  * Data checks before the workbook is built (no data rows, different column layouts, no rows in common, prior not older than
    current, internal vs external, ...). Answering No returns to the window with the selections kept.
  * Workbook, in this order:
      - Changes    rows that are not in both months. Rows only in the CURRENT month are red (new); rows only in the PRIOR month are
                   green (resolved). Ig rows are left out.
      - Unchanged  rows that are in both months (same IP, QID, Type, Severity and Port), each listed once as it appears in the current
                   month. Ig rows are left out. (The names of these two sheets are CHANGES_SHEET_NAME and UNCHANGED_SHEET_NAME below.)
      - one worksheet per CSV (named by launch date). Text is never wrapped and each column is fitted to its content (up to 100
        characters wide), so a value such as 192.168.120.254 is never cut off; every row stays 15 points high.
      - Stats - Top IPs and Stats - Top QIDs: collapsed detail groups. The position and the count are shown with their change from the
        prior month, like the Type Severity sheet: "1 (+1)", "17 (+3)". +N is red, -N is green, "-" (unchanged) and "new" are bold.
        Top IPs shows the change of the Total QID Count; Top QIDs shows the change of the Total Hosts.
      - Type Severity, and Stats charts: the two Top 25 charts, a severity chart (prior month next to current month), and a chart of the
        findings that are new (red), unchanged (gray) and resolved (green).
  * After a workbook is created and opened the program starts again with an empty window. The Exit button quits.

Differences from the PowerShell version (all on purpose):
  * No Excel automation: the workbook is written with XlsxWriter, so it is much faster and cannot leave an Excel process running.
    Text from the scanned network is always stored as text, so it can never run as a formula; no "'" prefix is needed.
  * Column widths are estimated (Excel's AutoFit is not available) and the 0.2 inch data-label margin of the charts cannot be set.
  * The certificate revocation check of the PowerShell version is not available in Python's ssl module. Certificates are still fully
    verified (chain and host name) against the Windows certificate store, and only TLS 1.2 or newer is allowed.
"""
from __future__ import annotations

import base64
import collections
import csv
import datetime as dt
import errno
import http.client
import json
import math
import os
import queue
import re
import shutil
import socket
import ssl
import sys
import threading
import time
import traceback
import urllib.parse
import urllib.request
import uuid
import xml.etree.ElementTree as ET
import zipfile
import zlib
from dataclasses import dataclass, field
from typing import Any, Callable, Dict, Iterable, List, Optional, Sequence, Set, Tuple

try:  # the only third-party package
    import xlsxwriter  # type: ignore
except ImportError:  # reported with instructions when the program starts
    xlsxwriter = None  # type: ignore

APP_NAME = "CompareQualysCSVs"
UTC = dt.timezone.utc
IS_WINDOWS = os.name == "nt"


# ----------------------------------------------------------------------------------------------------------------------
# Small helpers
# ----------------------------------------------------------------------------------------------------------------------
class AppState:
    """State that is shared by the whole program (the PowerShell $Script: variables)."""

    def __init__(self) -> None:
        self.use_utc_dates: bool = False
        self.approved_hosts: Set[str] = set()
        self.scan_cache: Optional[dict] = None
        self.template_cache: Optional[dict] = None
        self.quick_info_cache: Dict[Tuple[str, int, int], "FileInfo"] = {}
        self.registry_cache: Optional[List[dict]] = None
        self.registry_stamp: Optional[float] = None
        self.tls_context: Optional[ssl.SSLContext] = None
        self.cells_truncated: int = 0
        self.run_started: Optional[float] = None


STATE = AppState()

CANCEL_MESSAGE = "The Qualys download was canceled."
MAX_MEMORY_BYTES = 50 * 1024 * 1024  # answers held in memory (everything except file downloads)
MAX_ZIP_ENTRIES = 50_000
MAX_ZIP_BYTES = 2 * 1024 ** 3
QUICK_INFO_MAX_CHARS = 4 * 1024 * 1024  # how much of a CSV the status line in the window reads
CLOUD_DEFER_BYTES = 20 * 1024 * 1024  # larger cloud-only files are not read for the status line
EXCEL_MAX_ROWS = 1_048_576
EXCEL_MAX_CELL = 32_767

HEADER_LINE_RE = re.compile(r'^"?IP"?[ \t]*,[ \t]*"?DNS"?[ \t]*(?:,|\r?\n?$)', re.IGNORECASE)

# Column positions the program reads by index. If a header differs, the user is warned before continuing.
REQUIRED_COLUMNS: List[Tuple[int, str]] = [
    (0, "IP"), (1, "DNS"), (5, "QID"), (6, "Title"), (7, "Type"), (8, "Severity"), (9, "Port"), (16, "Threat"), (24, "Category"),
]

PLATFORM_CHOICES = [
    "US Platform 1 - https://qualysapi.qualys.com",
    "US Platform 2 - https://qualysapi.qg2.apps.qualys.com",
    "US Platform 3 - https://qualysapi.qg3.apps.qualys.com",
    "EU Platform 1 - https://qualysapi.qualys.eu",
    "EU Platform 2 - https://qualysapi.qg2.apps.qualys.eu",
    "India Platform - https://qualysapi.qg1.apps.qualys.in",
    "Canada Platform - https://qualysapi.qg1.apps.qualys.ca",
]
CSV_SOURCE_CHOICES = [
    "Scan results download (recommended - same as Download > CSV on the scan in Qualys)",
    "Report from a template (needs Report Share)",
]
FORMATS: List[Tuple[str, str]] = [("html", "HTML"), ("xml", "XML"), ("csv", "CSV"), ("pdf", "PDF")]
DEFAULT_FORMATS = ["html", "xml", "csv"]


class Cancelled(Exception):
    """The user pressed Stop."""


class QualysError(Exception):
    """A problem with Qualys that the user should see (message is ready to show)."""


def say(text: str = "") -> None:
    """Console output. Never fails on characters the console cannot show."""
    try:
        print(text, flush=True)
    except UnicodeEncodeError:
        print(text.encode("ascii", "replace").decode("ascii"), flush=True)
    except Exception:
        pass


def is_blank(text: Optional[str]) -> bool:
    return text is None or str(text).strip() == ""


def clean_path_text(text: Optional[str]) -> str:
    if is_blank(text):
        return ""
    return str(text).strip().strip('"').strip()


def format_bytes(n: float) -> str:
    if n >= 1024 ** 3:
        return f"{n / 1024 ** 3:,.2f} GB"
    if n >= 1024 ** 2:
        return f"{n / 1024 ** 2:,.1f} MB"
    if n >= 1024:
        return f"{n / 1024:,.0f} KB"
    return f"{n:,.0f} bytes"


def format_elapsed(seconds: float) -> str:
    seconds = max(0, int(seconds))
    return f"{seconds // 60}:{seconds % 60:02d}"


def snippet(text: Optional[str], limit: int = 1500) -> str:
    if is_blank(text):
        return ""
    t = str(text).strip()
    return t if len(t) <= limit else t[:limit] + " ... (shortened)"


def app_data_dir() -> str:
    base = os.environ.get("APPDATA") or os.path.join(os.path.expanduser("~"), ".config")
    return os.path.join(base, APP_NAME)


def atomic_write_text(path: str, text: str) -> None:
    """Write to a temporary file with a name of its own, then replace the real file (no half-written files, no collisions)."""
    folder = os.path.dirname(path)
    os.makedirs(folder, exist_ok=True)
    temp = f"{path}.{uuid.uuid4().hex}.tmp"
    try:
        with open(temp, "w", encoding="utf-8") as handle:
            handle.write(text)
        os.replace(temp, path)
        temp = ""
    finally:
        if temp and os.path.exists(temp):
            try:
                os.remove(temp)
            except OSError:
                pass


# ----------------------------------------------------------------------------------------------------------------------
# Saved settings (the password is never saved)
# ----------------------------------------------------------------------------------------------------------------------
def settings_path() -> str:
    return os.path.join(app_data_dir(), "settings.json")


def read_settings() -> dict:
    settings = {"BaseUrl": "", "Username": "", "DaysBack": 90, "TemplateText": "", "CsvSource": "ScanResults", "UseUtcDates": False}
    try:
        with open(settings_path(), "r", encoding="utf-8") as handle:
            saved = json.load(handle)
        if isinstance(saved, dict):
            for key in ("BaseUrl", "Username", "TemplateText"):
                if isinstance(saved.get(key), str):
                    settings[key] = saved[key]
            if saved.get("CsvSource") == "Report":
                settings["CsvSource"] = "Report"
            if isinstance(saved.get("UseUtcDates"), bool):
                settings["UseUtcDates"] = saved["UseUtcDates"]
            days = saved.get("DaysBack")
            if isinstance(days, int) and 1 <= days <= 730:
                settings["DaysBack"] = days
    except (OSError, ValueError):
        pass  # saved settings are a convenience only
    return settings


def save_settings(base_url: str = "", username: str = "", days_back: int = 90, template_text: str = "", csv_source: str = "ScanResults") -> None:
    data = {
        "BaseUrl": base_url or "", "Username": username or "", "DaysBack": int(days_back), "TemplateText": template_text or "",
        "CsvSource": csv_source, "UseUtcDates": bool(STATE.use_utc_dates),
    }
    try:
        atomic_write_text(settings_path(), json.dumps(data, indent=2))
    except OSError:
        pass


def save_date_preference() -> None:
    current = read_settings()
    save_settings(current["BaseUrl"], current["Username"], current["DaysBack"], current["TemplateText"], current["CsvSource"])


# ----------------------------------------------------------------------------------------------------------------------
# Time zones: every launch time is an aware UTC datetime
# ----------------------------------------------------------------------------------------------------------------------
def to_utc(value: dt.datetime) -> dt.datetime:
    """The instant as UTC. A time without a time zone is read as local time."""
    if value.tzinfo is None:
        value = value.astimezone()  # a naive datetime is taken as local time
    return value.astimezone(UTC)


def date_text(value: dt.datetime, fmt: str, *, force_local: bool = False, force_utc: bool = False) -> str:
    """A date/time of an instant as text, as the local or the UTC date. Follows the 'UTC dates' choice by default."""
    utc = to_utc(value)
    use_utc = STATE.use_utc_dates
    if force_local:
        use_utc = False
    if force_utc:
        use_utc = True
    return (utc if use_utc else utc.astimezone()).strftime(fmt)


def format_time_text(value: Optional[dt.datetime], always_local: bool = False) -> str:
    """A launch time as text. When the local and UTC dates differ (a scan near midnight) the other date is added."""
    if value is None:
        return "not found"
    utc = to_utc(value)
    local = utc.astimezone()
    if always_local:
        return local.strftime("%Y-%m-%d %H:%M")
    differ = utc.strftime("%Y%m%d") != local.strftime("%Y%m%d")
    if STATE.use_utc_dates:
        text = utc.strftime("%Y-%m-%d %H:%M") + " UTC"
        if differ:
            text += f" (local date {local.strftime('%Y-%m-%d')})"
        return text
    text = local.strftime("%Y-%m-%d %H:%M")
    if differ:
        text += f" (UTC date {utc.strftime('%Y-%m-%d')})"
    return text


def date_text_has_zone(text: Optional[str]) -> bool:
    """Does the date text say which time zone it is in (Z, GMT, UTC, or an offset such as -0400 or +02:00)?"""
    if is_blank(text):
        return False
    return bool(re.search(r"(\bGMT\b|\bUTC\b|\d\s*Z\s*$|[+-]\d{2}:?\d{2}\s*\)?\s*$)", str(text).strip().strip('"'), re.IGNORECASE))


_ISO_RE = re.compile(r"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?")
_US_RE = re.compile(
    r"^(\d{1,2})/(\d{1,2})/(\d{4})\s+(?:at\s+)?(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?\s*(?:\(?\s*GMT\s*([+-])(\d{2}):?(\d{2})\s*\)?)?",
    re.IGNORECASE,
)
_GMT_RE = re.compile(r"^(?:[A-Za-z]{3},?\s+)?([A-Za-z]{3})\s+(\d{1,2})\s+(\d{4}),?\s+(\d{1,2}):(\d{2}):(\d{2})\s*GMT", re.IGNORECASE)
_MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]


def parse_date_text(text: Optional[str], assume_utc: bool = False) -> Optional[dt.datetime]:
    """
    Read the date/time formats found in Qualys files; returns an aware UTC datetime, or None when the text is not recognised.
      1. ISO 8601                      2026-10-02T21:07:44Z
      2. US style, optional "at", AM/PM and (GMT-0400)      10/02/2026 at 5:07:44 PM (GMT-0400)
         A first number above 12 is read as the day (31/12/2026). 03/04/2026 is read as March 4 (it cannot be told from April 3).
      3. Host Scan Time style          Fri, Oct 02 2026, 21:07:44 GMT
    A date and time with no time zone is read as UTC when assume_utc is set (Qualys API output is UTC), otherwise as local time.
    """
    if is_blank(text):
        return None
    t = str(text).strip().strip('"').strip()

    m = _ISO_RE.match(t)
    if m:
        try:
            year, month, day, hour, minute, second = (int(m.group(i)) for i in range(1, 7))
            zone = m.group(7)
            naive = dt.datetime(year, month, day, hour, minute, second)
            if zone is None:
                return naive.replace(tzinfo=UTC) if assume_utc else to_utc(naive)
            if zone == "Z":
                return naive.replace(tzinfo=UTC)
            sign = -1 if zone[0] == "-" else 1
            digits = zone[1:].replace(":", "")
            offset = dt.timedelta(hours=int(digits[:2]), minutes=int(digits[2:4])) * sign
            return naive.replace(tzinfo=dt.timezone(offset)).astimezone(UTC)
        except ValueError:
            pass

    m = _US_RE.match(t)
    if m:
        try:
            month, day, year = int(m.group(1)), int(m.group(2)), int(m.group(3))
            if month > 12 and day <= 12:  # a first number above 12 can only be a day
                month, day = day, month
            hour, minute = int(m.group(4)), int(m.group(5))
            second = int(m.group(6)) if m.group(6) else 0
            meridiem = (m.group(7) or "").upper()
            if meridiem == "PM" and hour < 12:
                hour += 12
            if meridiem == "AM" and hour == 12:
                hour = 0
            naive = dt.datetime(year, month, day, hour, minute, second)
            if m.group(8):
                sign = -1 if m.group(8) == "-" else 1
                offset = dt.timedelta(hours=int(m.group(9)), minutes=int(m.group(10))) * sign
                return naive.replace(tzinfo=dt.timezone(offset)).astimezone(UTC)
            return naive.replace(tzinfo=UTC) if assume_utc else to_utc(naive)
        except ValueError:
            pass

    m = _GMT_RE.match(t)
    if m:
        name = m.group(1).lower()
        if name in _MONTHS:
            try:
                return dt.datetime(int(m.group(3)), _MONTHS.index(name) + 1, int(m.group(2)), int(m.group(4)), int(m.group(5)), int(m.group(6)), tzinfo=UTC)
            except ValueError:
                return None
    return None


def launch_plausible(value: Optional[dt.datetime]) -> bool:
    """A scan launch must be after the year 2000 and not more than two days ahead (otherwise it is a parsing mistake or a wrong clock)."""
    if value is None:
        return False
    utc = to_utc(value)
    return dt.datetime(2000, 1, 1, tzinfo=UTC) <= utc <= dt.datetime.now(UTC) + dt.timedelta(days=2)


# ----------------------------------------------------------------------------------------------------------------------
# Remembered launch times of CSV files downloaded by this program
# ----------------------------------------------------------------------------------------------------------------------
def registry_path() -> str:
    return os.path.join(app_data_dir(), "launch-times.json")


def read_registry() -> List[dict]:
    """The list is kept in memory and read again only when the file on disk has changed."""
    path = registry_path()
    try:
        stamp = os.stat(path).st_mtime
    except OSError:
        STATE.registry_cache, STATE.registry_stamp = [], None
        return []
    if STATE.registry_cache is not None and STATE.registry_stamp == stamp:
        return STATE.registry_cache
    entries: List[dict] = []
    try:
        with open(path, "r", encoding="utf-8") as handle:
            saved = json.load(handle)
        for entry in saved if isinstance(saved, list) else []:
            if isinstance(entry, dict) and all(k in entry for k in ("Path", "LaunchUnix", "Length")):
                entries.append(entry)
        STATE.registry_cache, STATE.registry_stamp = entries, stamp
    except (OSError, ValueError):
        STATE.registry_cache, STATE.registry_stamp = None, None
    return entries


def save_launch_record(path: str, launch: dt.datetime, ref: str, title: str, length: int) -> None:
    """Remember the scan launch time of a downloaded CSV (the file size is stored, so a replaced file is not matched)."""
    try:
        full = os.path.abspath(path)
        unix = int(to_utc(launch).timestamp())
        kept = [e for e in read_registry() if str(e.get("Path", "")).lower() != full.lower()]
        kept.append({"Path": full, "LaunchUnix": unix, "Ref": ref or "", "Title": title or "", "Length": int(length),
                     "Saved": dt.datetime.now().isoformat(timespec="seconds")})
        kept = kept[-300:]  # only the most recent downloads are remembered
        atomic_write_text(registry_path(), json.dumps(kept, indent=1))
        STATE.registry_cache, STATE.registry_stamp = None, None
    except OSError:
        pass  # the registry is a convenience only


@dataclass
class LaunchRecord:
    launch: dt.datetime
    ref: str
    title: str
    moved: bool


def find_launch_record(path: str, length: int) -> Optional[LaunchRecord]:
    """
    The remembered scan of a file, or None. The file size must match. If the file was moved or its folder renamed, a record with the same
    file name and size is used, but only when every such record has the same launch time.
    """
    full = os.path.abspath(path).lower()
    name = os.path.basename(full)
    exact = None
    same_name: List[dict] = []
    for entry in read_registry():
        try:
            if int(entry["Length"]) != length:
                continue
            entry_path = str(entry["Path"]).lower()
            if entry_path == full:
                exact = entry
            elif os.path.basename(entry_path) == name:
                same_name.append(entry)
        except (KeyError, ValueError, TypeError):
            continue
    found, moved = exact, False
    if found is None and same_name and all(int(e["LaunchUnix"]) == int(same_name[0]["LaunchUnix"]) for e in same_name):
        found, moved = same_name[-1], True
    if found is None:
        return None
    return LaunchRecord(dt.datetime.fromtimestamp(int(found["LaunchUnix"]), UTC), str(found.get("Ref", "")), str(found.get("Title", "")), moved)


# ----------------------------------------------------------------------------------------------------------------------
# Internal / external IP detection
# ----------------------------------------------------------------------------------------------------------------------
_IPV4_RE = re.compile(r"^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$")


def ip_network_kind(ip: Optional[str]) -> str:
    """
    Internal: 10/8, 172.16/12, 192.168/16, 127/8, 169.254/16, 100.64/10; IPv6 ::1, fe80::/10, fc00::/7.
    External: any other routable address. Unknown: not an IP address, or a special address (0.x, multicast, reserved).
    """
    if is_blank(ip):
        return "Unknown"
    text = str(ip).strip()
    m = _IPV4_RE.match(text)
    if m:
        a, b, c, d = (int(g) for g in m.groups())
        if max(a, b, c, d) > 255:
            return "Unknown"
        if a == 10 or (a == 172 and 16 <= b <= 31) or (a == 192 and b == 168) or a == 127 or (a == 169 and b == 254) or (a == 100 and 64 <= b <= 127):
            return "Internal"
        if a == 0 or a >= 224:
            return "Unknown"
        return "External"
    if ":" in text and re.match(r"^[0-9A-Fa-f:.]+$", text):
        low = text.lower()
        if low == "::1":
            return "Internal"
        if low == "::":
            return "Unknown"
        if re.match(r"^fe[89ab][0-9a-f]:", low) or re.match(r"^f[cd][0-9a-f]{2}:", low):
            return "Internal"
        if re.match(r"^ff[0-9a-f]{2}:", low):
            return "Unknown"
        return "External"
    return "Unknown"


@dataclass
class NetworkProfile:
    kind: str
    internal: int
    external: int
    text: str


def make_network_profile(internal: int, external: int) -> NetworkProfile:
    """Internal when at least 90% of the IP addresses are internal, External when at most 10% are, otherwise Mixed."""
    total = internal + external
    kind = "Unknown"
    if total > 0:
        share = internal / total
        kind = "Internal" if share >= 0.9 else ("External" if share <= 0.1 else "Mixed")
    text = "Unknown (no IP addresses found)"
    if total > 0:
        if kind == "Internal" and external == 0:
            text = f"Internal ({internal} IPs)"
        elif kind == "External" and internal == 0:
            text = f"External ({external} IPs)"
        else:
            text = f"{kind} ({internal} internal, {external} external IPs)"
    return NetworkProfile(kind, internal, external, text)


def network_profile_from_ips(ips: Iterable[str]) -> NetworkProfile:
    internal = external = 0
    for ip in ips:
        kind = ip_network_kind(ip)
        if kind == "Internal":
            internal += 1
        elif kind == "External":
            external += 1
    return make_network_profile(internal, external)


def network_mismatch_text(current: Optional[NetworkProfile], previous: Optional[NetworkProfile], short: bool = False) -> Optional[str]:
    """None when the two files are the same kind of network (or either is unknown); otherwise the warning text."""
    if current is None or previous is None or "Unknown" in (current.kind, previous.kind) or current.kind == previous.kind:
        return None
    if short:
        return f"Network mismatch: the current month CSV is {current.text}, but the prior month CSV is {previous.text}. These files may not be comparable."
    return ("The two CSV files appear to cover different networks.\n\n"
            f"Current month CSV: {current.text}\nPrior month CSV: {previous.text}\n\n"
            "Private addresses (10.x, 172.16-31.x, 192.168.x and similar) count as internal. An internal scan and an external scan share almost no "
            "IP addresses, so nearly every row would show as different and the Stats position changes would not be meaningful. "
            "One of the files may be the wrong one.")


# ----------------------------------------------------------------------------------------------------------------------
# Quick check of a CSV: launch date/time and network type
# ----------------------------------------------------------------------------------------------------------------------
@dataclass
class FileInfo:
    path: str
    name: str
    length: int
    launch: Optional[dt.datetime] = None
    launch_source: str = ""
    approximate: bool = False
    ref: str = ""
    scan_title: str = ""
    launch_note: str = ""
    file_created: dt.datetime = field(default_factory=lambda: dt.datetime.now(UTC))
    network: NetworkProfile = field(default_factory=lambda: make_network_profile(0, 0))
    sampled: bool = False
    read_error: Optional[str] = None
    deferred: bool = False


def file_created_time(st: os.stat_result) -> dt.datetime:
    stamp = getattr(st, "st_birthtime", None) or st.st_ctime  # Windows: creation time
    return dt.datetime.fromtimestamp(stamp, UTC)


def is_cloud_placeholder(st: os.stat_result) -> bool:
    """A OneDrive 'Files On-Demand' file that is not on this computer yet; reading it makes Windows download all of it."""
    attrs = getattr(st, "st_file_attributes", 0)
    return bool(attrs & (0x1000 | 0x40000 | 0x400000))  # OFFLINE, RECALL_ON_OPEN, RECALL_ON_DATA_ACCESS


_START_TIME_RE = re.compile(r"Start time:\s*((?:[A-Za-z]{3},?\s+)?[A-Za-z]{3}\s+\d{1,2}\s+\d{4},?\s+\d{1,2}:\d{2}:\d{2}\s*GMT)")
_IP_AT_LINE_START_RE = re.compile(r'(?m)^"?(\d{1,3}(?:\.\d{1,3}){3})"?,')
_HEADER_SEARCH_RE = re.compile(r'(?mi)^"?IP"?[ \t]*,[ \t]*"?DNS"?[ \t]*(?:,|\r?$)')
_KEY_VALUE_RE = re.compile(r'^\s*"?([^",]*)"?\s*,\s*"?(.*?)"?\s*$')
_LAUNCH_KEY_RE = re.compile(r"\b(launch(ed)?|start(ed)?)\b", re.IGNORECASE)
_NOT_LAUNCH_KEY_RE = re.compile(r"\b(report|generat\w*|end(ed)?|finish(ed)?|complet\w*|duration)\b", re.IGNORECASE)


def get_quick_info(path: str) -> FileInfo:
    """
    Find the scan launch time and the network type of a CSV by reading only the start of the file. The launch time comes from the first of:
      1. the Qualys scan list, remembered when this program downloaded the file (file size must still match);
      2. a launch or start line in the header block above the IP,DNS header;
      3. the earliest 'Start time' in the Host Scan Time results (QID 45038): a little after the real launch, so marked approximate.
    The full check of every row replaces it when the workbook is built. Results are cached per file (path, size, modification time).
    """
    st = os.stat(path)
    full = os.path.abspath(path)
    cache_key = (full.lower(), st.st_size, int(st.st_mtime_ns))
    cached = STATE.quick_info_cache.get(cache_key)
    if cached is not None:
        return cached

    info = FileInfo(path=full, name=os.path.basename(full), length=st.st_size, file_created=file_created_time(st))

    try:  # 1. remembered from the Qualys scan list
        record = find_launch_record(full, st.st_size)
        if record is not None:
            if launch_plausible(record.launch):
                info.launch = record.launch
                info.launch_source = "Qualys scan list" + (", file was moved" if record.moved else "")
            else:
                info.launch_note = "The remembered launch time was not plausible and was ignored."
            info.ref, info.scan_title = record.ref, record.title
    except Exception:  # noqa: BLE001 - a convenience only
        pass

    info.deferred = st.st_size > CLOUD_DEFER_BYTES and is_cloud_placeholder(st)
    text = ""
    if not info.deferred:
        try:
            with open(full, "r", encoding="utf-8-sig", errors="replace", newline="") as handle:
                text = handle.read(QUICK_INFO_MAX_CHARS)
                info.sampled = bool(handle.read(1))
        except OSError as exc:
            info.read_error = str(exc)
            text = ""

    ip_set: Set[str] = set()
    if text:
        if info.launch is None:  # 2. launch/start line in the header block
            header = _HEADER_SEARCH_RE.search(text)
            if header and header.start() > 0:
                for line in text[: min(header.start(), 65536)].splitlines():
                    kv = _KEY_VALUE_RE.match(line)
                    if not kv:
                        continue
                    key = kv.group(1)
                    if not _LAUNCH_KEY_RE.search(key) or _NOT_LAUNCH_KEY_RE.search(key):
                        continue  # not a launch/start line, or a report time, an end time, or a duration
                    value = kv.group(2)
                    parsed = parse_date_text(value, assume_utc=True)
                    if parsed is None:
                        continue
                    if launch_plausible(parsed):
                        info.launch = parsed
                        info.launch_source = "CSV header: " + key.strip()
                        if not date_text_has_zone(value):
                            info.launch_source += ", no time zone given, read as UTC"
                        break
                    info.launch_note = f"The date in the CSV header line '{key.strip()}' was not plausible and was ignored."
        if info.launch is None:  # 3. earliest host start time
            earliest = None
            for m in _START_TIME_RE.finditer(text):
                parsed = parse_date_text(m.group(1))
                if parsed is not None and launch_plausible(parsed) and (earliest is None or parsed < earliest):
                    earliest = parsed
            if earliest is not None:
                info.launch, info.approximate = earliest, True
                info.launch_source = "Host Scan Time, earliest start in the first part of the file" if info.sampled else "Host Scan Time, earliest host start"
        ip_set = {m.group(1) for m in _IP_AT_LINE_START_RE.finditer(text)}
    info.network = network_profile_from_ips(ip_set)
    STATE.quick_info_cache[cache_key] = info
    return info


def info_line(info: FileInfo) -> str:
    if info.launch is not None:
        suffix = "; approximate, a little after the real launch" if info.approximate else ""
        return f"Launched: {format_time_text(info.launch)} ({info.launch_source}{suffix})"
    text = "Launch date/time not found in the file."
    if info.launch_note:
        text += " " + info.launch_note
    return f"{text} File created: {format_time_text(info.file_created, always_local=True)} (less reliable)"


def approximate_date_note(info: Optional[FileInfo], label: str = "The file") -> Optional[str]:
    """A launch time from the first host start is a little after the real launch; in the first hour after midnight it may be the day before."""
    if info is None or info.launch is None or not info.approximate:
        return None
    utc = to_utc(info.launch)
    stamp, basis = (utc, "UTC") if STATE.use_utc_dates else (utc.astimezone(), "local")
    minutes = stamp.hour * 60 + stamp.minute
    if minutes >= 60:
        return None
    return (f"{label}: the launch time is approximate (the first host start) and is only {minutes} minute(s) after midnight ({basis} time), "
            f"so the scan may really have been launched on the previous day. The worksheet name uses {date_text(utc, '%Y%m%d')}.")


# ----------------------------------------------------------------------------------------------------------------------
# Order of the two files
# ----------------------------------------------------------------------------------------------------------------------
def launch_order_times(current: FileInfo, previous: FileInfo) -> Tuple[str, dt.datetime, dt.datetime]:
    """Both launch times if both files have one, otherwise the creation dates of BOTH (two different kinds of time are never compared)."""
    if current.launch is not None and previous.launch is not None:
        return "launch", current.launch, previous.launch
    return "file created", current.file_created, previous.file_created


def launch_order_problem(current: FileInfo, previous: FileInfo) -> Optional[str]:
    """None when the prior month file is older than the current one; otherwise the warning text. Also reports two files from the same scan."""
    basis, current_time, previous_time = launch_order_times(current, previous)
    same_scan = bool(current.ref) and bool(previous.ref) and current.ref == previous.ref
    if not same_scan and previous_time < current_time:
        return None
    if same_scan:
        text = f"Both files were downloaded from the same Qualys scan (reference {current.ref}), so the comparison would show no changes.\n\n"
    else:
        text = "The prior month CSV does not appear to be older than the current month CSV.\n\n"
    text += f"Prior month CSV:\n{previous.name}\n{info_line(previous)}\n\n"
    text += f"Current month CSV:\n{current.name}\n{info_line(current)}\n\n"
    text += "The two files may be swapped, or one may be the wrong scan."
    if basis != "launch":
        text += ("\n\nAt least one file has no launch date/time that could be read, so the file creation dates of both files were compared instead. "
                 "Creation dates change when a file is copied or downloaded, so this may be a false alarm.")
    return text


def launch_gap_note(current: FileInfo, previous: FileInfo) -> Optional[str]:
    """A console note when the two launch dates are far from a month apart."""
    if current.launch is None or previous.launch is None:
        return None
    days = (current.launch - previous.launch).total_seconds() / 86400
    if days <= 0:
        return None
    if days < 7:
        return f"The two scans were launched only {days:.1f} days apart, which is short for a month-over-month comparison."
    if days > 100:
        return f"The two scans were launched {days:,.0f} days apart, which is long for a month-over-month comparison."
    return None


def scan_order_problem(role: str, scan: dict, other: Optional[FileInfo]) -> Optional[str]:
    """Used by the Qualys picker: is the selected scan the same as, or on the wrong side of, the file chosen for the other month?"""
    if other is None:
        return None
    other_role = "current" if role == "prior" else "prior"
    if scan.get("Ref") and other.ref and scan["Ref"] == other.ref:
        return f"This is the same scan (reference {scan['Ref']}) as the file already chosen for the {other_role} month, so the comparison would show no changes."
    launch = scan.get("Launch")
    if launch is None or other.launch is None:
        return None
    wrong = launch >= other.launch if role == "prior" else launch <= other.launch
    if not wrong:
        return None
    expected = "older" if role == "prior" else "newer"
    return (f"The selected scan should be the {role} month, so it should be {expected} than the {other_role} month CSV, but it is not.\n\n"
            f"Selected scan: {scan.get('Title', '')}\nLaunched: {format_time_text(launch)}\n\n"
            f"{other_role} month CSV: {other.name}\n{info_line(other)}")


def sheet_names_for(current: Optional[FileInfo], previous: Optional[FileInfo], current_file: str, previous_file: str) -> Tuple[str, str]:
    """Worksheet names: the scan launch date (yyyyMMdd, local or UTC). Without a launch date the CSV file name is used.
    If both scans were launched on the same day the time is added (yyyyMMdd_HHmm) so the two names differ."""
    current_name = os.path.splitext(os.path.basename(current_file))[0]
    previous_name = os.path.splitext(os.path.basename(previous_file))[0]
    has_current = current is not None and current.launch is not None
    has_previous = previous is not None and previous.launch is not None
    if has_current:
        current_name = date_text(current.launch, "%Y%m%d")  # type: ignore[union-attr, arg-type]
    if has_previous:
        previous_name = date_text(previous.launch, "%Y%m%d")  # type: ignore[union-attr, arg-type]
    if has_current and has_previous and current_name == previous_name:
        current_name = date_text(current.launch, "%Y%m%d_%H%M")  # type: ignore[union-attr, arg-type]
        previous_name = date_text(previous.launch, "%Y%m%d_%H%M")  # type: ignore[union-attr, arg-type]
    return current_name, previous_name


def default_output_file_name(info: Optional[FileInfo], run_stamp: str) -> str:
    """Results_<launch date of the current CSV>-<run date and time>.xlsx, e.g. Results_20261104-20261207_1903.xlsx.
    The launch date follows the 'UTC dates' choice (it is the current month's worksheet name); without one it is 'undated'."""
    date_part = "undated"
    if info is not None and info.launch is not None:
        date_part = date_text(info.launch, "%Y%m%d")
    return f"Results_{date_part}-{run_stamp}.xlsx"


# ----------------------------------------------------------------------------------------------------------------------
# CSV format checks and the selection validation
# ----------------------------------------------------------------------------------------------------------------------
RESERVED_NAME_RE = re.compile(r"^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$", re.IGNORECASE)


def is_reserved_file_name(name: Optional[str]) -> bool:
    """Windows does not allow these names (with or without an extension) for files or folders."""
    return not is_blank(name) and bool(RESERVED_NAME_RE.match(str(name).strip()))


def parse_header_fields(line: str) -> List[str]:
    try:
        return next(csv.reader([line.strip("\r\n")]))
    except (csv.Error, StopIteration):
        return line.strip().split(",")


@dataclass
class CsvFormat:
    is_valid: bool = False
    header_line: int = 0
    header_fields: List[str] = field(default_factory=list)
    preview: List[str] = field(default_factory=list)
    error: Optional[str] = None


def test_csv_format(path: str) -> CsvFormat:
    """Does the file contain a header line that begins with IP,DNS (quotes optional)? Reads at most the first 20,000 lines."""
    result = CsvFormat()
    try:
        with open(path, "r", encoding="utf-8-sig", errors="replace", newline="") as handle:
            for number, line in enumerate(handle, start=1):
                if number > 20000:
                    break
                text = line.lstrip("\ufeff")
                if HEADER_LINE_RE.match(text):
                    result.is_valid, result.header_line, result.header_fields = True, number, parse_header_fields(text)
                    break
                if len(result.preview) < 3 and not is_blank(text):
                    stripped = text.rstrip("\r\n")
                    result.preview.append(stripped if len(stripped) <= 110 else stripped[:110] + "...")
    except OSError as exc:
        result.error = str(exc)
    return result


def header_column_problems(header: Sequence[str], label: str) -> List[str]:
    problems = []
    for index, name in REQUIRED_COLUMNS:
        actual = header[index].strip() if index < len(header) and header[index] is not None else ""
        if actual.lower() != name.lower():
            problems.append(f"{label}: column {index + 1} should be '{name}' but is '{actual or '(missing)'}'.")
    return problems


def folder_write_problem(folder: str) -> Optional[str]:
    """Creates a tiny file and removes it again. None when the folder can be written to, otherwise the reason."""
    probe = os.path.join(folder, f".compare-write-test-{uuid.uuid4().hex}.tmp")
    try:
        fd = os.open(probe, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
        try:
            os.write(fd, b"0")
        finally:
            os.close(fd)
        return None
    except OSError as exc:
        return str(exc)
    finally:
        try:
            os.remove(probe)
        except OSError:
            pass


@dataclass
class CsvCheck:
    path: Optional[str] = None
    header_fields: List[str] = field(default_factory=list)
    error: Optional[str] = None


def check_csv_file(path_text: Optional[str], label: str) -> CsvCheck:
    clean = clean_path_text(path_text)
    if not clean:
        return CsvCheck(error=f"Select the {label}.")
    if not os.path.isfile(clean):
        return CsvCheck(error=f"The {label} could not be found:\n\n{clean}\n\nThe file may have been moved, renamed, deleted, or may no longer be available through OneDrive.")
    if os.path.splitext(clean)[1].lower() != ".csv":
        return CsvCheck(error=f"The {label} is not a .csv file:\n\n{os.path.abspath(clean)}")
    fmt = test_csv_format(clean)
    full = os.path.abspath(clean)
    if fmt.error:
        return CsvCheck(error=f"The {label} could not be read:\n\n{full}\n\n{fmt.error}")
    if not fmt.is_valid:
        preview = "\n".join(fmt.preview) if fmt.preview else "(the file appears to be empty)"
        return CsvCheck(error=f'The {label} does not contain the expected header line beginning with IP,DNS (for example "IP","DNS",...), '
                              f"so it cannot be imported:\n\n{full}\n\nFirst lines of the file:\n{preview}")
    return CsvCheck(path=full, header_fields=fmt.header_fields)


@dataclass
class Validation:
    is_valid: bool = False
    message: str = ""
    focus_field: str = ""
    warnings: List[str] = field(default_factory=list)
    current_path: str = ""
    previous_path: str = ""
    current_info: Optional[FileInfo] = None
    previous_info: Optional[FileInfo] = None
    output_path: str = ""
    output_folder: str = ""
    output_folder_missing: bool = False
    output_exists: bool = False
    output_auto: bool = False
    path_warning: str = ""


def validate_selections(current_text: str, previous_text: str, output_text: str) -> Validation:
    """Checks the three entries of the window. Hard problems set message and focus_field; soft problems are collected in warnings."""
    result = Validation()
    current = check_csv_file(current_text, "current month CSV file")
    if current.error:
        result.message, result.focus_field = current.error, "current"
        return result
    previous = check_csv_file(previous_text, "prior month CSV file")
    if previous.error:
        result.message, result.focus_field = previous.error, "previous"
        return result
    if os.path.normcase(current.path) == os.path.normcase(previous.path):  # type: ignore[arg-type]
        result.message, result.focus_field = "The current month CSV and the prior month CSV cannot be the same file.", "previous"
        return result

    out = clean_path_text(output_text)
    if not out:
        result.message, result.focus_field = "Enter or browse to the output XLSX file name and path.", "output"
        return result
    try:
        full_out = os.path.abspath(out)
    except (ValueError, OSError):
        result.message, result.focus_field = f"The output path is not valid, or it is too long:\n\n{out}", "output"
        return result
    if IS_WINDOWS and len(full_out) >= 260:
        result.message = (f"The output path is {len(full_out)} characters long. Windows programs, including Excel, cannot use paths of 260 characters "
                          f"or more. Choose a shorter folder or file name:\n\n{full_out}")
        result.focus_field = "output"
        return result
    if os.path.splitext(full_out)[1].lower() != ".xlsx":
        result.message, result.focus_field = f"The output file name must end with .xlsx:\n\n{full_out}", "output"
        return result
    if is_reserved_file_name(os.path.splitext(os.path.basename(full_out))[0]):
        result.message = f"Windows does not allow that output file name (CON, PRN, AUX, NUL, COM1-9 and LPT1-9 are reserved):\n\n{full_out}"
        result.focus_field = "output"
        return result
    if os.path.isdir(full_out):
        result.message, result.focus_field = f"The output path is a folder. Enter a file name ending with .xlsx:\n\n{full_out}", "output"
        return result
    if os.path.normcase(full_out) in (os.path.normcase(current.path), os.path.normcase(previous.path)):  # type: ignore[arg-type]
        result.message, result.focus_field = "The output file cannot be the same as one of the input CSV files.", "output"
        return result
    folder = os.path.dirname(full_out)
    if not folder:
        result.message, result.focus_field = f"The output path does not contain a folder:\n\n{full_out}", "output"
        return result
    # Fail now, not after the work has been done, if the folder cannot be written to.
    if os.path.isdir(folder):
        problem = folder_write_problem(folder)
        if problem:
            result.message, result.focus_field = f"The output folder cannot be written to:\n\n{folder}\n\n{problem}", "output"
            return result
    exists = os.path.isfile(full_out)
    if exists:  # an existing workbook that is open in Excel cannot be replaced
        try:
            with open(full_out, "r+b"):
                pass
        except OSError:
            result.message = f"The output file exists but cannot be overwritten. It may be open in Excel or read-only:\n\n{full_out}"
            result.focus_field = "output"
            return result
    if len(full_out) > 218:
        result.path_warning = (f"The output path is {len(full_out)} characters long. Excel often cannot open or save a workbook when the full path is longer than 218 "
                               f"characters, so opening it may fail at the end:\n\n{full_out}\n\nContinue anyway? (Choose No to pick a shorter path.)")

    result.warnings.extend(header_column_problems(current.header_fields, "Current month CSV"))
    result.warnings.extend(header_column_problems(previous.header_fields, "Prior month CSV"))
    if len(current.header_fields) != len(previous.header_fields):
        result.warnings.append(f"The two CSV files have a different number of columns (current: {len(current.header_fields)}, "
                               f"prior: {len(previous.header_fields)}), so they may be different export types.")
    for attr, path in (("current_info", current.path), ("previous_info", previous.path)):
        try:  # a failure here is not fatal; the file is then treated as having no launch date
            setattr(result, attr, get_quick_info(path))  # type: ignore[arg-type]
        except Exception:  # noqa: BLE001
            setattr(result, attr, None)
    result.is_valid = True
    result.current_path, result.previous_path = current.path or "", previous.path or ""
    result.output_path, result.output_folder = full_out, folder
    result.output_folder_missing = not os.path.isdir(folder)
    result.output_exists = exists
    return result


@dataclass
class FileStatus:
    kind: str  # Blank, Missing, NotCsv, Error, Ok
    text: str = ""
    info: Optional[FileInfo] = None


def get_file_status(path_text: Optional[str]) -> FileStatus:
    """What is shown under a path box: green check, red cross, or warning."""
    clean = clean_path_text(path_text)
    if not clean:
        return FileStatus("Blank")
    try:
        is_file, is_dir = os.path.isfile(clean), os.path.isdir(clean)
    except (OSError, ValueError):
        is_file = is_dir = False
    if not is_file:
        return FileStatus("Missing", "That is a folder, not a file." if is_dir else "File not found.")
    if os.path.splitext(clean)[1].lower() != ".csv":
        return FileStatus("NotCsv", "File exists, but it is not a .csv file.")
    try:
        info = get_quick_info(clean)
    except OSError as exc:
        return FileStatus("Error", f"File exists, but it could not be read: {exc}")
    parts = ["File found", format_bytes(info.length)]
    if info.deferred:
        parts.append("stored in the cloud only, not downloaded yet")
        if info.launch is not None:
            parts.append(f"launched {format_time_text(info.launch)} ({info.launch_source})")
        parts.append("launch date and network are read when the workbook is built")
        return FileStatus("Ok", " - ".join(parts), info)
    if info.launch is not None:
        parts.append(f"launched {format_time_text(info.launch)} ({info.launch_source}{'; approximate' if info.approximate else ''})")
        if approximate_date_note(info) is not None:
            parts.append("within an hour after midnight, so the real launch date may be the day before")
    else:
        parts.append("launch date/time not found in the file")
    if info.network.kind != "Unknown":
        parts.append("network: " + info.network.text + (" (from the first part of the file)" if info.sampled else ""))
    return FileStatus("Ok", " - ".join(parts), info)


# ----------------------------------------------------------------------------------------------------------------------
# Reading a CSV
# ----------------------------------------------------------------------------------------------------------------------
_IPV4_ROW_RE = re.compile(r"^\d{1,3}(\.\d{1,3}){3}$")
_IPV6_ROW_RE = re.compile(r"^[0-9A-Fa-f:]*:[0-9A-Fa-f:.]*$")
_QID_RE = re.compile(r"^\d+$")
KEY_COLUMNS = (0, 5, 7, 8, 9)  # IP, QID, Type, Severity, Port


class CsvFormatError(Exception):
    pass


def is_data_row(row: Sequence[str]) -> bool:
    """A data row has an IP address (IPv4 or IPv6) in column A and a numeric QID in column F. A report footer is not data."""
    if len(row) < 6:
        return False
    ip, qid = row[0].strip(), row[5].strip()
    return bool(_IPV4_ROW_RE.match(ip) or _IPV6_ROW_RE.match(ip)) and bool(_QID_RE.match(qid))


def row_key(row: Sequence[str]) -> Tuple[str, str, str, str, str]:
    n = len(row)
    return tuple(row[i] if i < n and row[i] is not None else "" for i in KEY_COLUMNS)  # type: ignore[return-value]


@dataclass
class CsvData:
    rows: List[List[str]]                      # rows[0] is the header
    row_keys: List[Optional[tuple]]            # aligned with rows; None for the header
    key_set: Set[tuple]
    header: List[str]
    column_count: int
    data_row_count: int
    footer_removed: int
    footer_preview: List[str]
    wrong_column_count_rows: int
    non_data_rows_inside: int
    type_counts: "collections.Counter[str]"
    ips: Set[str]
    host_start_earliest: Optional[dt.datetime]
    host_start_count: int


def read_csv_data(path: str) -> CsvData:
    """
    Read a Qualys CSV. The data begins at the first line that starts with IP,DNS (quotes optional); trailing non-data rows (a report footer)
    are removed. Keys, Type counts, IP addresses and the earliest host start time are worked out in one pass.
    """
    size = os.path.getsize(path)
    if sys.maxsize <= 2 ** 32 and size > 150 * 1024 * 1024:
        raise QualysError(f"This CSV is {format_bytes(size)} and this Python is 32-bit, which runs out of memory on large files. "
                          f"Install and use 64-bit Python.\n{path}")
    csv.field_size_limit(2 ** 31 - 1)
    rows: List[List[str]] = []
    try:
        with open(path, "r", encoding="utf-8-sig", errors="replace", newline="") as handle:
            header_line = None
            for line in handle:
                if HEADER_LINE_RE.match(line.lstrip("\ufeff")):
                    header_line = line
                    break
            if header_line is None:
                raise CsvFormatError(f"Could not find a header line beginning with IP,DNS in file: {path}")
            reader = csv.reader(_chain_lines(header_line, handle), strict=True)
            try:
                for fields in reader:
                    if fields:  # blank lines are skipped
                        rows.append(fields)
            except csv.Error as exc:
                raise CsvFormatError(f"The CSV could not be parsed (bad quoting or line structure) near line {reader.line_num} after the header "
                                     f"in file: {path} ({exc})") from exc
    except MemoryError as exc:
        raise QualysError(f"There is not enough memory to read this CSV ({format_bytes(size)}) after {len(rows):,} rows. "
                          f"Close other programs and try again.\n{path}") from exc

    removed: List[List[str]] = []
    while len(rows) > 1 and not is_data_row(rows[-1]):  # a file that ends with a data row loses nothing
        removed.insert(0, rows.pop())

    header = rows[0] if rows else []
    qid_index, results_index = 5, 21
    for index, name in enumerate(header):
        lowered = name.strip().lower()
        if lowered == "qid":
            qid_index = index
        elif lowered == "results":
            results_index = index

    type_counts: collections.Counter = collections.Counter()
    ips: Set[str] = set()
    keys: List[Optional[tuple]] = [None] * len(rows)
    key_set: Set[tuple] = set()
    wrong_count = non_data = host_count = 0
    earliest: Optional[dt.datetime] = None
    column_count = len(header)
    for i in range(1, len(rows)):
        row = rows[i]
        n = len(row)
        if n != column_count:
            wrong_count += 1
        type_text = row[7].strip() if n > 7 and row[7] is not None else ""
        type_counts[type_text or "(blank)"] += 1
        if n and row[0].strip():
            ips.add(row[0].strip())
        if not is_data_row(row):
            non_data += 1
        key = row_key(row)
        keys[i] = key
        key_set.add(key)
        if n > qid_index and n > results_index and row[qid_index] == "45038":  # Host Scan Time: the earliest start is the scan launch (about)
            m = _START_TIME_RE.search(row[results_index])
            if m:
                parsed = parse_date_text(m.group(1))
                if parsed is not None and launch_plausible(parsed):
                    host_count += 1
                    if earliest is None or parsed < earliest:
                        earliest = parsed

    preview = []
    for r in removed:
        text = ",".join(r)
        preview.append(text if len(text) <= 80 else text[:80] + "...")
    return CsvData(rows, keys, key_set, header, column_count, max(0, len(rows) - 1), len(removed), preview, wrong_count, non_data,
                   type_counts, ips, earliest, host_count)


def _chain_lines(first: str, rest: Iterable[str]) -> Iterable[str]:
    yield first
    yield from rest


def vuln_practice_count(type_counts: "collections.Counter[str]") -> int:
    return sum(count for name, count in type_counts.items() if name.strip().lower() in ("vuln", "practice"))


def type_count_text(type_counts: "collections.Counter[str]") -> str:
    if not type_counts:
        return "none"
    return ", ".join(f"{name} {type_counts[name]}" for name in sorted(type_counts, key=str.lower))


def update_info_from_data(info: Optional[FileInfo], file_path: str, data: CsvData) -> FileInfo:
    """
    Improve the quick result with every row of the CSV. A launch time from the Qualys scan list or the CSV header is kept. A launch time from
    the Host Scan Time results (or none at all) is replaced by the earliest host start found in all rows. Returns a new object.
    """
    import dataclasses
    st = os.stat(file_path)
    base = info if info is not None else FileInfo(path=os.path.abspath(file_path), name=os.path.basename(file_path), length=st.st_size,
                                                  file_created=file_created_time(st))
    if base.launch is not None and not base.approximate:
        return dataclasses.replace(base, sampled=False, deferred=False)
    if data.host_start_earliest is None:
        return dataclasses.replace(base, launch=None, launch_source="", approximate=False, sampled=False, deferred=False)
    return dataclasses.replace(base, launch=data.host_start_earliest, approximate=True, sampled=False, deferred=False,
                               launch_source=f"Host Scan Time, earliest start of {data.host_start_count} host(s)")


def print_import_summary(label: str, name: str, data: CsvData, info: Optional[FileInfo], profile: Optional[NetworkProfile]) -> None:
    say(f"{label}: {name}")
    say(f"    Columns: {data.column_count}; data rows: {data.data_row_count:,} ({type_count_text(data.type_counts)})")
    if info is not None:
        say(f"    {info_line(info)}")
    if profile is not None:
        say(f"    Network: {profile.text}")
    if data.footer_removed:
        say(f"    Non-data rows removed from the end of the file: {data.footer_removed}")
        for line in data.footer_preview:
            say(f"        {line}")
    else:
        say("    No footer detected; the last row is a data row and was kept.")
    if data.wrong_column_count_rows:
        say(f"    WARNING: {data.wrong_column_count_rows:,} data row(s) do not have {data.column_count} fields.")
    if data.non_data_rows_inside:
        say(f"    WARNING: {data.non_data_rows_inside:,} row(s) inside the file do not have an IP address and numeric QID.")


def csv_logic_checks(cur: CsvData, prev: CsvData, cur_profile: Optional[NetworkProfile], prev_profile: Optional[NetworkProfile],
                     cur_info: Optional[FileInfo], prev_info: Optional[FileInfo]) -> Tuple[List[str], List[str]]:
    """Returns (warnings, notes). Warnings must be confirmed by the user before the workbook is built; notes are only shown in the console."""
    warnings: List[str] = []
    notes: List[str] = []
    if cur.data_row_count == 0:
        warnings.append("The current month CSV has a header but no data rows.")
    if prev.data_row_count == 0:
        warnings.append("The prior month CSV has a header but no data rows.")
    if cur.column_count != prev.column_count:
        warnings.append(f"The CSV headers have a different number of columns (current: {cur.column_count}, prior: {prev.column_count}).")
    if cur_info is not None and prev_info is not None:  # prior month must be older (uses the launch times found in every row)
        problem = launch_order_problem(cur_info, prev_info)
        if problem:
            warnings.append(problem)
        else:
            gap = launch_gap_note(cur_info, prev_info)
            if gap:
                notes.append(gap)
    mismatch = network_mismatch_text(cur_profile, prev_profile)
    if mismatch:
        warnings.append(mismatch)
    if cur.data_row_count > 0 and prev.data_row_count > 0:
        shared = len(cur.key_set & prev.key_set)
        if shared == 0:
            warnings.append("The two CSV files have no rows in common (matching IP, QID, Type, Severity, and Port). They may be different scan types, "
                            "different clients, or the wrong files, so the Changes sheet would list every row.")
        else:
            notes.append(f"{shared:,} row key(s) appear in both CSV files.")
    if vuln_practice_count(cur.type_counts) == 0:
        notes.append("The current CSV has no Vuln or Practice rows, so the Stats worksheets and charts will be empty (Ig rows are not included in Stats).")
    if vuln_practice_count(prev.type_counts) == 0:
        notes.append("The prior CSV has no Vuln or Practice rows, so every item in the Stats tables will show as new.")
    return warnings, notes


# ----------------------------------------------------------------------------------------------------------------------
# Workbook: statistics
# ----------------------------------------------------------------------------------------------------------------------
# XlsxWriter writes no explicit row height when it equals Excel's default (15), and Excel then auto-fits rows with wrapped text. A hair above 15 forces
# an explicit height (it displays as 15), so a long, multi-line Results cell never makes a row tall.
ROW_HEIGHT = 15.0001
LARGE_WORKBOOK_ROWS = 150_000  # above this many rows in total the workbook is written row by row with little memory
CHANGES_SHEET_NAME = "Changes"      # rows in only one of the two months (it was called Comparison)
UNCHANGED_SHEET_NAME = "Unchanged"  # rows in both months


class WorkbookError(Exception):
    """The workbook could not be written (message is ready to show)."""


def safe_sheet_name(name: str, existing: Iterable[str] = ()) -> str:
    """A valid, unique (not case sensitive) worksheet name: no : \\ / ? * [ ], at most 31 characters, no leading or trailing apostrophe."""
    safe = re.sub(r"[:\\/?*\[\]]", "_", name or "").strip().strip("'").strip()
    if not safe:
        safe = "Sheet"
    if safe.lower() == "history":  # reserved by Excel
        safe += "_"
    safe = safe[:31]
    taken = {n.lower() for n in existing}
    base, counter = safe, 1
    while safe.lower() in taken:
        suffix = f"_{counter}"
        safe = base[: 31 - len(suffix)] + suffix
        counter += 1
    return safe


@dataclass
class ValueChange:
    """A number and its change from the prior month, shown as one cell: '17 (+3)'. The change is colored."""
    value: str
    change: str


def count_change_text(current: int, previous_counts: Dict[str, int], key: str) -> str:
    """The change of a count compared with the prior month: '+3', '-2', '-' (unchanged), or 'new' (not in the prior month at all)."""
    if key not in previous_counts:
        return "new"
    difference = current - previous_counts[key]
    return "-" if difference == 0 else (f"+{difference}" if difference > 0 else str(difference))


def position_change(key: str, position: int, previous_positions: Dict[str, int]) -> str:
    if key not in previous_positions:
        return "new"
    change = previous_positions[key] - position
    return "-" if change == 0 else (f"+{change}" if change > 0 else str(change))


def _rank(counts: Dict[str, int]) -> List[Tuple[str, int]]:
    return sorted(counts.items(), key=lambda kv: (-kv[1], kv[0].lower()))


def vuln_practice_rows(data: CsvData) -> List[List[str]]:
    """Only the Vuln and Practice rows (the header is left out). Worked out once per file."""
    out = []
    for row in data.rows[1:]:
        if len(row) > 7:
            kind = row[7].strip().lower()
            if kind == "vuln" or kind == "practice":
                out.append(row)
    return out


def top_ip_stats(cur_vp: List[List[str]], prev_vp: List[List[str]]) -> List[Tuple[str, int, int, str, str]]:
    """The 25 IPs with most Vuln and Practice rows: (ip, count, position, position change, count change)."""
    def counts(rows: List[List[str]]) -> Dict[str, int]:
        c: Dict[str, int] = {}
        for r in rows:
            ip = r[0] if r else ""
            if ip.strip():
                c[ip] = c.get(ip, 0) + 1
        return c
    prev_counts = counts(prev_vp)  # every IP of the prior month, not only its top 25
    previous_positions = {key: i + 1 for i, (key, _) in enumerate(_rank(prev_counts)[:25])}
    return [(ip, n, i + 1, position_change(ip, i + 1, previous_positions), count_change_text(n, prev_counts, ip))
            for i, (ip, n) in enumerate(_rank(counts(cur_vp))[:25])]


def _qid_sets(rows: List[List[str]]) -> Tuple[Dict[str, Set[str]], Dict[str, str]]:
    sets: Dict[str, Set[str]] = {}
    titles: Dict[str, str] = {}
    for r in rows:
        if len(r) < 7:
            continue
        qid, ip, title = r[5], r[0], r[6]
        if not qid.strip():
            continue
        sets.setdefault(qid, set())
        if ip.strip():
            sets[qid].add(ip)
        if qid not in titles and title.strip():
            titles[qid] = title
    return sets, titles


def top_qid_stats(cur_vp: List[List[str]], prev_vp: List[List[str]]) -> List[Tuple[str, str, int, int, str, str]]:
    """The 25 QIDs found on most distinct hosts: (qid, title, hosts, position, position change, hosts change)."""
    cur_sets, titles = _qid_sets(cur_vp)
    prev_sets, _ = _qid_sets(prev_vp)
    prev_counts = {q: len(s) for q, s in prev_sets.items()}  # every QID of the prior month, not only its top 25
    previous_positions = {key: i + 1 for i, (key, _) in enumerate(_rank(prev_counts)[:25])}
    ranked = _rank({q: len(s) for q, s in cur_sets.items()})[:25]
    return [(q, titles.get(q, ""), n, i + 1, position_change(q, i + 1, previous_positions), count_change_text(n, prev_counts, q))
            for i, (q, n) in enumerate(ranked)]


def top_ip_chart_stats(cur_vp: List[List[str]]) -> List[Tuple[str, int, int, int]]:
    stats: Dict[str, List[int]] = {}
    for r in cur_vp:
        ip = r[0]
        if not ip.strip():
            continue
        entry = stats.setdefault(ip, [0, 0])
        entry[0 if r[7].strip().lower() == "vuln" else 1] += 1
    ranked = sorted(stats.items(), key=lambda kv: (-(kv[1][0] + kv[1][1]), kv[0].lower()))[:25]
    return [(ip, v[0], v[1], v[0] + v[1]) for ip, v in ranked]


def top_qid_chart_stats(cur_vp: List[List[str]]) -> List[Tuple[str, int, int, int]]:
    """Per QID: hosts with a Vuln, hosts with a Practice, and distinct hosts in total (ranked by that total)."""
    vuln: Dict[str, Set[str]] = {}
    practice: Dict[str, Set[str]] = {}
    total: Dict[str, Set[str]] = {}
    for r in cur_vp:
        qid, ip = r[5], r[0]
        if not qid.strip():
            continue
        total.setdefault(qid, set())
        if ip.strip():
            total[qid].add(ip)
            (vuln if r[7].strip().lower() == "vuln" else practice).setdefault(qid, set()).add(ip)
    ranked = sorted(total.items(), key=lambda kv: (-len(kv[1]), kv[0].lower()))[:25]
    return [(q, len(vuln.get(q, ())), len(practice.get(q, ())), len(s)) for q, s in ranked]


def type_severity_counts(data: CsvData) -> Dict[Tuple[str, int], int]:
    counts = {(t, s): 0 for t in ("Vuln", "Practice", "Ig") for s in (5, 4, 3, 2, 1)}
    names = {"vuln": "Vuln", "practice": "Practice", "ig": "Ig"}
    for row in data.rows[1:]:
        if len(row) <= 8:
            continue
        kind = names.get(row[7].strip().lower())
        sev = row[8].strip()
        if kind and sev in ("1", "2", "3", "4", "5"):
            counts[(kind, int(sev))] += 1
    return counts


@dataclass
class Comparison:
    change_rows: List[List[str]]     # header, then the rows only in the current month, then the rows only in the prior month
    unchanged_rows: List[List[str]]  # header, then the rows in both months (as they appear in the current month)
    only_current: int
    only_previous: int
    in_both: int
    ig_excluded: int
    counts: Dict[str, int]           # 'New|Vuln', 'Unchanged|Practice', 'Resolved|Vuln', ... (Vuln and Practice rows only)


def compare_months(cur: CsvData, prev: CsvData, cur_sheet: str, prev_sheet: str) -> Comparison:
    """
    One pass over each file: which rows are only in the current month (new), only in the prior month (resolved), or in both (unchanged).
    Two rows are the same when they have the same IP, QID, Type, Severity and Port. Ig rows are left out of all three lists.
    """
    indexes = (0, 5, 6, 7, 8, 9, 16, 24)
    fallback = ("A", "F", "G", "H", "I", "J", "Q", "Y")
    source_header = cur.header or prev.header
    header = ["Only In Worksheet"]
    for i, index in enumerate(indexes):
        value = source_header[index].strip() if index < len(source_header) else ""
        header.append(value or fallback[i])
    change_rows: List[List[str]] = [header]
    unchanged_header = list(header)
    unchanged_header[0] = "In Both Worksheets"
    unchanged_rows: List[List[str]] = [unchanged_header]
    counts = {f"{status}|{kind}": 0 for status in ("New", "Unchanged", "Resolved") for kind in ("Vuln", "Practice")}
    both_label = f"{cur_sheet} + {prev_sheet}"
    only_cur = only_prev = in_both = ig = 0

    def pick(row: List[str], label: str) -> List[str]:
        return [label] + [row[i] if i < len(row) else "" for i in indexes]

    for i in range(1, len(cur.rows)):
        row = cur.rows[i]
        kind = row[7].strip().lower() if len(row) > 7 else ""
        in_prev = cur.row_keys[i] in prev.key_set
        if kind == "ig":
            if not in_prev:
                ig += 1
            continue
        if in_prev:
            status = "Unchanged"
            in_both += 1
            unchanged_rows.append(pick(row, both_label))
        else:
            status = "New"
            only_cur += 1
            change_rows.append(pick(row, cur_sheet))
        if kind == "vuln":
            counts[status + "|Vuln"] += 1
        elif kind == "practice":
            counts[status + "|Practice"] += 1
    for i in range(1, len(prev.rows)):
        if prev.row_keys[i] in cur.key_set:
            continue
        row = prev.rows[i]
        kind = row[7].strip().lower() if len(row) > 7 else ""
        if kind == "ig":
            ig += 1
            continue
        only_prev += 1
        change_rows.append(pick(row, prev_sheet))
        if kind == "vuln":
            counts["Resolved|Vuln"] += 1
        elif kind == "practice":
            counts["Resolved|Practice"] += 1
    say(f"Comparison: {only_cur:,} row(s) only in '{cur_sheet}' (new), {only_prev:,} row(s) only in '{prev_sheet}' (resolved), "
        f"{in_both:,} row(s) in both months, {ig:,} Ig row(s) excluded.")
    return Comparison(change_rows, unchanged_rows, only_cur, only_prev, in_both, ig, counts)


# ----------------------------------------------------------------------------------------------------------------------
# Workbook: writing
# ----------------------------------------------------------------------------------------------------------------------
_NUMBER_COLUMNS = {5, 8, 9}  # QID, Severity, Port in the CSV (stored as numbers so they sort and filter like numbers)


def _cell(value: Any, number: bool = False) -> Tuple[str, Any]:
    """('n', int) for a plain whole number in a numeric column, otherwise ('s', text) cut to Excel's cell limit."""
    if value is None:
        return "s", ""
    if isinstance(value, int):
        return "n", value
    text = str(value)
    if number and text.isdigit() and text.isascii() and len(text) <= 15 and (text == "0" or not text.startswith("0")):
        return "n", int(text)
    if len(text) > EXCEL_MAX_CELL:
        STATE.cells_truncated += 1
        text = text[: EXCEL_MAX_CELL - len(" ...(truncated)")] + " ...(truncated)"
    return "s", text


def _write_value(ws: Any, r: int, c: int, value: Any, fmt: Any = None, number: bool = False) -> None:
    kind, v = _cell(value, number)
    if kind == "n":
        ws.write_number(r, c, v, fmt)
    elif v != "":
        ws.write_string(r, c, v, fmt)  # always text: a value that starts with = can never become a formula


def fit_widths(rows: Sequence[Sequence[Any]], max_width: float = 100.0, extra: float = 3.0, bold_header_factor: float = 1.15) -> Dict[int, float]:
    """
    Column widths that show every value in full (the sheets do not wrap text): the longest value of each column, plus room for the filter
    button at the end of the header, and never wider than max_width. A long free-text column such as Results therefore shows the beginning
    of its text; the whole text is still in the cell. (Excel's own AutoFit is not available when the workbook is written directly, so the
    width is worked out from the number of characters; bold header text counts a little wider.)
    """
    widest: List[float] = []
    for r, row in enumerate(rows):
        try:
            lengths = list(map(len, row))
        except TypeError:  # a value that is not text
            lengths = [len(str(v)) if v is not None else 0 for v in row]
        if len(lengths) > len(widest):
            widest.extend([0.0] * (len(lengths) - len(widest)))
        if r == 0:
            lengths = [n * bold_header_factor for n in lengths]
        for c, n in enumerate(lengths):
            if n > widest[c]:
                widest[c] = n
    return {c: float(min(max(w + extra, 8.43), max_width)) for c, w in enumerate(widest)}


class SheetFormats:
    def __init__(self, wb: Any) -> None:
        self.header = wb.add_format({"bold": True, "bg_color": "#C0C0C0", "text_wrap": True, "valign": "top"})  # stats sheets (taller header row)
        self.header_nowrap = wb.add_format({"bold": True, "bg_color": "#C0C0C0", "valign": "top"})
        # No wrapped text anywhere on the data sheets: with a fixed row height, wrapping would show only the last line of a value that is wider
        # than its column (192.168.120.254 would look like 20.254).
        self.cell = wb.add_format({"valign": "top"})
        self.cell_red = wb.add_format({"valign": "top", "font_color": "#FF0000"})      # only in the current month (new)
        self.cell_green = wb.add_format({"valign": "top", "font_color": "#00B050"})    # only in the prior month (resolved)
        self.title = wb.add_format({"bold": True, "font_size": 12})
        self.plain = wb.add_format({"valign": "top"})
        self.text_left = wb.add_format({"num_format": "@", "align": "left", "valign": "top"})
        self.center = wb.add_format({"align": "center", "valign": "vcenter"})
        self.center_bold_gray = wb.add_format({"align": "center", "valign": "vcenter", "bold": True, "bg_color": "#C0C0C0"})
        self.helper_header = wb.add_format({"bold": True})
        self.sev_red = wb.add_format({"font_color": "#FF0000"})
        self.sev_green = wb.add_format({"font_color": "#00B050"})
        self.sev_bold = wb.add_format({"bold": True})



def _write_data_sheet(ws: Any, fm: SheetFormats, rows: Sequence[Sequence[Any]], number_columns: Set[int], widths: Optional[Dict[int, float]] = None,
                      row_formats: Sequence[Tuple[int, int, Any]] = ()) -> None:
    """
    A sheet that is a plain table: gray bold header row, NO text wrapping, row height 15 (long text never makes rows tall), filter, frozen header.
    Columns are fitted to their content (fit_widths) unless widths are given. row_formats is a list of (first row, last row, cell format) for
    rows that use another format (for example red text); rows are numbered from 0, and the header is row 0.
    """
    write_string, write_number, set_row = ws.write_string, ws.write_number, ws.set_row
    header_format, cell_format = fm.header_nowrap, fm.cell
    limit = EXCEL_MAX_CELL
    suffix = " ...(truncated)"
    for r, row in enumerate(rows):
        set_row(r, ROW_HEIGHT)
        if r == 0:
            for c, value in enumerate(row):
                _write_value(ws, 0, c, value, header_format)
            continue
        row_format = cell_format
        for first, last, special in row_formats:
            if first <= r <= last:
                row_format = special
                break
        for c, value in enumerate(row):  # the hot loop: written without helper calls (it runs once per cell)
            if not value:
                continue
            if c in number_columns and value.isdigit() and value.isascii() and len(value) <= 15 and (value == "0" or value[0] != "0"):
                write_number(r, c, int(value), row_format)
                continue
            if len(value) > limit:
                STATE.cells_truncated += 1
                value = value[: limit - len(suffix)] + suffix
            write_string(r, c, value, row_format)  # always text: a value that starts with = can never become a formula
    if rows and rows[0]:
        ws.autofilter(0, 0, max(len(rows) - 1, 0), len(rows[0]) - 1)
        ws.freeze_panes(1, 0)
    fitted = fit_widths(rows)
    fitted.update(widths or {})
    for column, width in fitted.items():
        ws.set_column(column, column, width)


def _write_value_change(ws: Any, r: int, c: int, item: ValueChange, fm: SheetFormats) -> None:
    """Writes '17 (+3)' with only the change colored, like the Type Severity sheet: +N red, -N green, bold for '-' (unchanged) and 'new'."""
    change = item.change
    fragment = fm.sev_red if change.startswith("+") else (fm.sev_green if change.startswith("-") and change != "-" else fm.sev_bold)
    try:
        ws.write_rich_string(r, c, f"{item.value} (", fragment, change, ")", fm.plain)
    except Exception:  # noqa: BLE001 - the text is still correct without the colors
        ws.write_string(r, c, f"{item.value} ({change})", fm.plain)


def _write_grouped_stats(ws: Any, fm: SheetFormats, title: str, header: List[str], blocks: List[dict], empty_message: str, widths: Sequence[float],
                         left_text_column: Optional[int]) -> None:
    """
    Title, header, then one summary row per item followed by a collapsed group of detail rows (summary rows are above their group).
    A summary value that is a ValueChange is written as 'value (change)' with the change colored.
    """
    ws.outline_settings(True, False, True, False)  # visible outline, summary rows ABOVE the detail rows
    ws.set_row(0, ROW_HEIGHT)
    ws.write_string(0, 0, title, fm.title)
    ws.set_row(1, 24)
    for c, name in enumerate(header):
        ws.write_string(1, c, name, fm.header)
    r = 2
    if not blocks:
        ws.set_row(r, ROW_HEIGHT)
        ws.write_string(r, 0, empty_message, fm.plain)
    for block in blocks:
        summary = block["summary"]
        has_detail = bool(block["detail"])
        ws.set_row(r, ROW_HEIGHT, None, {"collapsed": True} if has_detail else {})
        for c, value in enumerate(summary):
            if isinstance(value, ValueChange):
                _write_value_change(ws, r, c, value, fm)
            else:
                _write_value(ws, r, c, value, fm.plain, number=(c == 0 and str(value).isdigit()))
        r += 1
        if has_detail:
            ws.set_row(r, ROW_HEIGHT, None, {"level": 1, "hidden": True})
            for c, name in enumerate(block["detail_header"]):
                if name != "":
                    ws.write_string(r, c, name, fm.header_nowrap)
                else:
                    ws.write_blank(r, c, None, fm.header_nowrap)
            r += 1
            for detail in block["detail"]:
                ws.set_row(r, ROW_HEIGHT, None, {"level": 1, "hidden": True})
                for c, value in enumerate(detail):
                    _write_value(ws, r, c, value, fm.text_left if c == left_text_column else fm.plain)
                r += 1
    ws.freeze_panes(2, 0)
    for c, w in enumerate(widths):
        ws.set_column(c, c, w)


def _axis_scale(max_total: int, spacer: int, gridlines_above: int) -> Tuple[Optional[float], Optional[float]]:
    """(major unit, maximum) of the value axis, so that there is room above the tallest column for the label."""
    if max_total <= 0:
        return None, None
    if gridlines_above > 0:
        major = max(1, -(-max_total // 5))
        major = max(major, spacer)
        maximum = (max_total // major + gridlines_above) * major
        while maximum < max_total + spacer:
            major += 1
            maximum = (max_total // major + gridlines_above) * major
        return float(major), float(maximum)
    return None, float(math.ceil((max_total + spacer * 2.25) * 1.08))


def _add_stacked_chart(wb: Any, ws: Any, sheet: str, title: str, first_row: int, rows: int, spacer: int, max_total: int, gridlines_above: int,
                       x_offset: int, y_offset: int) -> None:
    """A stacked column chart with an invisible third series that carries the rotated 'V / P / T' label above every column."""
    from xlsxwriter.utility import xl_col_to_name
    cat_col, vuln_col, prac_col, spacer_col, text_col = 52, 53, 54, 56, 57
    last = first_row + rows - 1

    def ref(col: int) -> list:
        return [sheet, first_row, col, last, col]

    chart = wb.add_chart({"type": "column", "subtype": "stacked"})
    chart.add_series({"name": "Vuln", "categories": ref(cat_col), "values": ref(vuln_col), "fill": {"color": "#FF0000"}, "gap": 100, "overlap": 100})
    chart.add_series({"name": "Practice", "categories": ref(cat_col), "values": ref(prac_col), "fill": {"color": "#0070C0"}})
    label_col = xl_col_to_name(text_col)
    chart.add_series({
        "name": "Values", "categories": ref(cat_col), "values": ref(spacer_col), "fill": {"none": True}, "border": {"none": True},
        "data_labels": {
            "value": True, "position": "inside_base", "font": {"bold": True, "size": 10, "color": "#000000", "rotation": -90},  # upward: V at the bottom, T at the top
            "custom": [{"value": f"='{sheet}'!${label_col}${first_row + 1 + i}"} for i in range(rows)],
        },
    })
    chart.set_title({"name": title})
    chart.set_legend({"position": "right", "delete_series": [2]})
    # OOXML angles are clockwise, so a negative angle reads upward, like the 45 degrees Excel itself uses
    chart.set_x_axis({"num_font": {"rotation": -45, "size": 7}})
    major, maximum = _axis_scale(max_total, spacer, gridlines_above)
    y_axis: Dict[str, Any] = {"major_gridlines": {"visible": True}, "min": 0}
    if major:
        y_axis["major_unit"] = major
    if maximum:
        y_axis["max"] = maximum
    chart.set_y_axis(y_axis)
    chart.set_size({"width": 1266, "height": 480})  # 950 x 360 points
    ws.insert_chart(0, 0, chart, {"x_offset": x_offset, "y_offset": y_offset})


def _add_clustered_chart(wb: Any, ws: Any, sheet: str, title: str, header_row: int, rows: int, series: Sequence[Tuple[str, int, str]], x_offset: int,
                         y_offset: int, width: int = 827, height: int = 440) -> None:
    """
    A clustered column chart (the series side by side) with the values above the columns. The categories are in column BA (52) of the helper table
    whose header is on header_row; series is a list of (name, column, color).
    """
    first, last = header_row + 1, header_row + rows
    chart = wb.add_chart({"type": "column"})
    for index, (name, column, color) in enumerate(series):
        options: Dict[str, Any] = {
            "name": name, "categories": [sheet, first, 52, last, 52], "values": [sheet, first, column, last, column], "fill": {"color": color},
            "data_labels": {"value": True, "position": "outside_end", "font": {"size": 9}},
        }
        if index == 0:
            options["gap"] = 80
        chart.add_series(options)
    chart.set_title({"name": title})
    chart.set_legend({"position": "bottom"})
    chart.set_y_axis({"major_gridlines": {"visible": True}, "min": 0})
    chart.set_size({"width": width, "height": height})
    ws.insert_chart(0, 0, chart, {"x_offset": x_offset, "y_offset": y_offset})


def build_workbook(output_path: str, cur: CsvData, prev: CsvData, cur_sheet_base: str, prev_sheet_base: str) -> None:
    """
    Write the comparison workbook. The workbook is written to a temporary file in the same folder and then moved over the output file,
    so a failure never leaves a half-written workbook, and a workbook that is open in Excel gives a clear message.
    """
    if xlsxwriter is None:
        raise WorkbookError("The xlsxwriter package is not installed. Install it with:  pip install xlsxwriter")
    for label, data in (("current month", cur), ("prior month", prev)):
        if len(data.rows) > EXCEL_MAX_ROWS:
            raise WorkbookError(f"The {label} CSV has {data.data_row_count:,} data rows, but an Excel worksheet holds at most 1,048,575. "
                                f"It is too large for one worksheet.")

    names: List[str] = []
    cur_name = safe_sheet_name(cur_sheet_base, names)
    names.append(cur_name)
    prev_name = safe_sheet_name(prev_sheet_base, names)
    names.append(prev_name)
    changes_name = safe_sheet_name(CHANGES_SHEET_NAME, names)
    names.append(changes_name)
    unchanged_name = safe_sheet_name(UNCHANGED_SHEET_NAME, names)
    names.append(unchanged_name)
    ips_name = safe_sheet_name("Stats - Top IPs", names)
    names.append(ips_name)
    qids_name = safe_sheet_name("Stats - Top QIDs", names)
    names.append(qids_name)
    severity_name = safe_sheet_name("Type Severity", names)
    names.append(severity_name)
    charts_name = safe_sheet_name("Stats charts", names)
    say(f"Worksheet names: current month = '{cur_name}', prior month = '{prev_name}'")

    say("Working out the comparison and the statistics...")
    cur_vp, prev_vp = vuln_practice_rows(cur), vuln_practice_rows(prev)
    comparison = compare_months(cur, prev, cur_name, prev_name)
    change_rows, unchanged_rows = comparison.change_rows, comparison.unchanged_rows
    if len(change_rows) > EXCEL_MAX_ROWS:
        raise WorkbookError(f"The {changes_name} worksheet would need {len(change_rows):,} rows, but an Excel worksheet holds at most 1,048,576. "
                            f"The two files are too different to compare in one workbook.")
    if len(unchanged_rows) > EXCEL_MAX_ROWS:
        raise WorkbookError(f"The {unchanged_name} worksheet would need {len(unchanged_rows):,} rows, but an Excel worksheet holds at most 1,048,576.")
    if len(change_rows) == 1:
        change_rows.append(["No differences found (excluding Ig rows)" if comparison.ig_excluded else "No differences found"] + [""] * 8)
    if len(unchanged_rows) == 1:
        unchanged_rows.append(["No items were found in both months (excluding Ig rows)"] + [""] * 8)

    ip_stats = top_ip_stats(cur_vp, prev_vp)
    qid_stats = top_qid_stats(cur_vp, prev_vp)
    by_ip: Dict[str, List[List[str]]] = {}
    by_qid: Dict[str, List[List[str]]] = {}
    for r in cur_vp:
        by_ip.setdefault(r[0], []).append(r)
        by_qid.setdefault(r[5], []).append(r)
    ip_chart, qid_chart = top_ip_chart_stats(cur_vp), top_qid_chart_stats(cur_vp)
    cur_sev, prev_sev = type_severity_counts(cur), type_severity_counts(prev)

    # The workbook is written row by row, with little memory, when the data is large.
    constant_memory = (len(cur.rows) + len(prev.rows) + len(change_rows) + len(unchanged_rows)) > LARGE_WORKBOOK_ROWS
    folder = os.path.dirname(output_path) or "."
    temp_path = os.path.join(folder, f".{os.path.basename(output_path)}.{uuid.uuid4().hex}.tmp")
    say("Writing the workbook" + (" (large file: low-memory mode)..." if constant_memory else "..."))
    try:
        wb = xlsxwriter.Workbook(temp_path, {"constant_memory": constant_memory, "strings_to_numbers": False, "strings_to_formulas": False,
                                             "strings_to_urls": False, "nan_inf_to_errors": True})
        fm = SheetFormats(wb)
        # The worksheets are created in their final order; Changes is first (and is the sheet that is open), Unchanged is second.
        ws_changes = wb.add_worksheet(changes_name)
        ws_unchanged = wb.add_worksheet(unchanged_name)
        ws_cur = wb.add_worksheet(cur_name)
        ws_prev = wb.add_worksheet(prev_name)
        ws_ips = wb.add_worksheet(ips_name)
        ws_qids = wb.add_worksheet(qids_name)
        ws_sev = wb.add_worksheet(severity_name)
        ws_charts = wb.add_worksheet(charts_name)
        ws_changes.activate()
        ws_changes.set_first_sheet()

        # Changes and Unchanged: column D (Title) 50 wide, H (Threat) 100 wide, the rest fitted to their content.
        fixed_widths = {3: 50.0, 7: 100.0}
        # Changes: the rows are written as two blocks, first the rows only in the current month (red), then the rows only in the prior month (green).
        only_cur, only_prev = comparison.only_current, comparison.only_previous
        colored = []
        if only_cur:
            colored.append((1, only_cur, fm.cell_red))
        if only_prev:
            colored.append((1 + only_cur, only_cur + only_prev, fm.cell_green))
        _write_data_sheet(ws_changes, fm, change_rows, {2, 5, 6}, fixed_widths, colored)
        _write_data_sheet(ws_unchanged, fm, unchanged_rows, {2, 5, 6}, fixed_widths)
        _write_data_sheet(ws_cur, fm, cur.rows, _NUMBER_COLUMNS)
        _write_data_sheet(ws_prev, fm, prev.rows, _NUMBER_COLUMNS)

        # Stats - Top IPs
        blocks = []
        for ip, count, position, position_delta, count_delta in ip_stats:
            details = {}
            for r in by_ip.get(ip, []):
                details[(r[5], r[6], r[7].strip())] = None
            ordered = sorted(details, key=lambda k: (k[0].lower(), k[2].lower(), k[1].lower()))
            blocks.append({"summary": [ip, ValueChange(str(count), count_delta), ValueChange(str(position), position_delta), ""],
                           "detail_header": ["", "QID", "Title", "Type"], "detail": [["", q, t, ty] for q, t, ty in ordered]})
        _write_grouped_stats(ws_ips, fm, "Top 25 IPs by Total QID Count - Vuln and Practice",
                             ["IP", "Total QID Count (change) / QID", "Position (change) / Title", "Type"], blocks,
                             "No Vuln or Practice rows were found in the current CSV.", [20, 32, 70, 22], 1)

        # Stats - Top QIDs
        blocks = []
        for qid, title, hosts, position, position_delta, hosts_delta in qid_stats:
            details = {}
            for r in by_qid.get(qid, []):
                if r[0].strip():
                    details[(r[0], r[1], r[7].strip())] = None
            ordered = sorted(details, key=lambda k: (k[0].lower(), k[2].lower(), k[1].lower()))
            blocks.append({"summary": [qid, title, ValueChange(str(hosts), hosts_delta), ValueChange(str(position), position_delta)],
                           "detail_header": ["", "IPs", "DNS", "Type"], "detail": [["", ip, dns, ty] for ip, dns, ty in ordered]})
        _write_grouped_stats(ws_qids, fm, "Top 25 QIDs by Total Hosts - Vuln and Practice",
                             ["QID", "Title / IP", "Total Hosts (change) / DNS", "Position (change) / Type"], blocks,
                             "No Vuln or Practice rows were found in the current CSV.", [16, 62, 32, 28], None)

        # Type Severity: "count (+change)" with the change coloured (red more, green fewer, bold when unchanged)
        ws_sev.set_row(0, ROW_HEIGHT)
        ws_sev.write_string(0, 0, "Type Severity Summary", fm.title)
        ws_sev.set_row(1, ROW_HEIGHT)
        for c, name in enumerate(["Type", "Severity 5", "Severity 4", "Severity 3", "Severity 2", "Severity 1"]):
            ws_sev.write_string(1, c, name, fm.center_bold_gray)
        for i, kind in enumerate(["Vuln", "Practice", "Ig"]):
            r = 2 + i
            ws_sev.set_row(r, ROW_HEIGHT)
            ws_sev.write_string(r, 0, kind, fm.center)
            for j, severity in enumerate([5, 4, 3, 2, 1]):
                now, before = cur_sev[(kind, severity)], prev_sev[(kind, severity)]
                delta = now - before
                change_text = f"+{delta}" if delta > 0 else (str(delta) if delta < 0 else "-")
                color = fm.sev_red if delta > 0 else (fm.sev_green if delta < 0 else fm.sev_bold)
                try:
                    ws_sev.write_rich_string(r, 1 + j, f"{now} (", color, change_text, ")", fm.center)
                except Exception:  # noqa: BLE001 - e.g. a writing mode without rich strings
                    ws_sev.write_string(r, 1 + j, f"{now} ({change_text})", fm.center)
        for c in range(6):
            ws_sev.set_column(c, c, 14)

        # Stats charts: helper tables far to the right (column BA), and the two charts
        helper: Dict[int, Dict[int, Any]] = {}
        max_ip = max((t for *_, t in ip_chart), default=0)
        max_qid = max((t for *_, t in qid_chart), default=0)
        ip_spacer = max(12, math.ceil(max_ip * 0.45)) if max_ip > 0 else 12     # invisible label-anchor height above each column
        qid_spacer = max(5, math.ceil(max_qid * 0.19)) if max_qid > 0 else 5
        # header rows 0 (BA1) and 34 (BA35); the data rows follow them
        for header_row, label, data, spacer in ((0, "IP", ip_chart, ip_spacer), (34, "QID", qid_chart, qid_spacer)):
            helper.setdefault(header_row, {})
            for c, name in enumerate([label, "Vuln", "Practice", "Total"]):
                helper[header_row][52 + c] = ("h", name)
            for i, (key, v, p, t) in enumerate(data):
                helper.setdefault(header_row + 1 + i, {}).update({52: ("s", key), 53: ("n", v), 54: ("n", p), 55: ("n", t), 56: ("n", spacer),
                                                                   57: ("s", f"V:{v}    P:{p}    T:{t}")})
        # Chart 3: Vuln and Practice findings by severity, prior month next to current month (helper table header on row 70, column BA).
        severity_header_row, status_header_row = 69, 79
        severity_rows = []
        for severity in (5, 4, 3, 2, 1):
            prior_count = prev_sev[("Vuln", severity)] + prev_sev[("Practice", severity)]
            current_count = cur_sev[("Vuln", severity)] + cur_sev[("Practice", severity)]
            severity_rows.append((f"Severity {severity}", prior_count, current_count))
        severity_has_data = any(p or c for _, p, c in severity_rows)
        helper[severity_header_row] = {52: ("h", "Severity"), 53: ("h", "Prior month"), 54: ("h", "Current month")}
        for i, (label, prior_count, current_count) in enumerate(severity_rows):
            helper[severity_header_row + 1 + i] = {52: ("s", label), 53: ("n", prior_count), 54: ("n", current_count)}
        # Chart 4: Vuln and Practice findings that are new, unchanged or resolved (the Changes and Unchanged worksheets).
        status_rows = [(kind, comparison.counts[f"New|{kind}"], comparison.counts[f"Unchanged|{kind}"], comparison.counts[f"Resolved|{kind}"])
                       for kind in ("Vuln", "Practice")]
        status_has_data = any(n or u or r for _, n, u, r in status_rows)
        helper[status_header_row] = {52: ("h", "Type"), 53: ("h", "New (only in current month)"), 54: ("h", "Unchanged (in both months)"),
                                     55: ("h", "Resolved (only in prior month)")}
        for i, (label, new_count, unchanged_count, resolved_count) in enumerate(status_rows):
            helper[status_header_row + 1 + i] = {52: ("s", label), 53: ("n", new_count), 54: ("n", unchanged_count), 55: ("n", resolved_count)}
        if not ip_chart and not qid_chart:
            helper.setdefault(0, {})[0] = ("m", "No Vuln or Practice rows were found in the current CSV, so no charts were created.")
        for r in sorted(helper):
            ws_charts.set_row(r, ROW_HEIGHT)
            for c in sorted(helper[r]):
                kind, value = helper[r][c]
                if kind == "h":
                    ws_charts.write_string(r, c, value, fm.helper_header)
                elif kind == "n":
                    ws_charts.write_number(r, c, value)
                else:
                    _write_value(ws_charts, r, c, value)
        if ip_chart:
            _add_stacked_chart(wb, ws_charts, charts_name, "Top 25 IPs by QID Count - Vuln and Practice", 1, len(ip_chart), ip_spacer, max_ip, 3, 27, 27)
        if qid_chart:
            _add_stacked_chart(wb, ws_charts, charts_name, "Top 25 QIDs by Total Hosts - Vuln and Practice", 35, len(qid_chart), qid_spacer, max_qid, 2, 27, 560)
        # Gray = prior month or unchanged, blue = current month, red = new (only in the current month), green = resolved (only in the prior month).
        if severity_has_data:
            _add_clustered_chart(wb, ws_charts, charts_name, "Vuln and Practice findings by severity - prior month vs current month", severity_header_row, 5,
                                 [("Prior month", 53, "#808080"), ("Current month", 54, "#0070C0")], 27, 1093)
        if status_has_data:
            _add_clustered_chart(wb, ws_charts, charts_name, "Vuln and Practice findings - new, unchanged, and resolved", status_header_row, 2,
                                 [("New", 53, "#FF0000"), ("Unchanged", 54, "#808080"), ("Resolved", 55, "#00B050")], 880, 1093)
        wb.close()
        try:
            os.replace(temp_path, output_path)
        except PermissionError as exc:
            raise WorkbookError(f"The workbook was written, but the output file could not be replaced. Is it open in Excel?\n{output_path}\n{exc}") from exc
        temp_path = ""
    except WorkbookError:
        raise
    except MemoryError as exc:
        raise WorkbookError("There is not enough memory to write this workbook. Close other programs and try again.") from exc
    except OSError as exc:
        reason = "The disk may be full, or the folder may be read-only. " if getattr(exc, "errno", None) in (errno.ENOSPC, errno.EACCES, errno.EROFS) else ""
        raise WorkbookError(f"The workbook could not be written: {reason}{exc}") from exc
    except Exception as exc:  # noqa: BLE001 - XlsxWriter's own exceptions
        if type(exc).__module__.startswith("xlsxwriter"):
            raise WorkbookError(f"The workbook could not be written: {exc}") from exc
        raise
    finally:
        if temp_path and os.path.exists(temp_path):
            try:
                os.remove(temp_path)
            except OSError:
                pass
    if not os.path.isfile(output_path) or os.path.getsize(output_path) == 0:
        raise WorkbookError(f"The workbook was not found or is empty after writing: {output_path}")


def open_with_default_program(path: str) -> Optional[str]:
    """Open a file with its default program. Returns None, or the reason it could not be opened."""
    try:
        if IS_WINDOWS:
            os.startfile(path)  # type: ignore[attr-defined]  # noqa: S606
        elif sys.platform == "darwin":
            import subprocess
            subprocess.Popen(["open", path])
        else:
            import subprocess
            subprocess.Popen(["xdg-open", path])
        return None
    except Exception as exc:  # noqa: BLE001
        return str(exc)


# ----------------------------------------------------------------------------------------------------------------------
# Qualys API: addresses, sign-in, XML
# ----------------------------------------------------------------------------------------------------------------------
RETRY_DELAY_SECONDS = 5          # wait before a dropped connection is retried
MAX_NETWORK_ATTEMPTS = 3
MAX_LIMIT_RETRIES = 4            # HTTP 409 (API limit) retries


class Progress:
    """What the Qualys functions use to report status, write the log, and see a Stop request. Safe to use from a worker thread."""

    def __init__(self, status_callback: Optional[Callable[[str], None]] = None, log_callback: Optional[Callable[[str], None]] = None) -> None:
        self._cancel = threading.Event()
        self._status_callback = status_callback
        self._log_callback = log_callback

    def cancel(self) -> None:
        self._cancel.set()

    @property
    def cancelled(self) -> bool:
        return self._cancel.is_set()

    def check(self) -> None:
        if self._cancel.is_set():
            raise Cancelled(CANCEL_MESSAGE)

    def status(self, text: str) -> None:
        if self._status_callback:
            self._status_callback(text)

    def log(self, text: str) -> None:
        say(f"[{time.strftime('%H:%M:%S')}] Qualys: {text}")
        if self._log_callback:
            self._log_callback(text)


def get_qualys_base_url(text: Optional[str]) -> str:
    """
    Turn what is in the platform box into a safe base address, https://host or https://host:port.
    The text is parsed as a real address, so https://qualysapi.qualys.com@other.example (the real host is the part after the @) is refused.
    Only https is accepted, so the credentials are never sent unencrypted.
    """
    clean = clean_path_text(text)
    if not clean:
        raise QualysError("Choose or enter the Qualys API server URL.")
    m = re.search(r"https?://\S+", clean)
    if m:
        candidate = m.group(0)
    elif re.match(r"^[A-Za-z0-9.-]+\.[A-Za-z]{2,}(:\d+)?(/\S*)?$", clean):
        candidate = "https://" + clean
    else:
        raise QualysError(f"The Qualys API server URL is not valid:\n\n{clean}")
    if re.search(r"[\\\s\x00-\x1f]", candidate):
        raise QualysError(f"The Qualys API server URL is not valid:\n\n{clean}")
    try:
        parts = urllib.parse.urlsplit(candidate)
        port = parts.port
        user = parts.username
        host = parts.hostname
    except ValueError as exc:
        raise QualysError(f"The Qualys API server URL is not valid:\n\n{clean}") from exc
    if parts.scheme != "https":
        raise QualysError("The Qualys API server URL must start with https:// so the credentials are not sent unencrypted.")
    if user is not None or "@" in parts.netloc:
        raise QualysError("The Qualys API server URL contains a user name part (text before an @ sign). That is a common way to disguise another "
                          f"web site, so it is refused:\n\n{clean}")
    if not host or not re.match(r"^[A-Za-z0-9.-]+$", host):
        raise QualysError(f"The Qualys API server URL has no valid host name:\n\n{clean}")
    return "https://" + host + (f":{port}" if port not in (None, 443) else "")


def is_known_qualys_host(base_url: str) -> bool:
    """Is the host a Qualys cloud address (qualys.com, qualys.eu, qualys.in, qualys.ca, or a sub-domain of them)?"""
    host = (urllib.parse.urlsplit(base_url).hostname or "").lower()
    return any(host == s or host.endswith("." + s) for s in ("qualys.com", "qualys.eu", "qualys.in", "qualys.ca"))


def make_auth_header(username: Optional[str], password: Optional[str]) -> str:
    if is_blank(username):
        raise QualysError("Enter the Qualys user name.")
    if ":" in str(username):
        raise QualysError("A Qualys user name cannot contain a colon (:). With basic authentication the colon separates the user name from the password.")
    if not password:
        raise QualysError("Enter the Qualys password.")
    return "Basic " + base64.b64encode(f"{str(username).strip()}:{password}".encode("utf-8")).decode("ascii")


def template_id_from_text(text: Optional[str]) -> Optional[int]:
    if is_blank(text):
        return None
    m = re.search(r"\bID\s+(\d+)\b", str(text)) or re.match(r"^\s*(\d+)\s*$", str(text))
    return int(m.group(1)) if m else None


def parse_xml_safely(text: str) -> ET.Element:
    """
    Read XML from Qualys without trusting it. A document with an ENTITY declaration is refused (that is what makes entity bombs and external
    entities possible), the DOCTYPE line that Qualys puts in its answers is dropped, and the XML declaration is removed so the text decodes once.
    """
    t = text.lstrip("\ufeff").lstrip()
    if re.search(r"<!ENTITY", t, re.IGNORECASE):
        raise ValueError("XML entity declarations are not allowed")
    t = re.sub(r"^<\?xml[^>]*\?>", "", t, flags=re.IGNORECASE)
    t = re.sub(r"<!DOCTYPE[^>\[]*(\[.*?\])?\s*>", "", t, flags=re.IGNORECASE | re.DOTALL)
    return ET.fromstring(t)


def qualys_error_text(body: Optional[str]) -> str:
    if is_blank(body):
        return ""
    try:
        root = parse_xml_safely(str(body))
        parts = []
        code, text = root.find(".//CODE"), root.find(".//TEXT")
        if code is not None and not is_blank(code.text):
            parts.append("Qualys error code " + code.text.strip())  # type: ignore[union-attr]
        if text is not None and not is_blank(text.text):
            parts.append(text.text.strip())  # type: ignore[union-attr]
        if parts:
            return ": ".join(parts)
    except (ET.ParseError, ValueError):
        pass
    return snippet(body, 300)


def qualys_xml(text: Optional[str], context: str) -> ET.Element:
    """Parse an answer from Qualys; an answer that is an error (SIMPLE_RETURN with a CODE) raises a QualysError with the full text."""
    if is_blank(text):
        raise QualysError(f"Qualys returned an empty response ({context}).")
    try:
        root = parse_xml_safely(str(text))
    except (ET.ParseError, ValueError) as exc:
        raise QualysError(f"Qualys returned a response that could not be read as XML ({context}):\n{snippet(text, 400)}") from exc
    if root.tag == "SIMPLE_RETURN" and root.find(".//CODE") is not None:
        raise QualysError(f"Qualys reported an error ({context}): {qualys_error_text(text)}\nFull response from Qualys:\n{snippet(text, 1200)}")
    return root


def xml_text(node: ET.Element, path: str) -> str:
    child = node.find(path)
    return (child.text or "").strip() if child is not None and child.text is not None else ""


# ----------------------------------------------------------------------------------------------------------------------
# Qualys API: one HTTPS call, with retries
# ----------------------------------------------------------------------------------------------------------------------
@dataclass
class HttpResult:
    status: int = 0
    text: str = ""
    bytes: int = 0
    rate_remaining: str = ""
    to_wait: str = ""
    location: str = ""
    network_error: Optional[str] = None   # may go away if the call is repeated
    fatal: str = ""                       # will not (a write error, an answer that is too large); never retried


def tls_context() -> ssl.SSLContext:
    """Only TLS 1.2 or newer; the server certificate and host name are verified against the system certificate store."""
    if STATE.tls_context is None:
        ctx = ssl.create_default_context()
        ctx.minimum_version = ssl.TLSVersion.TLSv1_2
        STATE.tls_context = ctx
    return STATE.tls_context


def proxy_for(host: str) -> Optional[Tuple[str, int, Dict[str, str]]]:
    """The Windows/environment proxy for an https address, as (host, port, tunnel headers), or None."""
    try:
        if urllib.request.proxy_bypass(host):
            return None
        proxy = urllib.request.getproxies().get("https")
        if not proxy:
            return None
        if "://" not in proxy:
            proxy = "http://" + proxy
        parts = urllib.parse.urlsplit(proxy)
        headers: Dict[str, str] = {}
        if parts.username:
            token = base64.b64encode(f"{urllib.parse.unquote(parts.username)}:{urllib.parse.unquote(parts.password or '')}".encode()).decode()
            headers["Proxy-Authorization"] = "Basic " + token
        return parts.hostname or "", parts.port or 8080, headers
    except Exception:  # noqa: BLE001 - fall back to a direct connection
        return None


def _decompress(decomp: Any, chunk: bytes) -> Iterable[bytes]:
    """Decompress in bounded pieces, so a tiny 'compression bomb' cannot allocate gigabytes in one step."""
    data = chunk
    while True:
        out = decomp.decompress(data, 4 * 1024 * 1024)
        if out:
            yield out
        data = decomp.unconsumed_tail
        if not data:
            return


def http_once(url: str, auth: str, method: str = "GET", body: Optional[str] = None, out_path: Optional[str] = None, response_timeout: float = 120,
              stall_timeout: float = 120, label: Optional[str] = None, progress: Optional[Progress] = None) -> HttpResult:
    """
    One HTTPS call. Returns a result instead of raising for HTTP and network failures; only Stop (Cancelled) and file-creation errors raise.
    The answer goes to out_path as a stream (any size) or, without out_path, into memory (at most MAX_MEMORY_BYTES).
    Redirects are never followed, so the credentials can never be sent to another address.
    response_timeout: how long to wait for Qualys to start answering (it may prepare a large file first).
    stall_timeout: how long a transfer may go without any data. There is no overall limit, so a large download is never cut off while data arrives.
    Stop is honoured within a fraction of a second, even while waiting for Qualys.
    """
    result = HttpResult()
    parts = urllib.parse.urlsplit(url)
    host, port = parts.hostname or "", parts.port or 443
    path = (parts.path or "/") + ("?" + parts.query if parts.query else "")
    context = tls_context()
    proxy = proxy_for(host)
    started = time.monotonic()
    done = threading.Event()
    state = {"waiting": True}
    sock_holder: Dict[str, Any] = {"sock": None}

    def watcher() -> None:
        while not done.wait(0.25):
            if progress is not None and progress.cancelled:
                sock = sock_holder["sock"]
                if sock is not None:
                    try:
                        sock.shutdown(socket.SHUT_RDWR)
                    except OSError:
                        pass
                    try:
                        sock.close()
                    except OSError:
                        pass
                return
            if state["waiting"] and label and progress is not None:
                progress.status(f"{label}: waiting for Qualys to prepare the file, {format_elapsed(time.monotonic() - started)} elapsed")

    headers = {"X-Requested-With": "CompareQualysCSVs", "Authorization": auth, "User-Agent": "CompareQualysCSVs", "Accept": "*/*",
               "Accept-Encoding": "gzip", "Connection": "close"}
    data = None
    if method == "POST":
        data = (body or "").encode("utf-8")
        headers["Content-Type"] = "application/x-www-form-urlencoded"

    conn: Optional[http.client.HTTPSConnection] = None
    target: Any = None
    watcher_thread = threading.Thread(target=watcher, daemon=True)
    try:
        try:
            if proxy:
                conn = http.client.HTTPSConnection(proxy[0], proxy[1], timeout=30, context=context)
                conn.set_tunnel(host, port, headers=proxy[2])
            else:
                conn = http.client.HTTPSConnection(host, port, timeout=30, context=context)
            conn.connect()
        except ssl.SSLCertVerificationError as exc:
            result.fatal = (f"The security certificate of {host} could not be verified, so no credentials were sent: {exc}. "
                            "Check the platform address, and that this computer trusts the certificate (a company proxy may need its certificate installed).")
            return result
        except (OSError, http.client.HTTPException) as exc:
            if progress is not None and progress.cancelled:
                raise Cancelled(CANCEL_MESSAGE) from exc
            result.network_error = f"Could not connect to {host}: {exc}"
            return result

        sock = conn.sock
        sock_holder["sock"] = sock
        watcher_thread.start()
        if progress is not None and progress.cancelled:  # Stop was pressed while connecting
            raise Cancelled(CANCEL_MESSAGE)
        try:
            sock.settimeout(response_timeout)
            conn.request(method, path, body=data, headers=headers)
            response = conn.getresponse()
        except (socket.timeout, TimeoutError):
            if progress is not None and progress.cancelled:
                raise Cancelled(CANCEL_MESSAGE) from None
            result.network_error = f"Qualys did not start answering within {response_timeout:g} seconds."
            return result
        except (OSError, http.client.HTTPException, ValueError) as exc:
            if progress is not None and progress.cancelled:
                raise Cancelled(CANCEL_MESSAGE) from exc
            result.network_error = str(exc) or exc.__class__.__name__
            return result

        state["waiting"] = False
        result.status = response.status
        result.rate_remaining = response.getheader("X-RateLimit-Remaining") or ""
        result.to_wait = response.getheader("X-RateLimit-ToWait-Sec") or ""
        result.location = response.getheader("Location") or ""
        if not 200 <= response.status < 300:  # includes redirects, which are not followed; only a small part of the answer is read
            try:
                result.text = response.read(65536).decode("utf-8", "replace")
            except (OSError, http.client.HTTPException):
                pass
            return result

        if out_path:
            try:
                target = open(out_path, "wb")
            except OSError as exc:
                raise QualysError(f"Could not create the file {out_path}: {exc}") from exc
        memory = bytearray()
        encoding = (response.getheader("Content-Encoding") or "").lower()
        decomp = zlib.decompressobj(16 + zlib.MAX_WBITS) if "gzip" in encoding else (zlib.decompressobj() if "deflate" in encoding else None)
        content_length = response.getheader("Content-Length")
        expected = int(content_length) if content_length and content_length.isdigit() else None
        try:
            sock.settimeout(stall_timeout)
        except OSError:
            pass
        raw_total = 0
        last_report = 0.0
        while True:
            try:
                chunk = response.read(65536)
            except (socket.timeout, TimeoutError):
                if progress is not None and progress.cancelled:
                    raise Cancelled(CANCEL_MESSAGE) from None
                result.network_error = f"No data was received for {stall_timeout:g} seconds, so the transfer was treated as stalled."
                break
            except http.client.IncompleteRead as exc:
                chunk = exc.partial
                result.network_error = "The connection closed before all the data arrived."
                if not chunk:
                    break
            except (OSError, http.client.HTTPException, ValueError) as exc:
                if progress is not None and progress.cancelled:
                    raise Cancelled(CANCEL_MESSAGE) from exc
                result.network_error = "The connection was interrupted: " + (str(exc) or exc.__class__.__name__)
                break
            if not chunk:
                break
            raw_total += len(chunk)
            try:
                pieces = list(_decompress(decomp, chunk)) if decomp is not None else [chunk]
            except zlib.error as exc:
                result.fatal = f"Qualys sent data that could not be decompressed: {exc}"
                break
            failed = False
            for piece in pieces:
                if target is not None:
                    try:
                        target.write(piece)
                    except OSError as exc:  # disk full, folder became read-only: not a network problem, so not retried
                        result.fatal = f"Could not write the downloaded data to disk ({exc}). Is the disk full, or is the folder read-only?"
                        failed = True
                        break
                else:
                    memory.extend(piece)
                    if len(memory) > MAX_MEMORY_BYTES:
                        result.fatal = (f"Qualys sent an answer larger than {format_bytes(MAX_MEMORY_BYTES)}, which is far more than any normal "
                                        f"answer, so it was stopped.")
                        failed = True
                        break
                result.bytes += len(piece)
            if failed:
                break
            if progress is not None:
                if progress.cancelled:
                    raise Cancelled(CANCEL_MESSAGE)
                now = time.monotonic()
                if label and now - last_report >= 0.25:
                    last_report = now
                    elapsed = now - started
                    message = f"{label}: {format_bytes(result.bytes)}"
                    if expected:
                        message += f" of about {format_bytes(expected)} ({min(100.0, 100.0 * raw_total / expected):.0f}%)" if decomp is None else f" ({min(100.0, 100.0 * raw_total / expected):.0f}%)"
                    if elapsed >= 1:
                        message += f", {format_bytes(result.bytes / elapsed)}/s"
                    progress.status(message + f", {format_elapsed(elapsed)} elapsed")
        if not result.fatal and not result.network_error:
            if expected is not None and raw_total < expected:  # a connection that closes early can look like a normal end of file
                result.network_error = f"The transfer ended early: received {format_bytes(raw_total)} of the {format_bytes(expected)} that Qualys announced."
            elif decomp is not None and not decomp.eof:
                result.network_error = "The compressed data ended early."
        if target is None and not result.fatal:
            result.text = bytes(memory).decode("utf-8", "replace")
        return result
    finally:
        done.set()
        if target is not None:
            try:
                target.close()
            except OSError:
                pass
        if conn is not None:
            try:
                conn.close()
            except OSError:
                pass


def wait_seconds(seconds: float, message: str, progress: Optional[Progress], since: Optional[float] = None) -> None:
    """Wait without freezing anything; Stop is honoured within a fraction of a second. The message counts down to the next attempt."""
    end = time.monotonic() + seconds
    while True:
        remaining = end - time.monotonic()
        if remaining <= 0:
            return
        if progress is not None:
            progress.check()
            text = message
            if since is not None:
                text += f", {format_elapsed(time.monotonic() - since)} elapsed"
            progress.status(text + f" (next attempt in {int(remaining) + 1} s)")
        time.sleep(min(0.25, remaining))


def qualys_request(base_url: str, auth: str, path: str, method: str = "GET", params: Optional[Dict[str, str]] = None, out_path: Optional[str] = None,
                   response_timeout: float = 120, stall_timeout: float = 120, label: Optional[str] = None, progress: Optional[Progress] = None,
                   retry_network: bool = False) -> HttpResult:
    """One Qualys API call. A dropped connection is retried (when allowed), an API limit (HTTP 409) is waited out, everything else raises."""
    query = urllib.parse.urlencode(params or {}, quote_via=urllib.parse.quote)
    url = base_url.rstrip("/") + path
    body = None
    if method == "GET" and query:
        url += "?" + query
    elif method == "POST":
        body = query
    attempts = MAX_NETWORK_ATTEMPTS if retry_network else 1
    network_attempts = limit_retries = 0
    while True:
        result = http_once(url, auth, method, body, out_path, response_timeout, stall_timeout, label, progress)
        if result.fatal:
            raise QualysError(result.fatal)
        if result.network_error is not None:
            network_attempts += 1
            if network_attempts < attempts:
                if progress is not None:
                    progress.log(f"Connection problem: {result.network_error} Retrying in {RETRY_DELAY_SECONDS} seconds (attempt {network_attempts + 1} of {attempts}).")
                wait_seconds(RETRY_DELAY_SECONDS, "Connection problem; retrying", progress)
                continue
            raise QualysError(f"Could not complete the request to Qualys. {result.network_error}")
        if 200 <= result.status < 300:
            return result
        if result.status in (301, 302, 303, 307, 308):  # never followed: the credentials must not go anywhere else
            raise QualysError(f"Qualys answered with a redirect (HTTP {result.status}) to '{snippet(result.location, 200)}'. For safety the program does not follow "
                              f"redirects, so your user name and password are never sent to another address. Check the platform address: it must be the "
                              f"API server (qualysapi...), not the web login address.")
        if result.status == 409 and limit_retries < MAX_LIMIT_RETRIES:
            limit_retries += 1
            wait = 20
            if result.to_wait.isdigit() and int(result.to_wait) > 0:
                wait = int(result.to_wait) + 1
            if wait > 180:
                raise QualysError(f"The Qualys API limit was reached. Qualys says to wait {result.to_wait} seconds before the next call, so try again later. "
                                  f"{qualys_error_text(result.text)}")
            if progress is not None:
                progress.log(f"Qualys API limit reached. Waiting {wait} seconds before retrying.")
            wait_seconds(wait, "Qualys API limit reached; waiting to retry", progress)
            continue
        detail = qualys_error_text(result.text)
        messages = {
            401: "Qualys rejected the user name or password (HTTP 401).",
            403: "This Qualys account is not allowed to use this API function (HTTP 403).",
            404: "The Qualys API server URL or API path was not found (HTTP 404). Check the platform URL; it must be the API server (qualysapi...), "
                 "not the web login address.",
            409: "The Qualys API limit was reached (HTTP 409).",
        }
        raise QualysError(f"{messages.get(result.status, f'Qualys returned HTTP {result.status}.')} {detail}".strip())


def get_scan_list(base_url: str, auth: str, days_back: int, progress: Optional[Progress] = None) -> List[dict]:
    """Finished scans from the last N days (without a start date Qualys lists only 30 days, too short for a month-over-month comparison)."""
    after = (dt.datetime.now(UTC) - dt.timedelta(days=days_back)).strftime("%Y-%m-%dT%H:%M:%SZ")
    result = qualys_request(base_url, auth, "/api/2.0/fo/scan/", "GET", {"action": "list", "state": "Finished", "launched_after_datetime": after},
                            response_timeout=180, progress=progress, retry_network=True)
    root = qualys_xml(result.text, "scan list")
    scans = []
    for node in root.iterfind(".//SCAN_LIST/SCAN"):
        scans.append({"Title": xml_text(node, "TITLE"), "Ref": xml_text(node, "REF"), "Type": xml_text(node, "TYPE"), "Target": xml_text(node, "TARGET"),
                      "Processed": xml_text(node, "PROCESSED"), "Launch": parse_date_text(xml_text(node, "LAUNCH_DATETIME"), assume_utc=True)})
    scans.sort(key=lambda s: s["Launch"] or dt.datetime.min.replace(tzinfo=UTC), reverse=True)
    return scans


def get_scan_template_choices(base_url: str, auth: str, progress: Optional[Progress] = None) -> List[str]:
    """Scan report templates as 'Title (ID n)'. (The template list is part of the older /msp/ API.)"""
    result = qualys_request(base_url, auth, "/msp/report_template_list.php", "GET", progress=progress, retry_network=True)
    root = qualys_xml(result.text, "report template list")
    choices = []
    for node in root.iter():
        if node.find("ID") is not None and node.find("TEMPLATE_TYPE") is not None and xml_text(node, "TEMPLATE_TYPE") == "Scan":
            ident = xml_text(node, "ID")
            if ident.isdigit():
                choices.append(f"{xml_text(node, 'TITLE')} (ID {ident})")
    return sorted(choices, key=str.lower)


# ----------------------------------------------------------------------------------------------------------------------
# Downloaded files: names, checks, saving
# ----------------------------------------------------------------------------------------------------------------------
_INVALID_NAME_CHARS_RE = re.compile(r'[<>:"/\\|?*\x00-\x1f]')


def suggested_base_name(scan: dict) -> str:
    """Part of the scan title plus the launch date, e.g. 'October External_20261002'."""
    title = _INVALID_NAME_CHARS_RE.sub(" ", str(scan.get("Title", "")))
    title = re.sub(r"\s+", " ", title).strip().rstrip(".").strip()[:60].strip() or "Qualys scan"
    launch = scan.get("Launch")
    return f"{title}_{date_text(launch, '%Y%m%d') if launch is not None else 'undated'}"


def base_name_from_text(text: Optional[str]) -> str:
    """Remove a file extension the user may have typed, so the same base name works for every format."""
    name = clean_path_text(text)
    for ext in (".csv", ".xml", ".pdf", ".html", ".htm", ".zip"):
        if name.lower().endswith(ext):
            name = name[: -len(ext)]
            break
    return name.strip().rstrip(".").strip()


def target_path(folder: str, base: str, key: str, html_kind: str = "zip") -> str:
    names = {"csv": base + ".csv", "xml": base + ".xml", "pdf": base + ".pdf", "html": base + (".html" if html_kind == "html" else "_html.zip")}
    return os.path.join(folder, names[key])


def html_folder_path(folder: str, base: str) -> str:
    return os.path.join(folder, base + "_html")


def temp_download_path(folder: str, base: str, key: str) -> str:
    return os.path.join(folder, f"{base}.{key}.download")


def read_file_bytes(path: str, part: str, count: int) -> bytes:
    with open(path, "rb") as handle:
        if part == "tail":
            size = handle.seek(0, os.SEEK_END)
            handle.seek(max(0, size - count))
        return handle.read(count)


def xml_root_name(head_text: str) -> str:
    text = re.sub(r"<\?.*?\?>", "", head_text, flags=re.DOTALL)
    text = re.sub(r"<!--.*?-->", "", text, flags=re.DOTALL)
    text = re.sub(r"<!DOCTYPE[^>\[]*(\[.*?\])?\s*>", "", text, flags=re.DOTALL | re.IGNORECASE)
    m = re.search(r"<([A-Za-z_][\w.\-:]*)", text)
    return m.group(1) if m else ""


def html_kind_of(path: str) -> str:
    head = read_file_bytes(path, "head", 4096)
    if head[:2] == b"PK":
        return "zip"
    text = head.decode("utf-8", "replace").lstrip("\ufeff").lstrip()
    if text.startswith("<") and re.search(r"<html|<!doctype html|<head|<body", text, re.IGNORECASE):
        return "html"
    return "unknown"


def download_problem(path: str, kind: str) -> Optional[str]:
    """None when the downloaded file looks right for its kind (csv, xml, pdf, zip, html); otherwise a message saying why not. Reads only the ends."""
    size = os.path.getsize(path)
    if size == 0:
        return "Qualys returned an empty file (0 bytes)."
    head = read_file_bytes(path, "head", 8192)
    head_text = head.decode("utf-8", "replace").lstrip("\ufeff").lstrip()
    is_zip = head[:2] == b"PK"
    if head_text.startswith("<") and size < 100000 and "<SIMPLE_RETURN" in head_text and "<CODE>" in head_text:  # an error instead of the file
        return f"Qualys returned an error instead of the file: {qualys_error_text(head_text)}\nFull response from Qualys:\n{snippet(head_text, 1500)}"
    if kind == "csv":
        if is_zip:
            return "Qualys returned a ZIP file instead of a CSV."
        if head_text.startswith("<"):
            return f"Qualys returned XML or HTML instead of a CSV. It starts with:\n{snippet(head_text, 300)}"
        fmt = test_csv_format(path)
        if fmt.error:
            return f"The downloaded file could not be read: {fmt.error}"
        if not fmt.is_valid:
            preview = "\n".join(fmt.preview) if fmt.preview else "(empty)"
            return f"The downloaded file does not contain the expected header line beginning with IP,DNS.\n\nFirst lines of the file:\n{preview}"
    elif kind == "xml":
        if is_zip:
            return "Qualys returned a ZIP file instead of an XML file."
        if not head_text.startswith("<"):
            return f"The file does not look like XML. It starts with:\n{snippet(head_text, 300)}"
        root = xml_root_name(head_text)
        if root and f"</{root}>" not in read_file_bytes(path, "tail", 16384).decode("utf-8", "replace"):
            return f"The XML file looks incomplete: the closing </{root}> tag was not found at the end of the file."
    elif kind == "pdf":
        if is_zip:
            return "Qualys returned a ZIP file instead of a PDF."
        if not head_text.startswith("%PDF-"):
            return f"The file does not look like a PDF. It starts with:\n{snippet(head_text, 200)}"
        if "%%EOF" not in read_file_bytes(path, "tail", 8192).decode("latin-1"):
            return "The PDF looks incomplete: the end-of-file marker was not found."
    elif kind == "zip":
        if not is_zip:
            return f"The file is not a ZIP file. It starts with:\n{snippet(head_text, 200)}"
        try:
            with zipfile.ZipFile(path) as archive:
                if not archive.namelist():
                    return "The HTML report ZIP is empty."
        except (zipfile.BadZipFile, OSError) as exc:
            return f"The HTML report ZIP could not be opened (it may be incomplete): {exc}"
    elif kind == "html":
        if not re.search(r"<html|<!doctype html|<head|<body", head_text, re.IGNORECASE):
            return f"The file does not look like an HTML page. It starts with:\n{snippet(head_text, 200)}"
    return None


def expand_html_zip(zip_path: str, folder_path: str, progress: Optional[Progress] = None) -> str:
    """
    Unzip an HTML report into a folder. Files go into a temporary folder first and are moved into place only when all were extracted.
    Entries that would be written outside the folder are refused, and so is a ZIP with too many files or too much data (counted while
    unpacking, so a ZIP that lies about its sizes is stopped too). The ZIP is deleted after a complete extraction.
    """
    temp_folder = folder_path + ".extracting"
    if os.path.exists(temp_folder):
        shutil.rmtree(temp_folder)
    os.makedirs(temp_folder)
    root = os.path.abspath(temp_folder)
    count = 0
    unpacked = 0
    complete = False
    try:
        with zipfile.ZipFile(zip_path) as archive:
            infos = archive.infolist()
            if len(infos) > MAX_ZIP_ENTRIES:
                raise QualysError(f"The ZIP holds {len(infos):,} entries, more than the {MAX_ZIP_ENTRIES:,} allowed, so it was not unpacked.")
            if sum(i.file_size for i in infos) > MAX_ZIP_BYTES:
                raise QualysError(f"The ZIP would unpack to {format_bytes(sum(i.file_size for i in infos))}, more than the {format_bytes(MAX_ZIP_BYTES)} allowed, so it was not unpacked.")
            for info in infos:
                if info.is_dir():
                    continue
                name = info.filename.replace("\\", "/")
                destination = os.path.abspath(os.path.join(root, *[p for p in name.split("/") if p not in ("", ".")]))
                if os.path.isabs(name) or re.match(r"^[A-Za-z]:", name) or os.path.commonpath([root, destination]) != root:
                    raise QualysError(f"The ZIP contains a file path that points outside the folder: {info.filename}")
                os.makedirs(os.path.dirname(destination), exist_ok=True)
                with archive.open(info) as source, open(destination, "wb") as out:
                    while True:
                        block = source.read(1024 * 1024)
                        if not block:
                            break
                        unpacked += len(block)
                        if unpacked > MAX_ZIP_BYTES:
                            raise QualysError(f"The ZIP unpacked to more than {format_bytes(MAX_ZIP_BYTES)}, so it was stopped.")
                        out.write(block)
                count += 1
                if progress is not None and count % 10 == 1:
                    progress.check()
                    progress.status(f"Unzipping the HTML report: file {count} of {len(infos)}")
        if count == 0:
            raise QualysError("The HTML report ZIP did not contain any files.")
        complete = True
    finally:
        if not complete and os.path.exists(temp_folder):
            shutil.rmtree(temp_folder, ignore_errors=True)
    if os.path.exists(folder_path):
        shutil.rmtree(folder_path)
    os.rename(temp_folder, folder_path)
    try:
        os.remove(zip_path)
    except OSError:
        pass
    if progress is not None:
        progress.log(f"Unzipped {count} file(s) into {folder_path} and removed the ZIP.")
    return folder_path


def set_file_times(path: str, when: dt.datetime) -> None:
    """Give a downloaded file the scan launch time (used only for the default newest / next-oldest suggestions)."""
    stamp = to_utc(when).timestamp()
    os.utime(path, (stamp, stamp))
    if IS_WINDOWS:  # the creation time needs the Windows API
        import ctypes
        from ctypes import wintypes
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.CreateFileW.argtypes = [wintypes.LPCWSTR, wintypes.DWORD, wintypes.DWORD, wintypes.LPVOID, wintypes.DWORD, wintypes.DWORD, wintypes.HANDLE]
        kernel32.CreateFileW.restype = wintypes.HANDLE
        kernel32.SetFileTime.argtypes = [wintypes.HANDLE, ctypes.POINTER(wintypes.FILETIME), ctypes.POINTER(wintypes.FILETIME), ctypes.POINTER(wintypes.FILETIME)]
        kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
        handle = kernel32.CreateFileW(path, 0x100, 7, None, 3, 0x80, None)  # FILE_WRITE_ATTRIBUTES, share all, OPEN_EXISTING, NORMAL
        if handle == wintypes.HANDLE(-1).value:
            raise OSError(ctypes.get_last_error(), "could not open the file to set its creation time")
        try:
            ticks = int((stamp + 11644473600) * 10_000_000)
            filetime = wintypes.FILETIME(ticks & 0xFFFFFFFF, ticks >> 32)
            if not kernel32.SetFileTime(handle, ctypes.byref(filetime), None, None):
                raise OSError(ctypes.get_last_error(), "SetFileTime failed")
        finally:
            kernel32.CloseHandle(handle)


@dataclass
class SavedFile:
    key: str
    path: str
    bytes: int


def complete_download(temp_path: str, key: str, folder: str, base: str, scan: dict, failure_prefix: str, nbytes: int, started: float, unzip: bool,
                      progress: Optional[Progress]) -> SavedFile:
    """Check the temporary file for its format, move it to its final name, remember the launch time (CSV), and optionally unzip an HTML report."""
    label = dict(FORMATS)[key]
    if progress is not None:
        progress.status(f"Checking the downloaded {label} file...")
    kind = key
    html_kind = "zip"
    if key == "html":
        html_kind = html_kind_of(temp_path)
        html_kind = "zip" if html_kind == "unknown" else html_kind
        kind = html_kind
    problem = download_problem(temp_path, kind)
    if problem:
        raise QualysError(f"{failure_prefix}\n{problem}")
    if progress is not None:
        if key == "csv":
            fmt = test_csv_format(temp_path)
            progress.log(f"CSV check passed: header found on line {fmt.header_line} with {len(fmt.header_fields)} columns.")
        else:
            progress.log(f"{label} check passed ({format_bytes(nbytes)}).")
    final = target_path(folder, base, key, html_kind)
    os.replace(temp_path, final)
    launch = scan.get("Launch")
    if key == "csv" and launch is not None:
        try:
            save_launch_record(final, launch, scan.get("Ref", ""), scan.get("Title", ""), os.path.getsize(final))
            if progress is not None:
                progress.log(f"Remembered the scan launch time ({format_time_text(launch)}) for this CSV.")
        except OSError as exc:
            if progress is not None:
                progress.log(f"Could not remember the scan launch time: {exc}")
    if launch is not None:
        try:
            set_file_times(final, launch)
        except Exception as exc:  # noqa: BLE001
            if progress is not None:
                progress.log(f"Could not set the file dates to the scan launch time: {exc}")
    result_path = final
    if key == "html" and html_kind == "zip" and unzip:
        try:
            result_path = expand_html_zip(final, html_folder_path(folder, base), progress)
        except Cancelled:
            raise
        except Exception as exc:  # noqa: BLE001 - the ZIP is kept
            if progress is not None:
                progress.log(f"The HTML report could not be unzipped ({exc}). The ZIP was kept: {final}")
            result_path = final
    if progress is not None:
        progress.log(f"Saved {label}: {result_path} ({format_bytes(nbytes)}). Time {format_elapsed(time.monotonic() - started)}.")
    return SavedFile(key, result_path, nbytes)


def save_scan_results_csv(base_url: str, auth: str, scan: dict, folder: str, base: str, role: str, progress: Optional[Progress]) -> SavedFile:
    """
    The CSV scan results, the same as Download > CSV on the scan in Qualys:
    POST /api/2.0/fo/scan/  action=fetch  scan_ref=...  mode=extended  output_format=csv_extended
    Qualys prepares the file and then sends it; it is streamed to a temporary file, checked, and moved into place.
    """
    started = time.monotonic()
    temp = temp_download_path(folder, base, "csv")
    context = (f"Scan: '{scan.get('Title')}'\nScan reference: {scan.get('Ref')}\nFormat: CSV\n"
               f"Method: scan results download (mode=extended, output_format=csv_extended)")
    if progress is not None:
        progress.log(f"Requesting the CSV scan results for '{scan.get('Title')}' (scan reference {scan.get('Ref')}). Qualys prepares the file before "
                     f"it starts sending it, which can take several minutes for a large scan.")
    try:
        try:
            download = qualys_request(base_url, auth, "/api/2.0/fo/scan/", "POST",
                                      {"action": "fetch", "scan_ref": str(scan.get("Ref")), "mode": "extended", "output_format": "csv_extended"},
                                      out_path=temp, response_timeout=1800, stall_timeout=180, label=f"Downloading the {role} month CSV from Qualys",
                                      progress=progress, retry_network=True)
        except (Cancelled, QualysError) as exc:
            if isinstance(exc, Cancelled):
                raise
            raise QualysError(f"Qualys could not provide the CSV scan results.\n{context}\nWhat went wrong: {exc}") from exc
        if progress is not None:
            progress.log(f"Received {format_bytes(download.bytes)} in {format_elapsed(time.monotonic() - started)}. Checking the file.")
        return complete_download(temp, "csv", folder, base, scan, f"The CSV download did not produce a usable file.\n{context}", download.bytes, started, False, progress)
    finally:
        if os.path.exists(temp):
            try:
                os.remove(temp)
            except OSError:
                pass


# ----------------------------------------------------------------------------------------------------------------------
# Reports from a template (HTML, XML, PDF, and optionally CSV)
# ----------------------------------------------------------------------------------------------------------------------
@dataclass
class ReportJob:
    key: str
    label: str
    report_id: str
    template_id: int
    context: str


def report_failure_text(format_label: str, scan: dict, template_id: int, report_id: str, node: ET.Element) -> str:
    """The full explanation shown when Qualys ends a report in a failed state: IDs, state, every status field, and the raw entry."""
    lines = [f"Qualys could not generate the {format_label} report.", "", f"Report ID: {report_id}", f"Final state: {xml_text(node, 'STATUS/STATE')}",
             f"Format: {format_label}", f"Scan: '{scan.get('Title')}'", f"Scan reference: {scan.get('Ref')}", f"Template ID: {template_id}"]
    for name, path in (("Report title", "TITLE"), ("Report type", "TYPE"), ("Output format", "OUTPUT_FORMAT"), ("Launched by", "USER_LOGIN"),
                       ("Launched", "LAUNCH_DATETIME"), ("Size", "SIZE"), ("Expires", "EXPIRATION_DATETIME")):
        value = xml_text(node, path)
        if value:
            lines.append(f"{name}: {value}")
    lines += ["", "Status returned by Qualys:"]
    status = node.find("STATUS")
    if status is not None:
        lines += [f"    {child.tag}: {(child.text or '').strip()}" for child in status]
    else:
        lines.append("    (no status element was returned)")
    lines += ["", "Report entry exactly as Qualys returned it:", snippet(ET.tostring(node, encoding="unicode"), 2000), "",
              f"To see the same status in Qualys, open Reports > Reports and look for report ID {report_id}."]
    return "\n".join(lines)


def start_report(base_url: str, auth: str, template_id: int, scan: dict, key: str, progress: Optional[Progress]) -> ReportJob:
    """Launch one report (one format per report). Qualys builds it in the background, so several can be launched first and collected afterwards."""
    label = dict(FORMATS)[key]
    title = f"CompareQualysCSVs - {scan.get('Title')} ({label})"[:128]
    context = (f"Scan: '{scan.get('Title')}'\nScan reference: {scan.get('Ref')}\nTemplate ID: {template_id}\nFormat: {label}\n"
               f"Method: report from a template")
    if progress is not None:
        progress.log(f"Requesting a {label} report for scan '{scan.get('Title')}' (template ID {template_id}).")
        progress.status(f"Requesting the {label} report from Qualys...")
    try:
        launched = qualys_request(base_url, auth, "/api/2.0/fo/report/", "POST",
                                  {"action": "launch", "template_id": str(template_id), "output_format": key, "report_refs": str(scan.get("Ref")),
                                   "report_title": title}, progress=progress)
        root = qualys_xml(launched.text, "report launch")
    except QualysError as exc:
        raise QualysError(f"Qualys did not accept the request for the {label} report.\n{context}\nWhat went wrong: {exc}") from exc
    report_id = ""
    for item in root.iter("ITEM"):
        if xml_text(item, "KEY") == "ID":
            report_id = xml_text(item, "VALUE")
            break
    if not report_id.isdigit():
        raise QualysError(f"Qualys accepted the request for the {label} report but no report ID was found in its answer.\n{context}\n"
                          f"Full response from Qualys:\n{snippet(launched.text, 1500)}")
    if progress is not None:
        progress.log(f"Qualys accepted the {label} request. Report ID {report_id}. It also appears in your Qualys Reports list.")
    return ReportJob(key, label, report_id, template_id, context + f"\nReport ID: {report_id}")


def wait_for_report(base_url: str, auth: str, job: ReportJob, scan: dict, progress: Optional[Progress], max_wait_minutes: float = 90) -> None:
    """Poll one report until Qualys finishes it (the interval slows from 5 to 30 seconds). Raises, with the full Qualys status, on failure or timeout."""
    started = time.monotonic()
    interval = 5.0
    not_found = 0
    last_state = ""
    if progress is not None:
        progress.log(f"Waiting for Qualys to generate the {job.label} report (ID {job.report_id}). Large scans can take several minutes.")
    while True:
        try:
            listed = qualys_request(base_url, auth, "/api/2.0/fo/report/", "GET", {"action": "list", "id": job.report_id}, progress=progress, retry_network=True)
            root = qualys_xml(listed.text, "report list")
        except QualysError as exc:
            raise QualysError(f"The status of the {job.label} report could not be checked.\n{job.context}\nWhat went wrong: {exc}") from exc
        node = next((n for n in root.iter("REPORT") if xml_text(n, "ID") == job.report_id), None)
        state_text, percent_text = "Waiting", ""
        if node is None:
            not_found += 1
            if not_found >= 3:
                raise QualysError(f"Report ID {job.report_id} was not found in the Qualys report list after it was launched.\n{job.context}\n"
                                  f"Full response from Qualys:\n{snippet(listed.text, 1500)}")
        else:
            state_text = xml_text(node, "STATUS/STATE")
            percent = xml_text(node, "STATUS/PERCENT")
            message = xml_text(node, "STATUS/MESSAGE")
            percent_text = f" {percent}%" if percent else ""
            if state_text != last_state:
                if progress is not None:
                    progress.log(f"{job.label} report {job.report_id} status: {state_text}{percent_text}" + (f" - {message}" if message else ""))
                last_state = state_text
            if state_text == "Finished":
                break
            if state_text in ("Canceled", "Errors", "Error"):
                raise QualysError(report_failure_text(job.label, scan, job.template_id, job.report_id, node))
        if time.monotonic() - started > max_wait_minutes * 60:
            raise QualysError(f"Qualys is still generating the {job.label} report after {max_wait_minutes:g} minutes (last state: {state_text}).\n{job.context}\n"
                              f"The report stays in your Qualys Reports list under ID {job.report_id}; download it from there or try again later.")
        text = f"Waiting for the {job.label} report (ID {job.report_id}): {state_text}{percent_text}"
        if listed.rate_remaining:
            text += "; API calls left: " + listed.rate_remaining
        wait_seconds(interval, text, progress, since=started)
        interval = min(30.0, interval + 5)
    if progress is not None:
        progress.log(f"{job.label} report {job.report_id} is ready after {format_elapsed(time.monotonic() - started)}.")


def save_report(base_url: str, auth: str, job: ReportJob, scan: dict, folder: str, base: str, unzip: bool, progress: Optional[Progress]) -> SavedFile:
    """Download a finished report, check it, and save it next to the other files."""
    started = time.monotonic()
    temp = temp_download_path(folder, base, job.key)
    if progress is not None:
        progress.log(f"Downloading the {job.label} report (ID {job.report_id}).")
    try:
        try:
            download = qualys_request(base_url, auth, "/api/2.0/fo/report/", "GET", {"action": "fetch", "id": job.report_id}, out_path=temp,
                                      response_timeout=600, stall_timeout=180, label=f"Downloading the {job.label} report", progress=progress, retry_network=True)
        except QualysError as exc:
            raise QualysError(f"Report ID {job.report_id} was generated, but it could not be downloaded.\n{job.context}\nWhat went wrong: {exc}") from exc
        if progress is not None:
            progress.log(f"Received {format_bytes(download.bytes)} for the {job.label} report. Checking the file.")
        return complete_download(temp, job.key, folder, base, scan, f"The {job.label} report was downloaded, but it is not a usable file.\n{job.context}",
                                 download.bytes, started, unzip, progress)
    finally:
        if os.path.exists(temp):
            try:
                os.remove(temp)
            except OSError:
                pass


@dataclass
class ExportResult:
    key: str
    label: str
    ok: bool
    path: Optional[str] = None
    bytes: int = 0
    error: str = ""


def export_scan_files(base_url: str, auth: str, scan: dict, folder: str, base: str, keys: Sequence[str], csv_source: str, template_id: Optional[int],
                      unzip: bool, role: str, progress: Optional[Progress]) -> List[ExportResult]:
    """
    Download one scan in the requested formats into one folder, with the same base name.
      1. every report-based format (HTML, XML, PDF, and CSV when its source is a report) is launched first, so Qualys builds them together;
      2. the CSV scan results download (if CSV uses it) runs while Qualys builds the reports;
      3. each report is then waited for, downloaded, checked and saved.
    One format failing does not stop the others; every format gets a result. Only Stop raises (Cancelled).
    """
    ordered = [k for k, _ in FORMATS if k in keys]
    if not ordered:
        raise QualysError("No download format was selected.")
    report_keys = [k for k in ordered if not (k == "csv" and csv_source == "ScanResults")]
    direct_keys = [k for k in ordered if k == "csv" and csv_source == "ScanResults"]
    if report_keys and template_id is None:
        raise QualysError("A report template is needed for: " + ", ".join(dict(FORMATS)[k] for k in report_keys) + ".")
    results: List[ExportResult] = []
    jobs: List[ReportJob] = []
    labels = ", ".join(dict(FORMATS)[k] for k in ordered)
    if progress is not None:
        progress.log(f"Downloading {len(ordered)} format(s) for scan '{scan.get('Title')}': {labels}.")

    def failure(key: str, exc: Exception) -> None:
        if progress is not None:
            progress.log(f"{dict(FORMATS)[key]} failed: " + re.sub(r"\s*\n+\s*", " | ", str(exc)))
        results.append(ExportResult(key, dict(FORMATS)[key], False, error=str(exc)))

    for key in report_keys:  # 1. launch the reports
        try:
            jobs.append(start_report(base_url, auth, int(template_id), scan, key, progress))  # type: ignore[arg-type]
        except Cancelled:
            raise
        except Exception as exc:  # noqa: BLE001
            failure(key, exc)
    for key in direct_keys:  # 2. the CSV scan results download
        try:
            saved = save_scan_results_csv(base_url, auth, scan, folder, base, role, progress)
            results.append(ExportResult(key, "CSV", True, saved.path, saved.bytes))
        except Cancelled:
            raise
        except Exception as exc:  # noqa: BLE001
            failure(key, exc)
    for job in jobs:  # 3. collect the reports
        try:
            wait_for_report(base_url, auth, job, scan, progress)
            saved = save_report(base_url, auth, job, scan, folder, base, unzip, progress)
            results.append(ExportResult(job.key, job.label, True, saved.path, saved.bytes))
        except Cancelled:
            raise
        except Exception as exc:  # noqa: BLE001
            failure(job.key, exc)
    order = {k: i for i, k in enumerate(ordered)}
    return sorted(results, key=lambda r: order[r.key])


def result_summary_text(results: Sequence[ExportResult]) -> str:
    """What was saved and, for anything that failed, the full details."""
    saved = [r for r in results if r.ok]
    failed = [r for r in results if not r.ok]
    lines: List[str] = []
    if saved:
        lines.append(f"Saved ({len(saved)}):")
        lines += [f"    {r.label}: {r.path} ({format_bytes(r.bytes)})" for r in saved]
    if failed:
        if lines:
            lines.append("")
        lines.append(f"Not downloaded ({len(failed)}):")
        for r in failed:
            lines += ["", f"{r.label}:", r.error]
    return "\n".join(lines)


# ----------------------------------------------------------------------------------------------------------------------
# One pass: read and check the files, then build the workbook
# ----------------------------------------------------------------------------------------------------------------------
def run_comparison(selection: Validation, ask_yes_no: Callable[[str, str], bool], show_info: Callable[[str, str], None]) -> str:
    """
    Read and check both CSV files, ask about anything suspicious, build the workbook and open it.
    Returns "Created", or "Back" when the user answered No to a data warning (the window is then shown again). Errors are raised.
    ask_yes_no(title, text) and show_info(title, text) show message boxes (they are parameters so this function can be tested).
    """
    current_path, previous_path, output_path = selection.current_path, selection.previous_path, selection.output_path
    STATE.cells_truncated = 0
    STATE.run_started = time.monotonic()

    def progress_line(percent: int, text: str) -> None:
        say(f"[{percent:3d}%] [Elapsed {format_elapsed(time.monotonic() - (STATE.run_started or time.monotonic()))}] {text}")

    say("")
    say(f"Selected current CSV : {current_path}")
    say(f"Selected previous CSV: {previous_path}")
    say(f"Output workbook      : {output_path}")

    progress_line(10, "Reading and checking the CSV files...")
    current = read_csv_data(current_path)
    previous = read_csv_data(previous_path)

    # The launch time is now worked out from every row, not just the start of each file; the network type from every IP address.
    current_info = update_info_from_data(selection.current_info, current_path, current)
    previous_info = update_info_from_data(selection.previous_info, previous_path, previous)
    current_profile = network_profile_from_ips(current.ips)
    previous_profile = network_profile_from_ips(previous.ips)

    say("")
    print_import_summary("Current CSV ", os.path.basename(current_path), current, current_info, current_profile)
    print_import_summary("Previous CSV", os.path.basename(previous_path), previous, previous_info, previous_profile)

    warnings, notes = csv_logic_checks(current, previous, current_profile, previous_profile, current_info, previous_info)
    for note in notes:
        say(f"NOTE: {note}")
    for label, info in (("Current month CSV", current_info), ("Prior month CSV", previous_info)):
        near_midnight = approximate_date_note(info, label)
        if near_midnight:
            say(f"NOTE: {near_midnight}")
    if warnings:
        for warning in warnings:
            say("WARNING: " + re.sub(r"\s*\n+\s*", " ", warning))
        text = "\n\n----------\n\n".join(warnings) + "\n\nContinue anyway?\n(Choose No to go back and change the files.)"
        if not ask_yes_no("Check the CSV data before continuing", text):
            say("Returning to the file selection window.")
            return "Back"

    current_sheet, previous_sheet = sheet_names_for(current_info, previous_info, current_path, previous_path)
    progress_line(15, "CSV files checked. Building the workbook...")
    build_workbook(output_path, current, previous, current_sheet, previous_sheet)
    progress_line(100, "Workbook created successfully.")
    if STATE.cells_truncated:
        say(f"NOTE: {STATE.cells_truncated:,} cell(s) were longer than Excel's limit of 32,767 characters and were shortened.")
    say("")
    say("Workbook created successfully:")
    say(output_path)
    say(f"Total elapsed time  : {format_elapsed(time.monotonic() - (STATE.run_started or time.monotonic()))}")
    say("")
    say("Opening workbook...")
    problem = open_with_default_program(output_path)  # the workbook exists now: failing to open it must not look like a failed build
    if problem:
        say(f"NOTE: the workbook was created but could not be opened automatically: {problem}")
        show_info("Compare Qualys CSVs", f"The workbook was created, but it could not be opened automatically:\n\n{problem}\n\nOpen it from:\n{output_path}")
    return "Created"


# ----------------------------------------------------------------------------------------------------------------------
# The windows (tkinter). All real work is done by the functions above; the windows only collect choices and show results.
# ----------------------------------------------------------------------------------------------------------------------
try:
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk
except ImportError:  # reported with instructions when the program starts
    tk = None  # type: ignore
    filedialog = messagebox = ttk = None  # type: ignore

GREEN, RED, ORANGE, GRAY = "#008000", "#C00000", "#CC6600", "#666666"
CHECK, CROSS, WARN = "\u2713", "\u2717", "\u26A0"


def ask_yes_no(parent: Any, title: str, text: str) -> bool:
    """Yes/No question; the safe answer (No) is the default button."""
    return bool(messagebox.askyesno(title, text, icon="warning", default="no", parent=parent))


def show_warning(parent: Any, title: str, text: str) -> None:
    messagebox.showwarning(title, text, parent=parent)


def show_info(parent: Any, title: str, text: str) -> None:
    messagebox.showinfo(title, text, parent=parent)


class StatusLine:
    """A line under an entry: a symbol (check, cross, warning) and a text, in one colour. Hidden when empty."""

    def __init__(self, parent: Any, wraplength: int = 780) -> None:
        self.frame = ttk.Frame(parent)
        self.mark = tk.Label(self.frame, text="", font=("Segoe UI Symbol", 10, "bold"))
        self.text = tk.Label(self.frame, text="", justify="left", anchor="w", wraplength=wraplength)
        self.mark.pack(side="left", padx=(0, 4))
        self.text.pack(side="left", fill="x", expand=True)
        self.visible = False

    def show(self, mark: str, text: str, color: str) -> None:
        self.mark.configure(text=mark, fg=color)
        self.text.configure(text=text, fg=color)
        self.visible = True
        self.frame.grid()

    def hide(self) -> None:
        self.visible = False
        self.frame.grid_remove()


class ScanPicker:
    """The Qualys window: choose a scan, formats, folder and file name, and download. Qualys calls run in a worker thread; Stop cancels them."""

    def __init__(self, parent: Any, role: str, base_url: str, auth: str, username: str, initial_folder: str, other_path: str) -> None:
        self.parent, self.role, self.base_url, self.auth, self.username = parent, role, base_url, auth, username
        self.initial_folder, self.other_path = initial_folder, other_path
        self.settings = read_settings()
        self.scan: Optional[dict] = None
        self.busy = False
        self.name_edited = False
        self.setting_name = False
        self.progress = Progress()
        self.queue: "queue.Queue[tuple]" = queue.Queue()
        self.result: Optional[dict] = None
        self.days_used = int(self.settings["DaysBack"])

        self.win = tk.Toplevel(parent)
        self.win.title(f"Download the {role} month scan from Qualys")
        self.win.transient(parent)
        self.win.resizable(False, False)
        self._build()
        self.apply_format_state()
        self.update_preview()
        self.win.protocol("WM_DELETE_WINDOW", self.on_close)
        self.win.after(100, self.poll)
        self.win.after(150, lambda: self.load_scans(False))

    # ---- layout ----
    def _build(self) -> None:
        w = self.win
        outer = ttk.Frame(w, padding=14)
        outer.grid(sticky="nsew")
        outer.columnconfigure(1, weight=1)
        r = 0
        ttk.Label(outer, text=f"Select the scan to use as the {self.role} month, choose the formats, and choose where to save the files.").grid(row=r, column=0, columnspan=3, sticky="w", pady=(0, 8))
        r += 1
        ttk.Label(outer, text="Find scans:").grid(row=r, column=0, sticky="w", pady=4)
        find = ttk.Frame(outer)
        find.grid(row=r, column=1, sticky="w")
        ttk.Label(find, text="Last").pack(side="left")
        self.days_var = tk.IntVar(value=int(self.settings["DaysBack"]))
        self.days_box = ttk.Spinbox(find, from_=1, to=730, width=5, textvariable=self.days_var)
        self.days_box.pack(side="left", padx=4)
        ttk.Label(find, text="days;  title contains:").pack(side="left")
        self.filter_var = tk.StringVar()
        self.filter_box = ttk.Entry(find, width=28, textvariable=self.filter_var)
        self.filter_box.pack(side="left", padx=4)
        self.filter_var.trace_add("write", lambda *_: self.populate())
        self.refresh_button = ttk.Button(outer, text="Refresh", command=lambda: self.load_scans(True))
        self.refresh_button.grid(row=r, column=2, sticky="w", padx=4)
        r += 1
        launched = "Launched (UTC)" if STATE.use_utc_dates else "Launched (local)"
        self.columns = (("Title", 230), ("Launched", 140), ("Type", 70), ("Processed", 70), ("Target", 120), ("Reference", 130))
        self.tree = ttk.Treeview(outer, columns=[c for c, _ in self.columns], show="headings", height=7, selectmode="browse")
        for name, width in self.columns:
            self.tree.heading(name, text=launched if name == "Launched" else name)
            self.tree.column(name, width=width, anchor="w")
        self.tree.grid(row=r, column=0, columnspan=3, sticky="nsew", pady=(4, 2))
        self.tree.bind("<<TreeviewSelect>>", lambda _e: self.on_select())
        r += 1
        self.selected = StatusLine(outer)
        self.selected.frame.grid(row=r, column=0, columnspan=3, sticky="w")
        self.selected.hide()
        r += 1
        ttk.Label(outer, text="Download as:").grid(row=r, column=0, sticky="w", pady=4)
        formats = ttk.Frame(outer)
        formats.grid(row=r, column=1, columnspan=2, sticky="w")
        self.format_vars: Dict[str, Any] = {}
        for key, label in FORMATS:
            var = tk.BooleanVar(value=key in DEFAULT_FORMATS)
            self.format_vars[key] = var
            ttk.Checkbutton(formats, text=label, variable=var, command=self.on_formats_changed).pack(side="left", padx=(0, 14))
        r += 1
        self.unzip_var = tk.BooleanVar(value=True)
        self.unzip_check = ttk.Checkbutton(outer, text="Unzip the HTML report into a folder (the ZIP is then removed)", variable=self.unzip_var, command=self.update_preview)
        self.unzip_check.grid(row=r, column=1, columnspan=2, sticky="w")
        r += 1
        self.csv_source_label = ttk.Label(outer, text="CSV comes from:")
        self.csv_source_label.grid(row=r, column=0, sticky="w", pady=4)
        self.csv_source_var = tk.StringVar(value=CSV_SOURCE_CHOICES[1 if self.settings["CsvSource"] == "Report" else 0])
        self.csv_source_box = ttk.Combobox(outer, textvariable=self.csv_source_var, values=CSV_SOURCE_CHOICES, state="readonly", width=70)
        self.csv_source_box.grid(row=r, column=1, columnspan=2, sticky="ew")
        self.csv_source_box.bind("<<ComboboxSelected>>", lambda _e: self.on_formats_changed())
        r += 1
        self.template_label = ttk.Label(outer, text="Report template:")
        self.template_label.grid(row=r, column=0, sticky="w", pady=4)
        self.template_var = tk.StringVar(value=self.settings["TemplateText"])
        self.template_box = ttk.Combobox(outer, textvariable=self.template_var, width=70)
        self.template_box.grid(row=r, column=1, sticky="ew")
        self.template_hint = ttk.Label(outer, text="Needed for HTML, XML, PDF", foreground=GRAY)
        self.template_hint.grid(row=r, column=2, sticky="w", padx=4)
        r += 1
        ttk.Label(outer, text="Save in folder:").grid(row=r, column=0, sticky="w", pady=4)
        self.folder_var = tk.StringVar(value=self.initial_folder)
        self.folder_box = ttk.Entry(outer, textvariable=self.folder_var, width=72)
        self.folder_box.grid(row=r, column=1, sticky="ew")
        self.folder_browse = ttk.Button(outer, text="Browse...", command=self.browse_folder)
        self.folder_browse.grid(row=r, column=2, sticky="w", padx=4)
        self.folder_var.trace_add("write", lambda *_: self.update_preview())
        r += 1
        ttk.Label(outer, text="File name:").grid(row=r, column=0, sticky="w", pady=4)
        self.name_var = tk.StringVar()
        self.name_box = ttk.Entry(outer, textvariable=self.name_var, width=72)
        self.name_box.grid(row=r, column=1, sticky="ew")
        self.name_reset = ttk.Button(outer, text="Use scan title", command=self.set_suggested_name)
        self.name_reset.grid(row=r, column=2, sticky="w", padx=4)
        self.name_var.trace_add("write", lambda *_: self.on_name_edited())
        r += 1
        self.preview = tk.Label(outer, text="Select a scan to see the file names.", fg=GRAY, justify="left", anchor="w", wraplength=700)
        self.preview.grid(row=r, column=1, columnspan=2, sticky="w")
        r += 1
        self.exists = StatusLine(outer, wraplength=640)
        self.exists.frame.grid(row=r, column=1, columnspan=2, sticky="w")
        self.exists.hide()
        r += 1
        self.status = tk.Label(outer, text="Ready.", font=("Segoe UI", 9, "bold"), justify="left", anchor="w", wraplength=800)
        self.status.grid(row=r, column=0, columnspan=3, sticky="w", pady=(8, 2))
        r += 1
        self.bar = ttk.Progressbar(outer, mode="indeterminate")
        self.bar.grid(row=r, column=0, columnspan=3, sticky="ew", pady=2)
        r += 1
        self.log_box = tk.Text(outer, height=6, width=100, state="disabled", wrap="word")
        self.log_box.grid(row=r, column=0, columnspan=3, sticky="ew", pady=2)
        r += 1
        buttons = ttk.Frame(outer)
        buttons.grid(row=r, column=0, columnspan=3, sticky="e", pady=(8, 0))
        self.download_button = ttk.Button(buttons, text="Download", command=self.on_download, state="disabled")
        self.download_button.pack(side="left", padx=4)
        self.close_button = ttk.Button(buttons, text="Close", command=self.on_close)
        self.close_button.pack(side="left", padx=4)

    # ---- helpers ----
    def run(self) -> Optional[dict]:
        try:
            self.win.wait_visibility()  # a window must be visible before it can grab the input
            self.win.grab_set()
        except Exception:  # noqa: BLE001 - cosmetic
            pass
        self.win.wait_window()
        return self.result

    def days(self) -> int:
        """The number of days in the box, 1 to 730; 90 when the box does not hold a number."""
        try:
            return max(1, min(730, int(self.days_var.get())))
        except (ValueError, tk.TclError):
            return 90

    def selected_formats(self) -> List[str]:
        return [k for k, _ in FORMATS if self.format_vars[k].get()]

    def csv_source(self) -> str:
        return "Report" if self.csv_source_var.get() == CSV_SOURCE_CHOICES[1] else "ScanResults"

    def needs_template(self) -> bool:
        formats = self.selected_formats()
        return any(k != "csv" for k in formats) or ("csv" in formats and self.csv_source() == "Report")

    def set_status(self, text: str) -> None:
        self.status.configure(text=text)

    def log(self, text: str) -> None:
        self.log_box.configure(state="normal")
        self.log_box.insert("end", f"[{time.strftime('%H:%M:%S')}] {text}\n")
        self.log_box.see("end")
        self.log_box.configure(state="disabled")

    def apply_format_state(self) -> None:
        formats = self.selected_formats()
        template = self.needs_template()
        idle = not self.busy
        self.unzip_check.configure(state="normal" if "html" in formats and idle else "disabled")
        self.csv_source_box.configure(state="readonly" if "csv" in formats and idle else "disabled")
        self.csv_source_label.configure(state="normal" if "csv" in formats else "disabled")
        self.template_box.configure(state="normal" if template and idle else "disabled")
        self.template_label.configure(state="normal" if template else "disabled")
        self.template_hint.configure(state="normal" if template else "disabled")
        self.download_button.configure(state="normal" if idle and self.scan is not None and formats else "disabled")

    def set_busy(self, busy: bool) -> None:
        self.busy = busy
        state = "disabled" if busy else "normal"
        for widget in (self.days_box, self.filter_box, self.refresh_button, self.folder_box, self.folder_browse, self.name_box, self.name_reset):
            widget.configure(state=state)
        self.tree.configure(selectmode="none" if busy else "browse")
        self.close_button.configure(text="Stop" if busy else "Close")
        if busy:
            self.bar.start(30)
        else:
            self.bar.stop()
        self.apply_format_state()

    def on_formats_changed(self) -> None:
        self.apply_format_state()
        self.update_preview()
        if not self.busy and self.needs_template() and not self.templates_cached():
            self.start_worker(self.work_templates, self.done_templates, "Listing scan report templates...")

    def update_preview(self) -> None:
        """The files that will be created, and (green) any of them that already exist in the folder."""
        self.exists.hide()
        base = base_name_from_text(self.name_var.get())
        formats = self.selected_formats()
        if not formats:
            self.preview.configure(text="Select at least one format.")
            return
        if not base:
            self.preview.configure(text="Enter a file name, or select a scan to fill in the default.")
            return
        folder = clean_path_text(self.folder_var.get())
        names, existing = [], []
        for key, _label in FORMATS:
            if key not in formats:
                continue
            if key == "html":
                shown = base + ("_html (folder)" if self.unzip_var.get() else "_html.zip")
                path = html_folder_path(folder, base) if self.unzip_var.get() else target_path(folder, base, "html")
            else:
                shown = base + "." + key
                path = target_path(folder, base, key)
            names.append(shown)
            try:
                if folder and os.path.exists(path):
                    existing.append(shown)
            except (OSError, ValueError):
                pass
        self.preview.configure(text="Will save: " + ",  ".join(names))
        if existing:
            self.exists.show(CHECK, "Already in the folder (they will be replaced): " + ",  ".join(existing), GREEN)

    def set_suggested_name(self) -> None:
        if self.scan is None:
            return
        self.setting_name = True
        self.name_var.set(suggested_base_name(self.scan))
        self.setting_name = False
        self.name_edited = False
        self.update_preview()

    def on_name_edited(self) -> None:
        if not self.setting_name:
            self.name_edited = True
        self.update_preview()

    def browse_folder(self) -> None:
        start = get_existing_folder(self.folder_var.get(), self.initial_folder)
        chosen = filedialog.askdirectory(parent=self.win, initialdir=start, title="Choose the folder for the downloaded files")
        if chosen:
            self.folder_var.set(os.path.normpath(chosen))

    def populate(self) -> None:
        for item in self.tree.get_children():
            self.tree.delete(item)
        text = self.filter_var.get().strip().lower()
        scans = (STATE.scan_cache or {}).get("scans", [])
        self.tree_scans: Dict[str, dict] = {}
        for index, scan in enumerate(scans):
            if text and text not in scan["Title"].lower():
                continue
            when = date_text(scan["Launch"], "%Y-%m-%d %H:%M") if scan["Launch"] is not None else ""
            iid = str(index)
            self.tree.insert("", "end", iid=iid, values=(scan["Title"], when, scan["Type"], scan["Processed"], scan["Target"], scan["Ref"]))
            self.tree_scans[iid] = scan
            if self.scan is not None and scan["Ref"] == self.scan["Ref"]:
                self.tree.selection_set(iid)

    def on_select(self) -> None:
        selection = self.tree.selection()
        if len(selection) == 1:
            self.scan = getattr(self, "tree_scans", {}).get(selection[0])
            if self.scan is not None and not self.name_edited:
                self.set_suggested_name()
        if self.scan is not None:
            when = "launched " + format_time_text(self.scan["Launch"]) if self.scan["Launch"] is not None else "launch date/time unknown"
            self.selected.show(CHECK, f"Selected: {self.scan['Title']} - {when} - {self.scan['Ref']}", GREEN)
        else:
            self.selected.hide()
        self.apply_format_state()

    # ---- worker threads ----
    def start_worker(self, target: Callable[[Progress], Any], on_done: Callable[[Any, Optional[BaseException]], None], status: str = "") -> None:
        self.progress = Progress(lambda t: self.queue.put(("status", t)), lambda t: self.queue.put(("log", t)))
        progress = self.progress

        def work() -> None:
            try:
                self.queue.put(("done", on_done, target(progress), None))
            except BaseException as exc:  # noqa: BLE001 - everything is handed to the window
                self.queue.put(("done", on_done, None, exc))

        self.set_busy(True)
        if status:
            self.set_status(status)
        threading.Thread(target=work, daemon=True).start()

    def poll(self) -> None:
        try:
            while True:
                item = self.queue.get_nowait()
                if item[0] == "status":
                    self.set_status(item[1])
                elif item[0] == "log":
                    self.log(item[1])
                elif item[0] == "done":
                    self.set_busy(False)
                    try:
                        item[1](item[2], item[3])
                    except Exception as exc:  # noqa: BLE001
                        self.set_status("Something went wrong in this window.")
                        show_warning(self.win, "Qualys", f"{exc}")
        except queue.Empty:
            pass
        try:
            self.win.after(100, self.poll)
        except Exception:  # noqa: BLE001 - the window is gone
            pass

    def templates_cached(self) -> bool:
        cache = STATE.template_cache
        return cache is not None and cache.get("key") == f"{self.base_url.lower()}|{self.username.lower()}"

    def work_templates(self, progress: Progress) -> list:
        try:
            items = get_scan_template_choices(self.base_url, self.auth, progress)
            progress.log(f"Found {len(items)} scan report template(s).")
        except QualysError as exc:
            progress.log(f"The template list could not be loaded ({exc}). Type the template ID in the Report template box.")
            items = []
        return items

    def done_templates(self, items: Any, exc: Optional[BaseException]) -> None:
        if isinstance(exc, Cancelled):
            self.set_status("Stopped.")
            return
        if exc is not None:
            self.set_status("The template list could not be loaded.")
            show_warning(self.win, "Qualys", str(exc))
            return
        STATE.template_cache = {"key": f"{self.base_url.lower()}|{self.username.lower()}", "items": items}
        self.fill_templates()
        self.set_status("Choose a report template, select a scan, then click Download.")

    def fill_templates(self) -> None:
        items = (STATE.template_cache or {}).get("items", [])
        saved_id = template_id_from_text(self.template_var.get())
        self.template_box.configure(values=items)
        if saved_id is not None:
            for item in items:
                if template_id_from_text(item) == saved_id:
                    self.template_var.set(item)
                    break

    def load_scans(self, force: bool) -> None:
        if self.busy:
            return
        days = self.days()
        key = f"{self.base_url.lower()}|{self.username.lower()}|{days}"
        have_scans = not force and STATE.scan_cache is not None and STATE.scan_cache.get("key") == key
        need_templates = self.needs_template() and not self.templates_cached()
        if have_scans and not need_templates:
            self.populate()
            self.set_status(f"Showing {len(STATE.scan_cache['scans'])} finished scan(s) from the last {days} days. Click Refresh to reload.")  # type: ignore[index]
            return

        def work(progress: Progress) -> dict:
            out: dict = {"key": key, "days": days}
            if not have_scans:
                progress.log(f"Listing finished scans from the last {days} days.")
                out["scans"] = get_scan_list(self.base_url, self.auth, days, progress)
                progress.log(f"Found {len(out['scans'])} finished scan(s).")
            if need_templates:
                out["templates"] = self.work_templates(progress)
            return out

        def done(out: Any, exc: Optional[BaseException]) -> None:
            if isinstance(exc, Cancelled):
                self.set_status("Stopped.")
                return
            if exc is not None:
                self.set_status("Could not list the scans. Check the sign-in details, then click Refresh.")
                self.log(f"Error: {exc}")
                show_warning(self.win, "Qualys", str(exc))
                return
            if "scans" in out:
                STATE.scan_cache = {"key": out["key"], "scans": out["scans"]}
            if "templates" in out:
                STATE.template_cache = {"key": f"{self.base_url.lower()}|{self.username.lower()}", "items": out["templates"]}
                self.fill_templates()
            self.populate()
            self.set_status(f"Found {len((STATE.scan_cache or {}).get('scans', []))} finished scan(s) from the last {days} days. Select one, then click Download.")

        self.start_worker(work, done, f"Connecting to Qualys and listing finished scans from the last {days} days...")

    # ---- download ----
    def on_download(self) -> None:
        try:
            self._download()
        except Exception as exc:  # noqa: BLE001 - never lose the window to a mistake in here
            self.set_status("The download did not start.")
            show_warning(self.win, "Qualys download", str(exc))

    def _download(self) -> None:
        if self.scan is None:
            show_warning(self.win, "Choose a scan", "Select a scan in the list first.")
            return
        formats = self.selected_formats()
        if not formats:
            show_warning(self.win, "Choose a format", "Select at least one format to download.")
            return
        template_id = None
        if self.needs_template():
            template_id = template_id_from_text(self.template_var.get())
            if template_id is None:
                show_warning(self.win, "Report template", "HTML, XML, and PDF reports need a report template. Choose one, or type its ID "
                                                          "(for example: 1234567, or My Template (ID 1234567)).")
                return
        folder = clean_path_text(self.folder_var.get())
        if not folder:
            show_warning(self.win, "Save folder", "Choose the folder to save the files in.")
            return
        base = base_name_from_text(self.name_var.get())
        if not base:
            show_warning(self.win, "File name", "Enter a file name.")
            return
        if re.search(r'[<>:"/\\|?*\x00-\x1f]', base):
            show_warning(self.win, "File name", 'The file name cannot contain any of these characters:  \\ / : * ? " < > |')
            return
        if is_reserved_file_name(base):
            show_warning(self.win, "File name", f"Windows does not allow '{base}' as a file name (CON, PRN, AUX, NUL, COM1-9 and LPT1-9 are reserved). Use a different name.")
            return
        try:
            test_path = os.path.abspath(os.path.join(folder, base + ".csv"))
        except (ValueError, OSError):
            show_warning(self.win, "Save location", f"The folder or file name is not valid, or it is too long:\n\n{folder}\n{base}")
            return
        # the longest name used while downloading is the temporary file (10 characters longer than the .csv name)
        if IS_WINDOWS and len(test_path) + 10 > 259:
            show_warning(self.win, "Path too long", f"The path of the downloaded files would be about {len(test_path) + 10} characters long, and Windows allows at "
                                                    f"most 259.\n\nChoose a folder closer to the top of the drive, or a shorter file name.\n\n{test_path}")
            return
        other_role = "prior" if self.role == "current" else "current"
        other_clean = clean_path_text(self.other_path)
        if "csv" in formats and other_clean and os.path.normcase(test_path) == os.path.normcase(os.path.abspath(other_clean)):
            show_warning(self.win, "File name", f"The CSV would replace the file already chosen as the {other_role} month CSV. Use a different file name.")
            return
        # not the same scan, and in the right order, compared with the file already chosen for the other month
        if other_clean and os.path.isfile(other_clean):
            try:
                other_info: Optional[FileInfo] = get_quick_info(other_clean)
            except OSError:
                other_info = None
            problem = scan_order_problem(self.role, self.scan, other_info)
            if problem and not ask_yes_no(self.win, "Check scan launch date", problem + "\n\nDownload it anyway?"):
                return
        if self.scan.get("Processed") == "0" and not ask_yes_no(
                self.win, "Scan results not ready", "Qualys reports that this scan has not finished processing its results yet, so the download may fail or be "
                                                    "incomplete.\n\nTry anyway?"):
            return
        if not os.path.isdir(folder):
            if not ask_yes_no(self.win, "Save folder", f"The folder does not exist:\n\n{folder}\n\nCreate it?"):
                return
            os.makedirs(folder, exist_ok=True)
        write_problem = folder_write_problem(folder)  # before anything is requested from Qualys
        if write_problem:
            show_warning(self.win, "Save folder", f"The folder cannot be written to:\n\n{folder}\n\n{write_problem}")
            return
        unzip = bool(self.unzip_var.get())
        existing = []
        for key in formats:
            if key == "html":
                path = html_folder_path(folder, base) if unzip else target_path(folder, base, "html")
                if os.path.exists(path):
                    existing.append(path + ("  (folder and its contents)" if unzip else ""))
            elif os.path.exists(target_path(folder, base, key)):
                existing.append(target_path(folder, base, key))
        if existing and not ask_yes_no(self.win, "Replace existing files", "These already exist and will be replaced:\n\n" + "\n".join(existing) + "\n\nContinue?"):
            return

        csv_source = self.csv_source()
        scan = self.scan
        self.log(f"Starting the {self.role} month download into {folder}")

        def work(progress: Progress) -> List[ExportResult]:
            return export_scan_files(self.base_url, self.auth, scan, folder, base, formats, csv_source, template_id, unzip, self.role, progress)

        def done(results: Any, exc: Optional[BaseException]) -> None:
            if isinstance(exc, Cancelled):
                self.set_status("Stopped. Files already saved were kept.")
                self.log("Stopped by the user. Files already saved were kept. A report that was already requested stays in your Qualys Reports list.")
                return
            if exc is not None:
                self.set_status("The download did not finish. See the message for the full details.")
                self.log("Error: " + re.sub(r"\s*\n+\s*", " | ", str(exc)))
                show_warning(self.win, "Qualys download failed", str(exc))
                return
            save_settings(self.base_url, self.username, self.days(), self.template_var.get(), csv_source)
            saved = [r for r in results if r.ok]
            failed = [r for r in results if not r.ok]
            summary = result_summary_text(results)
            if not saved:
                self.set_status("Nothing was downloaded. See the message for the full Qualys details.")
                self.log("Error: " + re.sub(r"\s*\n+\s*", " | ", summary))
                show_warning(self.win, "Qualys download failed", summary)
                return
            csv_saved = [r for r in saved if r.key == "csv"]
            self.result = {"csv_path": csv_saved[0].path if csv_saved else None, "files": [r.path for r in saved], "days": self.days()}
            if failed:
                self.set_status("Download finished with problems. See the message for the full Qualys details.")
                show_warning(self.win, "Qualys download finished with problems", summary)
            else:
                self.set_status("Download complete.")
                show_info(self.win, "Qualys download complete", summary)
            self.win.destroy()

        self.start_worker(work, done)

    def on_close(self) -> None:
        if self.busy:  # Stop: the worker ends within a fraction of a second; the window stays open until it has
            self.progress.cancel()
            self.set_status("Stopping...")
            return
        self.win.destroy()


def get_existing_folder(text: Optional[str], fallback: str) -> str:
    """The folder named in a path box (or the folder of the file named there), or the fallback."""
    clean = clean_path_text(text)
    if clean:
        try:
            if os.path.isdir(clean):
                return clean
            parent = os.path.dirname(clean)
            if parent and os.path.isdir(parent):
                return parent
        except (OSError, ValueError):
            pass
    return fallback


def newest_csv(folder: str) -> Optional[str]:
    """The newest CSV in a folder, by modification time. Only the folder is listed; no file is read."""
    try:
        files = [os.path.join(folder, f) for f in os.listdir(folder) if f.lower().endswith(".csv") and os.path.isfile(os.path.join(folder, f))]
    except OSError:
        return None
    return max(files, key=os.path.getmtime) if files else None


def next_oldest_csv(current: str) -> Optional[str]:
    """The CSV in the same folder that is next older than the current one (any other CSV when none is older)."""
    folder = os.path.dirname(os.path.abspath(current))
    try:
        files = [os.path.join(folder, f) for f in os.listdir(folder) if f.lower().endswith(".csv") and os.path.isfile(os.path.join(folder, f))]
    except OSError:
        return None
    others = [f for f in files if os.path.normcase(f) != os.path.normcase(os.path.abspath(current))]
    if not others:
        return None
    mtime = os.path.getmtime(current)
    older = sorted((f for f in others if os.path.getmtime(f) < mtime), key=os.path.getmtime, reverse=True)
    return older[0] if older else sorted(others, key=os.path.getmtime, reverse=True)[0]


class MainWindow:
    """Current / prior CSV, output workbook, and the Qualys sign-in. Returns a Validation (the selections) or None when the user chose Exit."""

    def __init__(self, root: Any, initial_dir: str, run_stamp: str, prefill: Optional[dict]) -> None:
        self.root, self.initial_dir, self.run_stamp, self.prefill = root, initial_dir, run_stamp, prefill
        self.settings = read_settings()
        STATE.use_utc_dates = bool(self.settings["UseUtcDates"])
        self.result: Optional[Validation] = None
        self.previous_auto = True
        self.updating_previous = False
        self.output_auto = True
        self.updating_output = False
        self._after_id: Any = None
        self.win = tk.Toplevel(root)
        self.win.title("Compare Qualys CSVs")
        self.win.resizable(False, False)
        self.entry_fg = ttk.Style().lookup("TEntry", "foreground") or "black"
        self._build()
        self._apply_defaults()
        self.win.protocol("WM_DELETE_WINDOW", self.on_exit)

    # ---- layout ----
    def _build(self) -> None:
        outer = ttk.Frame(self.win, padding=14)
        outer.grid(sticky="nsew")
        outer.columnconfigure(1, weight=1)
        ttk.Label(outer, text="Choose the current and prior month Qualys CSV files, browse to them or download them from Qualys, and choose where to save the workbook.",
                  wraplength=800).grid(row=0, column=0, columnspan=4, sticky="w", pady=(0, 10))
        self.current_var, self.previous_var, self.output_var = tk.StringVar(), tk.StringVar(), tk.StringVar()
        self.current_entry = self._file_row(outer, 1, "Current month CSV:", self.current_var, self.browse_current, lambda: self.start_qualys("current"))
        self.current_status = StatusLine(outer)
        self.current_status.frame.grid(row=2, column=1, columnspan=3, sticky="w")
        self.current_status.hide()
        self.previous_entry = self._file_row(outer, 3, "Prior month CSV:", self.previous_var, self.browse_previous, lambda: self.start_qualys("prior"))
        self.previous_status = StatusLine(outer)
        self.previous_status.frame.grid(row=4, column=1, columnspan=3, sticky="w")
        self.previous_status.hide()
        self.network_status = StatusLine(outer, wraplength=900)
        self.network_status.frame.grid(row=5, column=0, columnspan=4, sticky="w")
        self.network_status.hide()
        ttk.Label(outer, text="Output XLSX:").grid(row=6, column=0, sticky="w", pady=6)
        self.output_entry = ttk.Entry(outer, textvariable=self.output_var, width=72)
        self.output_entry.grid(row=6, column=1, sticky="ew")
        ttk.Button(outer, text="Browse...", command=self.browse_output).grid(row=6, column=2, sticky="w", padx=4)
        self.utc_var = tk.BooleanVar(value=STATE.use_utc_dates)
        self.utc_check = ttk.Checkbutton(outer, text="UTC dates", variable=self.utc_var, command=self.on_utc_changed)
        self.utc_check.grid(row=6, column=3, sticky="w", padx=4)
        ttk.Separator(outer).grid(row=7, column=0, columnspan=4, sticky="ew", pady=10)
        ttk.Label(outer, text="Qualys sign-in  (only needed for From Qualys...)", font=("Segoe UI", 9, "bold")).grid(row=8, column=0, columnspan=4, sticky="w")
        ttk.Label(outer, text="Platform:").grid(row=9, column=0, sticky="w", pady=4)
        self.platform_var = tk.StringVar()
        self.platform_box = ttk.Combobox(outer, textvariable=self.platform_var, values=PLATFORM_CHOICES, width=70)
        self.platform_box.grid(row=9, column=1, sticky="ew")
        ttk.Label(outer, text="User name:").grid(row=10, column=0, sticky="w", pady=4)
        self.user_var = tk.StringVar()
        self.user_box = ttk.Entry(outer, textvariable=self.user_var, width=72)
        self.user_box.grid(row=10, column=1, sticky="ew")
        ttk.Label(outer, text="Password:").grid(row=11, column=0, sticky="w", pady=4)
        self.pass_var = tk.StringVar()
        self.pass_box = ttk.Entry(outer, textvariable=self.pass_var, show="*", width=72)
        self.pass_box.grid(row=11, column=1, sticky="ew")
        ttk.Label(outer, text="The password is used only while this window is open and is never saved.", foreground=GRAY).grid(row=12, column=1, columnspan=3, sticky="w")
        buttons = ttk.Frame(outer)
        buttons.grid(row=13, column=0, columnspan=4, sticky="e", pady=(14, 0))
        self.run_button = ttk.Button(buttons, text="Create Workbook", command=self.on_create)
        self.run_button.pack(side="left", padx=4)
        ttk.Button(buttons, text="Exit", command=self.on_exit).pack(side="left", padx=4)
        self.current_var.trace_add("write", lambda *_: self.schedule_status())
        self.previous_var.trace_add("write", lambda *_: self._previous_edited())
        self.output_var.trace_add("write", lambda *_: self._output_edited())
        self.win.bind("<Return>", lambda _e: self.on_create())

    def _file_row(self, parent: Any, row: int, label: str, var: Any, browse: Callable[[], None], qualys: Callable[[], None]) -> Any:
        ttk.Label(parent, text=label).grid(row=row, column=0, sticky="w", pady=6)
        entry = ttk.Entry(parent, textvariable=var, width=72)
        entry.grid(row=row, column=1, sticky="ew")
        ttk.Button(parent, text="Browse...", command=browse).grid(row=row, column=2, sticky="w", padx=4)
        ttk.Button(parent, text="From Qualys...", command=qualys).grid(row=row, column=3, sticky="w", padx=4)
        return entry

    def _apply_defaults(self) -> None:
        """Defaults are only filled in as text: nothing is read when the window opens (the exception is a window shown again after a warning)."""
        current = newest_csv(self.initial_dir)
        if current:
            self.current_var.set(current)
            previous = next_oldest_csv(current)
            if previous:
                self.updating_previous = True
                self.previous_var.set(previous)
                self.updating_previous = False
        self._set_output(os.path.join(self.initial_dir, default_output_file_name(None, self.run_stamp)))
        pre = self.prefill
        if pre:
            if pre.get("Current"):
                self.current_var.set(pre["Current"])
            if pre.get("Previous"):
                self.updating_previous = True
                self.previous_var.set(pre["Previous"])
                self.updating_previous = False
                self.previous_auto = False
            if pre.get("Output"):
                if pre.get("OutputAuto"):  # the automatic name is worked out again (new run time); only its folder is kept
                    self._set_output(os.path.join(os.path.dirname(pre["Output"]) or self.initial_dir, default_output_file_name(None, self.run_stamp)))
                else:
                    self._set_output(pre["Output"])
                    self.output_auto = False
        self.platform_var.set(self.settings["BaseUrl"] or PLATFORM_CHOICES[0])
        self.user_var.set(self.settings["Username"])
        if pre:
            self.refresh_statuses()
        self.win.after(50, self._to_front)

    def _to_front(self) -> None:
        try:
            self.win.lift()
            self.win.attributes("-topmost", True)
            self.win.after(200, lambda: self.win.attributes("-topmost", False))
            self.win.focus_force()
        except Exception:  # noqa: BLE001 - cosmetic
            pass

    def run(self) -> Optional[Validation]:
        self.win.wait_window()
        return self.result

    # ---- status lines ----
    def _set_output(self, text: str) -> None:
        self.updating_output = True
        try:
            self.output_var.set(text)
        finally:
            self.updating_output = False

    def _previous_edited(self) -> None:
        if not self.updating_previous:
            self.previous_auto = False
        self.schedule_status()

    def _output_edited(self) -> None:
        if not self.updating_output:
            self.output_auto = False  # editing the name by hand turns the automatic name off

    def schedule_status(self) -> None:
        """Typing or pasting a path refreshes the status after a short pause, so not every keystroke reads the file."""
        if self._after_id is not None:
            try:
                self.win.after_cancel(self._after_id)
            except Exception:  # noqa: BLE001
                pass
        self._after_id = self.win.after(450, self.refresh_statuses)

    def apply_default_output_name(self, info: Optional[FileInfo]) -> None:
        if not self.output_auto:
            return
        folder = os.path.dirname(clean_path_text(self.output_var.get())) or self.initial_dir
        new_path = os.path.join(folder, default_output_file_name(info, self.run_stamp))
        if self.output_var.get() != new_path:
            self._set_output(new_path)

    def _update_file_status(self, entry: Any, line: StatusLine, text: str) -> FileStatus:
        status = get_file_status(text)
        if status.kind == "Blank":
            entry.configure(foreground=self.entry_fg)
            line.hide()
        elif status.kind == "Ok":
            entry.configure(foreground=GREEN)
            line.show(CHECK, status.text, GREEN)
        elif status.kind == "Missing":
            entry.configure(foreground=RED)
            line.show(CROSS, status.text, RED)
        else:
            entry.configure(foreground=ORANGE)
            line.show(WARN, status.text, ORANGE)
        return status

    def refresh_statuses(self) -> None:
        """Both file status lines, the default output name, and the internal / external mismatch warning."""
        self._after_id = None
        try:
            current = self._update_file_status(self.current_entry, self.current_status, self.current_var.get())
            previous = self._update_file_status(self.previous_entry, self.previous_status, self.previous_var.get())
            self.apply_default_output_name(current.info if current.kind == "Ok" else None)
            mismatch = None
            if current.kind == "Ok" and previous.kind == "Ok" and current.info and previous.info:
                mismatch = network_mismatch_text(current.info.network, previous.info.network, short=True)
            if mismatch:
                self.network_status.show(WARN, mismatch, ORANGE)
            else:
                self.network_status.hide()
        except Exception as exc:  # noqa: BLE001 - the status lines are informational only
            say(f"NOTE: the file status could not be shown: {exc}")

    def on_utc_changed(self) -> None:
        STATE.use_utc_dates = bool(self.utc_var.get())
        save_date_preference()
        self.refresh_statuses()

    def refresh_previous_default(self) -> None:
        current = clean_path_text(self.current_var.get())
        if not current or not os.path.isfile(current) or (not self.previous_auto and not is_blank(self.previous_var.get())):
            return
        suggestion = next_oldest_csv(current)
        self.updating_previous = True
        self.previous_var.set(suggestion or "")
        self.updating_previous = False
        self.previous_auto = True

    # ---- buttons ----
    def browse_current(self) -> None:
        chosen = filedialog.askopenfilename(parent=self.win, title="Select the CURRENT month CSV file", filetypes=[("CSV files", "*.csv"), ("All files", "*.*")],
                                            initialdir=get_existing_folder(self.current_var.get(), self.initial_dir))
        if chosen:
            self.current_var.set(os.path.normpath(chosen))
            self.refresh_previous_default()
            self.refresh_statuses()

    def browse_previous(self) -> None:
        start = get_existing_folder(self.previous_var.get(), get_existing_folder(self.current_var.get(), self.initial_dir))
        chosen = filedialog.askopenfilename(parent=self.win, title="Select the PRIOR month CSV file", filetypes=[("CSV files", "*.csv"), ("All files", "*.*")], initialdir=start)
        if chosen:
            self.previous_var.set(os.path.normpath(chosen))
            self.previous_auto = False
            self.refresh_statuses()

    def browse_output(self) -> None:
        existing = clean_path_text(self.output_var.get())
        chosen = filedialog.asksaveasfilename(parent=self.win, title="Save the comparison workbook as", defaultextension=".xlsx", filetypes=[("Excel workbook", "*.xlsx")],
                                              initialdir=get_existing_folder(existing, self.initial_dir), initialfile=os.path.basename(existing))
        if chosen:
            self.output_var.set(os.path.normpath(chosen))  # choosing a name in the dialog is an edit by hand

    def start_qualys(self, role: str) -> None:
        """From Qualys... for either row: check the sign-in fields, then open the scan window."""
        try:
            if is_blank(self.platform_var.get()):
                show_warning(self.win, "Qualys sign-in", "Choose or enter the Qualys platform in the Qualys sign-in section.")
                return
            if is_blank(self.user_var.get()):
                show_warning(self.win, "Qualys sign-in", "Enter your Qualys user name in the Qualys sign-in section.")
                return
            if not self.pass_var.get():
                show_warning(self.win, "Qualys sign-in", "Enter your Qualys password in the Qualys sign-in section.")
                return
            base_url = get_qualys_base_url(self.platform_var.get())
            key = base_url.lower()
            # The password is sent to this address. An address that is not a Qualys cloud address must be confirmed (once per session).
            if not is_known_qualys_host(base_url) and key not in STATE.approved_hosts:
                if not ask_yes_no(self.win, "Check the Qualys address",
                                  f"This address is not a known Qualys cloud address (qualys.com, qualys.eu, qualys.in, qualys.ca):\n\n{base_url}\n\n"
                                  f"Your Qualys user name and password would be sent to it. Only continue if it is your organization's own Qualys "
                                  f"(private cloud) server.\n\nSend the credentials to this address?"):
                    return
                STATE.approved_hosts.add(key)
            auth = make_auth_header(self.user_var.get(), self.pass_var.get())
            target_var, other_var = (self.current_var, self.previous_var) if role == "current" else (self.previous_var, self.current_var)
            other_folder = get_existing_folder(other_var.get(), self.initial_dir)
            start_folder = get_existing_folder(target_var.get(), other_folder)
            picker = ScanPicker(self.win, role, base_url, auth, self.user_var.get().strip(), start_folder, other_var.get())
            auth = ""  # the sign-in header is not kept here any more
            downloaded = picker.run()
            if not downloaded or not downloaded.get("csv_path"):  # HTML, XML and PDF files are only saved; only a CSV can be compared
                return
            if role == "current":
                self.current_var.set(downloaded["csv_path"])
                self.refresh_previous_default()
            else:
                self.updating_previous = True
                self.previous_var.set(downloaded["csv_path"])
                self.updating_previous = False
                self.previous_auto = False
            self.refresh_statuses()
        except QualysError as exc:
            show_warning(self.win, "Qualys download", str(exc))

    def on_create(self) -> None:
        try:
            if self.output_auto:  # with the default name, make sure it carries the launch date of the current CSV (the box may still say "undated")
                now = get_file_status(self.current_var.get())
                if now.kind == "Ok":
                    self.apply_default_output_name(now.info)
            v = validate_selections(self.current_var.get(), self.previous_var.get(), self.output_var.get())
            if not v.is_valid:
                show_warning(self.win, "Check your selections", v.message)
                {"current": self.current_entry, "previous": self.previous_entry, "output": self.output_entry}.get(v.focus_field, self.run_button).focus_set()
                return
            if v.warnings and not ask_yes_no(self.win, "Check CSV column layout",
                                             "The column layout does not match what this program expects:\n\n" + "\n".join(v.warnings) +
                                             "\n\nThe program reads columns by position, so results may be wrong if these columns have moved.\n\nContinue anyway?"):
                self.current_entry.focus_set()
                return
            if v.path_warning and not ask_yes_no(self.win, "Check the output path", v.path_warning):
                self.output_entry.focus_set()
                return
            if v.output_folder_missing:
                if not ask_yes_no(self.win, "Create output folder", f"The output folder does not exist:\n\n{v.output_folder}\n\nCreate it?"):
                    self.output_entry.focus_set()
                    return
                try:
                    os.makedirs(v.output_folder, exist_ok=True)
                except OSError as exc:
                    show_warning(self.win, "Output folder", f"The output folder could not be created:\n\n{v.output_folder}\n\n{exc}")
                    self.output_entry.focus_set()
                    return
            if v.output_exists and not ask_yes_no(self.win, "Overwrite output file", f"The output file already exists:\n\n{v.output_path}\n\nOverwrite it?"):
                self.output_entry.focus_set()
                return
            v.output_auto = bool(self.output_auto)
            self.result = v
            self.pass_var.set("")
            self.win.destroy()
        except Exception as exc:  # noqa: BLE001
            messagebox.showerror("Unexpected error", str(exc), parent=self.win)

    def on_exit(self) -> None:
        self.result = None
        self.pass_var.set("")
        self.win.destroy()


# ----------------------------------------------------------------------------------------------------------------------
# Main
# ----------------------------------------------------------------------------------------------------------------------
def _startup_problem(text: str) -> None:
    """A problem that stops the program before any window exists: shown in the console and, when possible, in a message box."""
    say("")
    say("ERROR: " + text)
    if tk is not None:
        try:
            root = tk.Tk()
            root.withdraw()
            messagebox.showerror("Compare Qualys CSVs", text)
            root.destroy()
        except Exception:  # noqa: BLE001
            pass


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(errors="replace")  # type: ignore[union-attr]
        except Exception:  # noqa: BLE001
            pass
    if sys.version_info < (3, 9):
        _startup_problem(f"This program needs Python 3.9 or newer; this is Python {sys.version_info.major}.{sys.version_info.minor}.")
        return 1
    if xlsxwriter is None:
        _startup_problem("The xlsxwriter package is not installed. Install it by typing this in a command window, then run the program again:\n\n    pip install xlsxwriter")
        return 1
    if tk is None:
        _startup_problem("tkinter (the window toolkit) is not available in this Python. On Windows, reinstall Python from python.org and keep "
                         "\"tcl/tk and IDLE\" ticked; on Linux install the python3-tk package.")
        return 1
    if IS_WINDOWS:
        try:  # sharp text on high-DPI displays
            import ctypes
            ctypes.windll.shcore.SetProcessDpiAwareness(1)  # type: ignore[attr-defined]
        except Exception:  # noqa: BLE001
            pass

    root = tk.Tk()
    root.withdraw()

    def report_callback_exception(exc_type: Any, exc: Any, tb: Any) -> None:
        """An error inside a window handler is shown and the program keeps running."""
        say("WINDOW ERROR: " + "".join(traceback.format_exception_only(exc_type, exc)).strip())
        say("".join(traceback.format_exception(exc_type, exc, tb)))
        try:
            show_warning(None, "Compare Qualys CSVs", f"Something went wrong in this window, but the program is still running.\n\n{exc}")
        except Exception:  # noqa: BLE001
            pass

    root.report_callback_exception = report_callback_exception  # type: ignore[assignment]
    initial_dir = os.getcwd()
    prefill: Optional[dict] = None
    window_failures = 0
    pass_number = 0
    say("")
    try:
        while True:
            pass_number += 1
            STATE.run_started = None
            run_stamp = dt.datetime.now().strftime("%Y%m%d_%H%M")  # the second part of the default output file name
            if pass_number > 1:
                say("")
                say("-" * 60)
                say("Ready for the next comparison. Choose Exit in the window to quit.")
            say("[  0%] Waiting for file selections...")
            selection: Optional[Validation] = None
            try:
                selection = MainWindow(root, initial_dir, run_stamp, prefill).run()
                window_failures = 0
            except Exception as exc:  # noqa: BLE001 - the window itself failed: try once more, but never loop forever
                window_failures += 1
                say("")
                say("ERROR: the window failed: " + re.sub(r"\s*\n+\s*", " ", str(exc)))
                say(traceback.format_exc())
                if window_failures >= 3:
                    say("The window failed three times in a row, so the program is ending.")
                    break
                messagebox.showerror("Compare Qualys CSVs", f"The window could not be shown.\n\n{exc}\n\nThe program will try again.")
                continue
            if selection is None:
                break
            # kept so the window can be filled in again if this pass has to go back or fails
            prefill = {"Current": selection.current_path, "Previous": selection.previous_path, "Output": selection.output_path, "OutputAuto": selection.output_auto}
            try:
                outcome = run_comparison(selection, lambda title, text: ask_yes_no(root, title, text), lambda title, text: show_info(root, title, text))
                if outcome == "Created":
                    prefill = None  # start from the beginning: empty window, defaults again
            except (QualysError, WorkbookError, CsvFormatError, OSError) as exc:
                say("")
                say("ERROR: " + re.sub(r"\s*\n+\s*", " ", str(exc)))
                show_warning(root, "Compare Qualys CSVs", f"The workbook could not be created.\n\n{exc}\n\nYour selections are kept. You can change them and try again, or choose Exit.")
            except Exception as exc:  # noqa: BLE001 - anything unexpected: show it with its details, keep the program alive
                say("")
                say("ERROR: " + re.sub(r"\s*\n+\s*", " ", str(exc)))
                say(traceback.format_exc())
                show_warning(root, "Compare Qualys CSVs", f"The workbook could not be created.\n\n{exc}\n\nYour selections are kept. You can change them and try again, or choose Exit.")
            import gc
            gc.collect()  # give the memory of the large CSV files back before the next pass
    except KeyboardInterrupt:
        say("")
        say("Interrupted.")
    finally:
        STATE.scan_cache = STATE.template_cache = None
        STATE.quick_info_cache.clear()
        STATE.approved_hosts.clear()
        try:
            root.destroy()
        except Exception:  # noqa: BLE001
            pass
    say("")
    say("Exited. No more workbooks will be created.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
