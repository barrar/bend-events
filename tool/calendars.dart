part of 'import_events.dart';

Iterable<Json> _schemaNodes(Object? node) sync* {
  if (node is List) {
    for (final child in node) {
      yield* _schemaNodes(child);
    }
  } else if (node is Json) {
    final types = node['@type'];
    if ((types is List ? types : [types]).any(
      (type) => type is String && type.endsWith('Event'),
    )) {
      yield node;
    }
    for (final key in ['@graph', 'itemListElement', 'item']) {
      yield* _schemaNodes(node[key]);
    }
  }
}

List<Event> schemaEvents(Source source, Document doc) {
  final events = <Event>[];
  for (final script in doc.querySelectorAll(
    'script[type="application/ld+json"]',
  )) {
    Object? data;
    try {
      data = jsonDecode(script.text);
    } on FormatException {
      continue;
    }
    for (final item in _schemaNodes(data)) {
      final location = item['location'];
      final place =
          (location is List ? location.firstOrNull : location) as Json?;
      final address = place?['address'];
      final addressText = address is Json
          ? [
              address['streetAddress'],
              address['addressLocality'],
              address['addressRegion'],
            ].whereType<String>().join(', ')
          : address as String?;
      if (source.venue == null && !_bend(addressText ?? '')) continue;
      final tickets = _publishedTickets(item['offers']);
      final allDay =
          item['startDate'] is String &&
          (item['startDate'] as String).length == 10;
      final last = allDay ? _isoDay(item['endDate']) : null;
      final record = _event(
        source,
        title: (item['name'] ?? '').toString(),
        venue: source.venue ?? (place?['name'] ?? '').toString(),
        date: _isoDay(item['startDate']),
        href: item['url']?.toString() ?? tickets.href,
        ticketHref: tickets.href,
        start: _isoInstant(item['startDate']),
        end: _isoInstant(item['endDate']),
        lastDate: last,
        allDay: allDay,
        address: addressText,
        status: _status((item['eventStatus'] ?? '').toString()),
        publisherSummary: item['description'] is String
            ? html.parseFragment(item['description'] as String).text
            : null,
        hint: (item['@type'] ?? '')
            .toString()
            .replaceAll('MusicEvent', 'live music')
            .replaceAll('ComedyEvent', 'comedy'),
        price: tickets.price,
      );
      if (record != null) events.add(record);
    }
  }
  if (events.isEmpty && source.format == SourceFormat.schema) {
    throw const FormatException('Expected structured venue listings');
  }
  return events;
}

List<Event> midtownEvents(Source source, Document doc, DateTime today) {
  final cards = doc.querySelectorAll('.eventColl-overlay');
  if (cards.isEmpty) {
    throw const FormatException('Midtown calendar markup unavailable');
  }
  return [
    for (final card in cards)
      if (_midtownCard(source, card, today) case final Event event) event,
  ];
}

Event? _midtownCard(Source source, Element card, DateTime today) {
  final title = _text(card, '.eventColl-eventInfo');
  final date = _localDate(_text(card, '.eventColl-detail--date'), today);
  if (date == null) return null;
  final url =
      _href(card, '.eventColl-eventInfo a') ??
      _href(card, '.eventColl-statusBtn');
  final venue = switch ('$title $url'.toLowerCase()) {
    final s when s.contains('annex') => 'The Annex',
    final s when s.contains('domino') || s.contains('family-mystic') =>
      'Domino Room',
    _ => 'Midtown Ballroom',
  };
  return _event(
    source,
    title: title,
    venue: venue,
    date: date,
    href: url,
    ticketHref: _href(card, '.eventColl-statusBtn--buy'),
    start: _clock(date, _text(card, '.eventColl-detail--doors')),
    doorTime: true,
    status: _status(title),
    price: _price(_text(card, '.eventColl-detail--price')),
  );
}

