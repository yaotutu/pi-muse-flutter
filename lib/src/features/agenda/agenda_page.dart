import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'agenda_calendar.dart';
import 'agenda_calendar_view.dart';
import 'agenda_controller.dart';
import 'agenda_item_page.dart';
import 'agenda_list.dart';
import 'agenda_models.dart';

/// 日程页。筛选、视图和选中日期由连接内的日程控制器持有。
class AgendaPage extends StatefulWidget {
  const AgendaPage({
    super.key,
    required this.agenda,
    required this.keyboardVisible,
    required this.showCalendarPane,
  });

  final AgendaController agenda;
  final bool keyboardVisible;
  final bool showCalendarPane;

  @override
  State<AgendaPage> createState() => _AgendaPageState();
}

class _AgendaPageState extends State<AgendaPage> {
  final _search = TextEditingController();
  final _weekScroll = ScrollController();
  final _weekHeaders = <DateTime, GlobalKey>{};
  String? _opening;
  DateTime? _pendingWeekScroll;
  double _calendarDragStartX = 0;

  // 7 个日期列各预留 48dp，另加两侧留白。
  static const _calendarPaneWidth = 360.0;

  AgendaController get _agenda => widget.agenda;
  bool get _showCreate => !_agenda.searching && !widget.keyboardVisible;
  AgendaView get _layoutDefault =>
      widget.showCalendarPane ? AgendaView.month : AgendaView.week;

