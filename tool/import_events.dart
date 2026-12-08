import 'dart:convert';
import 'dart:io';

import 'package:bend_events/events.dart';
import 'package:bend_events/venues.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

part 'calendars.dart';
part 'ai_concerts.dart';
part 'ai_calendar.dart';

enum SourceFormat {
  schema,
  midtown,
  tower,
  hayden,
  sourceWeekly,
  bendBuzz,
  bendTicket,
  squarespace,
  parallel,
  parks,
  ics,
  library,
  beertown,
  commonwealth,
  humore,
  bands,
  bandsintown,
  jambase,
  reference,
}

class Source {
  const Source(
    this.id,
    this.name,
    this.url,
    this.format, {
    this.venue,
    this.address,
    this.kind,
    this.authority = 1,
    this.endpoint,
  });
  final String id, name, url;
  final SourceFormat format;
  final String? venue, address, kind, endpoint;
  final int authority;
}

const sources = [
  Source(
    'volcanic',
    'Volcanic Theatre Pub',
    'https://volcanictheatre.com/calendar',
    SourceFormat.schema,
    venue: 'Volcanic Theatre Pub',
    address: '70 SW Century Drive, Bend, OR',
    kind: 'Live music',
    authority: 4,
  ),
  Source(
    'midtown',
    'Midtown Ballroom, Domino Room & Annex',
    'https://midtownballroom.com/calendar',
    SourceFormat.midtown,
    address: '51 NW Greenwood Avenue, Bend, OR',
    kind: 'Live music',
    authority: 4,
  ),
  Source(
    'tower',
    'Tower Theatre',
    'https://www.towertheatre.org/events',
    SourceFormat.tower,
    venue: 'Tower Theatre',
    address: '835 NW Wall Street, Bend, OR',
    kind: 'Arts & culture',
    authority: 4,
  ),
  Source(
    'hayden',
    'Hayden Homes Amphitheater',
    'https://www.bendconcerts.com/events',
    SourceFormat.hayden,
    venue: 'Hayden Homes Amphitheater',
    address: '344 SW Shevlin Hixon Drive, Bend, OR',
    kind: 'Live music',
    authority: 4,
  ),
  Source(
    'commonwealth',
    'The Commonwealth Pub',
    'https://thecommonwealthpub.com/events/',
    SourceFormat.commonwealth,
    venue: 'The Commonwealth Pub',
    address: '30 SW Century Drive, Bend, OR',
    kind: 'Live music',
    authority: 4,
  ),
  Source(
    'worthy',
    'Worthy Brewing',
    'https://worthybrewing.com/events/',
    SourceFormat.squarespace,
    venue: 'Worthy Brewing',
    address: '495 NE Bellevue Drive, Bend, OR',
    authority: 4,
  ),
  Source(
    'parallel',
    'Parallel 44 Presents',
    'https://parallel44presents.com/events',
    SourceFormat.parallel,
    kind: 'Live music',
    authority: 3,
  ),
  Source(
    'beertown',
    'Beertown Comedy',
    'https://beertowncomedy.com/openmic/c/comedyperformance',
    SourceFormat.beertown,
    kind: 'Comedy',
    authority: 4,
  ),
  Source(
    'humore',
    'Humore.us Productions',
    'https://www.humore.us/',
    SourceFormat.humore,
    kind: 'Comedy',
    authority: 3,
  ),
  Source(
    'bands',
    'Bands in Bend',
    'https://bandsinbend.com/',
    SourceFormat.bands,
    kind: 'Live music',
  ),
  Source(
    'bandsintown',
    'Bandsintown',
    'https://www.bandsintown.com/c/bend-or',
    SourceFormat.bandsintown,
  ),
  Source(
    'jambase',
    'JamBase',
    'https://www.jambase.com/concerts/us/oregon/concerts-in-bend-area',
    SourceFormat.jambase,
  ),
  Source(
    'ticket',
    'Bend Ticket',
    'https://www.bendticket.com/events/',
    SourceFormat.bendTicket,
    authority: 2,
  ),
  Source(
    'source',
    'The Source Weekly',
    'https://community.bendsource.com/bend/EventSearch',
    SourceFormat.sourceWeekly,
  ),
  Source(
    'buzz',
    'Bend Buzz',
    'https://bendbuzz.com/events',
    SourceFormat.bendBuzz,
  ),
  Source(
    'visit',
    'Visit Bend',
    'https://visitbend.com/event-calendar/list/',
    SourceFormat.ics,
    endpoint: 'https://visitbend.com/event-calendar/list/?ical=1',
  ),
  Source(
    'parks',
    'Bend Park & Recreation District',
    'https://www.bendparksandrec.org/events/',
    SourceFormat.parks,
    authority: 3,
  ),
  Source(
    'city',
    'City of Bend',
    'https://bendoregon.gov/events/',
    SourceFormat.ics,
    endpoint: 'https://bendoregon.gov/events/?ical=1',
    authority: 4,
  ),
  Source(
    'library',
    'Deschutes Public Library',
    'https://www.deschuteslibrary.org/calendar/default',
    SourceFormat.library,
    authority: 4,
  ),
  Source(
    'silver',
    'Silver Moon Brewing',
    'https://www.silvermoonbrewing.com/events',
    SourceFormat.reference,
  ),
  Source(
    'comedy',
    'Bend Comedy',
    'https://bendcomedy.com/',
    SourceFormat.reference,
  ),
  Source(
    'chamber',
    'Bend Chamber',
    'https://business.bendchamber.org/community-events',
    SourceFormat.reference,
  ),
  Source(
    'downtown',
    'Downtown Bend',
    'https://www.downtownbend.org/bend-events',
    SourceFormat.reference,
  ),
  Source(
    'oldmill',
    'Old Mill District',
    'https://www.oldmilldistrict.com/events/',
    SourceFormat.reference,
  ),
  Source(
    'bachelor',
    'Mt. Bachelor',
    'https://www.mtbachelor.com/events-activities/events/events-calendar/',
    SourceFormat.reference,
  ),
  Source(
    'museum',
    'High Desert Museum',
    'https://highdesertmuseum.org/events/',
    SourceFormat.reference,
  ),
  Source(
    'thelot',
    'The Lot',
    'https://thelotbend.com/calendar',
    SourceFormat.reference,
  ),
];