List<Event> _tower(Source source, Document doc, DateTime today) {
  final cards = doc.querySelectorAll('.upcoming_events_list_item');
  if (cards.isEmpty) {
    throw const FormatException('Tower Theatre calendar markup unavailable');
  }
  final events = <Event>[];
  for (final card in cards) {
    final title = _text(card, '.events_card-heading');
    final link = _href(card, '.events_card-heading-link');
    final fields = card.querySelectorAll(
      '.date_and_time_wrapper .events_card-extract',
    );
    final fullDate = RegExp(r'-(\d{1,2})-(\d{1,2})-(\d{2})(?:-|$)')
        .firstMatch(link ?? '');
    final data = fullDate == null
        ? fields.firstOrNull?.text ?? ''
        : '${fullDate[1]}/${fullDate[2]}/${fullDate[3]}';
    final date = _localDate(data, today);
    if (date == null) continue;
    final hints = card
        .querySelectorAll('.events_category-cms-reference .w-dyn-item')
        .map((e) => e.text)
        .join(' ');
    final event = _event(
      source,
      title: title,
      venue: source.venue!,
      date: date,
      href: link,
      start: fields.length > 1 ? _clock(date, fields[1].text) : null,
      hint: hints,
      price: _price(_text(card, '.events_card-price')),
      status: _status(title),
    );
    if (event != null) events.add(event);
  }
  return events;
}

Future<List<Event>> _hayden(
  CalendarImporter importer,
  Source source,
  Document doc,
) async {
  final cards = doc.querySelectorAll('.event26_item');
  if (cards.isEmpty &&
      !doc
          .querySelectorAll('.w-dyn-empty')
          .any((el) => el.text.contains('No items'))) {
    throw const FormatException('Amphitheater calendar markup unavailable');
  }
  return _batches(cards, 3, (card) async {
    final title = _text(card, '.event26_title');
    final date = _localDate(_text(card, '.event_meta-tag'), importer.today);
    final link = _href(card, 'a[href^="/events/event/"]');
    if (date == null || link == null) return <Event>[];
    DateTime? start;
    String? ticket;
    String? price;
    try {
      final detail = html.parse(
        await importer.fetch(Uri.parse(source.url).resolve(link)),
      );
      final fields = tidy(detail.body?.text);
      final offers = _pageTickets(detail);
      ticket =
          offers.href ??
          detail
              .querySelector('a[href*="ticketmaster.com/event/"]')
              ?.attributes['href'];
      price = offers.price;
      final marker = RegExp(
        r'(?:show starts|show time|showtime|show)\s*:?\s*(\d{1,2}(?::\d{2})?\s*[ap]\.?m\.?)(?!\w)',
        caseSensitive: false,
      ).firstMatch(fields);
      start = marker == null ? null : _clock(date, marker[1]!);
    } on Exception {
      /* The listing provides the date independently. */
    }
    final event = _event(
      source,
      title: title,
      venue: source.venue!,
      date: date,
      href: link,
      ticketHref: ticket,
      price: price,
      start: start,
      status: _status(title),
    );
    return [?event];
  });
}

final _repeatingWeekdays = RegExp(
  r'\b(Mondays|Tuesdays|Wednesdays|Thursdays|Fridays|Saturdays|Sundays)(?:-(Mondays|Tuesdays|Wednesdays|Thursdays|Fridays|Saturdays|Sundays))?\b',
  caseSensitive: false,
);

final _recurringSchedule = RegExp(
  r'\b(daily|weekly|biweekly|monthly|every (?:day|week|month|weekday|weekend|monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b',
  caseSensitive: false,
);

