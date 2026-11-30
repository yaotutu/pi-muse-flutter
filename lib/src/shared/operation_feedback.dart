import 'package:material_ui/material_ui.dart';

/// 当前操作的结果替换旧提示，避免过期反馈继续排队。
void showOperationFeedback(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));
}
