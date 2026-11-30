import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../network/api.dart';
import '../../shared/workspace_events.dart';
import 'agenda_calendar.dart';
import 'agenda_client.dart';
import 'agenda_models.dart';

/// 日程事项的本地状态。
///
/// 列表与日历共用同一份服务端事实：写操作成功后回读权威状态，
/// 结果不确定的失败只回读、不重发。连接级通知里的 `agenda_updated` 让页面失效重读。
class AgendaController extends ChangeNotifier {
  AgendaController({
    required AgendaClient client,
    required Stream<WorkspaceEvent> events,
    DateTime Function()? now,
  }) : _client = client,
       _now = now ?? DateTime.now {
    _subscription = events.listen(_onWorkspaceEvent);
  }

  final AgendaClient _client;
  final DateTime Function() _now;
  late final StreamSubscription<WorkspaceEvent> _subscription;

  bool _disposed = false;
  bool _running = false;
  bool _dirty = false;

  AgendaScope _scope = AgendaScope.unfinished;
  AgendaView _defaultView = AgendaView.week;
  AgendaView? _chosenView;
  DateTime? _selectedDay;
  String _query = '';
  bool _searching = false;
  bool _showUndated = false;

  AgendaScope get scope => _scope;
  AgendaView get view => _chosenView ?? _defaultView;
  DateTime get selectedDay => _selectedDay ?? today;
  String get query => _query;
  bool get searching => _searching;
  bool get showUndated => _showUndated;

  DateTime get today {
    final now = _now();
    return agendaDay(agendaTimeInZone(now, instanceZone) ?? now.toLocal());
  }

  AgendaDateRange get visibleRange => view.rangeFor(selectedDay);
  bool get _global => searching || showUndated;

  ({AgendaDateRange? range, AgendaScope scope, String query}) get _request => (
    range: _global ? null : visibleRange,
    scope: _global ? scope : AgendaScope.all,
    query: searching ? query : '',
  );

  // 结果按实际请求归属，快速翻页时不会用迟到的响应覆盖新范围。
  ({AgendaDateRange? range, AgendaScope scope, String query})? _loadedRequest;
  List<AgendaItem> _items = const [];
  List<AgendaItem> get items => _request == _loadedRequest ? _items : const [];

  /// 是否正在读取。
  bool loading = false;

  /// 读取失败提示。
  String? error;

  /// 最近一次操作提示。
  String? notice;

  /// 服务端通知引起的失效次数。详情页据此回读权威状态。
  int invalidationCount = 0;

  /// 需要打开的事项 ID。聊天里的事项卡片用它跳到同一个事项。
  String? focusItemId;

  /// 打开事项时是否直接定位到时间设置。
  bool focusTime = false;

  /// 服务端实例的时区。
  String? get instanceZone => _client.instanceZone;

  /// 读取可见日期范围或跨日期列表。日历标记与日期列表共享同一响应。
  Future<void> refresh() async {
    if (_disposed) return;
    if (_running) {
      _dirty = true;
      return;
    }
    _running = true;
    loading = true;
    _notify();
    try {
      await _client.loadInstanceZone();
      while (!_disposed) {
        _dirty = false;
        error = null;
        final request = _request;
        try {
          final result = await _client.list(
            scope: request.scope,
            query: request.query,
            from: request.range?.start,
            to: request.range?.end,
          );
          if (request == _request && !_disposed) {
            _items = result;
            _loadedRequest = request;
          }
        } catch (failure) {
          if (request == _request) error = agendaErrorMessage(failure);
        }
        if (!_dirty && request == _request) break;
      }
    } finally {
      _running = false;
      loading = false;
      _notify();
    }
  }

  /// 收到服务端变更通知后重新读取。
  void invalidate() {
    if (_disposed) return;
    unawaited(refresh());
  }

  void setScope(AgendaScope value) {
    if (scope == value) return;
    final previous = _request;
    _scope = value;
    _change(previous);
  }

  void setSearching(bool value) {
    if (searching == value) return;
    final previous = _request;
    _searching = value;
    if (!value) _query = '';
    _change(previous);
  }

  void setQuery(String value) {
    final text = value.trim();
    if (query == text) return;
    final previous = _request;
    _query = text;
    _change(previous);
  }

  void setShowUndated(bool value) {
    if (showUndated == value) return;
    final previous = _request;
    _showUndated = value;
    _change(previous);
  }

  /// 返回键先退出搜索或未安排列表，再由外壳切换工作区入口。
  bool closeSecondaryList() {
    if (searching) {
      setSearching(false);
      return true;
    }
    if (showUndated) {
      setShowUndated(false);
      return true;
    }
    return false;
  }

  /// 首次挂载时由页面统一发起读取。布局变化后只刷新受影响的默认视图。
  void setDefaultView(AgendaView value, {bool refresh = true}) {
    if (_defaultView == value) return;
    final previous = _request;
    _defaultView = value;
    if (refresh && _chosenView == null) _change(previous);
  }