Future<List<Event>> _weekly(
  CalendarImporter importer,
  Source source,
  Document first,
) async {
  final uri = Uri.parse(source.url);
  final events = <Event>[];
  var document = first;
  final visited = <Uri>{uri};
  while (true) {
    final cards = document.querySelectorAll('.fdn-event-search-text-block');
    if (cards.isEmpty) {
      throw const FormatException('Source Weekly calendar markup unavailable');
    }
    for (final card in cards) {
      final address = _text(
        card,
        '.fdn-event-teaser-location-block .fdn-inline-split-list span',
      );
      if (!_bend(address)) continue;
      final title = _text(card, '.fdn-teaser-headline a');
      final venue = _text(card, '.fdn-event-teaser-location');
      final href = _href(card, '.fdn-teaser-headline a');
      final times = _text(card, '.fdn-teaser-subheadline');
      final recurring =
          _repeatingWeekdays.hasMatch(times) ||
          _recurringSchedule.hasMatch(times);
      final kinds = _text(card, '.fdn-teaser-tag-link-block');
      for (final (date, start, end) in _weeklyDates(times, importer.today)) {
        final event = _event(
          source,
          title: title,
          venue: venue.isEmpty ? 'Bend' : venue,
          date: date,
          href: href,
          ticketHref: _href(card, 'a.fdn-teaser-ticket-link'),
          recurring: recurring,
          start: start,
          end: end,
          hint: kinds,
          publisherSummary: _text(card, '.fdn-teaser-description'),
          address: address,
          price: _price(_text(card, '.fdn-event-teaser-price')),
          status: _status(title),
        );
        if (event != null) events.add(event);
      }
    }
    final next = document
        .querySelectorAll('a.fdn-page-navigation-prev-next')
        .where((a) => tidy(a.text).toLowerCase() == 'next')
        .firstOrNull
        ?.attributes['href'];
    if (next == null) break;
    final url = uri.resolve(next);
    if (url.host != uri.host || !visited.add(url) || visited.length > 80) {
      throw const FormatException('Unexpected Source Weekly pagination');
    }
    document = html.parse(await importer.fetch(url));
  }
  return events;
}

Iterable<(DateTime, DateTime?, DateTime?)> _weeklyDates(
  String text,
  DateTime today,
) sync* {
  const weekdayPattern = r'(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)[a-z]*\.?';
  final normalized = text.replaceAll('–', '-').replaceAll('—', '-');
  final explicit = RegExp(
    '(?:$weekdayPattern,\\s*)?((?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\\.?\\s+\\d{1,2}(?:,? 20\\d{2})?)(?:,\\s*([^,]+))?',
    caseSensitive: false,
  );
  for (final match in explicit.allMatches(
    normalized.split('Continues through').first,
  )) {
    if (match.start >= 8 &&
        normalized
            .substring(match.start - 8, match.start)
            .toLowerCase()
            .contains('through')) {
      continue;
    }
    final day = _localDate(match[1]!, today);
    if (day == null || day.isBefore(today)) continue;
    yield* _sessions(day, match[2] ?? '');
  }
  final through = RegExp(
    r'(?:continues )?through (.+)',
    caseSensitive: false,
  ).firstMatch(normalized);
  final limit = through == null
      ? today.add(const Duration(days: 27))
      : _localDate(through[1]!, today);
  if (limit == null || limit.isBefore(today)) return;
  final names = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  final matches = _repeatingWeekdays.allMatches(normalized).toList();
  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    int weekday(String text) =>
        names.indexWhere((n) => '${n.toLowerCase()}s' == text.toLowerCase()) +
        1;
    final from = weekday(match[1]!);
    final to = match[2] == null ? from : weekday(match[2]!);
    final schedule = normalized.substring(
      match.end,
      i + 1 < matches.length ? matches[i + 1].start : normalized.length,
    );
    final hours = schedule
        .split(
          RegExp(
            r'(?: Continues |\band (?:Through|Mon\.|Tue\.|Wed\.|Thu\.|Fri\.|Sat\.|Sun\.))',
            caseSensitive: false,
          ),
        )
        .first;
    for (var day = today; !day.isAfter(limit); day = nextDay(day)) {
      final matchesDay = from <= to
          ? day.weekday >= from && day.weekday <= to
          : day.weekday >= from || day.weekday <= to;
      if (matchesDay) yield* _sessions(day, hours);
    }
  }
}