typedef Json = Map<String, dynamic>;

class CalendarImporter {
  CalendarImporter(this.client, this.today, {this.concertModel});
  final http.Client client;
  final DateTime today;
  final ReviewModel? concertModel;

  Future<String> fetch(Uri uri) async {
    if (uri.scheme != 'https') {
      throw const FormatException('Expected HTTPS source');
    }
    final response = await client
        .get(
          uri,
          headers: {
            'Accept':
                'text/html, application/json, text/calendar;q=0.9, */*;q=0.5',
            'User-Agent': 'BendEventsCalendar/1.0 (public event calendar)',
          },
        )
        .timeout(const Duration(seconds: 16));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw HttpException('HTTP ${response.statusCode}', uri: uri);
    }
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  }

  Future<List<Event>> read(Source source) async {
    if (source.format == SourceFormat.library) return _library(this, source);
    final uri = Uri.parse(source.endpoint ?? source.url);
    final content = await fetch(uri);
    if (source.format == SourceFormat.ics) {
      if (!content.contains('BEGIN:VCALENDAR')) {
        throw const FormatException('Calendar feed unavailable');
      }
      return _ics(source, content, today);
    }
    final doc = html.parse(content);
    return switch (source.format) {
      SourceFormat.schema => schemaEvents(source, doc),
      SourceFormat.midtown => _resolveTickets(
        this,
        midtownEvents(source, doc, today),
      ),
      SourceFormat.tower => _resolveTickets(this, _tower(source, doc, today)),
      SourceFormat.hayden => _resolveTickets(
        this,
        await _hayden(this, source, doc),
      ),
      SourceFormat.sourceWeekly => _weekly(this, source, doc),
      SourceFormat.bendBuzz => _buzz(source, doc),
      SourceFormat.bendTicket => _resolveTickets(
        this,
        _ticket(source, doc, today),
      ),
      SourceFormat.squarespace => _squarespace(source, doc),
      SourceFormat.parallel => _resolveTickets(
        this,
        _parallel(source, doc, today),
      ),
      SourceFormat.parks => _parks(source, doc),
      SourceFormat.beertown => _beertown(source, doc, today),
      SourceFormat.commonwealth => _commonwealth(this, source, doc),
      SourceFormat.humore => _humore(this, source, doc, today),
      SourceFormat.bands => _bands(source, doc, today),
      SourceFormat.bandsintown ||
      SourceFormat.jambase => _importAiConcerts(this, source, uri, doc),
      _ => const [],
    };
  }
}

