# Deep links & shareable book links

## Link formats

The app copies shareable links in an **app-link** format. The website serves
the same content under its canonical **web** format. The two differ only in
the path prefix — everything after it is identical.

| Purpose | Format |
| --- | --- |
| Shareable app link (what the app copies) | `https://epitaka.org/app/{lang}/{bookId}/{heading-slug}#{paraId}-{lineId}` |
| Legacy app link (still handled, no slug) | `https://epitaka.org/app/{bookId}/{paraId}/{lineId}` |
| Website canonical URL | `https://epitaka.org/{lang}/book/{bookId}/{heading-slug}#{paraId}-{lineId}` |

Example:

```
https://epitaka.org/app/en/Dhp/1-yamakavaggo-4#4-0
→ (web) https://epitaka.org/en/book/Dhp/1-yamakavaggo-4#4-0
```

Where:

- `{lang}` — translation language the link was copied in (e.g. `en`, `vi`,
  `my`, `si`, `th`, `lo`).
- `{bookId}` — the book's stable id (e.g. `dn1`).
- `{heading-slug}` — the nearest section heading, lowercased with
  punctuation dropped, spaces turned into hyphens and suffixed with its
  `para_id` (the "heading-para_id" part): `1. Yamakavaggo` at para 4 is
  `1-yamakavaggo-4`, matching the website's own section URLs. Optional —
  omitted when the reader has no heading for the position.
- `#paraId-lineId` — exact paragraph (and optional line) to open. The line
  part is optional (`#123` alone is valid).

## Search links and shared text

`epitaka://search?q={query}` (or `https://epitaka.org/app/search?q={query}`)
opens search on top of the current screen and runs the query, as if it had
been pasted and Enter pressed: Velthuis is not applied, so a real `aa` stays. If search is already on top, the query replaces
it. In the custom scheme the route name is the host (`search`, `reader`), not
the first path segment.

The query is cleaned first by `cleanIncomingSearchText`: URLs are removed,
apostrophes and hyphens are deleted (`dhamma-vinayaṃ` → `dhammavinayaṃ`, the
way the canon writes it), and any other character that is not a letter, mark,
digit or space becomes a space.

On Android, `ShareTextActivity` receives text from the share sheet
(`ACTION_SEND`) and the text-selection menu (`ACTION_PROCESS_TEXT`), and
forwards it to `MainActivity` as this link. Other platforms can feed the same
link later.

## Copied and shared passages

Copy, Excerpt, Share and the section Copy menu end with this app link on
its own line after the citation, so a pasted passage can be reopened at the
same place (the app when installed, otherwise the website). The link uses
the reading (primary translation) language as `{lang}`. Settings › Reading
options › Copy / Clipboard has **Add link to copied text** to turn it off.

## Sutta links

`epitaka://sutta?code={code}` opens a sutta by its code, offline, with the
lookup held in the app's own database. The route name is the host, like
`search` and `reader`. The same link as `https://epitaka.org/app/sutta?code=`
goes to the same handler. Pages that cannot pass an `epitaka://` link on (the
GoldenDict page of the Digital Pāḷi Dictionary) carry this web form: the website
page `/app/sutta` turns it into the app link, and Android opens the app directly.

- The code is DPD's own code in lower case (`an4.126`, `th141`, `sn45.172`).
  It follows the CST numbering that ePitaka's texts follow; the SuttaCentral
  number is off by one or two in the Saṃyutta and Aṅguttara nikāyas, so it is
  not used. Case and spaces do not matter (`normaliseCode`). The code is matched exactly, then against a
  range that covers it (`an2.15` in `an2.11-21`). A prefix never opens a sutta.
- A hit opens the sutta as the "Go to sutta" box does: a history entry, a
  reader tab at the paragraph, the reader screen.
- A miss opens "Go to sutta" with the code typed in and its code search already
  run (no name search). A link with no code opens the empty box. If that box is
  already open the link is ignored and logged.
- A link that arrives before the app screens exist is kept and runs once they
  appear, like every other link.
- Release order: an older ePitaka only logs "Unknown path" for this link, so
  release ePitaka first, then the DPD row that carries it.

## Behavior

- **Mobile with the app installed:** tapping an `/app/...` link opens the app
  (Android App Links / iOS Universal Links). Android verification is anchored
  on the `https://epitaka.org/app/` path prefix, so `/app/{lang}/…` links are
  covered too.
- **Plain browser (or no app):** the website rewrites `/app/...` to its
  canonical `/book/...` URL and shows the web reader at the same passage.

## Website redirect for `/app/...`

When a request comes in under `/app/`, rewrite the prefix and keep everything
after it untouched:

| Incoming | Outgoing |
| --- | --- |
| `/app/{lang}/{bookId}/{slug}` | `/{lang}/book/{bookId}/{slug}` |
| `/app/{lang}/{bookId}` | `/{lang}/book/{bookId}` |
| `/app/{bookId}/{paraId}/{lineId}` (legacy) | `/{lang}/book/{bookId}#{paraId}-{lineId}` (web picks `{lang}`) |
| `/app/reader/{bookId}` (legacy) | `/{lang}/book/{bookId}` |
| `/app/sutta?code={code}` | no web page for a code: the page's app button opens `epitaka://sutta?code={code}`, its browser button goes to `/{lang}/` |

**Important:** the URL fragment (`#paraId-lineId`) is never sent to the
server, and an HTTP redirect without a fragment drops it — which would lose
the exact passage. The rewrite must therefore be **client-side** (a JS/meta
redirect in the page served at `/app/...`, or the web app's router rewrites
the path in the browser) so `location.hash` is preserved. A server-side 301
is fine for the path part but the page that handles it must bounce the
browser to the `/book/...` URL including the original fragment.

The `/app/...` paths must keep being served (not 404) so that:

- Android App Links / iOS Universal Links verification
  (`/.well-known/assetlinks.json`, `/.well-known/apple-app-site-association`)
  keeps working, and
- browsers can run the client-side redirect above.