Iterable<(DateTime, DateTime?, DateTime?)> _sessions(
  DateTime day,
  String text,
) sync* {
  final parts = text.split('&');
  final defaultPeriod = _clockPattern.allMatches(text).firstOrNull?[3];
  for (final part in parts) {
    final range = part
        .trim()
        .replaceFirst(RegExp(r'^,\s*'), '')
        .split(RegExp(r'\s*(?:-|\bto\b)\s*'));
    DateTime? parse(String value) {
      return _clock(day, value) ??
          (defaultPeriod != null &&
                  RegExp(r'^\d{1,2}(?::\d\d)?$').hasMatch(value.trim())
              ? _clock(day, '$value ${defaultPeriod}m')
              : null);
    }

    var start = parse(range.first);
    var end = range.length > 1 ? parse(range[1]) : null;
    if (end != null && start != null && !end.isAfter(start)) {
      if (_clock(day, range.first) == null &&
          end.difference(start).inHours > -12) {
        start = start.subtract(const Duration(hours: 12));
      } else {
        final local = bendZoneDateTime(end);
        end = tz.TZDateTime(
          bendZone,
          day.year,
          day.month,
          day.day + 1,
          local.hour,
          local.minute,
        ).toUtc();
      }
    }
    yield (day, start, end);
  }
}

List<Event> _buzz(Source source, Document doc) {
  final cards = doc.querySelectorAll('li > a[href^="/events/"]');
  if (cards.isEmpty) {
    throw const FormatException('Bend Buzz calendar markup unavailable');
  }
  return [
    for (final card in cards)
      if (_buzzCard(source, card) case final Event event) event,
  ];
}

Event? _buzzCard(Source source, Element card) {
  final href = card.attributes['href'];
  final tag = RegExp(r'-(20\d\d-\d\d-\d\d)(?:[/-]|$)').firstMatch(href ?? '');
  final date = _isoDay(tag?[1]);
  if (date == null) return null;
  final place = _awayVenue(_text(card, 'p.text-small.text-muted'));
  if (place == null || place.isEmpty) return null;
  final title = _text(card, 'h3');
  final time = _text(card, 'span.text-h4');
  final endText = _text(card, 'p span.text-xs');
  final start = _clock(date, time);
  var end = _clock(date, endText);
  if (start != null && end != null && !end.isAfter(start)) {
    end = _clock(nextDay(date), endText);
  }
  return _event(
    source,
    title: title,
    venue: place,
    date: date,
    href: href,
    start: start,
    end: end,
    hint: _text(card, 'div p.text-xs.text-muted'),
    publisherSummary: _text(card, '.event-description'),
    allDay: time.toLowerCase() == 'all day',
    price: _price(_text(card, 'h3 + span')),
    status: _status(title),
  );
}

List<Event> _ticket(Source source, Document doc, DateTime today) {
  final cards = doc.querySelectorAll('.event-card');
  if (cards.isEmpty) {
    throw const FormatException('Bend Ticket calendar markup unavailable');
  }
  final events = <Event>[];
  for (final card in cards) {
    if (_normalized(_text(card, '.data-location-city')) != 'bend') continue;
    final title = _text(card, 'a[class*="font-bold"]');
    final venue = _text(
      card,
      '.data-location-address',
    ).replaceFirst(RegExp(r',\s*$'), '');
    final time = _text(card, 'div[class^="text-sm"]');
    final dates = time.split(RegExp(r'\s+to\s+', caseSensitive: false));
    final date = _localDate(dates.first, today);
    if (date == null) continue;
    final endDay = dates.length > 1 ? _localDate(dates[1], today) : null;
    final end = endDay == null ? null : _clock(endDay, dates[1]);
    final event = _event(
      source,
      title: title,
      venue: venue.isEmpty ? 'Bend' : venue,
      date: date,
      href: _href(card, 'a[class*="font-bold"]'),
      ticketHref: _href(card, 'a.event-card__tickets-btn'),
      start: _clock(date, dates.first),
      end: end,
      lastDate: end == null ? endDay : null,
      status: _status(title),
    );
    if (event != null) events.add(event);
  }
  return events;
}

