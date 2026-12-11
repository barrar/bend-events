import 'dart:convert';
import 'dart:io';

import 'package:bend_events/events.dart';
import 'package:bend_events/venues.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timezone/data/latest_10y.dart' as tz;

import '../tool/import_events.dart';

void main() {
  setUpAll(tz.initializeTimeZones);

  test('publisher revalidation reuses the saved body across imports', () async {
    final cache = Directory.systemTemp.createTempSync('bend-publisher-cache-');
    addTearDown(() => cache.deleteSync(recursive: true));
    final uri = Uri.https('example.com', '/calendar');
    final today = DateTime.utc(2026, 12, 10);
    final first = MockClient((request) async {
      expect(request.headers['if-none-match'], isNull);
      return http.Response(
        'publisher calendar',
        200,
        headers: {'etag': '"v1"'},
      );
    });
    final next = MockClient((request) async {
      expect(request.headers['if-none-match'], '"v1"');
      return http.Response('', 304);
    });
    addTearDown(first.close);
    addTearDown(next.close);
    expect(
      await CalendarImporter(
        first,
        today,
        pageCacheDirectory: cache.path,
      ).fetch(uri),
      'publisher calendar',
    );
    expect(
      await CalendarImporter(
        next,
        today,
        pageCacheDirectory: cache.path,
      ).fetch(uri),
      'publisher calendar',
    );
  });

  test('Bend date rolls over at Pacific midnight across DST', () {
    expect(
      dayKey(bendDate(DateTime.parse('2027-03-14T07:59:00Z'))),
      '2027-03-13',
    );
    expect(
      dayKey(bendDate(DateTime.parse('2027-03-14T08:00:00Z'))),
      '2027-03-14',
    );
    expect(
      dayKey(bendDate(DateTime.parse('2027-03-15T06:59:00Z'))),
      '2027-03-14',
    );
    expect(
      dayKey(bendDate(DateTime.parse('2027-03-15T07:00:00Z'))),
      '2027-03-15',
    );
  });

  test('Volcanic converts UTC times and preserves promoter updates', () {
    final source = sources.firstWhere((source) => source.id == 'volcanic');
    final events = schemaEvents(
      source,
      html.parse('''
      <script type="application/ld+json">
      {"@type":"Event","name":"A Concert","startDate":"2026-12-02T04:00:00Z",
        "eventStatus":"https://schema.org/EventCancelled",
        "offers":{"price":"30","url":"https://example.com/show"}}
      </script>
    '''),
    );
    final event = events.single;
    expect(event.venue, 'Volcanic Theatre Pub');
    expect(dayKey(event.date), '2026-12-01');
    expect(event.timeLabel(event.date), '8:00 PM');
    expect(event.status, 'Cancelled');
    expect(event.categories, contains('Live music'));
    expect(event.admission, 'Paid');
  });

  test('Midtown uses the correct room and new year for December calendars', () {
    final source = sources.firstWhere((source) => source.id == 'midtown');
    final events = midtownEvents(
      source,
      html.parse('''
      <div class="eventColl-overlay">
        <h2 class="eventColl-eventInfo"><a href="https://example.com/standup">Stand-up at The Domino Room</a></h2>
        <ul class="eventColl-details">
          <li class="eventColl-detail--date">01/16</li>
          <li class="eventColl-detail--doors">6:00pm</li>
        </ul>
      </div>
    '''),
      DateTime.utc(2026, 12, 1),
    );
    final event = events.single;
    expect(event.venue, 'Domino Room');
    expect(event.doorTime, isTrue);
    expect(dayKey(event.date), '2027-01-16');
    expect(event.timeLabel(event.date), '6:00 PM');
    expect(event.categories, contains('Comedy'));
  });

  test(
    'JamBase sends Bend concerts to AI and keeps publisher ticket facts',
    () async {
      final source = sources.firstWhere((source) => source.id == 'jambase');
      final calendar = Uri.parse(source.url);
      String listing(String city) =>
          '''
      <script type="application/ld+json">
      {"@type":"MusicEvent","name":"The Quartet - $city - Silver Moon Brewing",
        "url":"https://www.jambase.com/show/quartet-$city",
        "startDate":"2027-01-16","doorTime":"19:00:00",
        "location":{"name":"Silver Moon Brewing Company","address":{
          "addressLocality":"$city","addressRegion":"OR"}},
        "offers":[{"url":"https://example.com/tickets/quartet",
          "price":"24.50","priceCurrency":"USD"}]}
      </script>
    ''';
      final client = MockClient((request) async {
        if (request.url == calendar) {
          return http.Response('''
          <link rel="next" href="${calendar.path}/page/2">
          ${listing('Sisters')}
        ''', 200);
        }
        expect(request.url.path, '${calendar.path}/page/2');
        return http.Response(listing('Bend'), 200);
      });
      addTearDown(client.close);
      final importer = CalendarImporter(
        client,
        DateTime.utc(2027, 1, 1),
        concertModel: (request) async {
          final input = jsonDecode(
            (request['messages'] as List).last['content'] as String,
          );
          expect(input['events'], hasLength(1));
          expect(input['events'][0]['title'], contains('Bend'));
          return {
            'events': [
              {
                'index': 0,
                'title': 'The Quartet',
                'category': 'Live music',
                'everyday': false,
                'offer': 0,
              },
            ],
          };
        },
      );
      final event = (await importer.read(source)).single;
      expect(event.title, 'The Quartet');
      expect(event.venue, 'Silver Moon Brewing');
      expect(event.price, r'$24.50');
      expect(event.ticketUrl?.path, '/tickets/quartet');
      expect(event.timeLabel(event.date), '7:00 PM');
      expect(event.doorTime, isTrue);
      expect(event.allDay, isFalse);

      Event venueShow(String id, int minutes) => Event.fromJson({
        ...event.toJson(),
        'id': id,
        'title': 'An Evening with The Quartet and Guests',
        'start': event.start!.add(Duration(minutes: minutes)).toIso8601String(),
        'url': 'https://example.com/shows/$id',
        'ticketUrl': null,
        'sourceUrls': ['https://example.com/events'],
        'doorTime': false,
      });
      final merged = mergeEvents([
        (event, 1),
        (venueShow('early', 30), 4),
        (venueShow('late', 180), 4),
      ]);
      expect(merged.map((show) => show.id), ['early', 'late']);
      expect(merged.first.ticketUrl, event.ticketUrl);
    },
  );

  test(
    'Bandsintown verifies detail addresses and ignores an invalid offer index',
    () async {
      final source = sources.firstWhere((source) => source.id == 'bandsintown');
      final client = MockClient((request) async {
        final listing = request.url.path.startsWith('/c/');
        final address = listing
            ? '{}'
            : '{"addressLocality":"Bend","addressRegion":"OR"}';
        return http.Response('''
        <script type="application/ld+json">
        {"@type":"MusicEvent","name":"The Quartet @ Silver Moon Brewing",
          "url":"https://www.bandsintown.com/e/12345",
          "startDate":"2027-01-16T19:00:00",
          "location":{"name":"Silver Moon Brewing","address":$address}}
        </script>
        <script>window.__data={"eventView":{"body":{"eventInfoContainer":{
          "eventInfo":{"eventTitle":"Quartet Live"}}
        }}}</script>
      ''', 200);
      });
      addTearDown(client.close);
      final importer = CalendarImporter(
        client,
        DateTime.utc(2027, 1, 1),
        concertModel: (request) async {
          final input = jsonDecode(
            (request['messages'] as List).last['content'] as String,
          );
          expect(input['events'][0]['title'], 'Quartet Live');
          return {
            'events': [
              {
                'index': 0,
                'title': 'Quartet Live',
                'category': 'Live music',
                'everyday': false,
                'offer': 0,
              },
            ],
          };
        },
      );
      final event = (await importer.read(source)).single;
      expect(event.title, 'Quartet Live');
      expect(event.ticketUrl, isNull);
    },
  );

  test('show listings merge but distinct performances and multi-day events survive', () {
    final day = DateTime.utc(2026, 11, 29);
    final time = DateTime.utc(2026, 11, 29, 20);
    final url = Uri.parse('https://example.com/performance');
    Event performance(
      String id,
      DateTime start, {
      String status = 'Scheduled',
      bool doors = false,
    }) => Event(
      id: id,
      title: 'The Nutcracker',
      venue: 'Tower Theatre',
      date: day,
      categories: const ['Arts & culture'],
      url: url,
      start: start,
      lastDate: nextDay(day),
      status: status,
      doorTime: doors,
    );
    final events = mergeEvents([
      (performance('door', time, doors: true), 4),
      (
        performance(
          'source',
          time.add(const Duration(minutes: 30)),
          status: 'Cancelled',
        ),
        1,
      ),
      (performance('again', time.add(const Duration(hours: 4))), 4),
    ]);
    expect(events, hasLength(2));
    expect(events.first.status, 'Cancelled');
    expect(events.first.doorTime, isFalse);
    expect(events.first.occursOn(nextDay(day)), isTrue);
    expect(events.first.timeLabel(nextDay(day)), 'Ongoing');
    expect(events.first.occursOn(nextDay(nextDay(day))), isFalse);
  });

  test(
    'Midtown complex listings resolve to the confirmed room and showtime',
    () {
      final day = DateTime.utc(2026, 12, 12);
      final tickets = Uri.https('example.com', '/tickets/jeff-miller');
      final aggregate = Uri.https('bandsintown.com', '/e/108445078');
      final official = Event(
        id: 'official',
        title: 'Jeff Miller & The Congregation at The Domino Room',
        venue: 'Domino Room',
        date: day,
        start: DateTime.utc(2026, 12, 13, 3),
        doorTime: true,
        categories: const ['Live music'],
        url: tickets,
        ticketUrl: tickets,
        sourceUrls: [Uri.https('midtownballroom.com', '/calendar')],
        address: '51 NW Greenwood Avenue, Bend, OR',
        price: r'$24.28',
      );
      final otherPerformance = Event.fromJson({
        ...official.toJson(),
        'id': 'late',
        'venue': 'The Annex',
        'start': '2026-12-13T06:00:00Z',
        'doorTime': false,
      });
      final events = mergeEvents([
        (official, 4),
        (otherPerformance, 4),
        (
          Event(
            id: 'aggregator',
            title: 'Jeff Miller & The Congregation',
            venue: 'Midtown Ballroom/Domino Room/Annex',
            date: day,
            start: DateTime.utc(2026, 12, 13, 3),
            categories: const ['Live music'],
            url: aggregate,
            address: '51 NW Greenwood Ave, Bend, OR',
          ),
          1,
        ),
      ]);

      expect(events.map((event) => event.id), ['official', 'late']);
      final concert = events.first;
      expect(concert.venue, 'Domino Room');
      expect(concert.timeLabel(day), '8:00 PM');
      expect(concert.doorTime, isFalse);
      expect(concert.ticketUrl, tickets);
      expect(concert.price, r'$24.28');
      expect(concert.sourceUrls, contains(aggregate));
    },
  );

  test(
    'calendar AI merges alternate titles and replaces inherited categories',
    () async {
      final day = DateTime.utc(2026, 12, 8);
      final start = DateTime.utc(2026, 12, 9, 3);
      Event show(
        String id,
        String title,
        String venue,
        String host, {
        DateTime? at,
      }) => Event(
        id: id,
        title: title,
        venue: venue,
        date: day,
        start: at ?? start,
        categories: const ['Comedy'],
        url: Uri.https(host, '/event/$id'),
      );
      final events = await reviewCalendar(
        [
          (
            show(
              'official',
              'Michelle Van Handel – Tuesday Night Jazz',
              'Pub',
              'venue.example',
            ),
            4,
          ),
          (
            show(
              'copy',
              'Jazz with Michelle Van Handel Quartet',
              'Pub',
              'calendar.example',
            ),
            1,
          ),
          (
            show(
              'later',
              'Michelle Van Handel – Tuesday Night Jazz',
              'Pub',
              'venue.example',
              at: start.add(const Duration(hours: 2)),
            ),
            4,
          ),
          (show('karaoke', 'Karaoke', 'Other bar', 'calendar.example'), 1),
        ],
        model: (request) async {
          final messages = request['messages'] as List;
          final input = jsonDecode(messages.last['content'] as String);
          final rows = input['listings'] as List;
          if (input['genres'] != null) {
            expect(rows, hasLength(1));
            expect(rows.single[1][0], contains('Michelle Van Handel'));
            return {
              'reviews': [
                [0, 'Jazz'],
              ],
            };
          }
          if (input['categories'] == null) {
            expect(rows, hasLength(2));
            return {
              'reviews': [
                for (final row in rows) [row[0], row[1][1][2] == row[1][2][2]],
              ],
            };
          }
          return {
            'reviews': [
              for (final row in rows)
                row[1][0] == 'Karaoke'
                    ? [
                        row[0],
                        ['Community'],
                        true,
                      ]
                    : [
                        row[0],
                        ['Live music'],
                        true,
                      ],
            ],
          };
        },
      );
      expect(events.map((e) => e.id).toSet(), {'official', 'later', 'karaoke'});
      expect(
        events.firstWhere((e) => e.id == 'official').sourceUrls,
        contains(Uri.https('calendar.example', '/event/copy')),
      );
      expect(
        events.where((e) => e.categories.contains('Live music')),
        hasLength(2),
      );
      expect(
        events
            .where((e) => e.categories.contains('Live music'))
            .every((e) => !e.routineOrPromotional),
        isTrue,
      );
      final karaoke = events.firstWhere((e) => e.id == 'karaoke');
      expect(karaoke.categories, ['Community']);
      expect(karaoke.genre, isNull);
      expect(events.where((event) => event.genre == 'Jazz'), hasLength(2));
      expect(karaoke.routineOrPromotional, isTrue);
    },
  );

  test('calendar AI rejects missing or invented category decisions', () async {
    final event = Event(
      id: 'event',
      title: 'Football watch party',
      venue: 'Sports bar',
      date: DateTime.utc(2026, 12, 8),
      categories: const ['Live music'],
      url: Uri.https('example.com', '/event/football'),
    );
    for (final reviews in [
      [],
      [
        [
          0,
          ['Invented category'],
          false,
        ],
      ],
    ]) {
      await expectLater(
        reviewCalendar([(event, 1)], model: (_) async => {'reviews': reviews}),
        throwsFormatException,
      );
    }
  });

  test('minimum venue size uses room estimates and recognizes aliases', () {
    for (final venue in [
      'Midtown Ballroom',
      'Volcanic Theater Pub',
      'Hayden Homes Amphitheater',
    ]) {
      expect(meetsVenueMinimum(venue, VenueSize.large), isTrue);
    }
    expect(meetsVenueMinimum('The Domino Room', VenueSize.medium), isTrue);
    expect(meetsVenueMinimum('The Domino Room', VenueSize.large), isFalse);
    expect(meetsVenueMinimum('Café Example', VenueSize.small), isTrue);
    expect(meetsVenueMinimum('Café Example', VenueSize.medium), isFalse);
    expect(meetsVenueMinimum('Bend', VenueSize.small), isFalse);
    expect(meetsVenueMinimum('Bend', null), isTrue);
  });

  Future<Json> musicReviews(Json request) async {
    final input = jsonDecode(
      (request['messages'] as List).last['content'] as String,
    );
    return {
      'reviews': [
        for (final row in input['listings'] as List)
          if (input['genres'] != null)
            [row[0], null]
          else if (input['categories'] != null)
            [
              row[0],
              ['Live music'],
              false,
            ]
          else
            [row[0], false],
      ],
    };
  }

  test(
    'a venue show takes precedence over a conflicting roundup homepage entry',
    () async {
      final date = DateTime.utc(2026, 12, 11);
      final start = DateTime.utc(2026, 12, 12, 4);
      final roundup = Uri.https('bandsinbend.com', '/');
      Event show(
        String id,
        String title,
        Uri url, {
        DateTime? time,
        String venue = 'The Commonwealth Pub',
      }) => Event(
        id: id,
        title: title,
        date: date,
        venue: venue,
        start: time ?? start,
        url: url,
        categories: const ['Live music'],
      );
      final official = show(
        'official',
        'Linda Quon and Hello Trouble',
        Uri.https(
          'thecommonwealthpub.com',
          '/facebook-event/linda-quon-and-hello-trouble/',
        ),
      );
      final staleCopy = show('stale', 'Object Heavy', roundup);
      final records = [
        (official, 4),
        (staleCopy, 1),
        (
          show(
            'linked',
            'Another promoted show',
            Uri.https('bandsinbend.com', '/shows/promoted'),
          ),
          1,
        ),
        (
          show(
            'early',
            'Early set',
            roundup,
            time: start.subtract(const Duration(hours: 2)),
          ),
          1,
        ),
        (show('other-room', 'Another act', roundup, venue: 'The Annex'), 1),
      ];
      final current = await reviewCalendar(
        records,
        model: musicReviews,
        currentVenueCalendars: {'thecommonwealthpub.com'},
      );
      expect(
        current.map((e) => e.id),
        unorderedEquals(['official', 'linked', 'early', 'other-room']),
      );
      final archived = await reviewCalendar([
        (official, 4),
        (staleCopy, 1),
      ], model: musicReviews);
      expect(archived.map((e) => e.id), unorderedEquals(['official', 'stale']));
    },
  );

  test('a direct booking can repair an adjacent-day artist copy without hiding real shows', () async {
    final friday = DateTime.utc(2026, 12, 11);
    final saturday = nextDay(friday);
    final tickets = Uri.https(
      'www.tixr.com',
      '/groups/volcanictheatre/events/buku-w-stylust-213626',
    );
    final official = Event(
      id: 'official',
      title: 'Buku w/ Stylust',
      venue: 'Volcanic Theatre Pub',
      date: friday,
      start: DateTime.utc(2026, 12, 12, 4),
      categories: const ['Live music'],
      url: tickets,
      ticketUrl: tickets,
      sourceUrls: [Uri.https('volcanictheatre.com', '/calendar')],
    );
    final copy = Event.fromJson({
      ...official.toJson(),
      'id': 'copy',
      'title': 'Stylust',
      'date': dayKey(saturday),
      'start': '2026-12-13T05:00:00Z',
      'url': 'https://www.bandsintown.com/e/109162780-stylust',
      'ticketUrl': tickets
          .replace(queryParameters: {'direct': 'true'})
          .toString(),
      'sourceUrls': ['https://www.bandsintown.com/c/bend-or'],
    });
    final other = Event.fromJson({
      ...copy.toJson(),
      'id': 'other',
      'title': '90s Prom',
      'url':
          'https://www.tixr.com/groups/volcanictheatre/events/90s-prom-987654',
      'ticketUrl':
          'https://www.tixr.com/groups/volcanictheatre/events/90s-prom-987654',
      'sourceUrls': ['https://volcanictheatre.com/calendar'],
    });
    final records = [(official, 4), (copy, 1), (other, 4)];
    final calendar = await reviewCalendar(
      records,
      today: friday,
      model: musicReviews,
    );
    expect(calendar.map((event) => event.id), ['official', 'other']);
    expect(calendar.first.sourceUrls, contains(copy.url));
    final next = await reviewCalendar(
      records,
      today: saturday,
      model: musicReviews,
    );
    expect(next.single.id, 'other');
    final confirmedSecondShow = Event.fromJson({
      ...copy.toJson(),
      'id': 'separate',
      'title': official.title,
      'url': tickets.toString(),
      'sourceUrls': ['https://volcanictheatre.com/calendar'],
    });
    expect(
      mergeEvents([(official, 4), (copy, 1), (confirmedSecondShow, 4)])
          .map((event) => event.id),
      ['official', 'separate'],
    );
  });

  test('published doors unite copies of the same bill and retain the organizer showtime', () async {
    final date = DateTime.utc(2026, 12, 11);
    final doors = DateTime.utc(2026, 12, 12, 2);
    final showtime = doors.add(const Duration(hours: 1));
    final tickets = Uri.https(
      'www.eventbrite.com',
      '/e/benefit-tickets-2003638334194',
    );
    Event listing(
      String id,
      String title,
      String host,
      DateTime start, {
      bool doorTime = false,
      Uri? ticketUrl,
    }) => Event(
      id: id,
      title: title,
      venue: 'Domino Room',
      date: date,
      start: start,
      doorTime: doorTime,
      categories: const ['Live music'],
      url: Uri.https(host, '/events/$id'),
      ticketUrl: ticketUrl,
    );
    final calendar = await reviewCalendar([
      (
        listing(
          'venue',
          '5th Annual Holiday Benefit Jam at The Domino Room',
          'midtownballroom.com',
          doors,
          doorTime: true,
          ticketUrl: tickets,
        ),
        4,
      ),
      (
        listing(
          'promoter',
          'Fractal and Sonic Benders – The 5th Annual Benefit Jam',
          'parallel44presents.com',
          showtime,
          ticketUrl: tickets,
        ),
        3,
      ),
      (
        listing(
          'roundup',
          '5th Annual Holiday Benefit Jam',
          'bendbuzz.com',
          doors,
        ),
        1,
      ),
      (
        listing(
          'lineup',
          'Holiday Benefit Jam ft. Fractal, Sonic Benders & Pete Kartsounes',
          'bandsinbend.com',
          doors,
        ),
        1,
      ),
      (
        listing(
          'local-calendar',
          'Zenart Ink Studios 5th Annual Holiday Benefit Jam',
          'community.bendsource.com',
          showtime,
        ),
        1,
      ),
      (listing('other', 'Winter Cabaret', 'another.example', doors), 1),
    ], model: musicReviews);
    expect(calendar.map((event) => event.id), ['other', 'venue']);
    final confirmed = calendar.last;
    expect(confirmed.start, showtime);
    expect(confirmed.doorTime, isFalse);
    expect(confirmed.ticketUrl, tickets);
    expect(
      confirmed.sourceUrls,
      contains(Uri.https('bandsinbend.com', '/events/lineup')),
    );
    expect(
      confirmed.sourceUrls,
      contains(Uri.https('community.bendsource.com', '/events/local-calendar')),
    );
  });

  test(
    'venue picker ranks size first and active ticket sales within each size',
    () {
      final today = DateTime.utc(2026, 12, 10);
      Event event(
        String venue, {
        bool tickets = false,
        String admission = 'Unknown',
        String status = 'Scheduled',
        DateTime? day,
      }) => Event(
        id: '$venue-$admission-$status-$day',
        title: 'Show',
        venue: venue,
        date: day ?? today,
        categories: const ['Live music'],
        url: Uri.https('example.com', '/event'),
        ticketUrl: tickets ? Uri.https('example.com', '/tickets') : null,
        admission: admission,
        status: status,
      );
      expect(
        rankedVenues([
          event('Goodlife Brewing', tickets: true, admission: 'Free'),
          event('GoodLife Brewing', tickets: true, status: 'Cancelled'),
          event('51 NW Greenwood Ave', tickets: true, admission: 'Paid'),
          event('The Domino Room'),
          event(
            'Silver Moon Brewing',
            tickets: true,
            day: today.subtract(const Duration(days: 1)),
          ),
          event('Volcanic Theater Pub'),
          event('Tower Theatre', tickets: true, admission: 'Paid'),
          event('123 Main Street', tickets: true, admission: 'Paid'),
        ], today: today),
        [
          'Tower Theatre',
          'Volcanic Theatre Pub',
          'Domino Room',
          'GoodLife Brewing',
        ],
      );
    },
  );

  test(
    'venue resolution preserves named rooms and excludes unmatched addresses',
    () {
      const source = Source(
        'test',
        'Calendar',
        'https://example.com/events',
        SourceFormat.schema,
      );
      Map<String, dynamic> listing(String title, String name, String address) =>
          {
            '@type': 'Event',
            'name': title,
            'startDate': '2026-12-12T19:00:00-08:00',
            'location': {'name': name, 'address': address},
          };
      final events = schemaEvents(
        source,
        html.parse('''
      <script type="application/ld+json">${jsonEncode([listing('known', '51 Northwest Greenwood Avenue, Bend, OR 97701', '51 NW Greenwood Ave, Bend, OR'), listing('address field', '', '51 NW Greenwood Avenue, Bend, OR'), listing('ballroom', 'Midtown Ballroom', '51 NW Greenwood Ave, Bend, OR'), listing('unmatched', '615 NE 2nd St., Bend', '615 NE 2nd St., Bend'), listing('numbered business', '10 Barrel Brewing', '1135 NW Galveston Ave, Bend')])}</script>
    '''),
      );
      expect(events.map((event) => (event.title, event.venue)), [
        ('known', 'Domino Room'),
        ('address field', 'Domino Room'),
        ('ballroom', 'Midtown Ballroom'),
        ('numbered business', '10 Barrel Brewing'),
      ]);
      final archived = Event.fromJson({
        ...events.first.toJson(),
        'id': 'archive',
        'venue': '615 NE 2nd St., Bend',
        'address': '615 NE 2nd St., Bend',
      });
      expect(mergeEvents([(archived, 1)]), isEmpty);
      final feed = Feed.fromJson({
        'version': 1,
        'generatedAt': '2026-12-10T19:00:00Z',
        'events': [
          archived.toJson(),
          {...events.first.toJson(), 'venue': '51 NW Greenwood Ave'},
        ],
        'sources': [],
      });
      expect(feed.events.single.venue, 'Domino Room');
    },
  );

  test(
    'calendar review resolves conflicting starts from original sources',
    () async {
      final day = DateTime.utc(2026, 12, 19);
      final doors = DateTime.utc(2026, 12, 20, 1);
      final showtime = doors.add(const Duration(minutes: 100));
      Event listing(
        String id,
        String title,
        String venue,
        String publisher,
        DateTime start, {
        bool doorTime = false,
        DateTime? end,
        String? address,
      }) => Event(
        id: id,
        title: title,
        venue: venue,
        date: day,
        start: start,
        end: end,
        doorTime: doorTime,
        address: address,
        categories: const ['Live music'],
        url: Uri.https(publisher, '/$id'),
      );
      final events = await reviewCalendar(
        [
          (
            listing(
              'venue',
              'Night Bloom with Juniper Sky',
              'The Summit Stage',
              'venue.example',
              doors,
              doorTime: true,
              address: '20 NW Summit Drive, Bend',
            ),
            4,
          ),
          (
            listing(
              'copied-doors',
              'Night Bloom with Juniper Sky',
              'The Summit Stage',
              'mirror.example',
              doors,
              end: doors.add(const Duration(hours: 2)),
            ),
            1,
          ),
          (
            listing(
              'promoter',
              'Juniper Sky and Night Bloom Live',
              'Summit Music Hall',
              'organizer.example',
              showtime,
              address: '20 NW Summit Dr., Bend',
            ),
            3,
          ),
          (
            listing(
              'later',
              'Night Bloom with Juniper Sky',
              'The Summit Stage',
              'venue.example',
              showtime.add(const Duration(minutes: 60)),
              address: '20 NW Summit Drive, Bend',
            ),
            4,
          ),
        ],
        model: (request) async {
          final input = jsonDecode(
            (request['messages'] as List).last['content'] as String,
          );
          return {
            'reviews': [
              for (final row in input['listings'] as List)
                if (input['genres'] != null)
                  [row[0], null]
                else if (input['categories'] != null)
                  [
                    row[0],
                    ['Live music'],
                    false,
                  ]
                else
                  [
                    row[0],
                    (row[1] as List)
                            .skip(1)
                            .take(2)
                            .any(
                              (event) =>
                                  (event as List).first ==
                                  'Juniper Sky and Night Bloom Live',
                            ) &&
                        (row[1] as List)
                            .skip(1)
                            .take(2)
                            .any(
                              (event) =>
                                  (event as List).contains('5:00 PM doors'),
                            ),
                  ],
            ],
          };
        },
      );
      expect(events.map((event) => event.id), ['venue', 'later']);
      expect(events.first.title, 'Night Bloom with Juniper Sky');
      expect(events.first.venue, 'The Summit Stage');
      expect(events.first.start, showtime);
      expect(events.first.end, isNull);
      expect(events.first.doorTime, isFalse);
      expect(
        events.first.sourceUrls,
        contains(Uri.https('organizer.example', '/promoter')),
      );
    },
  );

  test('an AI match needs evidence beyond a shared venue and time', () async {
    Event workshop(String title, String host) => Event(
      id: title,
      title: title,
      venue: 'Central Library',
      date: DateTime.utc(2026, 12, 10),
      start: DateTime.utc(2026, 12, 11),
      categories: const ['Arts & culture'],
      url: Uri.https(host, '/events/workshop'),
    );
    final events = await reviewCalendar(
      [
        (workshop('Greeting Card Making Workshop', 'source.example'), 1),
        (workshop('Open Studio', 'calendar.example'), 1),
      ],
      model: (request) async {
        final input = jsonDecode(
          (request['messages'] as List).last['content'] as String,
        );
        return {
          'reviews': [
            for (final row in input['listings'] as List)
              input['categories'] == null
                  ? [row[0], true]
                  : [
                      row[0],
                      ['Arts & culture'],
                      false,
                    ],
          ],
        };
      },
    );
    expect(events, hasLength(2));
  });

  test('repeated publisher pages fall back only when coverage drops', () {
    final saved = List.generate(
      40,
      (id) => Event(
        id: '$id',
        title: 'Event $id',
        venue: 'Bend',
        date: DateTime.utc(2026, 12, 12),
        categories: const ['Community'],
        url: Uri.https('example.com', '/events/$id'),
      ),
    );
    expect(
      publisherReadLooksIncomplete([
        ...saved.take(30),
        ...saved.take(15),
      ], saved),
      isTrue,
    );
    expect(
      publisherReadLooksIncomplete([...saved, ...saved.take(15)], saved),
      isFalse,
    );
    expect(
      publisherReadLooksIncomplete(saved.take(30).toList(), saved),
      isFalse,
    );
  });

  test('feed round trip preserves the recurrence flag and unknown time', () {
    final day = DateTime.utc(2026, 11, 29);
    final event = Event(
      id: 'weekly',
      title: 'Weekly show',
      venue: 'Bend',
      date: day,
      categories: const ['Community'],
      url: Uri.parse('https://example.com/weekly'),
      recurring: true,
    );
    final json = event.toJson();
    expect(Event.fromJson(json).recurring, isTrue);
    expect(Event.fromJson(json).timeLabel(day), 'Time TBA');
    expect(Event.fromJson(json..remove('recurring')).recurring, isFalse);
  });

  test(
    'date groups are chronological, skip gaps and clip multi-day events',
    () {
      final first = DateTime.utc(2026, 12, 1);
      final last = DateTime.utc(2026, 12, 6);
      final url = Uri.parse('https://example.com/listing');
      Event event(String id, DateTime date, {DateTime? end}) => Event(
        id: id,
        title: id,
        venue: 'Bend',
        date: date,
        lastDate: end,
        categories: const ['Community'],
        url: url,
      );

      final days = groupEventDays(
        [
          event('last', last),
          event(
            'ongoing',
            DateTime.utc(2026, 11, 29),
            end: DateTime.utc(2026, 12, 2),
          ),
          event('same day', first),
          event('outside', nextDay(last)),
        ],
        firstDay: first,
        lastDay: last,
      );
      expect(days.map((day) => dayKey(day.key)), [
        '2026-12-01',
        '2026-12-02',
        '2026-12-06',
      ]);
      expect(days.first.value.map((event) => event.id), [
        'ongoing',
        'same day',
      ]);
      expect(days[1].value.single.id, 'ongoing');
      expect(days.last.value.single.id, 'last');
      expect(groupEventDays(days.first.value, firstDay: last), isEmpty);
    },
  );

  test('merge keeps recurring series and short-run performances distinct', () {
    Event event(
      String title,
      int day, {
      String venue = 'Community Center',
      bool recurring = false,
    }) => Event(
      id: '$title-$day-$venue',
      title: title,
      venue: venue,
      date: DateTime.utc(2026, 12, day),
      categories: const ['Community'],
      url: Uri.https('example.com', '/$venue/$title'),
      recurring: recurring,
    );

    final events = mergeEvents([
      for (final day in [1, 8, 15]) (event('Weekly show', day), 2),
      (event('Weekly show', 1, venue: 'Other venue'), 2),
      for (final day in [5, 6, 7]) (event('Weekend show', day), 2),
      (event('Open Mic', 1), 4),
      (event('Open Mic', 1, recurring: true), 1),
      (event('Open Mic', 8), 2),
    ]);
    expect(
      events.where((event) => event.recurring).map((event) => event.id),
      unorderedEquals([
        'Weekly show-1-Community Center',
        'Weekly show-8-Community Center',
        'Weekly show-15-Community Center',
        'Open Mic-1-Community Center',
        'Open Mic-8-Community Center',
      ]),
    );
    expect(
      events.where((event) => event.title == 'Weekend show'),
      hasLength(3),
    );
  });

  test(
    'classifies routine offerings and sales without hiding real programs',
    () {
      const titles = <String, bool>{
        'Happier Hours + Power Hour': true,
        'Kids Open Gym': true,
        'Fill-A-Bag 20 Dollar Sale': true,
        'Holiday Studio Vault Sale': true,
        'Free Consultation at the Studio': true,
        'Neighborhood Drop-in Services': true,
        'Happy Hour Concert': false,
        'Western Wednesday & All Night Happy Hour': false,
        'Holiday Makers Market': false,
        'Charity Garage Sale Fundraiser': false,
        'Handcrafted Pens: Holiday Gift Workshop': false,
        'Art in a Domestic Setting: Sale and Show': false,
        'One-Night Comedy Showcase': false,
        'Weekly Jazz Night': false,
      };
      final expected = titles.entries
          .where((entry) => entry.value)
          .map((entry) => entry.key);
      final date = DateTime.utc(2026, 12, 5);
      final records = [
        for (final title in titles.keys)
          (
            Event(
              id: title,
              title: title,
              date: date,
              venue: 'Community Center',
              categories: title.startsWith('Western Wednesday')
                  ? const ['Arts & culture']
                  : const ['Community'],
              url: Uri.https('example.com', '/$title'),
              ticketUrl: Uri.https('example.com', '/tickets/$title'),
              price: '25 dollars',
              recurring: title.contains('Drop-in') || title.contains('Weekly'),
            ),
            1,
          ),
      ];
      final classified = mergeEvents(records);
      expect(
        classified
            .where((event) => event.routineOrPromotional)
            .map((event) => event.title),
        unorderedEquals(expected),
      );
      final jazz = classified.singleWhere(
        (event) => event.title == 'Weekly Jazz Night',
      );
      expect(jazz.recurring, isTrue);
      expect(jazz.routineOrPromotional, isFalse);
      expect(jazz.ticketUrl, isNotNull);
      final sale = classified.singleWhere(
        (event) => event.title == 'Holiday Studio Vault Sale',
      );
      expect(Event.fromJson(sale.toJson()).routineOrPromotional, isTrue);
      expect(
        Event.fromJson(sale.toJson()..remove('routineOrPromotional'))
            .routineOrPromotional,
        isFalse,
      );
    },
  );

  test('marks inferred drop-in repeats as routine', () {
    final items = mergeEvents([
      for (final day in [1, 8, 15])
        (
          Event(
            id: 'drop-in-$day',
            title: 'Neighborhood Drop-in Services',
            date: DateTime.utc(2026, 12, day),
            venue: 'Community Center',
            categories: const ['Community'],
            url: Uri.https('example.com', '/drop-in-services'),
          ),
          1,
        ),
    ]);
    expect(items, hasLength(3));
    expect(
      items.every((event) => event.recurring && event.routineOrPromotional),
      isTrue,
    );
  });

  test(
    'deduplicates venue aliases and punctuation while preserving showtimes',
    () {
      final date = DateTime.utc(2026, 12, 6);
      Event item(
        String id,
        String title,
        String venue,
        int? hour,
        String source, {
        bool ticketed = false,
      }) => Event(
        id: id,
        title: title,
        venue: venue,
        date: date,
        categories: const ['Arts & culture'],
        start: hour == null ? null : DateTime.utc(2026, 12, 6, hour),
        url: Uri.https('$source.example', '/event/$id'),
        ticketUrl: ticketed ? Uri.https('tickets.example', '/$id') : null,
      );
      final merged = mergeEvents([
        (
          item(
            'venue',
            'Paint, Print & Sip',
            'TEAL Tea + Art Lounge',
            17,
            'venue',
          ),
          4,
        ),
        (
          item(
            'calendar',
            'Paint Print and Sip',
            'Bend Tea and Art Lounge',
            17,
            'calendar',
            ticketed: true,
          ),
          1,
        ),
        (
          item(
            'evening',
            'Paint, Print & Sip',
            'TEAL Tea + Art Lounge',
            20,
            'venue',
          ),
          4,
        ),
        (item('tba', 'Paint Print and Sip', 'Bend TEAL', null, 'list'), 1),
        (
          item(
            'elsewhere',
            'Paint Print and Sip',
            'Elsewhere Studio',
            17,
            'other',
          ),
          1,
        ),
      ]);
      expect(
        merged.map((e) => e.id),
        unorderedEquals(['venue', 'evening', 'elsewhere']),
      );
      final original = merged.singleWhere((e) => e.id == 'venue');
      expect(original.venue, 'TEAL Tea + Art Lounge');
      expect(original.ticketUrl, Uri.https('tickets.example', '/calendar'));
      expect(
        original.sourceUrls,
        contains(Uri.https('calendar.example', '/event/calendar')),
      );
    },
  );

  test('reviewed everyday listings are marked and special programming stays visible', () {
    final date = DateTime.utc(2026, 12, 6);
    Event item(String title, String venue) => Event(
      id: title,
      title: title,
      venue: venue,
      date: date,
      categories: const ['Community'],
      url: Uri.https('example.com', '/$title'),
    );
    final everyday = [
      item('Sunday Funday NFL Ticket', 'The Commonwealth Pub'),
      item('Ultimate Scavenger Bend: Downtown', 'Downtown Bend'),
      item('¡La Búsqueda de Bend en español!', 'Downtown Bend'),
      item("Schilling's Holiday Makers Market", "Schilling's Garden Market"),
    ];
    final special = [
      item('Super Bowl XI Watch Party and Book Signing', 'Silver Moon Brewing'),
      item('Neighborhood Holiday Makers Market', 'Downtown Library'),
      item('Championship Game in Bend', 'Local Stadium'),
    ];
    final output = mergeEvents([
      for (final event in [...everyday, ...special]) (event, 1),
    ]);
    expect(
      output.where((e) => e.routineOrPromotional).map((e) => e.id),
      unorderedEquals(everyday.map((e) => e.id)),
    );
  });
}
