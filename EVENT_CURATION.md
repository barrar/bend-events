# Bend Events curation and future automation

## Current workflow

The Dart importer fetches the publisher calendars and preserves each source snapshot. It standardizes reviewed venue aliases, merges reports of the same occurrence, then assigns categories, recurrence, and everyday-listing visibility. The release is a compiled JSON snapshot served with the web app on Cloudflare.

The calendar starts with everyday listings hidden. **Show everyday listings** includes them, and **Hide recurring events** handles repeat performances and programs independently. Upcoming date, venue, and price filters apply in either view.

## Editorial decisions

- Hide regular sports broadcasts and bar watch listings, evergreen self-guided bookings such as Ultimate Scavenger, and routine retail or service promotions.
- Hide Schilling’s Garden Market listings by default as a reviewed local example. Review other markets based on their programming. A special festival, fundraiser, or community market can be worth showing.
- Keep scheduled concerts, performances, workshops, and named one-off activities in the main results. A ticket price, retail venue, or repeating schedule alone does not establish that a listing is everyday.
- Keep separate showtimes on the same date. When calendars disagree, use the official start time where available and retain the publisher and ticket links. Review ambiguous matches across venues or with conflicting start times.

## Examples from the December 6 review

- TEAL Tea + Art Lounge and Bend Tea and Art Lounge refer to the same venue. The Dec 7 Polaroid workshop is listed for 6:30 PM. [TEAL event page](https://www.bendteal.com/event-details/polaroid-photo-pressed-flower-frame-3) · [Visit Bend](https://visitbend.com/event/polaroid-photo-pressed-flower-frame-2/)
- Patagonia organized the Dec 18 screening at Volcanic Theatre Pub. The box office lists 7 PM doors and an 8 PM showtime. [Tixr](https://www.tixr.com/groups/volcanictheatre/events/out-there-a-snow-film-told-in-skintracks-217365)
- FREAK’N ART offered the Dec 6 wreath workshop at 12:30 PM and 3:30 PM. Both are separate sessions. [FREAK’N ART](https://freaknart.com/products/holiday-wreath-worshop-with-stumpmuck-farms-12-4)

## Future task

1. Run the importer on a schedule and retain the per-source results for comparison with the prior release.
2. Normalize known venues and addresses and deduplicate by local occurrence date, venue, title, showtime, and event or ticket identifiers. Retain source evidence for each merge.
3. Send the resulting records and any available publisher description to the classifier. Request structured category labels, a recurrence decision, an everyday-listing decision, a brief evidence-based reason, and confidence. Keep the original publisher text, prices, and URLs as source data.
4. Store human overrides keyed to the publisher event or series so they survive refreshes. Keep ambiguous new listings visible while awaiting review. Review uncertain duplicate matches, material category changes, and conflicting time or venue claims.
5. Validate the feed before publishing. Track source failures, duplicate candidates, and the share of listings hidden by default. Preserve the last successful source snapshot on temporary failures and retain the prior release for rollback.

Use `Event.categories`, `Event.recurring`, and `Event.routineOrPromotional` when producing the client feed. Review the release against examples such as a TV football listing, a self-guided scavenger tour, the Schilling’s market, a paid live show, and two performances with the same title on the same date.