Future<void> main(List<String> arguments) async {
  tz.initializeTimeZones();
  final reviewSnapshot = arguments.firstOrNull == '--review-snapshot';
  final paths = reviewSnapshot ? arguments.skip(1).toList() : arguments;
  if (paths.isNotEmpty && paths.length != 2) {
    stderr.writeln(
      'Usage: dart run tool/import_events.dart [--review-snapshot] [feed-path snapshot-path]',
    );
    exitCode = 64;
    return;
  }
  final feedPath = paths.isEmpty ? 'web/data/events.v1.json' : paths[0];
  final snapshotPath = paths.isEmpty
      ? '.cache/events-sources.v1.json'
      : paths[1];
  final oldSnapshot = File(snapshotPath);
  final previous = oldSnapshot.existsSync()
      ? (jsonDecode(oldSnapshot.readAsStringSync()) as Json)
      : <String, dynamic>{};
  final now = DateTime.now().toUtc();
  final today = bendDate(now);
  final events = <(Event, int)>[];
  final health = <Json>[];
  final snapshot = <String, dynamic>{};
  var successes = 0;
  final client = http.Client();
  final importer = CalendarImporter(client, today);
  try {
    for (var offset = 0; offset < sources.length; offset += 4) {
      final results = await Future.wait(
        sources.skip(offset).take(4).map((source) async {
          List<Event> records = [];
          DateTime? lastSuccess;
          var status = 'reference';
          if (source.format != SourceFormat.reference) {
            final prior = previous[source.id] as Json?;
            final saved = (prior?['events'] as List? ?? const [])
                .cast<Json>()
                .map(Event.fromJson)
                .where((event) => !event.finalDay.isBefore(today))
                .toList();
            if (reviewSnapshot) {
              status =
                  prior?['status'] as String? ??
                  (prior == null ? 'unavailable' : 'stale');
              if (prior != null) {
                lastSuccess = parseInstant(prior['lastSuccess']);
                records = saved;
              }
            } else {
              try {
                records = await importer.read(source);
                if (records.isEmpty && saved.isNotEmpty) {
                  throw const FormatException(
                    'Expected events disappeared from the calendar',
                  );
                }
                if (publisherReadLooksIncomplete(records, saved)) {
                  throw const FormatException(
                    'Publisher repeated pages and returned fewer distinct occurrences',
                  );
                }
                lastSuccess = now;
                status = 'current';
              } catch (error) {
                stderr.writeln('${source.name}: $error');
                status = prior == null ? 'unavailable' : 'stale';
                if (prior != null) {
                  lastSuccess = parseInstant(prior['lastSuccess']);
                  records = saved;
                }
              }
            }
          }
          return (
            source,
            records.where((e) => !e.finalDay.isBefore(today)).toList(),
            status,
            lastSuccess,
          );
        }),
      );
      for (final (source, records, status, lastSuccess) in results) {
        events.addAll(records.map((e) => (e, source.authority)));
        health.add({
          'id': source.id,
          'name': source.name,
          'url': source.url,
          'status': status,
          'count': records.length,
          if (lastSuccess != null) 'lastSuccess': lastSuccess.toIso8601String(),
        });
        if (lastSuccess != null) {
          snapshot[source.id] = {
            'lastSuccess': lastSuccess.toIso8601String(),
            'status': status,
            'events': records.map((e) => e.toJson()).toList(),
          };
        }
        if (status == 'current') successes++;
        stdout.writeln('${source.name}: ${records.length} ($status)');
      }
    }
  } finally {
    client.close();
  }
  final hasCoreVenues = ['volcanic', 'midtown'].every(
    (id) => health.any(
      (source) => source['id'] == id && (source['count'] as int) > 0,
    ),
  );
  if ((!reviewSnapshot && successes == 0) ||
      events.isEmpty ||
      (!File(feedPath).existsSync() && !hasCoreVenues)) {
    stderr.writeln(
      'The refresh could not validate an initial calendar. The previous feed is intact.',
    );
    exitCode = 1;
    return;
  }
  if (!reviewSnapshot) _writeFile(snapshotPath, jsonEncode(snapshot));
  final List<Event> merged;
  try {
    merged = await reviewCalendar(events);
    if (merged.isEmpty ||
        merged.map((event) => event.id).toSet().length != merged.length) {
      throw const FormatException(
        'The reviewed calendar has empty or duplicate event records',
      );
    }
  } catch (error) {
    stderr.writeln(
      'Calendar review stopped: $error. The previous feed is intact.',
    );
    exitCode = 1;
    return;
  }
  _writeFile(
    feedPath,
    jsonEncode({
      'version': 1,
      'generatedAt': now.toIso8601String(),
      'timezone': 'America/Los_Angeles',
      'events': merged
          .map((e) => e.toJson(includePublisherSummary: false))
          .toList(),
      'sources': health,
    }),
  );
  stdout.writeln(
    'Published ${merged.length} upcoming occurrences from ${health.where((s) => s['count'] != 0).length} sources.',
  );
}

bool publisherReadLooksIncomplete(List<Event> fresh, List<Event> saved) {
  if (fresh.length < 30 || saved.isEmpty) return false;
  final unique = fresh.map((event) => event.id).toSet().length;
  final previouslyUnique = saved.map((event) => event.id).toSet().length;
  final repeats = fresh.length - unique;
  return repeats * 6 > fresh.length && unique * 10 < previouslyUnique * 9;
}

void _writeFile(String path, String data) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  File('$path.next').writeAsStringSync('$data\n');
  File('$path.next').renameSync(file.path);
}

