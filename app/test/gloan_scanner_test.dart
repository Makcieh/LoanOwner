import 'dart:async';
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
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    return [
      for (final name in ['first.png', 'second.png'])
        XFile.fromData(MockClient.pngResponse().bodyBytes, name: name),
    ];
  }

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
  void Function(double)? reportProgress;
  ScannerUsage? usage;

  @override
  Future<({bool configured, ScannerUsage? usage})> scannerStatus() async => (configured: true, usage: usage);

  @override
  Future<ScannedBillResult> scanBill({
    String providerHint = 'spaylater',
    String? rawText,
    List<({String base64, String mimeType})> images = const [],
    Future<void>? cancelScan,
    void Function(double)? onUpload,
  }) {
    reportProgress = onUpload;
    return api.parseBillRemote(providerHint: providerHint, images: images, cancelScan: cancelScan);
  }
}

void main() {
  testWidgets('upload progress, scanning, and shared pause keep screenshots and allow text', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = original);
    ImagePickerPlatform.instance = _Picker();
    final reply = Completer<http.Response>();
    final ctrl = _ScannerController(CloudflareApiClient(
      baseUrl: 'https://loanowner.test',
      httpClient: MockClient((_) => reply.future),
    ));
    final now = DateTime.now();
    final usage = {
      'dailyLimit': 20, 'minuteLimit': 5, 'requests': 11,
      'startedAt': now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch,
      'resetAt': now.add(const Duration(hours: 2)).millisecondsSinceEpoch,
    };
    ctrl.usage = ScannerUsage.fromJson(usage);
    await tester.pumpWidget(LoanOwnerScope(
      controller: ctrl,
      child: MaterialApp(home: Builder(builder: (context) => TextButton(
        onPressed: () => showBillScreenshotImportDialog(context, initialProvider: 'tiktok', initialTab: 1),
        child: const Text('Open'),
      ))),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('20 requests per day'), findsOneWidget);
    await tester.tap(find.text('Choose screenshots'));
    await tester.pumpAndSettle();
    expect(find.textContaining('starts with 2 requests'), findsOneWidget);
    await tester.tap(find.text('Scan 2 screenshots'));
    await tester.pump();
    ctrl.reportProgress!(0.42);
    await tester.pump();
    expect(find.text('Uploading 2 screenshots…'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    ctrl.reportProgress!(1);
    await tester.pump();
    expect(find.text('Scanning 2 screenshots…'), findsOneWidget);
    reply.complete(http.Response(jsonEncode({
      'error': 'Limited', 'usage': {...usage, 'retryAfterSeconds': 45},
    }), 429));
    await tester.pumpAndSettle();
    expect(find.text('Scanner limit reached'), findsOneWidget);
    expect(find.textContaining('Try again at'), findsOneWidget);
    expect(find.text('Scan 2 screenshots'), findsNothing);
    expect(find.text('Screenshots (2/4)'), findsOneWidget);
    await tester.tap(find.text('Paste bill text'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text('Upload'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 46));
    await tester.pumpAndSettle();
    expect(find.text('Scan 2 screenshots'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
  });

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

  test('TikTok pasted text keeps amount due, installment progress and excludes refunds', () async {
    final ctrl = LoanOwnerController();
    const page = 'Amount due ₱140.75\nDue date Jan 5, 2027\nTotal statement ₱141.30\n'
        'Statement period: Nov 20, 2026 - Dec 19, 2026\n'
        '[2/6]Blue notebook ₱41.25\nOct 5\n[3/6] Pen set ₱100.05\nSep 1\n'
        '[3/6]Desk lamp ₱61.00\nSep 1\nRefund\nRepay';
    final result = await ctrl.scanBill(providerHint: 'tiktok', rawText: '$page\n$page');
    expect(result.bills.single.billAmount, 140.75);
    expect(result.bills.single.billMonth, '2027-01');
    expect(result.itemsMonthlySum, 141.30);
    expect(result.items.map((i) => i.paidInstallments), [1, 2]);
    expect(result.warnings.join(' '), contains('Refund (1)'));
    expect(result.warnings.join(' '), contains('141.30'));
  });

  testWidgets('TikTok multi-select reviews one statement and skips previously imported items', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(375, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final original = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = original);
    ImagePickerPlatform.instance = _Picker();
    var attempt = 0;
    final client = MockClient((request) async {
      final payload = jsonDecode(request.body);
      expect(payload['providerHint'], 'tiktok');
      expect(payload['images'], hasLength(2));
      if (attempt++ == 0) {
        return http.Response(jsonEncode({'error': 'Screenshot 2 timed out after a retry.'}), 504);
      }
      return http.Response(jsonEncode({
        'result': {
          'provider': 'tiktok',
          'billingDay': 5,
          'statementBillMonth': '2027-01',
          'items': [
            {'name': 'Notebook', 'dueDate': '2027-01-05', 'monthlyAmount': 60, 'currentInstallment': 2, 'totalInstallments': 3},
          ],
          'bills': [
            {'billMonth': '2027-01', 'dueDate': '2027-01-05', 'billAmount': 59.45},
          ],
          'warnings': ['Excluded rows marked Refund (2).'],
        },
      }), 200);
    });
    final ctrl = _ScannerController(CloudflareApiClient(baseUrl: 'https://loanowner.test', httpClient: client));
    await tester.pumpWidget(
      LoanOwnerScope(
        controller: ctrl,
        child: MaterialApp(
          home: Scaffold(body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showBillScreenshotImportDialog(context, initialProvider: 'tiktok',
                  targetLand: ctrl.payLaterHub('TikTok')),
              child: const Text('Open'),
            ),
          )),
        ),
      ),
    );
    Future<void> tap(String label) async {
      final button = find.text(label).last;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    for (var i = 0; i < 2; i++) {
      await tap('Open');
      expect(find.text('TikTok PayLater'), findsOneWidget);
      await tap('Choose screenshots');
      expect(find.text('Screenshots (2/4)'), findsOneWidget);
      await tap('Scan 2 screenshots');
      if (i == 0) {
        expect(find.textContaining('Screenshot 2 timed out'), findsOneWidget);
        expect(find.text('Screenshots (2/4)'), findsOneWidget);
        expect(ctrl.payLaterHub('TikTok'), isNull);
        await tap('Try again');
      }
      expect(find.text('Notebook'), findsOneWidget);
      expect(find.textContaining('Refund (2)'), findsOneWidget);
      if (i == 1) expect(find.textContaining('Skipped 1 matching'), findsOneWidget);
      await tap(i == 0 ? 'Import 1 item & 1 bill' : 'Import 0 items & 1 bill');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      final hub = ctrl.payLaterHub('TikTok')!;
      expect(hub.products, hasLength(1));
      expect(hub.bills, hasLength(2));
      expect(hub.totalAmount, 119.45);
      expect(hub.owners.single.shareAmount, 119.45);
      expect(unpaidBillShares(hub, hub.bills.first, const []).values.single, 59.45);
      expect(ctrl.payLaterHub('Shopee'), isNull);
    }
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