  @override
  void initState() {
    super.initState();
    _agenda.setDefaultView(_layoutDefault, refresh: false);
    _agenda.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_agenda.refresh());
      _openFocus();
    });
  }

  @override
  void didUpdateWidget(covariant AgendaPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showCalendarPane != widget.showCalendarPane) {
      _agenda.setDefaultView(_layoutDefault);
    }
  }

  @override
  void dispose() {
    _agenda.removeListener(_onChanged);
    _search.dispose();
    _weekScroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    _openFocus();
    if (!_agenda.searching && _search.text.isNotEmpty) _search.clear();
    final day = _pendingWeekScroll;
    if (day != null && !_agenda.loading) {
      _pendingWeekScroll = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || day != _agenda.selectedDay) return;
        final header = _weekHeaders[day]?.currentContext;
        if (header != null) {
          unawaited(
            Scrollable.ensureVisible(
              header,
              duration: const Duration(milliseconds: 220),
            ),
          );
        }
      });
    }
  }

  /// 聊天回执请求打开事项时，打开同一条记录。
  void _openFocus() {
    final id = _agenda.focusItemId;
    if (id == null || id == _opening) return;
    _opening = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final focusTime = _agenda.focusTime;
      _agenda.clearFocus();
      Navigator.of(context)
          .push<void>(
            MaterialPageRoute(
              builder: (_) => AgendaItemPage(
                agenda: _agenda,
                itemId: id,
                focusTime: focusTime,
              ),
            ),
          )
          .then((_) {
            if (mounted) setState(() => _opening = null);
          });
    });
  }

  void _openItem(AgendaItem item) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AgendaItemPage(agenda: _agenda, itemId: item.id),
      ),
    );
  }

  void _createItem() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AgendaItemPage(
          agenda: _agenda,
          initialScheduleDay: _agenda.showUndated ? null : _agenda.selectedDay,
        ),
      ),
    );
  }

  void _selectDay(DateTime date) {
    final changedWeek =
        date.isBefore(_agenda.visibleRange.start) ||
        !date.isBefore(_agenda.visibleRange.end);
    if (_agenda.view == AgendaView.week) {
      if (changedWeek && _weekScroll.hasClients) _weekScroll.jumpTo(0);
      _pendingWeekScroll = date;
    }
    _agenda.selectDay(date);
  }

  void _finishCalendarSwipe(DragEndDetails details) {
    final distance = details.globalPosition.dx - _calendarDragStartX;
    if (distance.abs() < 36) return;
    // 日视图的箭头逐日翻页，横滑按周移动并保留星期几。
    _selectDay(
      AgendaView.week.move(_agenda.selectedDay, distance < 0 ? 1 : -1),
    );
  }

  void _toggleSearch() {
    final next = !_agenda.searching;
    if (!next) {
      FocusManager.instance.primaryFocus?.unfocus();
      _search.clear();
    }
    _agenda.setSearching(next);
  }

  @override
  Widget build(BuildContext context) {
    final globalList = _agenda.searching || _agenda.showUndated;
    final range = _agenda.visibleRange;
    final days = globalList
        ? const <DateTime, List<AgendaDayItem>>{}
        : agendaDayItems(_agenda.items, range, _agenda.instanceZone);
    final canSwipeWeek = _agenda.view != AgendaView.month;
    final calendar = GestureDetector(
      excludeFromSemantics: true,
      onHorizontalDragDown: canSwipeWeek
          ? (details) => _calendarDragStartX = details.globalPosition.dx
          : null,
      onHorizontalDragEnd: canSwipeWeek ? _finishCalendarSwipe : null,
      child: AgendaCalendarView(
        view: _agenda.view,
        selectedDay: _agenda.selectedDay,
        today: _agenda.today,
        range: range,
        days: days,
        onDay: _selectDay,
      ),
    );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: globalList
            ? Text(_agenda.searching ? '搜索事项' : '未安排')
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SegmentedButton<AgendaView>(
                  segments: [
                    for (final mode in AgendaView.values)
                      ButtonSegment(
                        value: mode,
                        label: Text(mode.label),
                        tooltip: '${mode.label}视图',
                      ),
                  ],
                  selected: {_agenda.view},
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 12),
                    ),
                    minimumSize: WidgetStatePropertyAll(Size(52, 40)),
                  ),
                  onSelectionChanged: (value) => _agenda.setView(value.single),
                ),
              ),
        leading: _agenda.showUndated && !_agenda.searching
            ? BackButton(onPressed: () => _agenda.setShowUndated(false))
            : null,
        actions: [
          if (!globalList)
            TextButton(
              onPressed: () => _agenda.setShowUndated(true),
              child: const Text('未安排'),
            ),
          IconButton(
            tooltip: _agenda.searching ? '关闭搜索' : '搜索事项',
            icon: Icon(_agenda.searching ? Icons.search_off : Icons.search),
            onPressed: _toggleSearch,
          ),
        ],
      ),
      floatingActionButton: _showCreate
          ? FloatingActionButton.extended(
              heroTag: null,
              onPressed: _createItem,
              icon: const Icon(Icons.add),
              label: const Text('新建事项'),
            )
          : null,
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (globalList || widget.keyboardVisible) return _listPane(days);
            if (widget.showCalendarPane) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: _calendarPaneWidth,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: calendar,
                    ),
                  ),
                  VerticalDivider(
                    key: const Key('agenda-pane-divider'),
                    width: 1,
                    thickness: 1,
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                  Expanded(child: _listPane(days)),
                ],
              );
            }
            return Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(
                    // 给筛选和可下拉刷新的列表留空间，日历在自身高度内排完整。
                    maxHeight:
                        constraints.maxHeight -
                        (constraints.maxHeight / 3).clamp(0.0, 112.0),
                  ),
                  child: calendar,
                ),
                Expanded(child: _listPane(days)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _listPane(Map<DateTime, List<AgendaDayItem>> days) {
    final weekDays =
        _agenda.view == AgendaView.week &&
            !_agenda.searching &&
            !_agenda.showUndated
        ? agendaDays(_agenda.visibleRange).toList(growable: false)
        : const <DateTime>[];
    _weekHeaders.removeWhere((date, _) => !weekDays.contains(date));
    for (final day in weekDays) {
      _weekHeaders.putIfAbsent(day, GlobalKey.new);
    }
    final notice =
        _agenda.notice ?? (_agenda.items.isNotEmpty ? _agenda.error : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_agenda.searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SearchBar(
              controller: _search,
              autoFocus: true,
              textInputAction: TextInputAction.search,
              hintText: '搜索全部日期的事项',
              elevation: const WidgetStatePropertyAll(0),
              trailing: [
                IconButton(
                  tooltip: '应用搜索',
                  icon: const Icon(Icons.search),
                  onPressed: () {
                    FocusManager.instance.primaryFocus?.unfocus();
                    _agenda.setQuery(_search.text);
                  },
                ),
              ],
              onSubmitted: _agenda.setQuery,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
          child: Align(
            alignment: Alignment.centerLeft,
            child: SegmentedButton<AgendaScope>(
              segments: [
                for (final scope in AgendaScope.values)
                  ButtonSegment(value: scope, label: Text(scope.label)),
              ],
              selected: {_agenda.scope},
              showSelectedIcon: false,
              onSelectionChanged: (selection) =>
                  _agenda.setScope(selection.single),
            ),
          ),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              notice,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _agenda.refresh,
            child: SizedBox.expand(
              child: AgendaList(
                agenda: _agenda,
                days: days,
                weekDays: weekDays,
                weekHeaders: _weekHeaders,
                weekScroll: _weekScroll,
                showCreate: _showCreate,
                onOpen: _openItem,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