  void setView(AgendaView value) {
    final previous = _request;
    final changed = view != value;
    _chosenView = value;
    if (changed) _change(previous);
  }

  void selectDay(DateTime day) {
    final previous = _request;
    _selectedDay = agendaDay(day);
    _change(previous);
  }

  void _change(
    ({AgendaDateRange? range, AgendaScope scope, String query}) previous,
  ) {
    if (previous != _request) {
      error = null;
      unawaited(refresh());
    }
    _notify();
  }

  /// 读取单个事项。错误交给详情页展示，不覆盖列表的状态提示。
  Future<AgendaItem> read(String id) => _client.get(id);

  /// 新建事项。
  Future<AgendaItem?> create({
    required String title,
    String? notes,
    Json? schedule,
    Json? due,
  }) => _write(
    () => _client.create(
      title: title,
      notes: notes,
      schedule: schedule,
      due: due,
    ),
  );

  /// 修改事项。
  Future<AgendaItem?> update(
    String id, {
    String? title,
    String? notes,
    bool clearNotes = false,
    Json? schedule,
    bool clearSchedule = false,
    Json? due,
    bool clearDue = false,
  }) => _write(
    () => _client.update(
      id,
      title: title,
      notes: notes,
      clearNotes: clearNotes,
      schedule: schedule,
      clearSchedule: clearSchedule,
      due: due,
      clearDue: clearDue,
    ),
  );

  /// 置顶或取消置顶。
  Future<AgendaItem?> setPinned(AgendaItem item, bool pinned) =>
      _write(() => _client.update(item.id, pinned: pinned));

  /// 完成或重新打开事项。
  Future<AgendaItem?> setCompleted(AgendaItem item, bool completed) =>
      _write(() => _client.update(item.id, completed: completed));

  Future<bool> deleteItem(String id) => _performWrite(() async {
    await _client.deleteItem(id);
    if (!_disposed) _items = _items.where((item) => item.id != id).toList();
    return true;
  }, onFailure: false);

  /// 新建提醒。
  Future<AgendaItem?> addReminder(
    String itemId, {
    required DateTime day,
    String? time,
  }) => _write(
    () => _client.addReminder(itemId, date: formatAgendaDate(day), time: time),
  );

  /// 修改提醒。
  Future<AgendaItem?> updateReminder(
    String itemId,
    String reminderId, {
    required DateTime day,
    String? time,
  }) => _write(
    () => _client.updateReminder(
      itemId,
      reminderId,
      date: formatAgendaDate(day),
      time: time,
    ),
  );

  /// 取消提醒。
  Future<AgendaItem?> deleteReminder(String itemId, String reminderId) =>
      _write(() => _client.deleteReminder(itemId, reminderId));

  /// 请求打开某个事项。
  ///
  /// [focusTime] 为真时打开后直接定位到时间设置。
  void openItem(String id, [bool focusTime = false]) {
    if (_disposed) return;
    focusItemId = id;
    this.focusTime = focusTime;
    _notify();
  }

  /// 清除打开请求。
  void clearFocus() {
    if (_disposed || focusItemId == null) return;
    focusItemId = null;
    focusTime = false;
    _notify();
  }

  /// 执行写操作。
  ///
  /// 结果不确定时不重发写请求，改为回读权威状态并提示用户核对。
  Future<AgendaItem?> _write(Future<AgendaItem> Function() action) =>
      _performWrite<AgendaItem?>(() async {
        final item = await action();
        if (!_disposed) _apply(item);
        return item;
      }, onFailure: null);

  Future<T> _performWrite<T>(
    Future<T> Function() action, {
    required T onFailure,
  }) async {
    try {
      final item = await action();
      if (_disposed) return item;
      notice = null;
      _notify();
      unawaited(refresh());
      return item;
    } catch (failure) {
      if (_disposed) return onFailure;
      if (isAmbiguousAgendaFailure(failure)) {
        notice = '操作结果未确认，已刷新最新状态，请核对后再操作';
        await refresh();
      } else {
        notice = agendaErrorMessage(failure);
        _notify();
      }
      return onFailure;
    }
  }

  /// 先更新当前列表里的记录，新出现的记录由范围回读加入。
  void _apply(AgendaItem item) {
    final index = _items.indexWhere((entry) => entry.id == item.id);
    if (index < 0) return;
    final next = [..._items];
    if (_loadedRequest?.scope == AgendaScope.unfinished && item.completed) {
      next.removeAt(index);
    } else {
      next[index] = item;
    }
    _items = next;
  }

  void _onWorkspaceEvent(WorkspaceEvent event) {
    if (_disposed) return;
    // 连接就绪和事项变更都让页面失效，服务端是唯一事实来源。
    if (event.name != 'agenda_updated' && event.name != 'ready') return;
    invalidationCount++;
    invalidate();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription.cancel());
    super.dispose();
  }
}
