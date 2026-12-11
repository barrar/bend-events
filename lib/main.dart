import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_10y.dart' as tz;
import 'package:web/web.dart' as web;

import 'events.dart';
import 'venues.dart';

const _pine = Color(0xff203e34);
const _paper = Color(0xfff6f5ef);
const _ink = Color(0xff21352f);
const _muted = Color(0xff5e6b61);
const _line = Color(0xffdedfd3);
const _mint = Color(0xffdde8d9);
const _clay = Color(0xffedb387);

void main() {
  setUrlStrategy(null);
  tz.initializeTimeZones();
  runApp(const BendEventsApp());
}

class BendEventsApp extends StatelessWidget {
  const BendEventsApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Bend Events',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: _pine).copyWith(
        primary: _pine,
        onSurface: _ink,
        surface: Colors.white,
        outline: _line,
        secondaryContainer: _mint,
      ),
      scaffoldBackgroundColor: _paper,
      fontFamily: 'DM Sans',
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _line),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 12,
        ),
      ),
    ),
    home: const _CalendarPage(),
  );
}

class _CalendarPage extends StatefulWidget {
  const _CalendarPage();

  @override
  State<_CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<_CalendarPage>
    with WidgetsBindingObserver {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late final JSFunction _popState;
  late Timer _clock;
  Feed? _feed;
  bool _loading = true;
  bool _failed = false;
  DateTime _today = bendDate(DateTime.now());
  DateTimeRange<DateTime>? _dateRange;
  String _category = 'All events';
  Set<String> _selectedVenues = {};
  VenueSize? _minimumVenueSize;
  String _admission = 'Any price';
  bool _hideRecurring = false;
  bool _showEveryday = false;
  final _client = http.Client();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restore();
    _popState = ((web.Event _) => setState(_restore)).toJS;
    web.window.addEventListener('popstate', _popState);
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _updateDate());
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    web.window.removeEventListener('popstate', _popState);
    _clock.cancel();
    _search.dispose();
    _scroll.dispose();
    _client.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _updateDate();
  }

  void _updateDate() {
    final date = bendDate(DateTime.now());
    if (date != _today) {
      setState(() {
        _today = date;
        if (_dateRange?.end.isBefore(_today) ?? false) _dateRange = null;
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final response = await _client
          .get(Uri.base.resolve(feedPath))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) {
        throw const FormatException('Feed unavailable');
      }
      final data = Feed.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
      if (!mounted) return;
      setState(() {
        _feed = data;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  void _restore() {
    final query = Uri.base.queryParameters;
    final from = DateTime.tryParse(query['from'] ?? query['date'] ?? '')
        ?.toUtcDate();
    final through = DateTime.tryParse(query['through'] ?? query['date'] ?? '')
        ?.toUtcDate();
    _dateRange =
        from != null &&
            through != null &&
            !through.isBefore(from) &&
            !through.isBefore(_today)
        ? DateTimeRange(start: from, end: through)
        : null;
    _search.text = query['q'] ?? '';
    final category = query['category'];
    _category = categories.contains(category) ? category! : 'All events';
    _selectedVenues = {
      for (final value in Uri.base.queryParametersAll['venue'] ?? const [])
        ?listedVenue(value),
    };
    _minimumVenueSize = VenueSize.values.asNameMap()[query['minVenueSize']];
    final price = query['price'];
    _admission = ['Free', 'Paid', 'Unknown'].contains(price)
        ? price!
        : 'Any price';
    _hideRecurring = query['hideRecurring'] == '1';
    _showEveryday = query['showEveryday'] == '1';
  }

  void _change(VoidCallback update, {bool replace = false}) {
    setState(update);
    final query = <String, dynamic>{
      if (_dateRange case final range?) ...{
        'from': dayKey(range.start),
        'through': dayKey(range.end),
      },
      if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
      if (_category != 'All events') 'category': _category,
      if (_selectedVenues.isNotEmpty) 'venue': _selectedVenues.toList()..sort(),
      if (_minimumVenueSize case final size?) 'minVenueSize': size.name,
      if (_admission != 'Any price') 'price': _admission,
      if (_hideRecurring) 'hideRecurring': '1',
      if (_showEveryday) 'showEveryday': '1',
    };
    final url = Uri(
      path: Uri.base.path,
      queryParameters: query.isEmpty ? null : query,
    ).toString();
    if (replace) {
      web.window.history.replaceState(null, '', url);
    } else {
      web.window.history.pushState(null, '', url);
    }
  }

  void _clear() => _change(() {
    _search.clear();
    _category = 'All events';
    _selectedVenues = {};
    _minimumVenueSize = null;
    _admission = 'Any price';
    _dateRange = null;
    _hideRecurring = false;
    _showEveryday = false;
  });

  List<Event> _filtered({bool includeEveryday = false}) {
    final search = _search.text.trim().toLowerCase();
    final venueKeys = _selectedVenues.map(venueIdentity).toSet();
    return (_feed?.events ?? const <Event>[])
        .where(
          (event) =>
              event.occursBetween(_firstDay, _dateRange?.end) &&
              (!_hideRecurring || !event.recurring) &&
              (_showEveryday ||
                  includeEveryday ||
                  !event.routineOrPromotional) &&
              (_category == 'All events' ||
                  event.categories.contains(_category)) &&
              (venueKeys.isEmpty ||
                  venueKeys.contains(venueIdentity(event.venue))) &&
              meetsVenueMinimum(event.venue, _minimumVenueSize) &&
              (_admission == 'Any price' || event.admission == _admission) &&
              (search.isEmpty ||
                  '${event.title} ${event.venue}'.toLowerCase().contains(
                    search,
                  )),
        )
        .toList();
  }

  Future<void> _pickVenues() async {
    final choices = rankedVenues(
      _feed?.events ?? const [],
      today: _today,
      selected: _selectedVenues,
    );
    final selected = await showDialog<Set<String>>(
      context: context,
      builder: (context) => _VenuePicker(choices, _selectedVenues),
    );
    if (mounted && selected != null) {
      _change(() => _selectedVenues = selected);
    }
  }

  DateTime get _firstDay {
    final start = _dateRange?.start;
    return start != null && start.isAfter(_today) ? start : _today;
  }

  Future<void> _pickDateRange() async {
    final last = _feed?.lastDay(_today) ?? nextDay(_today);
    final rangeEnd = _dateRange?.end;
    final initial = rangeEnd != null && !_firstDay.isAfter(last)
        ? DateTimeRange(
            start: _firstDay,
            end: rangeEnd.isAfter(last) ? last : rangeEnd,
          )
        : null;
    final selected = await showDateRangePicker(
      context: context,
      initialDateRange: initial,
      firstDate: _today,
      lastDate: last,
      currentDate: _today,
      helpText: 'Pick a date range',
    );
    if (!mounted || selected == null) return;
    _change(
      () => _dateRange = DateTimeRange(
        start: selected.start.toUtcDate(),
        end: selected.end.toUtcDate(),
      ),
    );
  }

  String _rangeLabel(DateTimeRange<DateTime> range) {
    final format =
        range.start.year == _today.year && range.end.year == _today.year
        ? DateFormat.MMMd()
        : DateFormat.yMMMd();
    final start = format.format(range.start);
    return range.start == range.end
        ? start
        : '$start – ${format.format(range.end)}';
  }

  void _open(Uri uri) {
    if (uri.scheme == 'https' || uri.scheme == 'http') {
      web.window.open(uri.toString(), '_blank', 'noopener,noreferrer');
    }
  }

  void _sources() {
    final feed = _feed;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Calendar sources'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Listings cover public events in Bend and at venues with a Bend address. Visit the publisher for the latest details.',
                ),
                if (feed != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Last published ${DateFormat('MMM d, h:mm a').format(_local(feed.updatedAt))} Pacific',
                  ),
                  const SizedBox(height: 12),
                  for (final source in feed.sources)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(source['name'] as String),
                      subtitle: Text(switch (source['status']) {
                        'current' => '${source['count']} upcoming listings',
                        'stale' => 'Last available listings',
                        'reference' => 'Publisher calendar',
                        _ => 'Temporarily unavailable',
                      }),
                      trailing: const Icon(Icons.north_east_rounded, size: 17),
                      onTap: () => _open(Uri.parse(source['url'] as String)),
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _eventDetails(Event event, DateTime day) {
    final ticket = event.availableTickets;
    final price = event.priceLabel;
    showDialog<void>(
      context: context,
      builder: (context) => SelectionArea(
        child: AlertDialog(
          title: Text(event.title),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(DateFormat('EEEE, MMMM d, y').format(day)),
                  Text(
                    '${event.doorTime && day == event.date ? 'Doors at ' : ''}${event.timeLabel(day)}',
                  ),
                  const SizedBox(height: 14),
                  Text(
                    event.venue,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  if (event.address != null) Text(event.address!),
                  if (event.genre != null) Text(event.genre!),
                  if (price != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        price,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  if (event.status != 'Scheduled')
                    Text(
                      event.status,
                      style: const TextStyle(color: Color(0xff9c3b23)),
                    ),
                  for (final url
                      in event.sourceUrls
                          .where((url) => url != event.url && url != ticket)
                          .take(5))
                    TextButton(
                      onPressed: () => _open(url),
                      child: Text(url.host.replaceFirst('www.', '')),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            if (ticket == null)
              FilledButton.icon(
                onPressed: () => _open(event.url),
                icon: const Icon(Icons.north_east_rounded, size: 16),
                label: const Text('Original listing'),
              )
            else ...[
              if (ticket != event.url)
                TextButton(
                  onPressed: () => _open(event.url),
                  child: const Text('Original listing'),
                ),
              FilledButton.icon(
                onPressed: () => _open(ticket),
                icon: const Icon(Icons.north_east_rounded, size: 16),
                label: Text(event.ticketLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  DateTime _local(DateTime time) => bendZoneDateTime(time);

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 650;
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final gutter = narrow ? 17.0 : 34.0;
    final found = _filtered();
    final canShowEveryday =
        found.isEmpty &&
        !_showEveryday &&
        _filtered(includeEveryday: true).isNotEmpty;
    final feed = _feed;
    final days = groupEventDays(
      found,
      firstDay: _firstDay,
      lastDay: _dateRange?.end,
    );
    final filtersActive =
        _category != 'All events' ||
        _selectedVenues.isNotEmpty ||
        _minimumVenueSize != null ||
        _admission != 'Any price' ||
        _dateRange != null ||
        _hideRecurring ||
        _showEveryday ||
        _search.text.trim().isNotEmpty;
    final hasDelayedSources =
        feed?.sources.any(
          (s) => s['status'] == 'stale' || s['status'] == 'unavailable',
        ) ??
        false;

    return Scaffold(
      body: Scrollbar(
        controller: _scroll,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            SliverToBoxAdapter(child: _topBar(gutter, narrow)),
            SliverToBoxAdapter(
              child: _width(
                gutter,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _hero(narrow),
                    const SizedBox(height: 24),
                    _controls(filtersActive),
                    const SizedBox(height: 25),
                    if (hasDelayedSources ||
                        (feed != null &&
                            DateTime.now().difference(feed.updatedAt).inHours >=
                                12))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline,
                              size: 17,
                              color: _muted,
                            ),
                            const SizedBox(width: 7),
                            const Expanded(
                              child: Text(
                                'Some calendars may be out of date.',
                                style: TextStyle(color: _muted),
                              ),
                            ),
                            TextButton(
                              onPressed: _sources,
                              child: const Text('Sources'),
                            ),
                          ],
                        ),
                      ),
                    _listHeading(narrow, found.length),
                  ],
                ),
              ),
            ),
            if (_loading)
              SliverToBoxAdapter(
                child: _width(
                  gutter,
                  const Padding(
                    padding: EdgeInsets.all(36),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
              )
            else if (_failed && feed == null)
              SliverToBoxAdapter(
                child: _width(
                  gutter,
                  _message(
                    'The calendar couldn’t load.',
                    'Try loading the events again.',
                    'Retry',
                    _load,
                  ),
                ),
              )
            else if (found.isEmpty)
              SliverToBoxAdapter(
                child: _width(
                  gutter,
                  _message(
                    filtersActive || canShowEveryday
                        ? 'No matching events'
                        : 'No events listed',
                    canShowEveryday
                        ? 'Everyday listings are available for these filters.'
                        : filtersActive
                        ? 'Try another search or clear the filters.'
                        : 'Check the source calendars for listings.',
                    canShowEveryday
                        ? 'Show everyday listings'
                        : filtersActive
                        ? 'Clear filters'
                        : 'Calendar sources',
                    canShowEveryday
                        ? () => _change(() => _showEveryday = true)
                        : filtersActive
                        ? _clear
                        : _sources,
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: days.length,
                itemBuilder: (context, index) {
                  final day = days[index];
                  return _width(
                    gutter,
                    _daySection(day.key, day.value, wide, narrow),
                  );
                },
              ),
            SliverToBoxAdapter(child: _width(gutter, _footer(feed))),
          ],
        ),
      ),
    );
  }

  Widget _width(double gutter, Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1190),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: child,
      ),
    ),
  );

  Widget _topBar(double gutter, bool narrow) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _line)),
    ),
    child: _width(
      gutter,
      SizedBox(
        height: narrow ? 64 : 72,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _pine,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.landscape_outlined,
                size: 27,
                color: _paper,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Bend Events',
                style: TextStyle(
                  fontFamily: 'Bricolage Grotesque',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _sources,
              icon: const Icon(Icons.layers_outlined, size: 18),
              label: const Text('Sources'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _hero(bool narrow) => Padding(
    padding: EdgeInsets.only(top: narrow ? 18 : 25),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          const Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _ContourPainter()),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? 22 : 38,
              vertical: narrow ? 25 : 32,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.place_outlined, size: 16, color: _clay),
                    SizedBox(width: 5),
                    Text(
                      'BEND, OREGON',
                      style: TextStyle(
                        color: _clay,
                        fontSize: 11,
                        letterSpacing: 2.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Semantics(
                  header: true,
                  child: Text(
                    'What’s on in Bend',
                    style: TextStyle(
                      fontFamily: 'Bricolage Grotesque',
                      fontVariations: const [FontVariation.weight(710)],
                      fontWeight: FontWeight.w700,
                      fontSize: narrow ? 37 : 58,
                      color: _paper,
                      height: 1.04,
                      letterSpacing: narrow ? -1.6 : -2.3,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Live music, comedy, and events around town.',
                  style: TextStyle(fontSize: 16, color: Color(0xffe1ecdf)),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _controls(bool filtersActive) {
    final range = _dateRange;
    final venueCount = _selectedVenues.length;
    final venueName = switch (venueCount) {
      0 => 'All venues',
      1 => _selectedVenues.first,
      _ => '$venueCount selected',
    };
    final search = TextField(
      controller: _search,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search events or venues',
        prefixIcon: const Icon(Icons.search_rounded, size: 22, color: _pine),
        fillColor: const Color(0xfff7f8f3),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => _change(_search.clear, replace: true),
              ),
      ),
      onChanged: (_) => _change(() {}, replace: true),
    );
    final dateControl = _filterField(
      label: 'Dates',
      value: range == null ? 'Any date' : _rangeLabel(range),
      icon: Icons.calendar_month_outlined,
      active: range != null,
      onPressed: _pickDateRange,
      onClear: range == null ? null : () => _change(() => _dateRange = null),
    );
    final venueControl = _filterField(
      label: 'Venues',
      value: venueName,
      icon: Icons.place_outlined,
      active: venueCount > 0,
      onPressed: _pickVenues,
    );
    final admission = PopupMenuButton<String>(
      tooltip: 'Filter by price',
      onSelected: (value) => _change(() => _admission = value),
      itemBuilder: (context) => [
        for (final label in ['Any price', 'Free', 'Paid', 'Unknown'])
          CheckedPopupMenuItem(
            value: label,
            checked: label == _admission,
            child: Text(label == 'Unknown' ? 'Price unknown' : label),
          ),
      ],
      child: _filterField(
        label: 'Price',
        value: _admission == 'Unknown' ? 'Price unknown' : _admission,
        icon: Icons.local_offer_outlined,
        active: _admission != 'Any price',
      ),
    );
    const sizes = {
      'any': 'Any size',
      'small': 'Small or larger',
      'medium': 'Medium or larger',
      'large': 'Large only',
    };
    final sizeSelection = _minimumVenueSize?.name ?? 'any';
    final venueSizeControl = PopupMenuButton<String>(
      tooltip: 'Filter by estimated venue size',
      onSelected: (value) => _change(
        () => _minimumVenueSize = VenueSize.values.asNameMap()[value],
      ),
      itemBuilder: (context) => [
        for (final option in sizes.entries)
          CheckedPopupMenuItem(
            value: option.key,
            checked: option.key == sizeSelection,
            child: Text(option.value),
          ),
      ],
      child: _filterField(
        label: 'Minimum venue size',
        value: sizes[sizeSelection]!,
        icon: Icons.groups_outlined,
        active: _minimumVenueSize != null,
      ),
    );
    Widget selectorRow(List<Widget> controls) => Row(
      children: [
        for (final (index, control) in controls.indexed) ...[
          if (index > 0) const SizedBox(width: 7),
          Expanded(child: control),
        ],
      ],
    );
    final selectors = [dateControl, venueControl, venueSizeControl, admission];

    return Container(
      padding: const EdgeInsets.fromLTRB(17, 12, 17, 13),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.tune_rounded, size: 19, color: _pine),
              const SizedBox(width: 7),
              const Text(
                'Filters',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: _pine,
                ),
              ),
              const Spacer(),
              if (filtersActive)
                TextButton(
                  onPressed: _clear,
                  child: const Text('Clear filters'),
                )
              else
                const SizedBox(height: 36),
            ],
          ),
          const SizedBox(height: 7),
          LayoutBuilder(
            builder: (context, box) {
              if (box.maxWidth >= 1000) {
                return Row(
                  children: [
                    Expanded(flex: 3, child: search),
                    const SizedBox(width: 10),
                    Expanded(flex: 7, child: selectorRow(selectors)),
                  ],
                );
              }
              return Column(
                children: [
                  search,
                  const SizedBox(height: 9),
                  if (box.maxWidth >= 590)
                    selectorRow(selectors)
                  else ...[
                    selectorRow([dateControl, venueControl]),
                    const SizedBox(height: 7),
                    selectorRow([venueSizeControl, admission]),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            children: [
              for (final category in ['All events', ...categories.take(4)])
                ChoiceChip(
                  avatar: Icon(
                    category == 'All events'
                        ? Icons.apps_rounded
                        : _icon(category),
                    size: 17,
                  ),
                  label: Text(
                    category == 'All events' ? 'All categories' : category,
                  ),
                  selected: _category == category,
                  showCheckmark: false,
                  onSelected: (_) => _change(() => _category = category),
                ),
              PopupMenuButton<String>(
                tooltip: 'More categories',
                onSelected: (value) => _change(() => _category = value),
                itemBuilder: (context) => [
                  for (final category in categories.skip(4))
                    CheckedPopupMenuItem(
                      value: category,
                      checked: _category == category,
                      child: Text(category),
                    ),
                ],
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: categories.skip(4).contains(_category)
                        ? _mint
                        : Colors.white,
                    border: Border.all(color: _line),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        categories.skip(4).contains(_category)
                            ? _category
                            : 'More categories',
                      ),
                      const SizedBox(width: 3),
                      const Icon(Icons.keyboard_arrow_down, size: 17),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xfff1f5ec),
              borderRadius: BorderRadius.circular(11),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final everyday = SwitchListTile(
                  dense: true,
                  title: const Text('Show everyday listings'),
                  subtitle: const Text(
                    'Sports on TV, self-guided activities, and retail listings',
                  ),
                  value: _showEveryday,
                  onChanged: (selected) =>
                      _change(() => _showEveryday = selected),
                );
                final recurring = SwitchListTile(
                  dense: true,
                  title: const Text('Hide recurring events'),
                  value: _hideRecurring,
                  onChanged: (selected) =>
                      _change(() => _hideRecurring = selected),
                );
                if (box.maxWidth < 670) {
                  return Column(
                    children: [
                      everyday,
                      const Divider(height: 1, color: _line),
                      recurring,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: everyday),
                    Expanded(child: recurring),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterField({
    required String label,
    required String value,
    required IconData icon,
    required bool active,
    VoidCallback? onPressed,
    VoidCallback? onClear,
  }) {
    final border = BorderRadius.circular(10);
    final details = LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          if (box.maxWidth >= 100) ...[
            Icon(icon, size: 16, color: _pine),
            const SizedBox(width: 5),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: _muted),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: _pine,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Material(
      color: active ? const Color(0xffedf4e9) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: border,
        side: BorderSide(color: active ? const Color(0xffbacdb9) : _line),
      ),
      child: SizedBox(
        height: 51,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onPressed,
                borderRadius: border,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: details,
                ),
              ),
            ),
            if (onClear != null)
              IconButton(
                onPressed: onClear,
                tooltip: 'Clear date range',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close_rounded, size: 16, color: _muted),
              ),
          ],
        ),
      ),
    );
  }

  Widget _listHeading(bool narrow, int count) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Upcoming events',
            style: TextStyle(
              fontFamily: 'Bricolage Grotesque',
              fontWeight: FontWeight.w700,
              letterSpacing: -.6,
              fontSize: narrow ? 25 : 30,
            ),
          ),
        ),
        if (!_loading && !_failed)
          Text(
            '$count ${count == 1 ? 'event' : 'events'}',
            style: const TextStyle(fontSize: 13, color: _muted),
          ),
      ],
    ),
  );

  Widget _daySection(
    DateTime day,
    List<Event> entries,
    bool wide,
    bool narrow,
  ) {
    final heading = Semantics(
      header: true,
      child: Text(
        DateFormat('EEEE, MMM d').format(day),
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: _pine,
        ),
      ),
    );
    final cards = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: _line),
            _card(entries[i], day, narrow),
          ],
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14, top: 7),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 180,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: heading,
                  ),
                ),
                Expanded(child: cards),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [heading, const SizedBox(height: 8), cards],
            ),
    );
  }

  Widget _card(Event event, DateTime day, bool narrow) {
    final kind = event.categories.first;
    final ticket = event.availableTickets;
    final price = event.priceLabel;
    final ticketButton = ticket == null
        ? null
        : OutlinedButton.icon(
            onPressed: () => _open(ticket),
            icon: const Icon(Icons.north_east_rounded, size: 14),
            label: Text(event.ticketLabel),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              side: const BorderSide(color: Color(0xffbacdb9)),
              backgroundColor: const Color(0xfff3f7f0),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
    final tag = Container(
      decoration: BoxDecoration(
        color: _tag(kind),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      child: Text(
        event.genre ?? kind,
        style: const TextStyle(
          fontSize: 11,
          color: _ink,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _eventDetails(event, day),
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: 13,
            horizontal: narrow ? 9 : 16,
          ),
          child: Row(
            children: [
              SizedBox(
                width: narrow ? 67 : 104,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.timeLabel(day),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: narrow ? 12 : 14,
                      ),
                    ),
                    if (event.doorTime && day == event.date)
                      const Text(
                        'Doors',
                        style: TextStyle(color: _muted, fontSize: 10),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.title,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.venue,
                      style: const TextStyle(fontSize: 13, color: _muted),
                    ),
                    if (price != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          price,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (event.status != 'Scheduled')
                      Text(
                        event.status,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xff9c3b23),
                        ),
                      ),
                    if (narrow) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [tag, ?ticketButton],
                      ),
                    ],
                  ],
                ),
              ),
              if (!narrow) ...[
                const SizedBox(width: 12),
                tag,
                if (ticketButton != null) ...[
                  const SizedBox(width: 10),
                  ticketButton,
                ],
              ],
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                size: narrow ? 18 : 22,
                color: _muted,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String title, String text, String button, VoidCallback tap) =>
      Container(
        margin: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(text, style: const TextStyle(color: _muted)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: tap, child: Text(button)),
          ],
        ),
      );

  Widget _footer(Feed? feed) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 32),
    child: Column(
      children: [
        const Divider(color: _line),
        const SizedBox(height: 9),
        Wrap(
          spacing: 16,
          runSpacing: 0,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text(
              'Times shown in Pacific time.',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
            if (feed != null)
              Text(
                'Updated ${DateFormat('MMM d, h:mm a').format(_local(feed.updatedAt))}',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            TextButton(
              onPressed: _sources,
              child: const Text('Calendar sources'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _VenuePicker extends StatefulWidget {
  const _VenuePicker(this.venues, this.selected);

  final List<String> venues;
  final Set<String> selected;

  @override
  State<_VenuePicker> createState() => _VenuePickerState();
}

class _VenuePickerState extends State<_VenuePicker> {
  late final _selection = _initialSelection();
  String _search = '';

  Set<String> _initialSelection() {
    final keys = widget.selected.map(venueIdentity).toSet();
    return widget.venues
        .where((venue) => keys.contains(venueIdentity(venue)))
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    final matches = widget.venues
        .where((venue) => venueIdentity(venue).contains(_search))
        .toList();
    return AlertDialog(
      title: const Text('Filter by venue'),
      content: SizedBox(
        width: 440,
        height: math.min(390.0, MediaQuery.sizeOf(context).height * .48),
        child: Column(
          children: [
            TextField(
              decoration: const InputDecoration(
                labelText: 'Find a venue',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (value) =>
                  setState(() => _search = venueIdentity(value)),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('No matching venues'))
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final venue = matches[index];
                        return CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(venue),
                          value: _selection.contains(venue),
                          onChanged: (checked) => setState(() {
                            if (checked == true) {
                              _selection.add(venue);
                            } else {
                              _selection.remove(venue);
                            }
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _selection.isEmpty
              ? null
              : () => setState(_selection.clear),
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_selection),
          child: Text(
            _selection.isEmpty
                ? 'Show all venues'
                : 'Apply (${_selection.length})',
          ),
        ),
      ],
    );
  }
}

IconData _icon(String category) => switch (category) {
  'Live music' => Icons.music_note_rounded,
  'Comedy' => Icons.sentiment_very_satisfied_outlined,
  'Arts & culture' => Icons.palette_outlined,
  _ => Icons.people_outline_rounded,
};

Color _tag(String category) => switch (category) {
  'Live music' => const Color(0xffe7edda),
  'Comedy' => const Color(0xfff4e4da),
  'Arts & culture' => const Color(0xffeae4ef),
  'Community' => const Color(0xffe5ede8),
  'Outdoors' => const Color(0xffe1ecea),
  _ => const Color(0xffefeee5),
};

class _ContourPainter extends CustomPainter {
  const _ContourPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xff1c3b32), Color(0xff2b5042)],
        ).createShader(rect),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0x467eaa89);
    final span = math.min(size.width * .57, 660);
    for (var i = 0; i < 23; i++) {
      final level = i * 9.0;
      final path = Path();
      for (var x = 0.0; x < span + 12; x += 5) {
        final ratio = x / span;
        final fade = ratio.clamp(0.0, 1.0);
        final height =
            math.sin(ratio * 5.9 - i * .068) * (32 + 28 * fade) +
            math.sin(ratio * 13.0 + i * .14) * 13 * fade;
        final point = Offset(
          size.width - span + x + level * .16,
          size.height * .82 + height * fade - level,
        );
        if (x == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(path, line);
    }
  }

  @override
  bool shouldRepaint(_ContourPainter oldDelegate) => false;
}
