import 'package:http/http.dart' as http;

Future<http.Response> sendScan(
  http.Client client,
  http.AbortableRequest request,
  void Function(double) progress,
) => client.send(request).then(http.Response.fromStream);
