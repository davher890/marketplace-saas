import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with [text].
Future<void> shareText(String text) async {
  await SharePlus.instance.share(ShareParams(text: text));
}
