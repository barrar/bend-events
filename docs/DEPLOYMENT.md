# Refresh and deploy

## Credentials

| Operation | Access needed |
| --- | --- |
| Run the site or build locally | None. The calendar reads a public JSON file from its own origin. |
| Refresh event data | None. The importer uses public publisher calendars over HTTPS. |
| Clone or push the private GitHub repository | An authenticated GitHub account or connector with access to this repository and write access for a push. |
| Deploy manually | A Cloudflare account with permission to deploy the `bend-events` Worker. Use `npx cf login` to authenticate the CLI. |
| Deploy without an interactive login | Set `CLOUDFLARE_API_TOKEN` from your deployment environment’s secret store and `CLOUDFLARE_ACCOUNT_ID` to the target account identifier. Scope the token to that account with Workers Scripts Edit access. |

Keep authentication values in the CLI credential store or the deployment environment. The browser bundle and JSON feed are public, even when the GitHub repository is private. Keep secrets out of both. Local environment files, private key files, generated build directories, the feed, and source snapshots are ignored by Git.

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

After deployment, open the URL printed by `cf`. Confirm the calendar shows future events, **Sources** reports the intended refresh time, and date and venue filtering works. Open `/data/events.v1.json` on the same origin to verify `generatedAt`. Check a representative event’s price and ticket link against its publisher.

## Updating only the listings

Run the importer, review the source results, and rebuild and deploy the web directory. Browsers pick up the published snapshot when they load the calendar. There is no scheduled import or GitHub-triggered deployment in the current setup.

The importer takes either zero or two positional arguments. To generate a review copy without replacing the default feed or recovery snapshot, run this command.

```sh
dart run tool/import_events.dart /tmp/bend-events-review.json /tmp/bend-events-sources.json
```

| Source status | Meaning |
| --- | --- |
| `current` | The latest refresh read the source successfully. |
| `stale` | The latest read failed and the importer reused the source’s last successful snapshot. Past occurrences are removed. |
| `unavailable` | The read failed and no prior source snapshot exists. |
| `reference` | The source appears as a direct link in the app’s Sources dialog and is not imported. |

On a fresh checkout, the importer requires upcoming records from both Volcanic Theatre Pub and the Midtown venues before writing the first feed. A refresh with no successful imports or no upcoming events exits with an error and leaves any previous feed intact. Keep `.cache/events-sources.v1.json` between runs to preserve the fallback for each source. Review unexpected changes in counts or source status before deploying.

## Recovery

| Symptom | Check |
| --- | --- |
| The first import fails | Check the source errors in the importer output and retry after the affected core venue calendars are reachable. |
| The build reports that the feed is missing | Run `dart run tool/import_events.dart` with its default paths before building. |
| A previously working publisher drops out | Compare the source’s status and latest count. Check its public calendar and update the adapter if its format changed. |
| The live calendar still shows an old snapshot | Confirm that `cf deploy` targeted the intended account and Worker. Check `generatedAt` on the deployed feed, then reload the calendar. |
| The deployment is rejected | Run `npx cf whoami` and check the CLI account, token permissions, and Worker name. |

For a bad release, use the Cloudflare dashboard’s deployments view to roll back `bend-events` to the prior working version. Reopen the calendar and feed after rollback to check the restored data. Keep the local recovery snapshot for the next import.