String tidy(String? text) =>
    (text ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
String _text(Element parent, String selector) =>
    tidy(parent.querySelector(selector)?.text);
String? _href(Element parent, String selector) =>
    parent.querySelector(selector)?.attributes['href'];
String _normalized(String value) => value
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
    .trim();

bool _bend(String value) =>
    RegExp(
      r'\bBend(?:\s*,?\s*(?:Oregon|OR|United States)\b|\s*$)',
      caseSensitive: false,
    ).hasMatch(value) &&
    !RegExp(r'\bNorth Bend\b', caseSensitive: false).hasMatch(value);

String? _awayVenue(String value) {
  final parts = value.split(' · ');
  return parts.length > 1 && !_bend(parts.last) && parts.last != 'Tumalo'
      ? null
      : parts.first;
}

String _beforeComma(String text) => tidy(text.split(',').first);
String? _price(String value) {
  final clean = tidy(value);
  if (clean.isEmpty || clean.length > 240) return null;
  if (RegExp(r'^(?:free\s*)+$', caseSensitive: false).hasMatch(clean)) {
    return 'Free';
  }
  return RegExp(
        r'\$\s*\d|\bfree\b|\bdonation\b',
        caseSensitive: false,
      ).hasMatch(clean)
      ? clean
      : null;
}

List<String> _kinds(String title, String hint, String? fallback) {
  final context = '$title $hint'.toLowerCase();
  final result = <String>[];
  if (RegExp(
    r'\b(comedy|comedian|stand[ -]?up|improv|humor|billy wayne davis|nicole aim[eé]e schreiber|tanael joachim)\b',
  ).hasMatch(context)) {
    result.add('Comedy');
  }
  if (RegExp(
        r'\b(live music|music|concert|bluegrass|symphony|benefit jam|singer.songwriter|tribute band)\b',
      ).hasMatch(context) &&
      !RegExp(r'\b(music bingo|music trivia|record swap|listening party)\b')
          .hasMatch(context)) {
    result.add('Live music');
  }
  if (RegExp(r'\b(market|bazaar|craft fair|markets)\b').hasMatch(context)) {
    result.add('Markets');
  }
  if (RegExp(
    r'\b(art|arts|ballet|burlesque|dance|film|musical|theater|theatre|gallery|exhibit|workshop)\b',
  ).hasMatch(context)) {
    result.add('Arts & culture');
  }
  if (RegExp(
    r'\b(family (?:fun|friendly|event|program)|kids|children|storytime|story time)\b',
  ).hasMatch(context)) {
    result.add('Family');
  }
  if (RegExp(r'\b(food|wine|tasting|dinner|beer|drink|cocktail)\b')
      .hasMatch(context)) {
    result.add('Food & drink');
  }
  if (RegExp(
    r'\b(sports|hockey|soccer|pickleball|basketball|roller derby|watch party)\b',
  ).hasMatch(context)) {
    result.add('Sports');
  }
  if (RegExp(r'\b(outdoor|outdoors|hike|ski|snowshoe|trail)\b')
      .hasMatch(context)) {
    result.add('Outdoors');
  }
  if (RegExp(
    r'\b(community|benefit|fundraiser|volunteer|library|meetup|meeting|bingo|trivia)\b',
  ).hasMatch(context)) {
    result.add('Community');
  }
  final tag = _normalized(hint);
  final concert =
      fallback == 'Live music' &&
      !result.contains('Comedy') &&
      !RegExp(
        r'\b(market|burlesque|bingo|karaoke|trivia|watch party|listening party|celebration of life)\b',
      ).hasMatch(context);
  if (concert && !result.contains('Live music')) result.insert(0, 'Live music');
  if (fallback == 'Comedy' &&
      !result.contains('Comedy') &&
      !RegExp(r'\b(trivia|music listening)\b').hasMatch(context)) {
    result.insert(0, 'Comedy');
  }
  if (tag == 'music' && !result.contains('Live music')) {
    result.insert(0, 'Live music');
  }
  if (result.isEmpty && fallback != null && fallback != 'Live music') {
    result.add(fallback);
  }
  return result.isEmpty ? ['Other'] : result;
}

DateTime? _localDate(String text, DateTime today, {int pastGrace = 6}) {
  const months = [
    'jan',
    'feb',
    'mar',
    'apr',
    'may',
    'jun',
    'jul',
    'aug',
    'sep',
    'oct',
    'nov',
    'dec',
  ];
  final source = text.toLowerCase();
  final alpha = RegExp(
    r'\b(jan\w*|feb\w*|mar\w*|apr\w*|may|jun\w*|jul\w*|aug\w*|sep\w*|oct\w*|nov\w*|dec\w*)\.?\s+(\d{1,2})(?:\s*,?\s*(20\d{2}))?\b',
  ).firstMatch(source);
  final numeric = RegExp(r'\b(\d{1,2})/(\d{1,2})(?:/(20\d{2}|\d{2}))?\b')
      .firstMatch(source);
  if (alpha == null && numeric == null) return null;
  final month = alpha == null
      ? int.parse(numeric![1]!)
      : months.indexOf(alpha[1]!.substring(0, 3)) + 1;
  final day = int.parse(alpha?[2] ?? numeric![2]!);
  final rawYear = alpha?[3] ?? numeric?[3];
  var year = rawYear == null ? today.year : int.parse(rawYear);
  if (year < 100) year += 2000;
  var date = DateTime.utc(year, month, day);
  if (date.month != month || date.day != day) return null;
  if (rawYear == null &&
      date.isBefore(today.subtract(Duration(days: pastGrace)))) {
    date = DateTime.utc(year + 1, month, day);
  }
  if (rawYear == null && date.difference(today).inDays > 335) return null;
  return date;
}

final _clockPattern = RegExp(
  r'\b(1[0-2]|0?[1-9])(?::([0-5]\d))?\s*([ap])\.?\s*m\.?',
  caseSensitive: false,
);

DateTime? _clock(DateTime date, String value) {
  final match = _clockPattern.firstMatch(value);
  if (match == null) return null;
  return tz.TZDateTime(
    bendZone,
    date.year,
    date.month,
    date.day,
    int.parse(match[1]!) % 12 + (match[3]!.toLowerCase() == 'p' ? 12 : 0),
    int.tryParse(match[2] ?? '') ?? 0,
  ).toUtc();
}

DateTime? _isoInstant(Object? value) {
  if (value is! String || value.length <= 10) return null;
  final date = DateTime.tryParse(value);
  if (date == null) return null;
  if (date.isUtc) return date;
  return tz.TZDateTime(
    bendZone,
    date.year,
    date.month,
    date.day,
    date.hour,
    date.minute,
    date.second,
  ).toUtc();
}

DateTime? _isoDay(Object? value) {
  if (value is! String) return null;
  final instant = _isoInstant(value);
  return instant == null
      ? DateTime.tryParse(value)?.toUtcDate()
      : bendDate(instant);
}

String _status(String value) {
  final status = value.toLowerCase();
  if (status.contains('cancel')) return 'Cancelled';
  if (status.contains('postpon')) return 'Postponed';
  return 'Scheduled';
}

Event? _event(
  Source source, {
  required String title,
  required String venue,
  required DateTime? date,
  required String? href,
  String? ticketHref,
  DateTime? start,
  DateTime? end,
  DateTime? lastDate,
  String hint = '',
  String? publisherSummary,
  String? price,
  String? address,
  String status = 'Scheduled',
  bool allDay = false,
  bool doorTime = false,
  bool recurring = false,
  List<String>? categories,
  bool routineOrPromotional = false,
}) {
  if (date == null || tidy(title).isEmpty || tidy(venue).isEmpty) return null;
  final sourceUrl = Uri.parse(source.url);
  final url = sourceUrl.resolve(href?.isNotEmpty == true ? href! : source.url);
  if (url.scheme != 'https' && url.scheme != 'http') return null;
  final ticketUrl = _ticketLink(sourceUrl, ticketHref);
  final actualVenue = canonicalVenue(tidy(venue));
  final summary = tidy(publisherSummary);
  final endDay =
      lastDate ??
      (end == null
          ? null
          : bendDate(end.subtract(const Duration(microseconds: 1))));
  final id = sha256
      .convert(
        utf8.encode(
          '${_normalized(title)}|${_normalized(actualVenue)}|${dayKey(date)}|${start?.millisecondsSinceEpoch ?? ''}',
        ),
      )
      .toString()
      .substring(0, 20);
  return Event(
    id: id,
    title: tidy(title),
    venue: actualVenue,
    date: date,
    url: url,
    ticketUrl: ticketUrl,
    sourceUrls: [sourceUrl],
    categories: categories ?? _kinds(title, hint, source.kind),
    start: start,
    end: end,
    lastDate: endDay != null && endDay.isAfter(date) ? endDay : null,
    address: address ?? source.address,
    publisherSummary: summary.isEmpty ? null : _excerpt(summary, 450),
    price: price,
    admission: _admission(price),
    allDay: allDay,
    status: status,
    doorTime: doorTime,
    recurring: recurring,
    routineOrPromotional: routineOrPromotional,
  );
}

String _admission(String? price) {
  if (price == null) return 'Unknown';
  final usd = RegExp(r'\$\s*((?:\d+,)*\d+(?:\.\d+)?)');
  if (usd
      .allMatches(price)
      .any((match) => (num.tryParse(match[1]!.replaceAll(',', '')) ?? 0) > 0)) {
    return 'Paid';
  }
  return RegExp(r'\bfree\b', caseSensitive: false).hasMatch(price)
      ? 'Free'
      : 'Unknown';
}

Uri? _ticketLink(Uri source, String? href) {
  if (href == null || href.trim().isEmpty || href.startsWith('#')) return null;
  final candidate = Uri.tryParse(href.trim());
  if (candidate == null) return null;
  final url = source.resolveUri(candidate);
  final host = url.host.replaceFirst('www.', '');
  if (url.scheme != 'https' ||
      !url.hasAuthority ||
      url.path.isEmpty ||
      url.path == '/' ||
      url.userInfo.isNotEmpty ||
      const {
        'facebook.com',
        'instagram.com',
        'tinyurl.com',
        'bit.ly',
      }.contains(host)) {
    return null;
  }
  return url;
}

String _titleKey(Event event) => _normalized(
  event.title
      .replaceFirst(
        RegExp(
          r'^(?:VTP|Volcanic Theatre Pub) Presents:\s*',
          caseSensitive: false,
        ),
        '',
      )
      .replaceFirst(
        RegExp(
          r'\s+at\s+(?:the\s+)?(?:midtown ballroom|domino room|the annex|volcanic theat(?:er|re) pub)\s*$',
          caseSensitive: false,
        ),
        '',
      ),
);

String _occurrenceTitle(Event event) {
  final title = _titleKey(event).replaceAll(RegExp(r'\band\b'), ' ');
  final key = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  final reviewed =
      _reviewedConcertTitles[(dayKey(event.date), event.venue, key)];
  if (reviewed != null) return reviewed;
  if (canonicalVenue(event.venue) == "Schilling's Garden Market" &&
      (key == 'schilling s garden market 2026 makers market' ||
          key == 'schilling s holiday makers market')) {
    return 'schillings holiday makers market';
  }
  if (event.venue == 'Silver Moon Brewing' &&
      key == 'phil villapiano super bowl xi watch party new book signing') {
    return 'phil villapiano super bowl xi watch party book signing';
  }
  return key;
}

String _sourceHost(Event event) =>
    (event.sourceUrls.firstOrNull ?? event.url).host.replaceFirst('www.', '');

String? _eventLink(Uri url) {
  final host = url.host.replaceFirst('www.', '');
  final path = url.path.replaceFirst(RegExp(r'/+$'), '');
  if (path.isEmpty ||
      sources.any((source) {
        final calendar = Uri.parse(source.url);
        return calendar.host.replaceFirst('www.', '') == host &&
            calendar.path.replaceFirst(RegExp(r'/+$'), '') == path &&
            !url.hasQuery;
      })) {
    return null;
  }
  if (host == 'bendticket.com' || host == 'bendticket.ticketsauce.com') {
    if (path.startsWith('/e/')) {
      return 'bendticket.com${path.replaceFirst(RegExp(r'/tickets$'), '')}';
    }
  }
  final query = Map<String, String>.of(url.queryParameters)
    ..removeWhere((key, _) => key.startsWith('utm_') || key == 'aff');
  final stableQuery = {
    for (final key in query.keys.toList()..sort()) key: query[key]!,
  };
  return '$host${Uri(path: path, queryParameters: stableQuery.isEmpty ? null : stableQuery)}';
}

bool _sharesEventLink(Event a, Event b) {
  final aLinks = [
    _eventLink(a.url),
    if (a.ticketUrl case final ticket?) _eventLink(ticket),
  ];
  final bLinks = [
    _eventLink(b.url),
    if (b.ticketUrl case final ticket?) _eventLink(ticket),
  ];
  return aLinks.whereType<String>().any(bLinks.contains);
}

const _midtownRooms = {'Midtown Ballroom', 'Domino Room', 'The Annex'};
const _concertAggregatorHosts = {'bandsintown.com', 'jambase.com'};

int _matchScore(Event a, Event b) {
  final sameVenue = _normalized(a.venue) == _normalized(b.venue);
  final sourcesDiffer = _sourceHost(a) != _sourceHost(b);
  final aTitle = _occurrenceTitle(a);
  final bTitle = _occurrenceTitle(b);
  final sameTitle = aTitle == bTitle;
  final sameLink = _sharesEventLink(a, b);
  final aTime = a.start;
  final bTime = b.start;
  final officialMidtown =
      sourcesDiffer &&
      _midtownRooms.contains(a.venue) &&
      _midtownRooms.contains(b.venue) &&
      (_sourceHost(a) == 'midtownballroom.com' ||
          _sourceHost(b) == 'midtownballroom.com');
  if (!sameVenue && !(officialMidtown && sameTitle)) return 0;
  if (a.allDay != b.allDay && (a.start != null || b.start != null)) return 0;

  if (!sameTitle) {
    final shorter = aTitle.length < bTitle.length ? aTitle : bTitle;
    final longer = aTitle.length < bTitle.length ? bTitle : aTitle;
    final samePerformer =
        a.venue == 'Volcanic Theatre Pub' &&
        aTitle.contains('billy wayne davis') &&
        bTitle.contains('billy wayne davis');
    final matchingBilling =
        sameVenue &&
        sourcesDiffer &&
        (_concertAggregatorHosts.contains(_sourceHost(a)) ||
            _concertAggregatorHosts.contains(_sourceHost(b))) &&
        aTime != null &&
        bTime != null &&
        (aTime == bTime ||
            (a.doorTime != b.doorTime &&
                aTime.difference(bTime).inMinutes.abs() <= 90)) &&
        shorter.length >= 4 &&
        ' $longer '.contains(' $shorter ');
    if (!sameLink &&
        !samePerformer &&
        !matchingBilling &&
        (shorter.length < 12 || !longer.startsWith('$shorter '))) {
      return 0;
    }
  }

  if (aTime == null || bTime == null) {
    return sameVenue && sameTitle ? 1 : 0;
  }
  final minutes = aTime.difference(bTime).inMinutes.abs();
  if (minutes == 0) return sameTitle && sameVenue ? 5 : 4;
  if (minutes <= 90 &&
      a.doorTime != b.doorTime &&
      (sourcesDiffer || sameLink)) {
    return 2;
  }
  if (!sourcesDiffer) return 0;
  if (minutes <= 15 && (sameTitle || sameLink)) return 3;
  if (minutes <= 60 && (officialMidtown || a.venue == 'Volcanic Theatre Pub')) {
    return 2;
  }
  if (minutes <= 30 && sameLink) return 2;
  return 0;
}

// These publisher-verified adjustments apply to specific dated occurrences.
const _reviewedConcertTitles = {
  ('2026-12-10', 'Tower Theatre', 'jenner fox band john prine christmas'):
      'a john prine christmas with jenner fox band',
  ('2026-12-14', 'The Oxford Hotel', 'patrick lamb s holiday soul'):
      'holiday soul with patrick lamb',
  (
    '2026-12-31',
    'Volcanic Theatre Pub',
    'portal assembly presents mimosa goopsteppa peace luis liamlantern bodhi beats',
  ): 'new years eve w mimosa goopsteppa',
  ('2027-02-18', 'Midtown Ballroom', 'zoso the ultimate led zeppelin tribute'):
      'zoso the ultimate led zeppelin experience',
};

const _reviewedTimeOverrides = <(String, String, String), (String, String?)>{
  (
    '2026-12-07',
    'polaroid photo pressed flower frame',
    'TEAL Tea + Art Lounge',
  ): (
    '2026-12-08T02:30:00Z',
    '2026-12-08T03:30:00Z',
  ),
  ('2026-12-08', 'that 1 guy', 'Silver Moon Brewing'): (
    '2026-12-09T02:30:00Z',
    null,
  ),
  ('2026-12-09', 'bl egyptian', 'The Commonwealth Pub'): (
    '2026-12-10T04:00:00Z',
    null,
  ),
  ('2026-12-11', 'buku', 'Volcanic Theatre Pub'): (
    '2026-12-12T04:00:00Z',
    null,
  ),
  ('2026-12-12', 'eric leadbetter band', 'Silver Moon Brewing'): (
    '2026-12-13T03:00:00Z',
    null,
  ),
  ('2027-02-16', 'eddie 9v', 'Tower Theatre'): ('2027-02-17T03:30:00Z', null),
};

Event _canonicalOccurrence(Event event) {
  final day = dayKey(event.date);
  final title = _occurrenceTitle(event);
  final venue = canonicalVenue(event.venue);
  final time = _reviewedTimeOverrides[(day, title, venue)];
  final patagoniaPremiere =
      day == '2026-12-18' &&
      title == 'out there a snow film told in skintracks' &&
      venue == 'Patagonia Bend';
  if (venue == event.venue && time == null && !patagoniaPremiere) return event;
  return Event.fromJson({
    ...event.toJson(),
    'venue': patagoniaPremiere ? 'Volcanic Theatre Pub' : venue,
    if (patagoniaPremiere) ...{'doorTime': true, 'address': null},
    if (time != null) ...{
      'start': time.$1,
      if (time.$2 != null) 'end': time.$2,
      'doorTime': false,
    },
  });
}

List<(Event, int)> _mergeListings(Iterable<(Event, int)> records) {
  final ordered =
      [
        for (final (event, authority) in records)
          (_canonicalOccurrence(event), authority),
      ]..sort((a, b) {
        final byPrecision = (b.$1.start != null ? 1 : 0).compareTo(
          a.$1.start != null ? 1 : 0,
        );
        return byPrecision == 0 ? b.$2.compareTo(a.$2) : byPrecision;
      });
  final buckets = <DateTime, List<(Event, int)>>{};
  for (final (event, authority) in ordered) {
    final bucket = buckets.putIfAbsent(event.date, () => []);
    var best = 0;
    final matches = <int>[];
    for (var i = 0; i < bucket.length; i++) {
      final score = _matchScore(bucket[i].$1, event);
      if (score == 0 || score < best) continue;
      if (score > best) matches.clear();
      best = score;
      matches.add(i);
    }
    if (matches.length != 1) {
      // A generic time-TBA listing can cover multiple confirmed performances.
      if (!(event.start == null && matches.length > 1)) {
        bucket.add((event, authority));
      }
      continue;
    }
    final index = matches.single;
    bucket[index] = _combineListings(bucket[index], (event, authority));
  }
  return buckets.values.expand((list) => list).toList();
}

(Event, int) _combineListings((Event, int) first, (Event, int) second) {
  final (existing, existingAuthority) = first;
  final (event, authority) = second;
  final (primary, secondary) = authority > existingAuthority
      ? (event, existing)
      : (existing, event);
  final timed =
      primary.start == null ||
          (primary.doorTime && !secondary.doorTime && secondary.start != null)
      ? secondary
      : primary;
  final kinds = {...primary.categories, ...secondary.categories};
  if (kinds.length > 1) kinds.remove('Other');
  if (primary.categories.first == 'Comedy' &&
      !primary.categories.contains('Live music')) {
    kinds.remove('Live music');
  }
  return (
    Event(
      id: primary.id,
      title: primary.title,
      venue: primary.venue,
      date: primary.date,
      categories: kinds.toList(),
      url: primary.url,
      ticketUrl: primary.ticketUrl ?? secondary.ticketUrl,
      start: timed.start,
      end: timed.end ?? primary.end ?? secondary.end,
      lastDate: timed.lastDate ?? primary.lastDate ?? secondary.lastDate,
      allDay: timed.start == null && (primary.allDay || secondary.allDay),
      price: primary.price ?? secondary.price,
      admission: primary.admission == 'Unknown'
          ? secondary.admission
          : primary.admission,
      status: primary.status == 'Scheduled' ? secondary.status : primary.status,
      sourceUrls: {
        ...primary.sourceUrls,
        secondary.url,
        ...secondary.sourceUrls,
      }.toList(),
      address: primary.address ?? secondary.address,
      publisherSummary: primary.publisherSummary ?? secondary.publisherSummary,
      doorTime: timed.doorTime,
      recurring: primary.recurring || secondary.recurring,
      routineOrPromotional:
          primary.routineOrPromotional || secondary.routineOrPromotional,
    ),
    authority > existingAuthority ? authority : existingAuthority,
  );
}

List<Event> mergeEvents(Iterable<(Event, int)> records) => _sortCalendar(
  _classifyListings(_mergeListings(records).map((entry) => entry.$1)),
);

List<Event> _sortCalendar(List<Event> merged) {
  return merged..sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    final byTime = (a.start?.millisecondsSinceEpoch ?? 0).compareTo(
      b.start?.millisecondsSinceEpoch ?? 0,
    );
    return byTime == 0 ? a.title.compareTo(b.title) : byTime;
  });
}

