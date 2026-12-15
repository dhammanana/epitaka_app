#!/usr/bin/env python3
"""Download, convert and upload the dictionaries from Pauksociety.

Source page:
  http://dhamma.paauksociety.org/index.php?dir=Root%2FTipitaka%2FSqlLite%20Database%2FDictionaries

The page hosts SQLite databases inside zip files. Most databases have one or
more tables with `dict_key` and `dict_content` columns. This script converts
each needed table to the canonical ePitaka format (a `dictionary` table with
`word` and `definition`), adds it to `scripts/dictionary_tools/sources.json`,
and then runs `scripts/dicts_uploader.sh` to upload changed packages and
update `assets/dictionaries_manifest.json`.

Usage:
  python3 scripts/dictionary_tools/import_pauksociety.py
  python3 scripts/dictionary_tools/import_pauksociety.py --convert-only
"""

from __future__ import annotations

import argparse
import html
import json
import os
import re
import sqlite3
import subprocess
import sys
import urllib.parse
import urllib.request
import zipfile
from http.cookiejar import CookieJar
from pathlib import Path

from dictionary_format import write_dictionary_db

APP_DIR = Path(__file__).resolve().parents[2]
SOURCES_PATH = APP_DIR / "scripts" / "dictionary_tools" / "sources.json"
PAGE_URL = (
    "http://dhamma.paauksociety.org/index.php"
    "?dir=Root%2FTipitaka%2FSqlLite%20Database%2FDictionaries"
)
BASE_URL = "http://dhamma.paauksociety.org/Root/Tipitaka/SqlLite%20Database/Dictionaries/"
DOWNLOAD_DIR = APP_DIR.parent / "data" / "dicts" / "pauksociety"
EXTRACT_DIR = DOWNLOAD_DIR / "extracted"
CANONICAL_DIR = DOWNLOAD_DIR / "canonical"

# Files that must not be added, or are already in the catalog with the same
# content as an existing ePitaka dictionary.
SKIP_PREFIXES = {
    "dpd-": "excluded (DPD is shipped separately)",
    "pe-": "excluded by request",
    "pg-": "same content as the existing German dictionary",
    "pm-": "same content as the existing Myanmar dictionaries",
    "pm12e-": "same content as the existing PEA English dictionary",
    "ps-": "same content as the existing Sinhala dictionaries",
}

# zip prefix -> list of tables and metadata to register.
SPECS = {
    "pc-": [
        {
            "table": "pc4",
            "language": "zh",
            "versionKey": "pali_chinese_1",
            "displayName": "Pāḷi–Chinese Dictionary 1",
            "default": True,
        },
        {
            "table": "pc8",
            "language": "zh",
            "versionKey": "pali_chinese_2",
            "displayName": "Pāḷi–Chinese Dictionary 2",
        },
    ],
    "pd-": [
        {
            "table": "pd1",
            "language": "id",
            "versionKey": "pali_indonesian",
            "displayName": "Pāḷi–Indonesian Dictionary",
            "default": True,
        },
    ],
    "pi-": [
        {
            "table": "pi1",
            "language": "hi",
            "versionKey": "pali_hindi",
            "displayName": "Pāḷi–Hindi Dictionary",
            "default": True,
        },
    ],
    "pj-": [
        {
            "table": "pj1",
            "language": "ja",
            "versionKey": "pali_japanese",
            "displayName": "Pāḷi–Japanese Dictionary",
            "default": True,
        },
    ],
    "pk-": [
        {
            "table": "pk1",
            "language": "ko",
            "versionKey": "pali_korean",
            "displayName": "Pāḷi–Korean Dictionary",
            "default": True,
        },
    ],
    "pt1-": [
        {
            "table": "pt1",
            "language": "th",
            "versionKey": "pali_thai_2",
            "displayName": "Pāḷi–Thai Dictionary 2",
        },
    ],
    "pv-": [
        {
            "table": "pv1",
            "language": "vi",
            "versionKey": "pali_vietnamese_pv1",
            "displayName": "Pāḷi–Vietnamese Dictionary (PV1)",
        },
        {
            "table": "pv2",
            "language": "vi",
            "versionKey": "pali_vietnamese_pv2",
            "displayName": "Pāḷi–Vietnamese Dictionary (PV2)",
        },
        {
            "table": "pv3",
            "language": "vi",
            "versionKey": "pali_vietnamese_pv3",
            "displayName": "Pāḷi–Vietnamese Dictionary (PV3)",
        },
        {
            "table": "pv4",
            "language": "vi",
            "versionKey": "pali_vietnamese_pv4",
            "displayName": "Pāḷi–Vietnamese Dictionary (PV4)",
        },
    ],
    "pwa-": [
        {
            "table": "pwa",
            "language": "pi",
            "versionKey": "pwa",
            "displayName": "Pali Word Analyzer",
            "englishName": "Pali",
            "nativeName": "Pāḷi",
            "default": True,
        },
    ],
    "opentipitaka_dict_en-": [
        {
            "table": "ai_dict_en",
            "language": "en",
            "versionKey": "opentipitaka_en",
            "displayName": "OpenTipitaka Pāḷi–English Dictionary",
        },
    ],
    "opentipitaka_dict_th-": [
        {
            "table": "ai_dict_th",
            "language": "th",
            "versionKey": "opentipitaka_th",
            "displayName": "OpenTipitaka Pāḷi–Thai Dictionary",
        },
    ],
    "opentipitaka_dict_vi-": [
        {
            "table": "ai_dict_vi",
            "language": "vi",
            "versionKey": "opentipitaka_vi",
            "displayName": "OpenTipitaka Pāḷi–Vietnamese Dictionary",
        },
    ],
    "opentipitaka_dict_zh-": [
        {
            "table": "ai_dict_zh",
            "language": "zh",
            "versionKey": "opentipitaka_zh",
            "displayName": "OpenTipitaka Pāḷi–Chinese Dictionary",
        },
    ],
}

