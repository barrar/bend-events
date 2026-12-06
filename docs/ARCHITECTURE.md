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

1. `tool/import_events.dart` defines the source registry. It fetches public calendars over HTTPS in small batches. It reads structured event markup, iCalendar feeds, and publisher-specific HTML or JSON. Additional adapters live in `tool/calendars.dart`.
2. The importer limits coverage to Bend, normalizes venue aliases using `lib/venues.dart`, extracts dates and ticket information, and drops occurrences that have already ended. Where available, it distinguishes doors from showtime.
3. Duplicate detection considers the local occurrence date, normalized title and venue, timing, and publisher or ticket identity. The importer favors authoritative details and retains supporting source links. Distinct showtimes stay separate. It then identifies recurring series and applies editorial rules for everyday listings. [Curation rules and reviewed examples](../EVENT_CURATION.md)
4. The importer writes a versioned feed and a recovery snapshot. The Flutter app downloads the feed from the same origin and applies filters in the browser. There is no database, app server, visitor login, or upstream request per page view.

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
| `flutter_test` and `flutter_lints` | Regression tests and static analysis. The tests in `test/calendar_test.dart` cover calendar and importer behavior. |

## Feed and local dates

The feed is served at `/data/events.v1.json`. The top level has `version`, `generatedAt`, `timezone`, `events`, and `sources`. The reader in `lib/events.dart` requires version `1`.

| Data | Representation |
| --- | --- |
| Occurrence | `id`, `title`, `venue`, `date`, `categories`, and publisher `url`. Optional fields include `address`, `sourceUrls`, `lastDate`, and `allDay`. |
| Timing | `date` and inclusive `lastDate` are `YYYY-MM-DD` in Bend. `start` and `end` are UTC timestamps. The client displays local time using `America/Los_Angeles`, including daylight saving changes. |
| Tickets | `ticketUrl`, `admission`, `price`, and `status` when supplied. Admission can be Free, Paid, or Unknown. Ticket actions are shown for scheduled events with a valid HTTPS ticket link. |
| Visibility | `recurring` and `routineOrPromotional` are independent flags. Missing flags default to false. |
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
| `price` | `Free`, `Paid`, or `Unknown`. |
| `showEveryday` | Set to `1` to include everyday listings. |
| `hideRecurring` | Set to `1` to exclude recurring listings. |

## Change a publisher or rule

- Update the registry in `tool/import_events.dart`. Reuse an existing parser when the calendar format matches. Set the source authority based on whether the publisher is an organizer, ticket seller, or aggregator.
- Update `tool/calendars.dart` for source-specific parsing and `lib/venues.dart` for confirmed venue aliases. Review an overlapping listing against an official source when you change matching logic.
- Run `flutter test` and refresh the feed. Compare source counts and inspect examples for dates, distinct showtimes, ticket links, and everyday visibility before deployment.