List<Event> _squarespace(Source source, Document doc) {
  if (doc.querySelector('.eventlist') == null) {
    throw const FormatException('Venue calendar markup unavailable');
  }
  final events = <Event>[];
  for (final card in doc.querySelectorAll('article.eventlist-event')) {
    final anchor = card.querySelector('.eventlist-title-link');
    final google = card.querySelector(
      'a[href*="calendar/event"][href*="dates="]',
    );
    final dates = Uri.tryParse(google?.attributes['href'] ?? '')
        ?.queryParameters['dates']
        ?.split('/');
    final start = dates?.isNotEmpty == true
        ? DateTime.tryParse(dates!.first)
        : null;
    final end = dates?.length == 2 ? DateTime.tryParse(dates!.last) : null;
    final day = start == null
        ? _isoDay(card.querySelector('time')?.attributes['datetime'])
        : bendDate(start);
    final title = tidy(anchor?.text);
    final address = _text(card, '.eventlist-meta-address');
    if (address.contains('United States') && !_bend(address)) continue;
    final event = _event(
      source,
      title: title,
      venue: source.venue!,
      date: day,
      href: anchor?.attributes['href'],
      start: start,
      end: end,
      hint: _text(card, '.eventlist-cats'),
      address: address.isEmpty ? null : address,
      status: _status(title),
    );
    if (event != null) events.add(event);
  }
  return events;
}

List<Event> _parallel(Source source, Document doc, DateTime today) {
  final events = <Event>[];
  for (final row in doc.querySelectorAll('section.upcoming tr')) {
    final location = _text(row, '.event-location');
    if (!_bend(location)) continue;
    final title = _text(row, '.event-name .text');
    final date = _localDate(_text(row, '.date-long .date'), today);
    if (date == null) continue;
    final event = _event(
      source,
      title: title,
      venue: _beforeComma(location),
      date: date,
      href: _href(row, '.event-name a'),
      ticketHref: _href(row, '.event-tickets a'),
      start: _clock(date, _text(row, '.date-long .time')),
      status: _status(title),
    );
    if (event != null) events.add(event);
  }
  return events;
}

List<Event> _parks(Source source, Document doc) {
  if (doc.querySelector('.simcal-calendar') == null) {
    throw const FormatException('Parks calendar markup unavailable');
  }
  final events = <Event>[];
  for (final row in doc.querySelectorAll('.simcal-event[data-start]')) {
    final value = int.tryParse(row.attributes['data-start'] ?? '');
    final address = _text(row, '.simcal-event-start-location');
    if (value == null || !_bend(address)) continue;
    final start = DateTime.fromMillisecondsSinceEpoch(
      value * 1000,
      isUtc: true,
    );
    final title = _text(row, '.simcal-event-title');
    final event = _event(
      source,
      title: title,
      venue: _beforeComma(address),
      date: bendDate(start),
      href: _href(row, '.simcal-event-details a'),
      start: start,
      address: address,
      hint: 'community',
      status: _status(title),
    );
    if (event != null) events.add(event);
  }
  return events;
}

List<Event> _ics(Source source, String content, DateTime today) {
  final events = <Event>[];
  final unfolded = content.replaceAll(RegExp(r'\r?\n[ \t]'), '');
  for (final data in unfolded.split('BEGIN:VEVENT').skip(1)) {
    final fields = <String, String>{};
    for (final line in data.split('END:VEVENT').first.split(RegExp(r'\r?\n'))) {
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final name = line.substring(0, colon).split(';').first;
      fields[name] = line
          .substring(colon + 1)
          .replaceAll(r'\,', ',')
          .replaceAll(r'\;', ';')
          .replaceAll(r'\n', ' ');
    }
    final address = fields['LOCATION'] ?? '';
    if (address.isNotEmpty && !_bend(address)) continue;
    if (address.isEmpty && source.id != 'city') continue;
    final start = fields['DTSTART'];
    final finish = fields['DTEND'];
    final allDay = start?.length == 8;
    DateTime? parse(String? value) {
      if (value == null) return null;
      final date = DateTime.tryParse(value);
      return date == null
          ? null
          : date.isUtc
          ? date
          : tz.TZDateTime(
              bendZone,
              date.year,
              date.month,
              date.day,
              date.hour,
              date.minute,
            ).toUtc();
    }

    final when = parse(start);
    final end = parse(finish);
    if (when == null) continue;
    final day = bendDate(when);
    if ((end == null ? day : bendDate(end)).isBefore(today)) continue;
    final title = fields['SUMMARY'] ?? '';
    final event = _event(
      source,
      title: title,
      venue: address.isEmpty ? 'City of Bend' : _beforeComma(address),
      date: day,
      href: fields['URL'],
      start: allDay ? null : when,
      end: allDay ? null : end,
      lastDate: allDay && end != null
          ? bendDate(end).subtract(const Duration(days: 1))
          : null,
      allDay: allDay,
      address: address.isEmpty ? null : address,
      hint: fields['CATEGORIES'] ?? 'community',
      recurring:
          fields.containsKey('RRULE') ||
          fields.containsKey('RDATE') ||
          fields.containsKey('RECURRENCE-ID'),
      status: _status('${fields['STATUS'] ?? ''} $title'),
    );
    if (event != null) events.add(event);
  }
  return events;
}