HTML_TAG_RE = re.compile(r"</?[a-zA-Z][^>]*>")


def fetch_zip_names() -> list[str]:
    """Read the zip file names from the directory page."""
    opener = urllib.request.build_opener(
        urllib.request.HTTPCookieProcessor(CookieJar())
    )
    opener.addheaders = [("User-Agent", "Mozilla/5.0")]
    with opener.open(PAGE_URL, timeout=30) as response:
        page = response.read().decode("utf-8", errors="replace")
    names = set(
        re.findall(r'download="([^"]+\.zip)"', page, flags=re.IGNORECASE)
    )
    if not names:
        names = set(
            re.findall(
                r'href="[^"]*/([^"/]+\.zip)"', page, flags=re.IGNORECASE
            )
        )
    return sorted(names)


def download_zip(name: str) -> Path:
    out = DOWNLOAD_DIR / name
    if out.exists() and out.stat().st_size > 0:
        return out
    url = BASE_URL + urllib.parse.quote(name)
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    print(f"Downloading {name}...")
    with urllib.request.urlopen(req, timeout=600) as response, out.open("wb") as f:
        while True:
            chunk = response.read(1024 * 1024)
            if not chunk:
                break
            f.write(chunk)
    return out


def extract_db(zip_path: Path) -> Path:
    """Extract the SQLite file inside [zip_path] and return its path."""
    with zipfile.ZipFile(zip_path) as zf:
        names = [
            n
            for n in zf.namelist()
            if n.lower().endswith((".db", ".sqlite", ".sqlite3"))
            and not n.endswith("/")
        ]
        if not names:
            raise ValueError(f"No SQLite database in {zip_path.name}")
        member = names[0]
        out = EXTRACT_DIR / Path(member).name
        info = zf.getinfo(member)
        if not out.exists() or out.stat().st_size != info.file_size:
            print(f"Extracting {zip_path.name} -> {out.name}...")
            with zf.open(member) as src, out.open("wb") as dst:
                while True:
                    chunk = src.read(1024 * 1024)
                    if not chunk:
                        break
                    dst.write(chunk)
        return out


def definition_to_html(value: str) -> str:
    """Keep HTML definitions as-is; make plain text readable in the app."""
    text = str(value or "").strip()
    if not text:
        return ""
    if HTML_TAG_RE.search(text):
        return text
    escaped = html.escape(text, quote=False)
    escaped = escaped.replace("\r\n", "\n").replace("\r", "\n")
    return '<p class="definition">' + escaped.replace("\n", "<br>") + "</p>"


