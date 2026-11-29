import 'dart:math';

import '../../network/api.dart';
import 'visible_text.dart';

/// 聊天正文里的一条业务引用。
///
/// 服务端确认后把引用绑定到助手消息的显示位置：一条引用给出对象类型、记录 ID
/// 和它在正文里的精确区间。客户端只按记录 ID 定位业务记录，引用文字和正文都按
/// 不可信文本处理。
class BusinessRef {
  const BusinessRef({
    required this.kind,
    required this.id,
    required this.text,
    required this.start,
    required this.end,
  });

  /// 解析服务端下发的引用。字段不完整时返回 null，这条引用按普通正文展示。
  static BusinessRef? tryParse(Object? value) {
    if (value is! Json) return null;
    final kind = value['kind'];
    final id = value['id'];
    final text = value['text'];
    final start = value['start'];
    final end = value['end'];
    if (kind is! String || id is! String || text is! String) return null;
    if (kind.isEmpty || id.isEmpty || text.isEmpty) return null;
    if (start is! int || end is! int) return null;
    if (start < 0 || end <= start) return null;
    return BusinessRef(kind: kind, id: id, text: text, start: start, end: end);
  }

  /// 业务对象类型，例如 `agenda_item`。客户端按类型判断有没有对应视图。
  final String kind;

  /// 业务记录 ID。定位记录只认这个 ID，不认名称。
  final String id;

  /// 引用对应的正文文字。
  final String text;

  /// 引用在正文中的起始位置，UTF-16 偏移，含。
  final int start;

  /// 引用在正文中的结束位置，UTF-16 偏移，不含。
  final int end;
}

/// 读取助手消息里的业务引用。
///
/// 只有助手消息带引用；用户消息和工具消息里的同名字段一律忽略。坏数据只影响
/// 这一条引用，消息的其它内容照常展示。
List<BusinessRef> businessRefsFromMessage(Json message) {
  if (message['role'] != 'assistant') return const [];
  final references = message['references'];
  if (references is! List) return const [];
  return references
      .map(BusinessRef.tryParse)
      .whereType<BusinessRef>()
      .toList(growable: false);
}

/// AG-UI CUSTOM 事件里的业务引用。
///
/// 事件的 `value` 形如 `{messageId, content, references}`，引用内容与历史消息一致。
/// `content` 是服务端给出的权威正文：流式文本按 SDK 的分块拼接，可能和历史里的
/// 段落分隔不一致。
BusinessRefs? businessRefsFromEvent(Json event) {
  if (event['type'] != 'CUSTOM' || event['name'] != 'business_references') {
    return null;
  }
  final value = event['value'];
  if (value is! Json) return null;
  final messageId = value['messageId'];
  final references = value['references'];
  if (messageId is! String || messageId.isEmpty) return null;
  if (references is! List) return null;
  final refs = references
      .map(BusinessRef.tryParse)
      .whereType<BusinessRef>()
      .toList(growable: false);
  final content = value['content'];
  return BusinessRefs(
    messageId: messageId,
    refs: refs,
    content: content is String ? content : null,
  );
}

/// 一条消息上的业务引用。
class BusinessRefs {
  const BusinessRefs({
    required this.messageId,
    required this.refs,
    this.content,
  });

  /// 引用所属的消息 ID。
  final String messageId;

  /// 消息上的业务引用。
  final List<BusinessRef> refs;

  /// 服务端给出的权威正文。没有时沿用流式文本。
  final String? content;
}

/// 引用在正文里的绑定结果。
class BusinessRefBinding {
  const BusinessRefBinding({
    required this.ref,
    required this.start,
    required this.end,
  });

  final BusinessRef ref;

  /// 绑定区间在正文中的起点。
  final int start;

  /// 绑定区间在正文中的终点。
  final int end;
}

/// 把引用绑定到正文里的显示位置。
///
/// 只接受与服务端给出的区间精确对应的引用：区间要落在正文里，且那一段文字必须
/// 与引用携带的文字完全一致。对不上的引用不绑定，正文照常显示；互相重叠的引用
/// 只保留先出现的那个。
List<BusinessRefBinding> bindBusinessRefs(String text, List<BusinessRef> refs) {
  final bindings = <BusinessRefBinding>[];
  final taken = <({int start, int end})>[];
  for (final ref in refs) {
    if (ref.start < 0 || ref.end <= ref.start || ref.end > text.length) {
      continue;
    }
    if (text.substring(ref.start, ref.end) != ref.text) continue;
    final span = (start: ref.start, end: ref.end);
    final used = taken.any(
      (entry) => span.start < entry.end && entry.start < span.end,
    );
    if (used) continue;
    taken.add(span);
    bindings.add(
      BusinessRefBinding(ref: ref, start: span.start, end: span.end),
    );
  }
  bindings.sort((a, b) => a.start.compareTo(b.start));
  return bindings;
}

