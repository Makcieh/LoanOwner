import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';
import '../utils/formatters.dart';
import 'recommended_screenshot_examples.dart';
import 'tactile_components.dart';

/// Opens the guided Screenshot & Bill Text Importer for SPayLater, SLoan, and GLoan.
/// Returns the updated/created [LandPlot] if imported, or `null` if dismissed.
Future<LandPlot?> showBillScreenshotImportDialog(
  BuildContext context, {
  LandPlot? targetLand,
  String initialProvider = 'spaylater',
  int initialTab = 0, // 0 = How to Screenshot, 1 = Upload Screenshot, 2 = Paste Text
}) {
  return showDialog<LandPlot?>(
    context: context,
    builder: (_) => _BillScreenshotImportDialog(
      targetLand: targetLand,
      initialProvider: initialProvider,
      initialTab: initialTab,
    ),
  );
}

class _PickedScreenshot {
  const _PickedScreenshot({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });

  final String name;
  final Uint8List bytes;
  final String mimeType;
}

class _BillScreenshotImportDialog extends StatefulWidget {
  const _BillScreenshotImportDialog({
    this.targetLand,
    required this.initialProvider,
    required this.initialTab,
  });

  final LandPlot? targetLand;
  final String initialProvider;
  final int initialTab;

  @override
  State<_BillScreenshotImportDialog> createState() => _BillScreenshotImportDialogState();
}

class _BillScreenshotImportDialogState extends State<_BillScreenshotImportDialog> {
  final _picker = ImagePicker();
  final _rawTextController = TextEditingController();
  final _landNameController = TextEditingController();

  late int _tabIndex; // 0 = Guide, 1 = Upload Screenshot, 2 = Paste Text
  late String _provider;
  final List<_PickedScreenshot> _screenshots = [];
  bool? _visionAvailable;
  bool _scanning = false;
  bool _importing = false;
  bool _replaceExisting = false;
  String? _error;