def convert_table(db_path: Path, table: str, out_path: Path) -> int:
    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    try:
        columns = [r[1] for r in conn.execute(f'PRAGMA table_info("{table}")')]
        if not columns:
            raise ValueError(f"Table {table!r} not found in {db_path.name}")
        key_col = "dict_key" if "dict_key" in columns else columns[0]
        content_col = "dict_content" if "dict_content" in columns else columns[-1]

        def rows():
            query = f'SELECT "{key_col}", "{content_col}" FROM "{table}"'
            for key, content in conn.execute(query):
                yield str(key or ""), definition_to_html(content)

        return write_dictionary_db(rows(), out_path)
    finally:
        conn.close()


def update_sources(specs_added: list[dict]) -> None:
    config = json.loads(SOURCES_PATH.read_text("utf-8"))
    entries = config.setdefault("dictionaries", [])
    index = {
        (e.get("language"), e.get("versionKey")): i
        for i, e in enumerate(entries)
    }
    for item in specs_added:
        key = (item["language"], item["versionKey"])
        entry = {
            "language": item["language"],
            "versionKey": item["versionKey"],
            "displayName": item["displayName"],
        }
        for field in ("englishName", "nativeName", "author", "description"):
            if item.get(field):
                entry[field] = item[field]
        if item.get("default"):
            entry["default"] = True
        entry["source"] = {
            "type": "sqlite_table",
            "path": os.path.relpath(item["source_path"], APP_DIR),
            "table": "dictionary",
            "word_col": "word",
            "definition_col": "definition",
        }
        if key in index:
            entries[index[key]] = entry
        else:
            index[key] = len(entries)
            entries.append(entry)
    SOURCES_PATH.write_text(
        json.dumps(config, ensure_ascii=False, indent=2) + "\n", "utf-8"
    )


def spec_prefix(name: str) -> str | None:
    for prefix in SPECS:
        if name.startswith(prefix):
            return prefix
    return None


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--convert-only",
        action="store_true",
        help="Convert and update sources.json, but do not upload to GitHub.",
    )
    args = parser.parse_args()

    DOWNLOAD_DIR.mkdir(parents=True, exist_ok=True)
    EXTRACT_DIR.mkdir(parents=True, exist_ok=True)
    CANONICAL_DIR.mkdir(parents=True, exist_ok=True)

    try:
        page_names = fetch_zip_names()
    except Exception as exc:
        print(f"Warning: cannot read directory page: {exc}", file=sys.stderr)
        page_names = []

    local_names = [p.name for p in sorted(DOWNLOAD_DIR.glob("*.zip"))]
    zip_names = sorted(set(page_names) | set(local_names))
    if not zip_names:
        raise SystemExit("No zip files found on the page or in the local folder.")

    added: list[dict] = []
    skipped: list[str] = []
    unknown: list[str] = []

    for name in zip_names:
        skip = next(
            (why for prefix, why in SKIP_PREFIXES.items() if name.startswith(prefix)),
            None,
        )
        if skip:
            skipped.append(f"{name}: {skip}")
            continue
        prefix = spec_prefix(name)
        if prefix is None:
            unknown.append(name)
            continue

        zip_path = download_zip(name)
        db_path = extract_db(zip_path)
        for spec in SPECS[prefix]:
            filename = f"dict_{spec['language']}_{spec['versionKey']}.db"
            out_path = CANONICAL_DIR / filename
            count = convert_table(db_path, spec["table"], out_path)
            print(
                f"Converted {name} [{spec['table']}] -> {filename}: "
                f"{count} entries, {out_path.stat().st_size / 1048576:.1f} MB"
            )
            added.append({**spec, "source_path": str(out_path)})

    for line in skipped:
        print(f"Skip {line}")
    for name in unknown:
        print(f"Skip {name}: no mapping; add it to SPECS in this script.")

    if added:
        update_sources(added)
        print(f"Updated {SOURCES_PATH.relative_to(APP_DIR)} with {len(added)} dictionaries.")

    if args.convert_only:
        print("Convert only: skipped upload.")
        return

    subprocess.run(
        [str(APP_DIR / "scripts" / "dicts_uploader.sh")],
        cwd=APP_DIR,
        check=True,
    )


if __name__ == "__main__":
    main()