List<Event> _classifyListings(
  Iterable<Event> events, {
  bool inferRoutine = true,
}) {
  final seriesDates = <(String, String), Set<DateTime>>{};
  final recurringSeries = <(String, String)>{};
  (String, String) key(Event event) =>
      (_titleKey(event), _normalized(event.venue));

  for (final event in events) {
    final series = key(event);
    seriesDates.putIfAbsent(series, () => {}).add(event.date);
    if (event.recurring) recurringSeries.add(series);
  }

  for (final MapEntry(key: series, value: days) in seriesDates.entries) {
    if (days.length < 3) continue;
    final dates = days.toList()..sort();
    if (dates.last.difference(dates.first).inDays >= 14) {
      recurringSeries.add(series);
    }
  }

  return events.map((event) {
    final recurring = event.recurring || recurringSeries.contains(key(event));
    final routineOrPromotional =
        event.routineOrPromotional ||
        (inferRoutine && _isRoutineOrPromotional(event, recurring));
    if (recurring == event.recurring &&
        routineOrPromotional == event.routineOrPromotional) {
      return event;
    }
    return Event.fromJson({
      ...event.toJson(),
      'recurring': recurring,
      'routineOrPromotional': routineOrPromotional,
    });
  }).toList();
}

final _scheduledProgram = RegExp(
  r'\b(?:concerts?|live music|stand up|comedy|performances?|showcase|'
  r'workshops?|classes|class|lessons?|tournaments?|festivals?|fundraisers?|'
  r'makers markets?|farmers markets?|art walk|sale and show)\b',
);