  ScannedBillResult? _scanned;
  List<ScannedBillItem> _reviewItems = [];
  List<ScannedMonthlyBill> _reviewBills = [];
  List<ScannedLoanSummary> _reviewLoans = [];

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab.clamp(0, 2);
    _provider = widget.targetLand?.isSpayLater == true ? 'spaylater' : widget.initialProvider;
    _landNameController.text = widget.targetLand?.name ??
        (_provider == 'spaylater'
            ? 'SPayLater Hub'
            : _provider == 'gloan'
                ? 'GLoan'
                : 'SLoan');
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisionStatus());
  }

  @override
  void dispose() {
    _rawTextController.dispose();
    _landNameController.dispose();
    super.dispose();
  }

  Future<void> _checkVisionStatus() async {
    if (!mounted) return;
    final controller = LoanOwnerScope.of(context);
    final ok = await controller.checkVisionScannerAvailable();
    if (mounted) {
      setState(() => _visionAvailable = ok);
    }
  }

  Future<void> _pickScreenshot() async {
    if (_screenshots.length >= 3) {
      setState(() => _error = 'You can attach up to 3 screenshots per scan.');
      return;
    }
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final lower = file.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      if (!mounted) return;
      setState(() {
        _error = null;
        _screenshots.add(_PickedScreenshot(name: file.name, bytes: bytes, mimeType: mime));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not read the selected image. Please try another screenshot.');
    }
  }

  Future<void> _runScan(LoanOwnerController controller, {required bool useImages}) async {
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final result = await controller.scanBill(
        providerHint: _provider,
        rawText: useImages ? null : _rawTextController.text,
        images: useImages
            ? _screenshots
                .map((s) => (base64: base64Encode(s.bytes), mimeType: s.mimeType))
                .toList()
            : const [],
      );
      if (!mounted) return;
      final selfId = controller.caretakers.where((c) => c.isSelf).firstOrNull?.id;
      setState(() {
        _scanned = result;
        _provider = result.provider;
        _reviewItems = result.items.map((i) => i.copyWith(caretakerId: selfId)).toList();
        _reviewBills = List<ScannedMonthlyBill>.from(result.bills);
        _reviewLoans = List<ScannedLoanSummary>.from(result.loans);
        if (widget.targetLand == null && _landNameController.text.trim().isEmpty) {
          _landNameController.text = result.provider == 'spaylater'
              ? 'SPayLater Hub'
              : result.provider == 'gloan'
                  ? 'GLoan'
                  : 'SLoan';
        }
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiException ? e.message : 'Unable to scan right now. Try Paste Bill Text.';
      setState(() => _error = msg);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _confirmImport(LoanOwnerController controller) async {
    final scanned = _scanned;
    if (scanned == null) return;
    final selectedItems = _reviewItems.where((i) => i.selected).toList();
    final selectedBills = _reviewBills.where((b) => b.selected).toList();
    final selectedLoans = _reviewLoans.where((l) => l.selected).toList();

    if (selectedItems.isEmpty && selectedBills.isEmpty && selectedLoans.isEmpty) {
      setState(() => _error = 'Select at least one loan, installment item, or monthly bill to import.');
      return;
    }

    setState(() {
      _importing = true;
      _error = null;
    });

    try {
      final products = selectedItems
          .map(
            (i) => LandProduct(
              id: '',
              name: i.name,
              amount: i.remainingAmount,
              caretakerId: i.caretakerId,
              termMonths: i.totalInstallments,
              paidInstallments: i.paidInstallments,
              itemType: i.itemType,
              monthlyDue: i.monthlyAmount,
              totalAmount: i.remainingAmount,
              dueDate: i.dueDate,
            ),
          )
          .toList();

      final bills = selectedBills
          .map(
            (b) => MonthlyBill(
              id: '',
              billMonth: b.billMonth,
              monthLabel: b.monthLabel,
              cycleLabel: b.cycleLabel,
              dueDate: b.dueDate,
              dueDateLabel: InstallmentCalculator.formatShortDateWithYear(b.dueDate),
              billAmount: b.billAmount,
              paidAmount: b.status == 'paid' ? b.billAmount : 0,
              remainingAmount: b.status == 'paid' ? 0 : b.billAmount,
              status: b.status,
              isManualOverride: true,
            ),
          )
          .toList();

      final land = await controller.importScannedBill(
        landId: widget.targetLand?.id,
        landName: _landNameController.text.trim().isEmpty ? null : _landNameController.text.trim(),
        provider: _provider,
        billingDay: scanned.billingDay,
        replaceExisting: _replaceExisting,
        items: products,
        bills: bills,
        loans: selectedLoans,
      );

      if (!mounted) return;
      Navigator.of(context).pop(land);
      final snackText = selectedLoans.isNotEmpty
          ? 'Imported ${selectedLoans.length} ${selectedLoans.length == 1 ? 'loan' : 'loans'} into ${planetDisplayName(selectedLoans.first.provider)}!'
          : 'Imported ${selectedItems.length} items & ${selectedBills.length} monthly bills into ${land.name}!';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(snackText)));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e is ApiException ? e.message : 'Unable to save imported bills.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Dialog(
      backgroundColor: cs.surfaceContainerLowest,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    ),
                    child: Icon(Icons.document_scanner_outlined, color: cs.onPrimaryContainer),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _scanned != null
                              ? 'Review Scanned Bill'
                              : 'SPayLater & Loan Bill Importer',
                          style: tt.headlineSmall,
                        ),
                        Text(
                          _scanned != null
                              ? 'Verify centavos, [k/n] terms, and assign co-owners before importing.'
                              : 'Scan a scrolling screenshot or paste copied bill text for automatic setup.',
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(null),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Mode Tabs (hidden once in Review step)
            if (_scanned == null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OrchardFilterChip(
                      label: '1. How to Screenshot',
                      selected: _tabIndex == 0,
                      onTap: () => setState(() {
                        _tabIndex = 0;
                        _error = null;
                      }),
                    ),
                    OrchardFilterChip(
                      label: '2. Upload Screenshot',
                      selected: _tabIndex == 1,
                      onTap: () => setState(() {
                        _tabIndex = 1;
                        _error = null;
                      }),
                    ),
                    OrchardFilterChip(
                      label: '3. Paste Bill Text',
                      selected: _tabIndex == 2,
                      onTap: () => setState(() {
                        _tabIndex = 2;
                        _error = null;
                      }),
                    ),
                  ],
                ),
              ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cs.errorContainer.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.info_outline, size: 18, color: cs.onErrorContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: tt.bodySmall?.copyWith(color: cs.onErrorContainer),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_scanned != null)
                      _buildReviewStep(context, controller)
                    else if (_tabIndex == 0)
                      _buildCaptureGuideTab(context)
                    else if (_tabIndex == 1)
                      _buildUploadScreenshotTab(context, controller)
                    else
                      _buildPasteTextTab(context, controller),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCaptureGuideTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final guideSubtitle = switch (_provider) {
      'gloan' =>
        'Expand "View Breakdown of Charges" before snapping so Principal, Interest, Amount Paid, and 0 of 9 paid schedule import onto your GLoan Planet.',
      'sloan' =>
        'Snap a scrolling "Loan Details" screenshot (down to 1/12) so already-Paid months auto-credit your SLoan Planet, or snap "Outstanding Loans" to add all active SLoans at once.',
      _ =>
        'Uploading both your latest Bill Details AND your My Bills (Unpaid) screen lets LoanOwner import every [k/n] installment item, Cash Advance, Overdue bill, and future step-down total automatically.',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Choose App to View Recommended Screenshot Example', style: tt.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in const [
              ('spaylater', 'Shopee SPayLater'),
              ('sloan', 'Shopee SLoan'),
              ('gloan', 'GCash GLoan'),
            ])
              OrchardFilterChip(
                label: p.$2,
                selected: _provider == p.$1,
                onTap: () => setState(() => _provider = p.$1),
              ),
          ],
        ),
        const SizedBox(height: 12),

        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.secondaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
            border: Border.all(color: cs.secondary.withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.tips_and_updates_outlined, color: cs.secondary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _provider == 'gloan'
                          ? 'Recommended GLoan Screenshot'
                          : _provider == 'sloan'
                              ? 'Recommended SLoan Screenshots'
                              : 'Recommended SPayLater Screenshots',
                      style: tt.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      guideSubtitle,
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Visual phone-frame recommended screenshot mockups (sanitized dummy numbers)
        RecommendedScreenshotExamples(provider: _provider),
        const SizedBox(height: 14),

        // Do / Don't Checklist
        OrchardCard(
          backgroundColor: cs.surfaceContainerLow,
          padding: const EdgeInsets.all(14),
          borderRadius: LoanOwnerRadius.lg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Checklist for Accurate Automatic Input', style: tt.titleSmall),
              const SizedBox(height: 8),
              const _GuideChecklistRow(
                ok: true,
                text: 'Use Light Mode & standard font size so centavos (.99, .06, .33) and [k/n] tags stay crisp.',
              ),
              const _GuideChecklistRow(
                ok: true,
                text: 'Close Messenger chat heads, screen dimmers, or floating widgets before snapping.',
              ),
              const _GuideChecklistRow(
                ok: true,
                text: 'Wait until the full list finishes loading before starting a scrolling screenshot.',
              ),
              const _GuideChecklistRow(
                ok: false,
                text: 'Never capture OTP codes, MPIN, passwords, or full card numbers — only bill & loan details.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              onPressed: () => setState(() => _tabIndex = 2),
              icon: const Icon(Icons.content_paste_go, size: 17),
              label: const Text('Or Paste Copied Text'),
            ),
            FilledButton.icon(
              onPressed: () => setState(() => _tabIndex = 1),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: const Text('Ready — Upload Screenshots'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildUploadScreenshotTab(BuildContext context, LoanOwnerController controller) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Select Provider', style: tt.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in const [
              ('spaylater', 'Shopee SPayLater'),
              ('sloan', 'Shopee SLoan'),
              ('gloan', 'GCash GLoan'),
            ])
              OrchardFilterChip(
                label: p.$2,
                selected: _provider == p.$1,
                onTap: () => setState(() {
                  _provider = p.$1;
                  if (widget.targetLand == null) {
                    _landNameController.text =
                        p.$1 == 'spaylater' ? 'SPayLater Hub' : p.$1 == 'gloan' ? 'GLoan' : 'SLoan';
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),

        if (_visionAvailable == false) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 16, color: cs.primary),
                    const SizedBox(width: 6),
                    Text('Image OCR Setup Note', style: tt.titleSmall),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  controller.usingLiveApi
                      ? 'Automatic image scanning uses Gemini Vision on your Cloudflare Worker. Add your key with `npx wrangler secret put GEMINI_API_KEY`, or use "3. Paste Bill Text" right now for instant zero-key parsing.'
                      : 'Connect to your Cloudflare Worker with `GEMINI_API_KEY` for automatic image scanning, or switch to "3. Paste Bill Text" for instant offline parsing right now.',
                  style: tt.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Upload dropzone card
        InkWell(
          onTap: _scanning ? null : _pickScreenshot,
          borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
              border: Border.all(color: cs.primary.withValues(alpha: 0.45), width: 1.5),
            ),
            child: Column(
              children: [
                Icon(Icons.add_photo_alternate_outlined, size: 36, color: cs.primary),
                const SizedBox(height: 8),
                Text(
                  _screenshots.isEmpty
                      ? 'Tap to select ${_provider == 'gloan' ? 'GLoan' : _provider == 'sloan' ? 'SLoan' : 'Bill Details & My Bills'} screenshots'
                      : 'Add another screenshot (${_screenshots.length}/3 attached)',
                  style: tt.titleSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  'PNG, JPG, or WebP · Scrolling screenshots supported',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),

        if (_screenshots.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < _screenshots.length; i++)
                Container(
                  width: 150,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    border: Border.all(color: cs.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(LoanOwnerRadius.sm),
                            child: Image.memory(
                              _screenshots[i].bytes,
                              height: 100,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: InkWell(
                              onTap: () => setState(() => _screenshots.removeAt(i)),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.65),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.close, size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _screenshots[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: tt.labelSmall,
                      ),
                      Text(
                        '${(_screenshots[i].bytes.length / 1024).round()} KB',
                        style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],

        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _tabIndex = 0),
              icon: const Icon(Icons.help_outline, size: 16),
              label: const Text('View Screenshot Guide'),
            ),
            FilledButton.icon(
              onPressed: _scanning || _screenshots.isEmpty
                  ? null
                  : () => _runScan(controller, useImages: true),
              icon: _scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_fix_high, size: 18),
              label: Text(_scanning ? 'Scanning...' : 'Scan Screenshot(s)'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasteTextTab(BuildContext context, LoanOwnerController controller) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Select Provider', style: tt.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in const [
              ('spaylater', 'Shopee SPayLater'),
              ('sloan', 'Shopee SLoan'),
              ('gloan', 'GCash GLoan'),
            ])
              OrchardFilterChip(
                label: p.$2,
                selected: _provider == p.$1,
                onTap: () => setState(() => _provider = p.$1),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'On Android, open your screenshot in Photos / Google Lens, tap "Copy text", and paste it below. Parses every [k/n] item, Cash Advance, Due Date, and Overdue monthly bill instantly (works offline too!).',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _rawTextController,
          maxLines: 8,
          style: LoanOwnerTheme.monoSm(context),
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            alignLabelWithHint: true,
            hintText:
                'Dec 2026 Bill Details\nUnpaid Amount ₱5,746.99\nDue Date 15 Jan 2027\n05 Dec - 04 Jan\n[2/12] Cash Advance (Converted to SLoans) ₱225.84\n[3/12] Infinix XPAD 30e Series ₱1,389.08\n...\nNov Overdue Due Date 15 Dec 2026 ₱6,551.74',
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: () => setState(() => _tabIndex = 0),
              icon: const Icon(Icons.help_outline, size: 16),
              label: const Text('How to Capture'),
            ),
            FilledButton.icon(
              onPressed: _scanning || _rawTextController.text.trim().isEmpty
                  ? null
                  : () => _runScan(controller, useImages: false),
              icon: _scanning
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bolt, size: 18),
              label: Text(_scanning ? 'Parsing...' : 'Parse Bill Text'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReviewStep(BuildContext context, LoanOwnerController controller) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final scanned = _scanned!;
    final selectedItems = _reviewItems.where((i) => i.selected).toList();
    final selectedBills = _reviewBills.where((b) => b.selected).toList();
    final selectedLoans = _reviewLoans.where((l) => l.selected).toList();
    final selectedItemsMonthly = roundPesos(
      selectedItems.fold<double>(0.0, (s, i) => s + i.monthlyAmount),
    );
    final selectedBillsTotal = roundPesos(
      selectedBills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
    );
    final selectedLoansRemaining = roundPesos(
      selectedLoans.fold<double>(0.0, (s, l) => s + l.remainingAmount),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Summary KPI strip
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _ReviewStat(
                label: 'Provider',
                value: _provider == 'spaylater'
                    ? 'SPayLater'
                    : _provider == 'gloan'
                        ? 'GLoan'
                        : 'SLoan',
              ),
              _ReviewStat(
                label: 'Due Day',
                value: '${formatOrdinalDay(scanned.billingDay)} / mo',
              ),
              if (selectedLoans.isNotEmpty)
                _ReviewStat(
                  label: 'Loans (${selectedLoans.length})',
                  value: '${formatPeso(selectedLoansRemaining, alwaysShowCentavos: true)} left',
                  valueColor: cs.primary,
                )
              else ...[
                _ReviewStat(
                  label: 'Items (${selectedItems.length})',
                  value: '${formatPeso(selectedItemsMonthly, alwaysShowCentavos: true)}/mo',
                  valueColor: cs.primary,
                ),
                if (selectedBills.isNotEmpty)
                  _ReviewStat(
                    label: 'Unpaid Bills (${selectedBills.length})',
                    value: formatPeso(selectedBillsTotal, alwaysShowCentavos: true),
                    valueColor: cs.tertiary,
                  ),
              ],
            ],
          ),
        ),

        if (scanned.warnings.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final w in scanned.warnings)
                  Text('• $w', style: tt.bodySmall),
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),
        if (_reviewLoans.isNotEmpty) ...[
          // Planet Destination Banner for SLoan / GLoan!
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (_reviewLoans.first.provider == 'gloan'
                      ? const Color(0xFF1A73E8)
                      : cs.primary)
                  .withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              border: Border.all(
                color: (_reviewLoans.first.provider == 'gloan'
                        ? const Color(0xFF1A73E8)
                        : cs.primary)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                Image.asset(
                  planetStageAssetPath(_reviewLoans.first.provider, 3),
                  width: 44,
                  height: 44,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(Icons.public, size: 32),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Planting onto ${planetDisplayName(_reviewLoans.first.provider)}',
                        style: tt.titleSmall,
                      ),
                      Text(
                        'Each loan becomes its own Land inside this Planet. Existing loans with the same Loan ID or Start Date will sync automatically (no duplicates).',
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text('Scanned Loans (${selectedLoans.length}/${_reviewLoans.length})', style: tt.titleSmall),
          const SizedBox(height: 6),
          for (var i = 0; i < _reviewLoans.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _reviewLoans[i].selected,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() {
                      _reviewLoans[i] = _reviewLoans[i].copyWith(selected: v ?? true);
                    }),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_reviewLoans[i].name, style: tt.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          '${_reviewLoans[i].lenderName}'
                          '${_reviewLoans[i].startDate.isNotEmpty ? ' · Started ${formatMonthDayYear(_reviewLoans[i].startDate)}' : ''}'
                          '${_reviewLoans[i].externalLoanId.isNotEmpty ? ' · ID ${_reviewLoans[i].externalLoanId}' : ''}',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              '${formatPeso(_reviewLoans[i].monthlyDue, alwaysShowCentavos: true)}/mo · Due ${formatOrdinalDay(_reviewLoans[i].billingDay)}',
                              style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                            ),
                            Text(
                              '${_reviewLoans[i].paidInstallments}/${_reviewLoans[i].termMonths} paid',
                              style: LoanOwnerTheme.monoSm(context, color: cs.secondary),
                            ),
                            if (_reviewLoans[i].interestRate > 0)
                              Text(
                                '${formatRate(_reviewLoans[i].interestRate)}/mo',
                                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            if (_reviewLoans[i].protectionFeeAmount > 0)
                              Text(
                                'Prot. ${formatPeso(_reviewLoans[i].protectionFeeAmount)}',
                                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Total ${formatPeso(_reviewLoans[i].totalPayable, alwaysShowCentavos: true)} · Paid ${formatPeso(_reviewLoans[i].paidAmount, alwaysShowCentavos: true)} · ${formatPeso(_reviewLoans[i].remainingAmount, alwaysShowCentavos: true)} left',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ] else if (widget.targetLand == null) ...[
          TextField(
            controller: _landNameController,
            decoration: const InputDecoration(
              labelText: 'Land Hub Name',
              hintText: 'SPayLater Hub',
            ),
          ),
          const SizedBox(height: 10),
        ] else ...[
          CheckboxListTile(
            value: _replaceExisting,
            onChanged: (v) => setState(() => _replaceExisting = v ?? false),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('Replace existing items/bills in ${widget.targetLand!.name}', style: tt.bodySmall),
            subtitle: Text(
              'Leave unchecked to add/merge on top of existing items.',
              style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
        ],

        // Monthly Bills section (only shown when importing SPayLater bills directly)
        if (_reviewLoans.isEmpty && _reviewBills.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Monthly Bills (${selectedBills.length}/${_reviewBills.length})', style: tt.titleSmall),
          const SizedBox(height: 6),
          for (var i = 0; i < _reviewBills.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _reviewBills[i].status == 'overdue'
                    ? cs.errorContainer.withValues(alpha: 0.35)
                    : cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                border: Border.all(
                  color: _reviewBills[i].status == 'overdue' ? cs.error.withValues(alpha: 0.4) : cs.outlineVariant,
                ),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: _reviewBills[i].selected,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() {
                      _reviewBills[i] = _reviewBills[i].copyWith(selected: v ?? true);
                    }),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(_reviewBills[i].monthLabel, style: tt.titleSmall),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: _reviewBills[i].status == 'overdue'
                                    ? cs.error
                                    : cs.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _reviewBills[i].status == 'overdue'
                                    ? 'Overdue'
                                    : _reviewBills[i].status == 'paid'
                                        ? 'Paid'
                                        : 'Unpaid',
                                style: tt.labelSmall?.copyWith(
                                  color: _reviewBills[i].status == 'overdue'
                                      ? cs.onError
                                      : cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Due ${InstallmentCalculator.formatShortDateWithYear(_reviewBills[i].dueDate)}'
                          '${_reviewBills[i].cycleLabel.isNotEmpty ? ' · ${_reviewBills[i].cycleLabel}' : ''}',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatPeso(_reviewBills[i].billAmount, alwaysShowCentavos: true),
                    style: LoanOwnerTheme.monoSm(
                      context,
                      color: _reviewBills[i].status == 'overdue' ? cs.error : cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
        ],

        // Installment Items section with per-item Owner dropdown!
        if (_reviewItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Installment Items (${selectedItems.length}/${_reviewItems.length})',
            style: tt.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            'Assign any shared order to a co-owner so LoanOwner splits each monthly bill automatically.',
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _reviewItems.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                border: Border.all(color: cs.outlineVariant),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Checkbox(
                    value: _reviewItems[i].selected,
                    visualDensity: VisualDensity.compact,
                    onChanged: (v) => setState(() {
                      _reviewItems[i] = _reviewItems[i].copyWith(selected: v ?? true);
                    }),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: cs.primaryContainer,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _reviewItems[i].bracketTag,
                                style: LoanOwnerTheme.monoSm(context, color: cs.onPrimaryContainer),
                              ),
                            ),
                            if (_reviewItems[i].itemType == 'cash_advance')
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                  color: cs.tertiaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Cash Advance',
                                  style: tt.labelSmall?.copyWith(color: cs.onTertiaryContainer),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(_reviewItems[i].name, style: tt.bodySmall),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${formatPeso(_reviewItems[i].monthlyAmount, alwaysShowCentavos: true)}/mo · '
                              '${_reviewItems[i].remainingTerms} left (${formatPeso(_reviewItems[i].remainingAmount, alwaysShowCentavos: true)})',
                              style: LoanOwnerTheme.monoSm(context, color: cs.primary),
                            ),
                            if (controller.caretakers.length > 1)
                              DropdownButton<String>(
                                value: controller.caretakers.any((c) => c.id == _reviewItems[i].caretakerId)
                                    ? _reviewItems[i].caretakerId
                                    : controller.caretakers.first.id,
                                isDense: true,
                                underline: const SizedBox.shrink(),
                                style: tt.labelSmall?.copyWith(color: cs.onSurface),
                                items: [
                                  for (final ct in controller.caretakers)
                                    DropdownMenuItem(
                                      value: ct.id,
                                      child: Text(ct.isSelf ? 'You' : ct.name),
                                    ),
                                ],
                                onChanged: (val) => setState(() {
                                  _reviewItems[i] = _reviewItems[i].copyWith(caretakerId: val);
                                }),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],

        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          alignment: WrapAlignment.spaceBetween,
          children: [
            OutlinedButton.icon(
              onPressed: _importing
                  ? null
                  : () => setState(() {
                        _scanned = null;
                        _error = null;
                      }),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back'),
            ),
            FilledButton.icon(
              onPressed: _importing ? null : () => _confirmImport(controller),
              icon: _importing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_circle_outline, size: 18),
              label: Text(
                _importing
                    ? 'Importing...'
                    : selectedLoans.isNotEmpty
                        ? 'Import ${selectedLoans.length} ${selectedLoans.length == 1 ? 'Loan' : 'Loans'} to ${planetDisplayName(selectedLoans.first.provider)}'
                        : 'Import ${selectedItems.length} Items & ${selectedBills.length} Bills',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GuideChecklistRow extends StatelessWidget {
  const _GuideChecklistRow({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            ok ? Icons.check_circle_outline : Icons.shield_outlined,
            size: 16,
            color: ok ? cs.secondary : cs.error,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: tt.bodySmall)),
        ],
      ),
    );
  }
}

class _ReviewStat extends StatelessWidget {
  const _ReviewStat({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: tt.labelSmall),
        Text(value, style: LoanOwnerTheme.monoSm(context, color: valueColor)),
      ],
    );
  }
}
