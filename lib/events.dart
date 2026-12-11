import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import 'venues.dart';

const feedPath = '/data/events.v1.json';
const categories = [
  'Live music',
  'Comedy',
  'Arts & culture',
  'Community',
  'Family',
  'Food & drink',
  'Markets',
  'Outdoors',
  'Sports',
  'Other',
];

tz.Location get bendZone => tz.getLocation('America/Los_Angeles');

DateTime bendDate(DateTime instant) {
  final local = tz.TZDateTime.from(instant, bendZone);
  return DateTime.utc(local.year, local.month, local.day);
}

tz.TZDateTime bendZoneDateTime(DateTime instant) =>
    tz.TZDateTime.from(instant, bendZone);

String dayKey(DateTime date) => date.toIso8601String().substring(0, 10);
DateTime nextDay(DateTime date) => date.add(const Duration(days: 1));

class Event {
  const Event({
    required this.id,
    required this.title,
    required this.venue,
    required this.date,
    required this.categories,
    required this.url,
    this.ticketUrl,
    this.start,
    this.end,
    this.lastDate,
    this.allDay = false,
    this.admission = 'Unknown',
    this.price,
    this.status = 'Scheduled',
    this.sourceUrls = const [],
    this.address,
    this.publisherSummary,
    this.genre,
    this.doorTime = false,
    this.recurring = false,
    this.routineOrPromotional = false,
  });

  factory Event.fromJson(Map<String, dynamic> json) => Event(
    id: json['id'] as String,
    title: json['title'] as String,
    venue: json['venue'] as String,
    date: DateTime.parse(json['date'] as String).toUtcDate(),
    categories: List<String>.from(json['categories'] as List),
    url: Uri.parse(json['url'] as String),
    ticketUrl: _ticketUri(json['ticketUrl']),
    start: parseInstant(json['start']),
    end: parseInstant(json['end']),
    lastDate: parseInstant(json['lastDate'])?.toUtcDate(),
    allDay: json['allDay'] == true,
    admission: json['admission'] as String? ?? 'Unknown',
    price: json['price'] as String?,
    status: json['status'] as String? ?? 'Scheduled',
    sourceUrls: (json['sourceUrls'] as List? ?? [])
        .cast<String>()
        .map(Uri.parse)
        .toList(),
    address: json['address'] as String?,
    publisherSummary: json['publisherSummary'] as String?,
    genre: json['genre'] as String?,
    doorTime: json['doorTime'] == true,
    recurring: json['recurring'] == true,
    routineOrPromotional: json['routineOrPromotional'] == true,
  );

  final String id, title, venue, admission, status;
  final String? price, address, publisherSummary, genre;
  final DateTime date;
  final DateTime? start, end, lastDate;
  final bool allDay, doorTime, recurring, routineOrPromotional;
  final List<String> categories;
  final Uri url;
  final Uri? ticketUrl;
  final List<Uri> sourceUrls;

  Uri? get availableTickets => status == 'Scheduled' ? ticketUrl : null;

  String? get priceLabel =>
      price ??
      (admission == 'Free'
          ? 'Free'
          : ticketUrl == null
          ? null
          : 'Price not listed');

  String get ticketLabel => admission == 'Free' ? 'Get tickets' : 'Buy tickets';

  DateTime get finalDay => lastDate ?? date;

  bool occursOn(DateTime day) => occursBetween(day, day);

  bool occursBetween(DateTime first, DateTime? last) =>
      !finalDay.isBefore(first) && (last == null || !date.isAfter(last));

  String timeLabel(DateTime day) {
    if (allDay) return 'All day';
    if (day.isAfter(date)) return 'Ongoing';
    final time = start;
    return time == null
        ? 'Time TBA'
        : DateFormat('h:mm a').format(tz.TZDateTime.from(time, bendZone));
  }