Future<List<Event>> _library(CalendarImporter importer, Source source) async {
  final uri = Uri.https('dpl.libnet.info', '/eeventcaldata', {
    'event_type': '0',
    'req': jsonEncode({
      'private': false,
      'date': DateFormat('MM/dd/yyyy').format(importer.today),
      'search': '',
      'locations': [],
      'days': 100,
      'ages': [],
      'types': [],
    }),
  });
  final data = jsonDecode(await importer.fetch(uri)) as List;
  final events = <Event>[];
  for (final item in data.cast<Json>()) {
    final branch = (item['library'] ?? '').toString();
    final location = (item['location'] ?? '').toString();
    final venueName = (item['venue_name'] ?? '').toString();
    if (!_bend('$branch $location $venueName') &&
        !RegExp(
          r'\b(east bend|downtown bend|central library|deschutes public library central)\b',
          caseSensitive: false,
        ).hasMatch('$branch $location $venueName')) {
      continue;
    }
    final title = tidy(item['title']?.toString());
    final allDay = item['start_time'] == 'All Day';
    final start = _isoInstant(item['event_start']);
    final event = _event(
      source,
      title: title,
      venue: venueName.isNotEmpty ? venueName : branch,
      date: _isoDay(item['event_start']),
      href: Uri.parse('https://dpl.libnet.info/')
          .resolve(item['url']?.toString() ?? 'event/${item['id']}')
          .toString(),
      start: allDay ? null : start,
      end: allDay ? null : _isoInstant(item['event_end']),
      allDay: allDay,
      hint: 'library ${item['tagsArray']}',
      status: _status('${item['status']} $title'),
    );
    if (event != null) events.add(event);
  }
  return events;
}

List<Event> _beertown(Source source, Document doc, DateTime today) {
  final text = tidy(doc.body?.text).toLowerCase();
  if (!text.contains('beertown comedy open mic') || !text.contains('mondays')) {
    throw const FormatException('Open mic schedule unavailable');
  }
  final events = <Event>[];
  for (
    var day = today;
    day.isBefore(today.add(const Duration(days: 28)));
    day = nextDay(day)
  ) {
    final atSilverMoon =
        day.weekday == DateTime.monday && text.contains('monday');
    final atCraft =
        day.weekday == DateTime.wednesday &&
        RegExp(r'every wednesday|wednesday night|wednesdays').hasMatch(text);
    if (!atSilverMoon && !atCraft) continue;
    final event = _event(
      source,
      title: 'Beertown Comedy Open Mic',
      recurring: true,
      date: day,
      href: source.url,
      venue: atSilverMoon ? 'Silver Moon Brewing' : 'Craft Kitchen & Brewery',
      start: _clock(day, atSilverMoon ? '7 PM' : '7:30 PM'),
      price: text.contains('free to watch') ? 'Free' : null,
    );
    if (event != null) events.add(event);
  }
  return events;
}

