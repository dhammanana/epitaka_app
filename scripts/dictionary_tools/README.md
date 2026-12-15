# Downloadable dictionaries

ePitaka can download dictionaries separately from `epitaka.db`, like it
downloads translations. Dictionaries are uploaded to the GitHub release tag
**`dictionaries`**, and the app reads their list from
`assets/dictionaries_manifest.json`.

## Canonical dictionary database format

Every downloadable dictionary is one SQLite file with one table:

```sql
CREATE TABLE dictionary (
  word TEXT NOT NULL,
  definition TEXT NOT NULL
);
CREATE INDEX idx_dictionary_word ON dictionary(word);
```

Rules:

- `word` is the headword, stored lower-case (`word.strip().lower()`).
- `definition` is the text shown in the app. HTML is allowed (for example
  `<p class="definition">…</p>`).
- One row per headword. Multiple rows for the same word are allowed and shown
  together.
- Rows with an empty word or an empty definition are skipped.
- The file name in the app is `dict_<language>_<versionKey>.db`, where
  `<language>` is the same two-letter code as the translation language
  (`vi`, `th`, `my`, `en`, …).

The app verifies these checks after download:

1. The extracted file has a `dictionary` table with `word` and `definition`.
2. The table has at least one row.
3. The file size and SHA-256 match `assets/dictionaries_manifest.json`.

## How to add or update a dictionary

1. Convert the source into the canonical database with
   `scripts/dictionary_tools/convert_dictionary.py` (or write it directly with
   SQLite). Examples:

   ```bash
   # One book from epitaka.db
   python3 scripts/dictionary_tools/convert_dictionary.py \
     --output ../data/dictionary_packages/dict_vi_custom.db \
     --from-epitaka ../data/epitaka.db --book-id 71

   # A SQLite table from an external dictionary
   python3 scripts/dictionary_tools/convert_dictionary.py \
     --output ../data/dictionary_packages/dict_th_pali_thai.db \
     --from-sqlite ../data/dicts/thai/pali-thai.sqlite \
     --table p2t --word-col headword --definition-col content

   # JSON: [{"word": "...", "definition": "..."}] or CSV with word,definition
   python3 scripts/dictionary_tools/convert_dictionary.py \
     --output out.db --from-json source.json
   ```

   If the source uses a different schema, write a small Python conversion
   that yields `(word, definition)` rows and calls
   `dictionary_format.write_dictionary_db(rows, Path(out))`.

2. Add an entry to `scripts/dictionary_tools/sources.json`:

   ```json
   {
     "language": "vi",
     "versionKey": "pali_vietnamese_2",
     "displayName": "Pāḷi–Vietnamese Dictionary 2",
     "author": "…",
     "default": true,
     "source": { "type": "sqlite_table", "path": "../data/dicts/vi/vi2.sqlite",
                 "table": "dictionary", "word_col": "word",
                 "definition_col": "definition" }
   }
   ```

   - `language` must match a translation language code so the auto-download
     can find it.
   - `versionKey` must be unique inside the language and use only `a-z`, `0-9`
     and `_`.
   - Set `"default": true` on the dictionary to pick automatically when a
     translation is downloaded and when several dictionaries exist for one
     language.

3. Build, upload and update the manifest:

   ```bash
   scripts/dicts_uploader.sh
   ```

   The script creates the `dictionaries` release tag with `gh` if it is
   missing, builds every package, uploads only the zips whose checksum
   changed, and rewrites `assets/dictionaries_manifest.json` (preserving the
   `updated` date of unchanged dictionaries).

   Use `scripts/dicts_uploader.sh --build-only` to test locally without
   uploading. Packages are written to `../data/dictionary_packages/`.

## How the app uses it

- The manifest is fetched from
  `https://raw.githubusercontent.com/dhammanana/epitaka_app/refs/heads/main/assets/dictionaries_manifest.json`.
- A translation download automatically downloads the default dictionary for
  that language when no dictionary for the language is installed yet.
- Installed dictionaries appear in **Dictionary Settings → Dictionaries** and
  can be reordered and enabled/disabled like the other dictionaries.
- Updating, deleting and importing a downloaded zip from disk work like the
  translation database controls.

## Pauksociety dictionaries

`scripts/dictionary_tools/import_pauksociety.py` downloads the zip files from
the Pauksociety SQLite dictionary folder, converts their
`dict_key`/`dict_content` tables to the canonical format, and registers them
in `sources.json`. Then it runs `scripts/dicts_uploader.sh` to upload the
changed packages and update the manifest.

```bash
python3 scripts/dictionary_tools/import_pauksociety.py --convert-only
python3 scripts/dictionary_tools/import_pauksociety.py
```

The script skips `dpd-*`, `pe-*`, and the files that duplicate dictionaries
already in the catalog (`pg-*`, `pm-*`, `pm12e-*`, `ps-*`). Add a mapping to
`SPECS` in the script when Pauksociety adds a new dictionary.

## Current examples

`scripts/dictionary_tools/sources.json` contains the original ePitaka
dictionaries (books 1–6, 8, 9, 31, 32, 61), the Vietnamese dictionary in
`../data/dicts/vn1.zip`, the two Thai dictionaries in `../data/dicts/thai/`,
and the converted Pauksociety dictionaries in
`../data/dicts/pauksociety/canonical/`. The old ePitaka dictionary books are
kept as canonical SQLite files in `../data/dicts/epitaka_dictionaries/`,
because `epitaka.db` no longer carries the old `dictionary` and
`dictionary_books` tables. Add new entries in the same file.
