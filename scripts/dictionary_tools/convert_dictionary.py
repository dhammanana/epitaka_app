#!/usr/bin/env python3
"""Convert a dictionary source into the canonical ePitaka dictionary database.

Examples:
  # Extract one book from epitaka.db
  python3 scripts/dictionary_tools/convert_dictionary.py \
      --output ../data/dictionary_packages/dict_my_custom.db \
      --from-epitaka ../data/epitaka.db --book-id 71

  # From any SQLite table
  python3 scripts/dictionary_tools/convert_dictionary.py \
      --output ../data/dictionary_packages/dict_th_pali_thai.db \
      --from-sqlite ../data/dicts/thai/pali-thai.sqlite \
      --table p2t --word-col headword --definition-col content

  # From a JSON list of {"word": "...", "definition": "..."}
  python3 scripts/dictionary_tools/convert_dictionary.py \
      --output out.db --from-json source.json

See README.md in this folder for the full workflow.
"""

from __future__ import annotations

import argparse
from pathlib import Path

from dictionary_format import iter_source_rows, write_dictionary_db


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, help="Output .db path")
    parser.add_argument("--base-dir", default=".", help="Base dir for relative paths")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--from-epitaka", metavar="DB")
    parser.add_argument("--book-id", type=int)
    group.add_argument("--from-sqlite", metavar="DB")
    parser.add_argument("--table")
    parser.add_argument("--word-col", default="word")
    parser.add_argument("--definition-col", default="definition")
    parser.add_argument("--where")
    group.add_argument("--from-json", metavar="JSON")
    group.add_argument("--from-csv", metavar="CSV")
    group.add_argument("--from-sql-dump-zip", metavar="ZIP")
    parser.add_argument("--sql-name")
    parser.add_argument("--sqlite-table", default="dictionary")
    parser.add_argument("--sql-book-id", type=int)

    args = parser.parse_args()
    base = Path(args.base_dir).resolve()

    if args.from_epitaka:
        if args.book_id is None:
            parser.error("--from-epitaka needs --book-id")
        source = {
            "type": "epitaka_book",
            "db": args.from_epitaka,
            "book_id": args.book_id,
        }
    elif args.from_sqlite:
        if not args.table:
            parser.error("--from-sqlite needs --table")
        source = {
            "type": "sqlite_table",
            "path": args.from_sqlite,
            "table": args.table,
            "word_col": args.word_col,
            "definition_col": args.definition_col,
            "where": args.where,
        }
    elif args.from_json:
        source = {"type": "json", "path": args.from_json}
    elif args.from_csv:
        source = {"type": "csv", "path": args.from_csv}
    else:
        source = {
            "type": "sql_dump_zip",
            "path": args.from_sql_dump_zip,
            "sql_name": args.sql_name,
            "table": args.sqlite_table,
            "book_id": args.sql_book_id,
        }

    rows = iter_source_rows(source, base)
    count = write_dictionary_db(rows, Path(args.output))
    print(f"Wrote {count} entries to {args.output}")


if __name__ == "__main__":
    main()
