import 'dart:convert';

import 'package:bend_events/events.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timezone/data/latest_10y.dart' as tz;

import '../tool/import_events.dart';

void main() {
  setUpAll(tz.initializeTimeZones);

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
    'Bandsintown verifies detail addresses and rejects invented offer slots',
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
      await expectLater(importer.read(source), throwsFormatException);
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
          if (input['categories'] == null) {
            expect(rows, hasLength(1));
            return {
              'reviews': [
                [0, true],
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
      String venue = 'Bend',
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
        'Weekly show-1-Bend',
        'Weekly show-8-Bend',
        'Weekly show-15-Bend',
        'Open Mic-1-Bend',
        'Open Mic-8-Bend',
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
              venue: 'Bend',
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
            venue: 'Bend',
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
      item('Ultimate Scavenger Bend: Downtown', 'Bend'),
      item('¡La Búsqueda de Bend en español!', 'Bend'),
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