Future<List<Event>> _commonwealth(
  CalendarImporter importer,
  Source source,
  Document doc,
) async {
  final uri = Uri.parse(source.url);
  final cards = [...doc.querySelectorAll('.ife_event')];
  if (cards.isEmpty) {
    throw const FormatException('Commonwealth calendar markup unavailable');
  }
  final recent = cards.where((card) {
    final date = _localDate(
      '${_text(card, '.event_date .month')} ${_text(card, '.event_date .date')}',
      importer.today,
    );
    return date != null &&
        !date.isBefore(importer.today) &&
        date.difference(importer.today).inDays <= 180;
  });
  return _batches(recent.toList(), 3, (card) async {
    final title = _text(card, '.event_title');
    final url = _href(card, '.event_desc a');
    final date = _localDate(
      '${_text(card, '.event_date .month')} ${_text(card, '.event_date .date')}',
      importer.today,
    );
    if (date == null || url == null) return <Event>[];
    DateTime? start;
    DateTime? end;
    String? summary;
    try {
      final detail = html.parse(await importer.fetch(uri.resolve(url)));
      final structured = schemaEvents(source, detail);
      if (structured.isNotEmpty) return structured;
      final fields = detail.querySelector(
        '.ife_event_details, .event_details, main',
      );
      if (fields != null) {
        start = _clock(
          date,
          _text(fields, '.event_time, .start_time, .event_start_time'),
        );
        final details = fields.querySelector('.ife_eventmeta .details');
        final timeLabel = details
            ?.querySelectorAll('strong')
            .where((label) => tidy(label.text).toLowerCase() == 'time:')
            .firstOrNull;
        final times = timeLabel?.nextElementSibling?.text.split(
          RegExp(r'\s*[-–]\s*'),
        );
        start ??= _clock(date, times?.firstOrNull ?? '');
        end = _clock(date, times?.skip(1).firstOrNull ?? '');
        if (end != null && start != null && end.isBefore(start)) {
          end = _clock(nextDay(date), times?.skip(1).firstOrNull ?? '');
        }
        summary = fields
            .querySelector('.page-content')
            ?.children
            .where((child) => child.localName == 'p')
            .map((paragraph) => tidy(paragraph.text))
            .join(' ');
      }
    } on Exception {
      /* Calendar still confirms the date. */
    }
    final event = _event(
      source,
      title: title,
      venue: source.venue!,
      date: date,
      href: url,
      start: start,
      end: end,
      publisherSummary: summary,
      status: _status(title),
    );
    return [?event];
  });
}

Future<List<Event>> _humore(
  CalendarImporter importer,
  Source source,
  Document doc,
  DateTime today,
) async {
  final cards = doc.querySelectorAll('a[href][class*="biglink"]');
  if (cards.isEmpty) {
    throw const FormatException('Comedy promoter calendar markup unavailable');
  }
  final urls = cards
      .where((card) {
        final date = _localDate(_text(card, '.itemName'), today);
        final text = tidy(card.text).toLowerCase();
        return date != null &&
            !date.isBefore(today) &&
            date.difference(today).inDays < 95 &&
            RegExp(r'comedy|comedian|stand-up').hasMatch(text);
      })
      .map((card) => Uri.parse(source.url).resolve(card.attributes['href']!))
      .toSet();
  return _batches(urls.toList(), 3, (url) async {
    try {
      return schemaEvents(source, html.parse(await importer.fetch(url)));
    } on Exception {
      return <Event>[];
    }
  });
}

List<Event> _bands(Source source, Document doc, DateTime today) {
  final cards = doc.querySelectorAll('.public-show-panel');
  if (cards.isEmpty) {
    throw const FormatException('Music calendar markup unavailable');
  }
  final events = <Event>[];
  for (final card in cards) {
    final fields = card.querySelectorAll('.show-panel-info dd');
    if (fields.length < 2) continue;
    final when = tidy(fields[0].text);
    final venue = tidy(fields[1].text);
    if (RegExp(
      r'\b(Redmond|Sisters|Sunriver|La Pine|Prineville|Madras)\b',
      caseSensitive: false,
    ).hasMatch(venue)) {
      continue;
    }
    if (RegExp(
      r'\b(Silverleaf|The Suttle Lodge|High Desert Music Hall|Faith Hope|Blacksmith Public House|General Duffy)\b',
      caseSensitive: false,
    ).hasMatch(venue)) {
      continue;
    }
    final date = _localDate(when, today);
    if (date == null) continue;
    final anchor = card
        .querySelectorAll('.show-panel-websites a')
        .where((a) => a.text.contains('View show source'))
        .firstOrNull;
    final event = _event(
      source,
      title: _text(card, 'h2'),
      venue: venue,
      date: date,
      href: anchor?.attributes['href'],
      start: _clock(date, when),
    );
    if (event != null) events.add(event);
  }
  return events;
}

