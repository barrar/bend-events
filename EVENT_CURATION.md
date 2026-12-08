# Bend Events curation and future automation

## Current workflow

The importer collects source records, merges overlapping reports, identifies recurring series, and applies Workers AI review during the refresh. The final category describes the activity, and two independent flags describe recurrence and everyday visibility. The browser applies **Show everyday listings** and **Hide recurring events** alongside the visitor’s search, category, date, venue, and price filters. [End-to-end event pipeline](docs/EVENT_PIPELINE.md)

## Editorial decisions

- Hide regular sports broadcasts and bar watch listings, evergreen self-guided bookings such as Ultimate Scavenger, and routine retail or service promotions.
- Hide Schilling’s Garden Market listings by default as a reviewed local example. Review other markets based on their programming. A special festival, fundraiser, or community market can be worth showing.
- Keep scheduled concerts, performances, workshops, and named one-off activities in the main results. A ticket price, retail venue, or repeating schedule alone does not establish that a listing is everyday.
- Keep separate showtimes on the same date. When calendars disagree, use the official start time where available and retain the publisher and ticket links. Review ambiguous matches across venues or with conflicting start times.
- Use Sports for a football broadcast and Markets for a named vendor market. Musical theater belongs under Arts & culture. Reserve Live music and Comedy for performances and programs that actually fit those categories.

## Reviewed examples

- TEAL Tea + Art Lounge and Bend Tea and Art Lounge refer to the same venue. The Dec 7 Polaroid workshop is listed for 6:30 PM. [TEAL event page](https://www.bendteal.com/event-details/polaroid-photo-pressed-flower-frame-3) · [Visit Bend](https://visitbend.com/event/polaroid-photo-pressed-flower-frame-2/)
- Patagonia organized the Dec 18 screening at Volcanic Theatre Pub. The box office lists 7 PM doors and an 8 PM showtime. [Tixr](https://www.tixr.com/groups/volcanictheatre/events/out-there-a-snow-film-told-in-skintracks-217365)
- FREAK’N ART offered the Dec 6 wreath workshop at 12:30 PM and 3:30 PM. Both are separate sessions. [FREAK’N ART](https://freaknart.com/products/holiday-wreath-worshop-with-stumpmuck-farms-12-4)
- Three reports of Michelle Van Handel’s December 8 jazz performance at The Commonwealth Pub describe one 7 PM show. The combined occurrence uses Live music and keeps the supporting publisher links. [The Commonwealth Pub](https://thecommonwealthpub.com/facebook-event/michelle-van-handel-tuesday-night-jazz/)
- The SpongeBob Musical at Summit High School Auditorium had December 12 showtimes at 2 PM and 7 PM. Each has its own occurrence. [2 PM listing](https://bendbuzz.com/events/the-spongebob-musical-2026-12-12) · [7 PM listing](https://bendbuzz.com/events/the-spongebob-musical-2026-12-12-evening)

## Future scheduled refresh

1. Run the existing importer on a schedule with durable storage for source snapshots and AI review caches.
2. Capture source failures, duplicate review counts, and the share of listings hidden by default. Surface unexpected changes for inspection.
3. Keep publisher-verified corrections keyed to the relevant occurrence or series. Use publisher links when investigating a conflicting date, category, or venue.
4. Reuse the release validation and keep the preceding deployment available for rollback. [Release runbook](docs/DEPLOYMENT.md)