  Map<String, dynamic> toJson({bool includePublisherSummary = true}) => {
    'id': id,
    'title': title,
    'venue': venue,
    'date': dayKey(date),
    'categories': categories,
    'url': url.toString(),
    if (ticketUrl != null) 'ticketUrl': ticketUrl.toString(),
    if (start != null) 'start': start!.toUtc().toIso8601String(),
    if (end != null) 'end': end!.toUtc().toIso8601String(),
    if (lastDate != null && lastDate != date) 'lastDate': dayKey(lastDate!),
    if (allDay) 'allDay': true,
    if (admission != 'Unknown') 'admission': admission,
    if (price != null) 'price': price,
    if (status != 'Scheduled') 'status': status,
    if (sourceUrls.isNotEmpty)
      'sourceUrls': sourceUrls.map((uri) => uri.toString()).toList(),
    if (address != null) 'address': address,
    if (includePublisherSummary && publisherSummary != null)
      'publisherSummary': publisherSummary,
    if (genre != null) 'genre': genre,
    if (doorTime) 'doorTime': true,
    if (recurring) 'recurring': true,
    if (routineOrPromotional) 'routineOrPromotional': true,
  };
}

Uri? _ticketUri(Object? value) {
  final uri = value is String ? Uri.tryParse(value) : null;
  if (uri == null || !uri.hasAuthority || uri.scheme != 'https') return null;
  return uri;
}

DateTime? parseInstant(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

extension DateOnly on DateTime {
  DateTime toUtcDate() => DateTime.utc(year, month, day);
}

class Feed {
  const Feed(this.events, this.updatedAt, this.sources);

  factory Feed.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported event feed');
    }
    return Feed(
      [
        for (final row in (json['events'] as List).cast<Map<String, dynamic>>())
          if (listedVenue(
                row['venue'] as String,
                address: row['address'] as String?,
              )
              case final venue?)
            Event.fromJson({...row, 'venue': venue}),
      ],
      DateTime.parse(json['generatedAt'] as String),
      (json['sources'] as List).cast<Map<String, dynamic>>(),
    );
  }

  final List<Event> events;
  final DateTime updatedAt;
  final List<Map<String, dynamic>> sources;

  DateTime lastDay(DateTime today) => events.fold(
    nextDay(today),
    (latest, event) => event.finalDay.isAfter(latest) ? event.finalDay : latest,
  );
}

List<String> rankedVenues(
  Iterable<Event> events, {
  required DateTime today,
  Set<String> selected = const {},
}) {
  final venues = <String, ({String name, int size, int ticketed, int total})>{};
  for (final event in events) {
    if (event.finalDay.isBefore(today)) continue;
    final name = listedVenue(event.venue, address: event.address);
    if (name == null) continue;
    final key = venueIdentity(name);
    final previous = venues[key];
    final hasPaidTickets =
        event.availableTickets != null && event.admission != 'Free';
    venues[key] = (
      name: previous?.name ?? name,
      size: previous?.size ?? estimatedVenueSize(name)?.index ?? -1,
      ticketed: (previous?.ticketed ?? 0) + (hasPaidTickets ? 1 : 0),
      total: (previous?.total ?? 0) + 1,
    );
  }
  for (final value in selected) {
    if (listedVenue(value) case final name?) {
      venues.putIfAbsent(
        venueIdentity(name),
        () => (
          name: name,
          size: estimatedVenueSize(name)?.index ?? -1,
          ticketed: 0,
          total: 0,
        ),
      );
    }
  }
  final ordered = venues.values.toList()
    ..sort((a, b) {
      final size = b.size.compareTo(a.size);
      if (size != 0) return size;
      final ticketed = b.ticketed.compareTo(a.ticketed);
      if (ticketed != 0) return ticketed;
      final total = b.total.compareTo(a.total);
      return total == 0
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : total;
    });
  return ordered.map((venue) => venue.name).toList();
}

List<MapEntry<DateTime, List<Event>>> groupEventDays(
  Iterable<Event> events, {
  required DateTime firstDay,
  DateTime? lastDay,
}) {
  final groups = <DateTime, List<Event>>{};
  for (final event in events) {
    final first = event.date.isBefore(firstDay) ? firstDay : event.date;
    final last = lastDay != null && event.finalDay.isAfter(lastDay)
        ? lastDay
        : event.finalDay;
    for (var day = first; !day.isAfter(last); day = nextDay(day)) {
      groups.putIfAbsent(day, () => []).add(event);
    }
  }
  return groups.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
}
