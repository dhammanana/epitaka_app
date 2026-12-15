#!/usr/bin/env python3
"""Build canonical dictionary DBs/zips and update assets/dictionaries_manifest.json.

Run directly for a local build, or through scripts/dicts_uploader.sh (which
also uploads the changed zips to the GitHub release tag).

The script writes <build_dir>/changed.txt listing zip names whose checksum
changed (or that are new). The upload script reads that list.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
import subprocess
import zipfile
from pathlib import Path

from dictionary_format import iter_source_rows, write_dictionary_db

APP_DIR = Path(__file__).resolve().parents[2]
SOURCES_PATH = APP_DIR / "scripts" / "dictionary_tools" / "sources.json"
MANIFEST_PATH = APP_DIR / "assets" / "dictionaries_manifest.json"
TRANSLATIONS_MANIFEST_PATH = APP_DIR / "assets" / "translations_manifest.json"


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def repo_name() -> str:
    try:
        out = subprocess.check_output(
            ["gh", "repo", "view", "--json", "nameWithOwner", "-q", ".nameWithOwner"],
            cwd=APP_DIR,
            text=True,
            stderr=subprocess.DEVNULL,
        ).strip()
        if out:
            return out
    except Exception:
        pass
    return "dhammanana/epitaka_app"


def load_json(path: Path, default):
    if not path.exists():
        return default
    try:
        return json.loads(path.read_text("utf-8"))
    except Exception:
        return default


def main() -> None:
    config = load_json(SOURCES_PATH, {})
    tag = config.get("release_tag", "dictionaries")
    build_dir = (APP_DIR / config.get("build_dir", "../data/dictionary_packages")).resolve()
    build_dir.mkdir(parents=True, exist_ok=True)
    base_dir = APP_DIR
    default_epitaka = config.get("epitaka_db", "../data/epitaka.db")
    repo = repo_name()
    today = dt.date.today().isoformat()

    manifest = load_json(
        MANIFEST_PATH,
        {"version": 1, "languages": {}},
    )
    manifest.setdefault("version", 1)
    manifest.setdefault("languages", {})
    trans = load_json(TRANSLATIONS_MANIFEST_PATH, {})
    trans_langs = trans.get("languages", {})

    changed: list[str] = []

    for entry in config.get("dictionaries", []):
        language = entry["language"]
        version_key = entry["versionKey"]
        source = dict(entry.get("source", {}))
        if source.get("type") == "epitaka_book" and not source.get("db"):
            source["db"] = default_epitaka

        filename = f"dict_{language}_{version_key}.db"
        zip_name = f"dict_{language}_{version_key}.zip"
        db_path = build_dir / filename
        zip_path = build_dir / zip_name

        count = write_dictionary_db(iter_source_rows(source, base_dir), db_path)
        checksum = sha256_file(db_path)
        db_size = db_path.stat().st_size

        with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
            zf.write(db_path, arcname=filename)
        zip_size = zip_path.stat().st_size

        lang_data = manifest["languages"].setdefault(language, {})
        if language in trans_langs:
            lang_data.setdefault("englishName", trans_langs[language].get("englishName", language))
            lang_data.setdefault("nativeName", trans_langs[language].get("nativeName", language))
        lang_data.setdefault("englishName", entry.get("englishName", language))
        lang_data.setdefault("nativeName", entry.get("nativeName", language))
        versions = lang_data.setdefault("versions", {})
        previous = versions.get(version_key, {})
        updated = previous.get("updated") if previous.get("checksum") == checksum else today
        if not updated:
            updated = today

        versions[version_key] = {
            "displayName": entry.get("displayName", version_key),
            **({"author": entry["author"]} if entry.get("author") else {}),
            **({"description": entry["description"]} if entry.get("description") else {}),
            "entryCount": count,
            **({"default": True} if entry.get("default") else {}),
            "url": f"https://github.com/{repo}/releases/download/{tag}/{zip_name}",
            "size": zip_size,
            "dbSize": db_size,
            "updated": updated,
            "checksum": checksum,
        }

        if not previous or previous.get("checksum") != checksum:
            changed.append(zip_name)

        print(
            f"{'CHANGED' if zip_name in changed else 'same   '} "
            f"{filename}: {count} entries, {db_size / 1048576:.1f} MB db, "
            f"{zip_size / 1048576:.1f} MB zip"
        )

    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", "utf-8"
    )
    (build_dir / "changed.txt").write_text("\n".join(changed) + ("\n" if changed else ""), "utf-8")
    print(f"Manifest: {MANIFEST_PATH.relative_to(APP_DIR)}")
    print(f"Changed zips: {len(changed)} (written to {build_dir / 'changed.txt'})")


if __name__ == "__main__":
    main()
