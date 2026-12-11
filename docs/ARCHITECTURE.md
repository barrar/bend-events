# Architecture

## How a listing reaches the calendar

```mermaid
flowchart LR
    Sources[Public venue and publisher calendars] --> Importer[Dart importer]
    Snapshot[Local source snapshot] <--> Importer
    Importer --> Feed[Version 1 JSON feed]
    Feed --> Bundle[Flutter web build]
    App[Flutter calendar] --> Bundle
    Bundle --> Cloudflare[Cloudflare Workers static assets]
    Cloudflare --> Browser[Browser calendar and filters]
```

The Dart importer collects public listings and saves each publisher’s upcoming records. It normalizes those records, reviews duplicate occurrences and categories, and writes a versioned feed. The Flutter app reads the static feed from the same origin and applies filters in the browser. [End-to-end event pipeline](EVENT_PIPELINE.md)

### AI-assisted concert listings

Bandsintown and JamBase use Workers AI to extract display titles and select from published ticket offers before their records enter the shared review. Publisher data supplies the facts used in the feed. [Concert extraction and validation](EVENT_PIPELINE.md#concert-extraction-with-workers-ai)

### Calendar-wide AI review

The shared import stage uses Workers AI to review plausible duplicate pairs and assign final categories and everyday visibility. The importer verifies the model’s decisions and preserves the previous feed when review fails. Workers AI runs during refreshes and the published app serves static assets. [Deduplication](EVENT_PIPELINE.md#3-deduplicate-occurrences) · [Categorization](EVENT_PIPELINE.md#4-categorize-events-and-decide-default-visibility)

## Technology stack

| Technology | Role |
| --- | --- |
| Flutter 3.50.1 and Dart 3.14.0 | Flutter renders the web calendar. Dart runs the importer and shares the event model with the browser. `.flutter-version` records the SDK and `pubspec.lock` pins packages. |
| WebAssembly, Skwasm, and CanvasKit | The build uses `flutter build web --wasm`. Flutter selects the Wasm renderer on supported browsers or its JavaScript and CanvasKit fallback. Renderer files are served from the calendar’s origin. |
| Flutter Material, `material_ui`, DM Sans, and Bricolage Grotesque | UI components, responsive layout, icons, and local fonts. Font licenses are in `assets/fonts/`. |
| `flutter_web_plugins` and `web` | Web URL strategy, browser history, and external links. |
| `http` and `html` | HTTP requests and parsing of publisher HTML. |
| `timezone` and `intl` | Bend’s IANA timezone, local date and time display, and input date parsing. |
| `crypto` | Hashed event identifiers for normalized source records. |
| Bash and Node.js | `tool/build_web.sh` compiles the app. `tool/cache_headers.mjs` uses the Flutter build manifest to assign cache headers to content-hashed files. |
| Cloudflare Workers static assets and the `cf` CLI | Hosting and manual deployment of `build/web/`. `cloudflare.config.ts` provides the Worker name and compatibility date. `package-lock.json` pins the CLI. |
| Cloudflare Workers AI | Concert extraction, duplicate review, and category decisions through the `cf` CLI during import. The model uses public listings as evidence and runs outside the static web app. |
| `flutter_test` and `flutter_lints` | Regression tests and static analysis. The tests in `test/calendar_test.dart` cover calendar and importer behavior. |

## Feed and local dates

The feed is served at `/data/events.v1.json`. The top level has `version`, `generatedAt`, `timezone`, `events`, and `sources`. The reader in `lib/events.dart` requires version `1`. The `generatedAt` timestamp comes from the importer and identifies the freshness of the deployed snapshot.

| Data | Representation |
| --- | --- |
| Occurrence | `id`, `title`, `venue`, `date`, `categories`, and publisher `url`. Optional fields include `address`, `sourceUrls`, `lastDate`, and `allDay`. |
| Timing | `date` and inclusive `lastDate` are `YYYY-MM-DD` in Bend. `start` and `end` are UTC timestamps. The `doorTime` flag identifies a doors time. The client displays local time using `America/Los_Angeles`, including daylight saving changes. |
| Tickets | `ticketUrl`, `admission`, `price`, and `status` when supplied. Admission can be Free, Paid, or Unknown. Ticket actions are shown for scheduled events with a valid HTTPS ticket link. |
| Visibility | `recurring` and `routineOrPromotional` are independent flags. Missing flags default to false. |
| Genre | `genre` is an optional best-fit label for live music. The app shows it on the event card and in the details. |
| Source health | Each source reports its ID, name, URL, status, and occurrence count. `lastSuccess` is present when a successful fetch is known. |

An occurrence spanning multiple days appears on each matching day in its range. The app groups matches in chronological order and omits empty dates. Imports sort upcoming occurrences by date and time, with title as a tie-breaker.

## Shareable filters

`lib/main.dart` reads filter state from the query string and updates browser history as filters change. Encode parameter values using normal URL encoding.

| Parameter | Value |
| --- | --- |
| `q` | Text matched against the event title and venue. |
| `from` and `through` | Inclusive Bend dates in `YYYY-MM-DD` format. |
| `category` | One category name such as `Live music` or `Comedy`. |
| `venue` | Venue name. Repeat this parameter to select multiple venues. |
| `minVenueSize` | `small`, `medium`, or `large`. Omit for any size. |
| `price` | `Free`, `Paid`, or `Unknown`. |
| `showEveryday` | Set to `1` to include everyday listings. |
| `hideRecurring` | Set to `1` to exclude recurring listings. |

## Change a publisher or rule

- Update the registry in `tool/import_events.dart`. Reuse an existing parser when the calendar format matches. Set the source authority based on whether the publisher is an organizer, ticket seller, or aggregator.
- Update `tool/calendars.dart` for source-specific parsing and `lib/venues.dart` for confirmed venue aliases and estimated room sizes. Review an overlapping listing against an official source when you change matching logic.
- Run `flutter test` and refresh the feed. Compare source counts and inspect examples for dates, distinct showtimes, ticket links, and everyday visibility before deployment.
