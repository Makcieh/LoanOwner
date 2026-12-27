import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:loanowner/data/repositories/loanowner_controller.dart';
import 'package:loanowner/data/services/cloudflare_api_client.dart';
import 'package:loanowner/domain/models/models.dart';
import 'package:loanowner/ui/core/widgets/bill_screenshot_import_dialog.dart';

class _Picker extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    // Simulate a picker preserving the original filename after conversion.
    return XFile.fromData(MockClient.pngResponse().bodyBytes, name: 'gloan.jpg');
  }
}

class _ScannerController extends LoanOwnerController {
  _ScannerController(this.api);
  final CloudflareApiClient api;

  @override
  Future<bool> checkVisionScannerAvailable() async => true;

  @override
  Future<ScannedBillResult> scanBill({
    String providerHint = 'spaylater',
    String? rawText,
    List<({String base64, String mimeType})> images = const [],
    Future<void>? cancelScan,
  }) => api.parseBillRemote(providerHint: providerHint, images: images, cancelScan: cancelScan);
}

void main() {
  testWidgets('Small-screen offline import preserves text across tabs and shows an empty result inline', (
    tester,
  ) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      LoanOwnerScope(
        controller: LoanOwnerController(),
        child: MaterialApp(
          theme: ThemeData.dark(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showBillScreenshotImportDialog(context, initialProvider: 'gloan', initialTab: 1),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await tap('Open');
    expect(find.text('Screenshot scanning is unavailable'), findsOneWidget);
    await tap('Paste bill text');
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.enterText(find.byType(TextField), 'Unrecognized text');
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    await tap('Guide');
    await tap('Paste text');
    expect(find.text('Unrecognized text'), findsOneWidget);
    await tap('Review text');
    expect(find.textContaining('No loan or bill found'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('GLoan upload can be cancelled, time out and retry without reselecting', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final original = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = original);
    ImagePickerPlatform.instance = _Picker();
    var requests = 0;
    var aborted = 0;
    final client = MockClient.streaming((request, body) async {
      final payload = jsonDecode(await body.bytesToString());
      expect(payload['providerHint'], 'gloan');
      expect(payload['images'].single['mimeType'], 'image/png');
      if (++requests <= 2) {
        await (request as http.AbortableRequest).abortTrigger!;
        aborted++;
        throw http.RequestAbortedException();
      }
      final response = jsonEncode({
        'result': {
          'provider': 'gloan',
          'billingDay': 29,
          'loans': [
            {
              'provider': 'gloan',
              'termMonths': 9,
              'monthlyDue': 314.06,
              'totalPayable': 2827.70,
              'nextDueDate': '2026-12-29',
            },
          ],
        },
      });
      return http.StreamedResponse(Stream.value(utf8.encode(response)), 200);
    });
    final api = CloudflareApiClient(baseUrl: 'https://loanowner.test', httpClient: client);
    await tester.pumpWidget(
      LoanOwnerScope(
        controller: _ScannerController(api),
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showBillScreenshotImportDialog(context, initialProvider: 'gloan', initialTab: 1),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose screenshots'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('· Preview'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close preview'));
    await tester.pumpAndSettle();

    Future<void> startScan() async {
      final button = find.text(requests == 2 ? 'Try again' : 'Scan 1 screenshot');
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
    }

    await startScan();
    await tester.tap(find.text('Cancel scan'));
    await tester.pumpAndSettle();
    expect(aborted, 1);
    await startScan();
    await tester.pump(const Duration(seconds: 35));
    await tester.pumpAndSettle();
    expect(aborted, 2);
    expect(find.textContaining('Scanning timed out'), findsOneWidget);
    await startScan();
    await tester.pumpAndSettle();
    expect(find.text('0 of 9 installments paid'), findsOneWidget);
    expect(find.text('₱314.06'), findsOneWidget);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(
            find.ancestor(of: find.text('Import 0 loans'), matching: find.bySubtype<FilledButton>()),
          )
          .onPressed,
      isNull,
    );
    expect(requests, 3);
  });
}
