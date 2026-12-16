import 'package:web/web.dart' as web;

/// Triggers a direct file download in web browsers using a temporary anchor element.
bool triggerApkDownload(String url, {required String fileName}) {
  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..target = '_blank'
    ..rel = 'noopener noreferrer';
  anchor.style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  return true;
}
