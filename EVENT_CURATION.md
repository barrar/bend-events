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
- Midtown’s calendar identifies the December 31 Hasbens and Call Down Thunder show as a Domino Room event. Its ticket page uses the Greenwood Avenue address and lists 8 PM doors and a 9 PM show. [Midtown calendar](https://midtownballroom.com/calendar) · [Bend Ticket](https://www.bendticket.com/e/bend-nye-party-call-down-thunder-the-hasbens)
- TEAL’s December 11 Joel Chadd and Chiggi Momo concert starts at 7 PM. Two venue page slugs resolve to the same program, and a music aggregator listed it a day late. [TEAL event page](https://www.bendteal.com/event-details/live-music-joel-chadd-with-chiggi-momo)
- On Tap’s December 12 calendar lists one Bill Powers performance at 5 PM. A local roundup also listed the act as Bill Powers & Old Growth at 6 PM. [On Tap calendar](https://www.ontapbend.com/events)
- Bandsintown listed Stylust for December 12, but its direct ticket link pointed to the December 11 Buku w/ Stylust show at Volcanic Theatre Pub. The Holiday Benefit Jam’s 6 PM doors and 7 PM show are two times for one December 11 event at the Domino Room. [Buku w/ Stylust tickets](https://www.tixr.com/groups/volcanictheatre/events/buku-w-stylust-213626) · [Holiday Benefit Jam tickets](https://www.eventbrite.com/e/zenart-ink-studios-5th-annual-holiday-benefit-jam-tickets-2003638334194)
- An older Bands in Bend snapshot listed Object Heavy for December 11, 2026. The Commonwealth Pub’s yearless banner links to a December 11, 2025 booking. The pub’s calendar for 2026 lists Linda Quon and Hello Trouble at 8 PM. [Archived promoter listing](https://parallel44presents.com/event/6269192/736682201/family-mystic-object-heavy) · [Current venue listing](https://thecommonwealthpub.com/facebook-event/linda-quon-and-hello-trouble/)
- Wanderlust Tours lists one 6:30 PM Geminids departure per night on December 11–13. The RPA Battle of the Bands at Volcanic Theatre Pub lists 6 PM doors and a 7 PM start on January 13. [Wanderlust Tours](https://www.wanderlusttours.com/stargazing-at-fort-rock-geminids-meteor-shower) · [RPA tickets](https://www.tixr.com/groups/volcanictheatre/events/rpa-academy-battle-of-the-bands-217847)

## Future scheduled refresh

1. Run the existing importer on a schedule with durable storage for source snapshots and AI review caches.
2. Capture source failures, duplicate review counts, and the share of listings hidden by default. Surface unexpected changes for inspection.
3. Keep publisher-verified corrections keyed to the relevant occurrence or series. Use publisher links when investigating a conflicting date, category, or venue.
4. Reuse the release validation and keep the preceding deployment available for rollback. [Release runbook](docs/DEPLOYMENT.md)
