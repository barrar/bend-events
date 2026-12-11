# Refresh and deploy

## Credentials

| Operation | Access needed |
| --- | --- |
| Run the site or build locally | None. The calendar reads a public JSON file from its own origin. |
| Refresh and review event listings | An authenticated `cf` profile for an account with Workers AI access. For a token, include Workers AI Read alongside any deployment permissions. The publisher calendars are public. |
| Clone or push the GitHub repository | Anyone can clone the public repository. A push requires an authenticated GitHub account or connector with write access. |
| Deploy manually | A Cloudflare account with permission to deploy the `bend-events` Worker. Use `npx cf login` to authenticate the CLI. |
| Deploy without an interactive login | Set `CLOUDFLARE_API_TOKEN` from your deployment environment’s secret store and `CLOUDFLARE_ACCOUNT_ID` to the target account identifier. Scope the token to that account with Workers Scripts Edit access. |

Keep authentication values in the CLI credential store or the deployment environment. The browser bundle, JSON feed, and GitHub repository are public. Local environment files, private key files, generated build directories, the feed, and source snapshots are ignored by Git.

## Manual release

Use Flutter 3.50.1, Node.js 24.22.0 or a newer 24.x release, and npm. The pinned `cf` CLI also supports Node 22.23.0 and newer 22.x releases, and Node 26.12.0 and newer 26.x releases. Run the following from the repository root. The Worker name in `cloudflare.config.ts` targets `bend-events` in the currently selected account. Confirm that account before deploying. A first deploy on a new account may require a configured `workers.dev` subdomain.

```sh
flutter pub get
npm ci
npx cf login
npx cf whoami
dart run tool/import_events.dart
flutter analyze
flutter test
./tool/build_web.sh
npx cf deploy ./build/web
```

The build script requires an existing feed and writes `build/web/`. The deployment uses that directory as one static release, so the calendar and its feed ship together. `web/_headers` sets cross-origin isolation headers for Skwasm and asks the browser to revalidate the main page, bootstrap, and feed. The build script adds long-lived caching for assets whose filenames include content hashes.

Before deployment, inspect the importer’s review summary. The duplicate-pair count is the number sent to AI after the initial merge. The additional merge count is the number of occurrences removed by AI review. The classification count is the number of distinct title and venue combinations. A recurring series can contribute several occurrences to the published total.

Check a known duplicate, a pair of distinct showtimes, a categorized event, a routine listing, and a representative ticket and price against the publisher. After deployment, verify the live `/data/events.v1.json` timestamp and check the date and venue filters and **Sources** dialog. [Event pipeline and verification points](EVENT_PIPELINE.md)

## Updating only the listings

Run the importer, review the source results, and rebuild and deploy the web directory. Browsers pick up the published snapshot when they load the calendar. There is no scheduled import or GitHub-triggered deployment in the current setup.

A normal refresh reuses each successful publisher snapshot for six hours. For a fresh publisher check, run `dart run tool/import_events.dart --refresh`. Publishers that support HTTP validation can return `304` so the importer reuses the cached body in `.cache/publisher-http.v1/`. `--review-snapshot` skips publisher requests entirely.

The importer takes optional feed and snapshot paths as a pair. Pass temporary paths to review a refresh. Copy the current source snapshot to the temporary path first if the review should use the latest saved publisher records as fallback.

```sh
dart run tool/import_events.dart /tmp/bend-events-review.json /tmp/bend-events-sources.json
```

To repeat deduplication and categorization on the captured listings, run this command. Cached reviews can be reused, and new or changed batches still require Workers AI.

```sh
dart run tool/import_events.dart --review-snapshot /tmp/bend-events-review.json /tmp/bend-events-sources.json
```

Workers AI uses `@cf/google/gemma-4-26b-a4b-it` through `cf ai run`. The request sets `chat_template_kwargs.enable_thinking` to `false` so the output budget goes to JSON reviews. Keep `.cache/ai-evidence.v1/` to reuse individual extraction, duplicate, category, and genre decisions when the model, prompt, and evidence match. A changed listing can be reviewed independently of the rest of its previous batch. `.cache/concert-ai.v1/` and `.cache/calendar-ai.v1/` also retain exact batch responses and prepared requests. Bandsintown and JamBase fall back to their last source snapshots when concert extraction fails. [Gemma model](https://developers.cloudflare.com/workers-ai/models/gemma-4-26b-a4b-it/)

To use a connected Cloudflare API session, set `BEND_EVENTS_AI_PREPARE=1` and run the importer against temporary feed and snapshot paths. It writes missing `<hash>.request.json` files in the concert cache and the duplicate, classification, and genre subdirectories of the calendar cache. Submit the requests for the pending stage and save each model response object as the corresponding `<hash>.json`. Run collection again after filling missing concert responses so the snapshot includes those newly parsed listings. For the later review stages, rerun with `--review-snapshot` to reuse the captured records. Keep the prepare flag while exporting requests, then remove it to finish generating the feed. Cached responses go through the same validation.

| Source status | Meaning |
| --- | --- |
| `current` | The most recent collection attempt for the source succeeded. |
| `stale` | The latest read failed or repeated pages reduced distinct coverage, so the importer reused the source’s last successful snapshot. Past occurrences are removed. |
| `unavailable` | The read failed and no prior source snapshot exists. |
| `reference` | The source appears as a direct link in the app’s Sources dialog and is not imported. |

On a fresh checkout, the importer requires upcoming records from both Volcanic Theatre Pub and the Midtown venues before writing the first feed. A refresh with no successful imports or no upcoming events exits with an error and leaves any previous feed intact. Keep `.cache/events-sources.v1.json` between runs to preserve the fallback for each source. Review unexpected changes in counts or source status before deploying.

## Recovery

| Symptom | Check |
| --- | --- |
| The first import fails | Check the source errors in the importer output and retry after the affected core venue calendars are reachable. |
| The build reports that the feed is missing | Run `dart run tool/import_events.dart` with its default paths before building. |
| A previously working publisher drops out | Compare the source’s status and latest count. Check its public calendar and update the adapter if its format changed. |
| Calendar review stops before writing the feed | Check the stage in the error output and confirm Workers AI access or a complete cached response. Rerun review from the captured snapshot after resolving it. |
| The live calendar still shows an old snapshot | Confirm that `cf deploy` targeted the intended account and Worker. Check `generatedAt` on the deployed feed, then reload the calendar. |
| The deployment is rejected | Run `npx cf whoami` and check the CLI account, token permissions, and Worker name. |

For a bad release, use the Cloudflare dashboard’s deployments view to roll back `bend-events` to the prior working version. Reopen the calendar and feed after rollback to check the restored data. Keep the local recovery snapshot for the next import.