/// 引用入口使用的链接地址前缀。
const businessRefHrefPrefix = 'pi-muse-ref:';

/// 正文里的一个引用入口。
class BusinessRefLink {
  const BusinessRefLink({
    required this.ref,
    required this.label,
    required this.href,
  });

  /// 这条入口对应的业务引用。
  final BusinessRef ref;

  /// 入口显示的文字。
  final String label;

  /// 入口的链接地址。
  final String href;
}

/// 渲染用的正文与引用入口。
class BusinessRefText {
  const BusinessRefText({required this.source, required this.links});

  /// 渲染用的正文，引用位置替换成可点击入口。
  final String source;

  /// 正文里的引用入口，顺序与正文一致。
  final List<BusinessRefLink> links;
}

/// 把原文偏移投影到可见正文。隐藏思考和代码区间不参与链接渲染。
BusinessRefText linkedAssistantText(String source, List<BusinessRef> refs) {
  final bindings = bindBusinessRefs(source, refs);
  final visibleRanges = <({int start, int end, int visibleStart})>[];
  final text = visibleAssistantText(
    source,
    onLinkableRange: (start, end, at) {
      if (visibleRanges.isNotEmpty && visibleRanges.last.end == start) {
        final previous = visibleRanges.removeLast();
        visibleRanges.add((
          start: previous.start,
          end: end,
          visibleStart: previous.visibleStart,
        ));
      } else {
        visibleRanges.add((start: start, end: end, visibleStart: at));
      }
    },
  );
  final visibleBindings = <BusinessRefBinding>[];
  for (final binding in bindings) {
    for (final range in visibleRanges) {
      if (binding.start < range.start || binding.end > range.end) continue;
      final shift = range.visibleStart - range.start;
      visibleBindings.add(
        BusinessRefBinding(
          ref: binding.ref,
          start: binding.start + shift,
          end: binding.end + shift,
        ),
      );
      break;
    }
  }
  return _linkify(text, visibleBindings);
}

// 本机生成的地址只在本次渲染中有效。模型正文无法预先构造同一个跳转入口。
final _linkRandom = Random.secure();

BusinessRefText _linkify(String text, List<BusinessRefBinding> bindings) {
  if (bindings.isEmpty) return BusinessRefText(source: text, links: const []);
  final nonce = List.generate(
    4,
    (_) => _linkRandom.nextInt(1 << 32).toRadixString(16),
  ).join('-');
  final buffer = StringBuffer();
  final links = <BusinessRefLink>[];
  var position = 0;
  for (final binding in bindings) {
    buffer.write(text.substring(position, binding.start));
    final label = text.substring(binding.start, binding.end);
    final href = '$businessRefHrefPrefix$nonce-${links.length}';
    buffer.write('[${_escapeLinkText(label)}]($href)');
    links.add(BusinessRefLink(ref: binding.ref, label: label, href: href));
    position = binding.end;
  }
  buffer.write(text.substring(position));
  return BusinessRefText(source: buffer.toString(), links: links);
}

/// 在正文给出的入口里找到被点开的那一个。
///
/// 地址和文字都要对上，避免正文里的同名链接被当成本机的引用入口。
BusinessRefLink? businessRefLinkAt(
  BusinessRefText text,
  String label,
  String? href,
) {
  if (href == null) return null;
  for (final link in text.links) {
    if (link.href == href && link.label == label) return link;
  }
  return null;
}

// 链接文字里的 Markdown 记号按字面展示，正文内容不能拼出新的结构。
const _linkTextEscapes = {
  '\\',
  '[',
  ']',
  '(',
  ')',
  '*',
  '_',
  '`',
  '~',
  '<',
  '>',
};

String _escapeLinkText(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    final character = String.fromCharCode(rune);
    if (_linkTextEscapes.contains(character)) buffer.write('\\');
    buffer.write(character);
  }
  return buffer.toString();
}

/// 打开一条业务引用。
typedef BusinessRefOpener = void Function(BusinessRef ref);

/// 业务引用的应用导航入口。
///
/// 按对象类型登记打开回调。没有登记的类型不渲染成入口，正文照常可读。
class BusinessRefNavigator {
  const BusinessRefNavigator(this.openers);

  final Map<String, BusinessRefOpener> openers;

  /// 指定类型的打开回调。没有对应视图时返回 null。
  BusinessRefOpener? openerFor(String kind) => openers[kind];
}
