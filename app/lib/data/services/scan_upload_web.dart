import 'dart:async';
import 'dart:js_interop';
import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

// The browser's fetch client buffers the whole request. XHR reports the actual
// transfer progress separately from the time the server spends reading images.
Future<http.Response> sendScan(
  http.Client client,
  http.AbortableRequest request,
  void Function(double) progress,
) {
  final result = Completer<http.Response>();
  final xhr = web.XMLHttpRequest();
  xhr.upload.onprogress = ((web.ProgressEvent event) {
    if (event.lengthComputable && event.total > 0) {
      progress((event.loaded / event.total).clamp(0, 1));
    }
  }).toJS;
  xhr.upload.onload = ((web.Event _) => progress(1)).toJS;
  xhr.onload = ((web.Event _) {
    result.complete(http.Response(xhr.responseText, xhr.status,
        headers: {'content-type': 'application/json; charset=utf-8'}));
  }).toJS;
  xhr.onerror = ((web.Event _) {
    result.completeError(http.ClientException('Upload failed', request.url));
  }).toJS;
  xhr.onabort = ((web.Event _) {
    result.completeError(http.RequestAbortedException(request.url));
  }).toJS;
  xhr.open(request.method, request.url.toString());
  for (final header in request.headers.entries) {
    xhr.setRequestHeader(header.key, header.value);
  }
  request.abortTrigger?.then((_) {
    if (!result.isCompleted) xhr.abort();
  });
  xhr.send(request.body.toJS);
  return result.future;
}
