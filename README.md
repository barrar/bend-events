# Bend Events

Bend Events is a web calendar for public events in Bend, Oregon. It collects listings from venue calendars, ticket sellers, and local publishers, including Volcanic Theatre Pub, the Midtown Ballroom venues, Bandsintown, and JamBase. Visitors can find live music, comedy, and other local events and follow publisher or ticket links. [Live calendar](https://bend-events.xrhnf4gk2xe64hkp.workers.dev/)

## Using the calendar

- Browse from today in Bend local time, or pick an inclusive date range. Only dates with matching events appear.
- Search by title or venue. The venue picker lists larger venues first, then ranks venues of a similar size by upcoming ticketed listings. Combine venue selections with category, minimum size, and admission filters. Filter selections travel with the page URL.
- Live music listings show a best-fit genre when the importer can identify one.
- Keep the default curated view or turn on **Show everyday listings** to include routine promotions, standard sports watch parties, and evergreen activities. **Hide recurring events** is a separate filter.
- Open the event publisher for details or follow the ticket link when available. The calendar displays published prices or identifies missing pricing when a ticket link is available.
- Open **Sources** to see the last refresh and each publisher’s coverage. The calendar covers the public sources the importer can access. Additional listings may be available directly from venues or publishers.

## Run locally

Install Flutter **3.50.1** with its bundled Dart SDK and use Chrome or Chromium for the web preview. Install Node.js **24.22.0 or a newer 24.x release** with npm for the production build and Cloudflare CLI. Refreshing the calendar requires a Cloudflare account with Workers AI access for duplicate review and categorization.

From the repository root, run these commands.

```sh
flutter pub get
npm ci
npx cf login
dart run tool/import_events.dart
flutter run -d chrome --wasm
```

The importer generates `web/data/events.v1.json` and keeps a local recovery snapshot in `.cache/`. Both are ignored by Git. Keep the snapshot between refreshes so a temporary publisher outage does not immediately remove its upcoming events.

```sh
flutter analyze
flutter test
```

## Publish updates

The live calendar uses a static Cloudflare Worker. Refresh the feed, compile the web bundle, and deploy the two together. A GitHub push updates the source repository. Publishing the live calendar is a separate manual step.

- [Architecture and technology stack](docs/ARCHITECTURE.md)
- [Event collection, deduplication, categorization, and filtering](docs/EVENT_PIPELINE.md)
- [Refresh, deployment, and credentials](docs/DEPLOYMENT.md)
- [Curation rules and reviewed examples](EVENT_CURATION.md)