final _retailPromotion = RegExp(
  r'\b(?:clearance|warehouse|inventory|sample|sidewalk|storewide|store wide|'
  r'flash|vault|holiday|art|rummage|yard|garage|tag) sale\b|'
  r'\bfill a bag\b.*\bsale\b|'
  r'\b(?:pop up shop|product demo(?:nstration)?|product launch|'
  r'sales promotion|gift card promotion|service booking|free consultation|'
  r'walk in appointments?)\b',
);

final _routineOffering = RegExp(
  r'\b(?:happy hours?|happier hours?|coffee bar|open gym|open play|store hours|'
  r'retail hours|open studio hours|restaurant specials|lunch specials|'
  r'dinner specials|weekly specials)\b',
);

final _dropInService = RegExp(
  r'\bdrop in (?:sessions?|services?|appointments?|fitness)\b',
);

bool _isRoutineOrPromotional(Event event, bool recurring) {
  final title = _normalized(event.title);
  // Publisher listings that were reviewed for the main calendar.
  if (_reviewedEverydayListing(event, title, recurring)) return true;
  if (_scheduledProgram.hasMatch(title)) return false;
  if (_retailPromotion.hasMatch(title)) return true;
  if (event.categories.any(
    (category) => const {
      'Live music',
      'Comedy',
      'Arts & culture',
      'Sports',
    }.contains(category),
  )) {
    return false;
  }
  return _routineOffering.hasMatch(title) ||
      (recurring && _dropInService.hasMatch(title));
}