Future<List<R>> _batches<T, R>(
  List<T> items,
  int size,
  Future<List<R>> Function(T) read,
) async {
  final results = <R>[];
  for (var i = 0; i < items.length; i += size) {
    final batch = await Future.wait(items.skip(i).take(size).map(read));
    results.addAll(batch.expand((list) => list));
  }
  return results;
}

typedef _PublishedTickets = ({String? href, String? price});

_PublishedTickets _publishedTickets(Object? values) {
  final offers = (values is List ? values : [values])
      .whereType<Json>()
      .toList();
  final active = offers.where((offer) {
    final availability = offer['availability']?.toString().toLowerCase() ?? '';
    return !availability.endsWith('soldout') &&
        !availability.endsWith('outofstock');
  }).toList();
  final published = active.isNotEmpty ? active : offers;
  final href = published
      .map((offer) => offer['url'])
      .whereType<String>()
      .firstOrNull;

  final prices =
      published
          .expand((offer) {
            final currency = offer['priceCurrency']?.toString().toUpperCase();
            if (currency != null && currency != 'USD') return const <num>[];
            return [offer['price'], offer['lowPrice'], offer['highPrice']]
                .map((price) => num.tryParse(price?.toString() ?? ''))
                .whereType<num>()
                .where((price) => price.isFinite && price >= 0);
          })
          .toSet()
          .toList()
        ..sort();
  if (prices.isEmpty) return (href: href, price: null);
  final amount = prices.first;
  if (prices.length == 1 && amount == 0) return (href: href, price: 'Free');
  String display(num price) => NumberFormat.currency(
    locale: 'en_US',
    symbol: '\$',
    decimalDigits: price == price.roundToDouble() ? 0 : 2,
  ).format(price);
  final price = prices.length == 1
      ? display(amount)
      : amount == 0
      ? 'Free or up to ${display(prices.last)}'
      : 'From ${display(amount)}';
  return (href: href, price: price);
}

_PublishedTickets _pageTickets(Document page) {
  for (final script in page.querySelectorAll(
    'script[type="application/ld+json"]',
  )) {
    try {
      for (final event in _schemaNodes(jsonDecode(script.text))) {
        final tickets = _publishedTickets(event['offers']);
        if (tickets.href != null || tickets.price != null) return tickets;
      }
    } on FormatException {
      continue;
    }
  }
  return (href: null, price: null);
}

Future<List<Event>> _resolveTickets(
  CalendarImporter importer,
  List<Event> events,
) {
  final pages = <Uri, Future<_PublishedTickets>>{};
  return _batches(events, 6, (event) async {
    final host = event.url.host.replaceFirst('www.', '');
    final needBoxOffice =
        event.ticketUrl == null &&
        host == 'towertheatre.org' &&
        event.url.path.startsWith('/event/');
    if (!needBoxOffice && (event.price != null || event.ticketUrl == null)) {
      return [event];
    }
    final infoPage = needBoxOffice || host == 'bendticket.com'
        ? event.url
        : event.ticketUrl!;
    final seller = infoPage.host.replaceFirst('www.', '');
    if (!const {
      'towertheatre.org',
      'bendticket.com',
      'bendticket.ticketsauce.com',
      'eventbrite.com',
      'tixr.com',
      'zeffy.com',
      'ticketmaster.com',
      'parallel44presents.com',
    }.contains(seller)) {
      return [event];
    }

    final published = await pages.putIfAbsent(infoPage, () async {
      try {
        final page = html.parse(await importer.fetch(infoPage));
        return _pageTickets(page);
      } on Exception {
        return (href: null, price: null);
      }
    });
    final price = event.price ?? published.price;
    final ticket = _ticketLink(infoPage, published.href) ?? event.ticketUrl;
    if (price == event.price && ticket == event.ticketUrl) return [event];
    return [
      Event.fromJson({
        ...event.toJson(),
        'price': ?price,
        if (ticket != null) 'ticketUrl': ticket.toString(),
        'admission': _admission(price),
      }),
    ];
  });
}
