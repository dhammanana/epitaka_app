#!/usr/bin/env python3
"""Shared helpers for the canonical downloadable dictionary format.

Canonical database:
  SQLite file containing:
    CREATE TABLE dictionary (word TEXT NOT NULL, definition TEXT NOT NULL);
    CREATE INDEX idx_dictionary_word ON dictionary(word);

Words are stored lower-case. Definitions may contain HTML.
"""

from __future__ import annotations

import csv
import json
import sqlite3
import tempfile
import zipfile
from pathlib import Path
from typing import Iterable, Iterator


def normalize_word(word: object) -> str:
    return str(word or "").strip().lower()


def iter_source_rows(source: dict, base_dir: Path) -> Iterator[tuple[str, str]]:
    """Yield (word, definition) rows from one configured source."""
    kind = source.get("type")

    if kind == "epitaka_book":
        db_path = resolve_path(source.get("db") or "../data/epitaka.db", base_dir)
        book_id = source["book_id"]
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        try:
            sql = "SELECT word, definition FROM dictionary WHERE book_id = ?"
            for row in conn.execute(sql, (book_id,)):
                yield str(row[0] or ""), str(row[1] or "")
        finally:
            conn.close()
        return

    if kind == "sqlite_table":
        db_path = resolve_path(source["path"], base_dir)
        table = source["table"]
        word_col = source.get("word_col", "word")
        def_col = source.get("definition_col", "definition")
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        try:
            sql = f'SELECT "{word_col}", "{def_col}" FROM "{table}"'
            where = source.get("where")
            if where:
                sql += f" WHERE {where}"
            for row in conn.execute(sql):
                yield str(row[0] or ""), str(row[1] or "")
        finally:
            conn.close()
        return

    if kind == "json":
        data = json.loads(resolve_path(source["path"], base_dir).read_text("utf-8"))
        if isinstance(data, dict):
            data = data.get("entries", [])
        for row in data:
            if isinstance(row, dict):
                yield str(row.get("word") or ""), str(
                    row.get("definition") or row.get("content") or ""
                )
        return

    if kind == "csv":
        path = resolve_path(source["path"], base_dir)
        with path.open("r", encoding="utf-8", newline="") as fh:
            for row in csv.DictReader(fh):
                yield str(row.get("word") or ""), str(
                    row.get("definition") or row.get("content") or ""
                )
        return

    if kind == "sql_dump_zip":
        zip_path = resolve_path(source["path"], base_dir)
        sql_name = source.get("sql_name")
        table = source.get("table", "dictionary")
        book_id = source.get("book_id")
        with zipfile.ZipFile(zip_path) as zf:
            names = zf.namelist()
            if sql_name is None:
                sql_names = [n for n in names if n.lower().endswith(".sql")]
                if not sql_names:
                    raise ValueError(f"No .sql file in {zip_path}")
                sql_name = sql_names[0]
            sql_text = zf.read(sql_name).decode("utf-8", errors="replace")
        conn = sqlite3.connect(":memory:")
        try:
            conn.execute(
                "CREATE TABLE dictionary_books(id INT, name TEXT, "
                "user_order INT, user_choice INT)"
            )
            conn.execute(
                "CREATE TABLE dictionary(word TEXT, definition TEXT, book_id INT)"
            )
            # The dump may delete/insert only into these tables; tolerate
            # statements about tables this schema does not have.
            for stmt in split_sql(sql_text):
                try:
                    conn.execute(stmt)
                except sqlite3.Error:
                    pass
            conn.commit()
            if book_id is not None:
                rows = conn.execute(
                    f'SELECT word, definition FROM "{table}" WHERE book_id = ?',
                    (book_id,),
                )
            else:
                rows = conn.execute(f'SELECT word, definition FROM "{table}"')
            for row in rows:
                yield str(row[0] or ""), str(row[1] or "")
        finally:
            conn.close()
        return

    raise ValueError(f"Unknown dictionary source type: {kind!r}")


def split_sql(sql_text: str) -> Iterable[str]:
    """Split a simple .sql dump into statements, respecting quotes."""
    buf: list[str] = []
    in_str = False
    quote = ""
    i = 0
    while i < len(sql_text):
        ch = sql_text[i]
        if in_str:
            buf.append(ch)
            if ch == quote:
                if i + 1 < len(sql_text) and sql_text[i + 1] == quote:
                    buf.append(sql_text[i + 1])
                    i += 1
                else:
                    in_str = False
        else:
            if ch in ("'", '"'):
                in_str = True
                quote = ch
                buf.append(ch)
            elif ch == ";":
                stmt = "".join(buf).strip()
                if stmt:
                    yield stmt
                buf = []
            else:
                buf.append(ch)
        i += 1
    stmt = "".join(buf).strip()
    if stmt:
        yield stmt


def write_dictionary_db(rows: Iterable[tuple[str, str]], out_path: Path) -> int:
    """Write rows into a fresh canonical SQLite DB. Returns the row count."""
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if out_path.exists():
        out_path.unlink()

    conn = sqlite3.connect(str(out_path))
    try:
        conn.execute(
            "CREATE TABLE dictionary (word TEXT NOT NULL, "
            "definition TEXT NOT NULL)"
        )
        batch: list[tuple[str, str]] = []
        count = 0
        for word, definition in rows:
            w = normalize_word(word)
            d = str(definition or "")
            if not w or not d.strip():
                continue
            batch.append((w, d))
            if len(batch) >= 5000:
                conn.executemany(
                    "INSERT INTO dictionary(word, definition) VALUES (?, ?)", batch
                )
                count += len(batch)
                batch.clear()
        if batch:
            conn.executemany(
                "INSERT INTO dictionary(word, definition) VALUES (?, ?)", batch
            )
            count += len(batch)
        conn.execute(
            "CREATE INDEX idx_dictionary_word ON dictionary(word)"
        )
        conn.commit()
        conn.execute("VACUUM")
    finally:
        conn.close()
    return count


def resolve_path(value: str, base_dir: Path) -> Path:
    path = Path(value)
    return path if path.is_absolute() else (base_dir / path)