final _sportsBroadcast = RegExp(
  r'\b(?:nfl|college football|(?:monday|thursday|sunday) night football|'
  r'football (?:watch party|on tv|game)|football sundays?|sports watch party)\b|'
  r'\b(?:super bowl|ducks|huskies|seahawks|nba|mlb|world cup)\b.*\bwatch party\b',
);
final _selfGuidedTour = RegExp(
  r'\b(?:ultimate scavenger|la b squeda de bend|self guided scavenger)\b',
);
final _gardenMarket = RegExp(
  r'\b(?:makers market|holiday market|garden market)\b',
);
final _specialProgram = RegExp(
  r'\b(?:book signing|meet and greet|fundraiser|championship game in bend)\b',
);

bool _reviewedEverydayListing(Event event, String title, bool recurring) {
  if (_specialProgram.hasMatch(title)) return false;
  return _sportsBroadcast.hasMatch(title) ||
      _selfGuidedTour.hasMatch(title) ||
      (event.venue == "Schilling's Garden Market" &&
          _gardenMarket.hasMatch(title)) ||
      (recurring &&
          event.venue == 'Free Spirit Yoga + Ninja + Play' &&
          (title == 'yoga flow' ||
              title == 'yoga wall' ||
              title.contains('ninja six week series') ||
              title.contains('ninja 6 week series')));
}
