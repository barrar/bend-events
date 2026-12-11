# Event collection and review

Bend Events publishes a versioned snapshot of upcoming public events. A manual refresh collects publisher records, merges duplicate occurrences, and assigns categories and visibility. The web app reads the published snapshot and applies the visitor’s filters locally.

```mermaid
flowchart TD
    Sources[Public publisher calendars] --> Collect[Fetch and parse by source]
    Collect --> Normalize[Normalize Bend venues, times, and tickets]
    Normalize --> Snapshot[Save per-source results and health]
    Previous[Last successful source snapshot] --> Snapshot
    Snapshot --> Exact[Merge matching occurrences]
    Exact --> AI[Review possible duplicates with Workers AI]
    AI --> Series[Identify recurring series]
    Series --> Classify[Classify events and everyday visibility with Workers AI]
    Classify --> Verify[Validate and sort the public feed]
    Verify --> Deploy[Build and deploy to Cloudflare]
    Deploy --> Filter[Apply visitor filters in the browser]
```

## 1. Collect public listings

The source registry assigns each publisher a stable ID, a public calendar URL, a parsing format, and an authority rank. A source can also specify a separate feed endpoint, a known venue and address, or an initial category hint. The importer works through four sources at a time. Publisher and ticket-page reads use HTTPS with a timeout. [Source registry and importer](../tool/import_events.dart)

| Publisher group | Collection method |
| --- | --- |
| Volcanic Theatre Pub, the Midtown Ballroom venues, Tower Theatre, and Hayden Homes Amphitheater | Structured event metadata or venue-specific calendar adapters. Midtown records distinguish Midtown Ballroom, Domino Room, and the Annex and can preserve a doors time. |
| The Commonwealth Pub, Worthy Brewing, Parallel 44 Presents, Beertown Comedy, Humore.us Productions, and Bands in Bend | Venue and promoter calendar adapters. When a source publishes a supported repeating schedule, the adapter can materialize its upcoming occurrences. |
| Bandsintown and JamBase | Public concert metadata. Bandsintown detail pages supply venue and event evidence. JamBase uses its concert listings and follows its next-page links. |
| Bend Ticket, The Source Weekly, and Bend Buzz | Public listing cards and available event details. The Source Weekly follows calendar pagination and expands supported repeating schedules into dated sessions. |
| Visit Bend, City of Bend, Bend Park & Recreation District, and Deschutes Public Library | iCalendar feeds, public calendar HTML, or the library’s public JSON endpoint, depending on the publisher. |
| Silver Moon Brewing, Bend Comedy, Bend Chamber, Downtown Bend, Old Mill District, Mt. Bachelor, High Desert Museum, and The Lot | Direct calendar references in **Sources**. Events at these venues can still arrive through an imported publisher. |

Each adapter uses its own evidence to identify local listings, such as the published city, a Bend address, a recognized library location, or a known local venue calendar. Bandsintown and JamBase require a Bend, Oregon address locality in the source record. Coverage follows the public data the registry can read, and how far ahead publishers list events. [Publisher adapters](../tool/calendars.dart) · [Concert adapters](../tool/ai_concerts.dart)

### Concert extraction with Workers AI

Bandsintown and JamBase send numbered records with available titles, artists, descriptions, and offers to Workers AI. It returns a display title, preliminary category and everyday flag, and an index selecting an existing offer when available. The importer checks the title against the published title or performer evidence. If the offer index is out of range, it uses a sole available offer or leaves the ticket link blank. Dates, times, venue names, prices, and links come from publisher records. The calendar-wide review assigns the final category and visibility. [Concert extraction and validation](../tool/ai_concerts.dart)

## 2. Normalize and keep a source snapshot

- **Date and time.** The calendar day is in `America/Los_Angeles`. Explicit time offsets determine the local day, and local times without an offset are interpreted in Bend. Known start and end instants are stored in UTC. The adapter can mark an all-day event, a doors time, or an inclusive last date for a multi-day event. Events whose last date has passed are dropped. Events earlier on the current Bend calendar day can still appear.
- **Venue and occurrence ID.** Confirmed aliases give one venue name to equivalent publisher spellings. Each parsed row gets an ID based on the normalized title and venue, Bend date, and known start instant. Separate start times can therefore represent separate occurrences.
- **Ticket details.** Adapters resolve publisher and offer URLs. Ticket links must pass the HTTPS and URL checks. Some adapters read the ticket page for missing offers or prices. A published positive dollar price produces `Paid`, an explicit free label produces `Free`, and insufficient evidence produces `Unknown`. These values drive the admission filter.
- **Source recovery.** A successful read stores upcoming records and its last successful time in `.cache/events-sources.v1.json`. A publisher failure can reuse the last successful records while dropping expired occurrences. The importer treats a suddenly empty read with upcoming saved events as a failure. It also falls back when repeated rows accompany a substantial drop in distinct coverage. A source with no saved data is reported as unavailable.

