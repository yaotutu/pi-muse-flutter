import 'package:material_ui/material_ui.dart';

/// 聊天业务引用统一在当前页面上方预览，查看详情后才离开聊天。
Future<bool?> showBusinessRefPreview<T extends Object>(
  BuildContext context, {
  required String title,
  required Future<T> Function() read,
  required Widget Function(BuildContext, T) summary,
  required String Function(Object) errorMessage,
  bool Function(Object)? canRetry,
}) => showDialog<bool>(
  context: context,
  builder: (_) => _BusinessRefPreview<T>(
    title: title,
    read: read,
    summary: summary,
    errorMessage: errorMessage,
    canRetry: canRetry ?? (_) => true,
  ),
);

class _BusinessRefPreview<T extends Object> extends StatefulWidget {
  const _BusinessRefPreview({
    required this.title,
    required this.read,
    required this.summary,
    required this.errorMessage,
    required this.canRetry,
  });

  final String title;
  final Future<T> Function() read;
  final Widget Function(BuildContext, T) summary;
  final String Function(Object) errorMessage;
  final bool Function(Object) canRetry;

  @override
  State<_BusinessRefPreview<T>> createState() => _BusinessRefPreviewState<T>();
}

class _BusinessRefPreviewState<T extends Object>
    extends State<_BusinessRefPreview<T>> {
  Future<T> _load() => Future.sync(widget.read);
  late Future<T> _read = _load();

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _read,
    builder: (context, snapshot) {
      final loaded = snapshot.connectionState == ConnectionState.done;
      final record = loaded ? snapshot.data : null;
      final error = snapshot.error;
      final textTheme = Theme.of(context).textTheme;
      return Dialog(
        // 所有聊天引用共享尺寸，空间不足时由窗口边距限制。
        constraints: const BoxConstraints.tightFor(width: 360, height: 288),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      namesRoute: true,
                      header: true,
                      child: Text(widget.title, style: textTheme.headlineSmall),
                    ),
                    const SizedBox(height: 12),
                    DefaultTextStyle(
                      style: textTheme.bodyMedium!,
                      child: record != null
                          ? widget.summary(context, record)
                          : loaded
                          ? Text(widget.errorMessage(snapshot.error!))
                          : const Text('正在读取…'),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('关闭'),
                  ),
                  if (record != null)
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('查看详情'),
                    )
                  else if (loaded && error != null && widget.canRetry(error))
                    FilledButton(
                      onPressed: () => setState(() {
                        _read = _load();
                      }),
                      child: const Text('重试'),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