The repeated-row check applies when a fresh read contains at least 30 rows and the source has saved records. It flags the read when more than one sixth of the rows repeat an occurrence ID and distinct coverage falls by more than 10 percent compared with the saved upcoming IDs.

The snapshot keeps source records before cross-publisher deduplication. It can contain short publisher summaries used as review evidence. Each source count is the number of upcoming rows admitted from that source before the whole calendar is merged. First-party booking records from the previous day can remain in the snapshot as matching evidence. The published feed omits expired occurrences. The `--review-snapshot` option repeats review from captured records without fetching the publishers again. [Importer and source recovery](../tool/import_events.dart) · [Venue aliases](../lib/venues.dart) · [Refresh commands and source statuses](DEPLOYMENT.md#updating-only-the-listings)

Canonical venue names combine known spelling, branding, and address aliases. A street address is accepted as a venue only when it can be matched to a verified place. Unmatched addresses and unnamed location placeholders are dropped. Named rooms at the same address stay distinct. The importer applies these checks to new publisher records and saved snapshots. [Venue rules](../lib/venues.dart)

## 3. Deduplicate occurrences

### Match known equivalents

Before comparing listings by Bend date, the importer checks direct Tixr and Eventbrite booking IDs. Bandsintown can publish that direct booking alongside its own tracking link. An aggregator listing can move to a neighboring date when a unique venue or organizer record uses the same booking, names the act, and matches the room. The previous day’s booking evidence prevents a wrongly dated copy from reappearing after the real show. Separately confirmed showtimes and different bookings remain separate. [Concert adapters](../tool/ai_concerts.dart) · [Booking date reconciliation](../tool/import_events.dart)

The initial matcher then compares listings on the same Bend date using normalized titles and venues, published times, and event or ticket links. It applies narrow, publisher-verified title, venue, and time corrections before matching. Known publisher variants, such as a short artist billing or doors versus showtime, can match when the other evidence supports the same occurrence.

A timed listing with several equally strong matches stays separate. A time-unconfirmed listing with several equally strong matches can serve as a general announcement for confirmed sessions, so the matcher omits that extra row. Candidate selection and time checks keep separate performances with distinct published start times. [Initial matching and dated corrections](../tool/import_events.dart)

### Review remaining possibilities with AI

1. Compare remaining listings on the same local date using venue aliases, normalized street addresses, and event links. Candidate starts can differ by up to two hours, or three hours when one listing marks doors. Separately advertised rooms and showtimes from the same publisher are kept apart.
2. Resolve corroborated matches first. A group that repeats an official doors time can join the venue’s show when it names the same program and the original records support the match. Send Gemma the remaining pairs with their titles, venue names, times, publisher authority, and short summaries.
3. Require corroborating event evidence for an affirmative decision. Evidence includes equivalent normalized titles, an event-specific link, substantial title overlap, or a listing that names the other event in its summary.
4. Check every pair before combining groups. Keep the original publisher records through both passes so a vague report linking two distinct showtimes cannot join them into one.

Both passes use the same merge rules. The higher-authority record supplies the title and publisher link, and the named room can replace a general complex or city label. A showtime can replace a doors time. When equally authoritative publishers disagree on the start, independent reports agreeing on one time take precedence. The importer retains supporting links, fills gaps in ticket information, and propagates cancellations or postponements. Gemma decides whether listings match. The selected fields come from publisher evidence and verified corrections. [AI matching and group checks](../tool/ai_calendar.dart) · [Field selection and authority](../tool/import_events.dart)

## 4. Screen conflicting roundup listings, then categorize

An entry whose only evidence is the Bands in Bend homepage is excluded when a successfully read venue calendar schedules a different program in the same room at the same time. Event-specific links and supporting publishers preserve independently documented events. The check also applies when reviewing saved source snapshots. [Conflicting lineup check](../tool/ai_calendar.dart)

After deduplication, the importer identifies recurring series. It preserves publisher recurrence and can infer a series when the same title and venue occur on at least three dates with at least 14 days between the first and last. The dated occurrences stay in the feed so users can browse the individual sessions.

Workers AI then classifies each distinct normalized title and venue combination. This lets a recurring series share a classification. The input includes the title, venue, publisher, available summary, and context such as a repeating schedule or descriptive URL path. The result replaces preliminary tags from publisher adapters. Each review must contain one or two supported categories and a separate everyday decision.

For entries categorized as Live music, Gemma picks a single best-fit genre using the bill, title, and available publisher text. The genre is omitted when the evidence is too thin or mixed. Identical model inputs reuse saved decisions across refreshes, even when a listing moves to a different batch. [Genre and category review](../tool/ai_calendar.dart)

| Decision | Effect in the feed |
| --- | --- |
| `categories` | One or two of **Live music**, **Comedy**, **Arts & culture**, **Community**, **Family**, **Food & drink**, **Markets**, **Outdoors**, **Sports**, or **Other**. **Other** stands alone. |
| `recurring` | Records a repeating schedule. It drives **Hide recurring events**. |
| `routineOrPromotional` | Records default visibility for routine listings. It drives **Show everyday listings**. |

The model considers the activity itself. A sports broadcast belongs under Sports and a stage musical belongs under Arts & culture. A routine promotion, everyday drop-in, or evergreen booking can be hidden by default. Live music and comedy remain visible by default when the only reason to hide them was the model’s everyday decision. Reviewed editorial rules can still hide a specific routine listing. [Classification, recurrence, and visibility implementation](../tool/ai_calendar.dart) · [Editorial policy and examples](../EVENT_CURATION.md)

## 5. Validate, build, and publish

Workers AI returns structured JSON. The importer requires one valid decision per numbered candidate or listing and rejects missing rows, duplicate indices, invalid types, and unsupported categories. A malformed calendar-review batch can be retried in smaller batches. Completed model responses are cached by request and model in `.cache/`.

Before replacing the feed, the importer requires a nonempty set of reviewed events with unique IDs. A first feed also requires upcoming records from Volcanic Theatre Pub and the Midtown venues. An incomplete calendar review leaves the previous feed available. Collection can update the local recovery snapshot even when the later review fails.

The published `web/data/events.v1.json` contains the reviewed events, refresh time, and source health. The source snapshot and publisher summaries stay out of the public feed. The importer sorts occurrences by local date, then start time, then title. The web build and a manual Cloudflare deployment publish the app and its JSON together. [Feed contract and hosting](ARCHITECTURE.md#feed-and-local-dates) · [Manual release and verification](DEPLOYMENT.md#manual-release)

## 6. Apply visitor filters

The browser downloads the version 1 feed and combines the active filters. An event must satisfy every active filter. Selecting several venues includes matches at any of the selected venues.

| Filter | Behavior |
| --- | --- |
| Date range | Includes events whose date span overlaps the chosen range, using inclusive endpoints in Bend time. The view starts at today when the range starts earlier or no range is selected. |
| Search | Matches a trimmed, case-insensitive substring across the displayed title and venue. |
| Category | Includes an event when any of its assigned categories matches the selection. |
| Venues | Compares event venues with the selected canonical names. The picker orders venues by estimated size, followed by upcoming scheduled listings with paid or unpriced ticket links, then total upcoming listings. An empty selection includes all venues. |
| Minimum venue size | Includes named rooms at or above a rough Small, Medium, or Large estimate. Midtown Ballroom, Volcanic Theatre Pub, and Hayden Homes Amphitheater are Large. Other named venues default to Small when there is no stronger estimate. Any size also includes listings without a specific room. |
| Price | Filters by the stored Free, Paid, or Unknown admission value. Any price includes all three. |
| Show everyday listings | Includes routine or promotional records that are hidden in the default view. Other active filters still apply. |
| Hide recurring events | Excludes recurring occurrences independently of the everyday filter. |

The browser groups results by date and shows only days with matches. A multi-day occurrence can appear under several date headings with the same occurrence ID. Those headings represent days covered by one published event. The URL stores the active selections, so a saved link can reopen a specific view. For example, `/?category=Live+music&hideRecurring=1` shows upcoming live music and excludes recurring listings. [Query parameter reference](ARCHITECTURE.md#shareable-filters) · [Browser filter implementation](../lib/main.dart) · [Date grouping](../lib/events.dart)

## Trace an individual listing

1. Start with the event’s Bend date, venue, and title. Check those fields and the source health in the deployed feed, then compare with the publisher’s detail page.
2. If the event is in the feed, check the selected date range, categories, admission, and visibility flags against the page URL. For a multi-day event, compare its occurrence ID across the date headings.
3. If an event seems to be doubled or missing, compare the original rows in the source snapshot with the merged event and its `sourceUrls`. Check whether a publisher gave a doors time, named a different room, or announced more than one performance.
4. For a category issue, check the assigned categories and everyday flag separately. Review the publisher evidence and the relevant AI decision, then regenerate a candidate feed from the snapshot and compare it before deploying. [Review from a captured snapshot](DEPLOYMENT.md#updating-only-the-listings)
