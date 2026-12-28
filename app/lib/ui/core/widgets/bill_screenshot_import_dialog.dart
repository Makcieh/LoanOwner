import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../../data/services/cloudflare_api_client.dart';
import '../../../domain/models/models.dart';
import '../theme/loanowner_theme.dart';
import '../utils/formatters.dart';
import 'loan_owner_field.dart';
import 'recommended_screenshot_examples.dart';

/// Opens the guided Screenshot & Bill Text Importer for PayLater, SLoan, and GLoan.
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
  const _PickedScreenshot({required this.name, required this.bytes, required this.mimeType});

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
  final _scroll = ScrollController();
  Completer<void>? _activeScan;
  final _rawTextController = TextEditingController();
  final _landNameController = TextEditingController();

  late int _tabIndex; // 0 = Guide, 1 = Upload Screenshot, 2 = Paste Text
  late String _provider;
  final List<_PickedScreenshot> _screenshots = [];
  bool? _visionAvailable;
  ScannerUsage? _usage;
  Timer? _refresh;
  int _statusVersion = 0;
  bool _limited = false;
  DateTime? _retryAt;
  bool _picking = false;
  int _pickerId = 0;
  double? _upload;
  int _reading = 0;
  int _selected = 0;
  bool get _paused => _retryAt != null;
  bool get _scanning => _activeScan != null;
  bool _importing = false;
  bool get _isTikTok => _provider == 'tiktok';
  int get _maxScreenshots => _isTikTok ? 4 : 3;
  int _alreadyListed = 0;
  bool _hasRecordedPayment = false;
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
    _provider = widget.targetLand?.billScanProvider ??
        (_providers.containsKey(widget.initialProvider) ? widget.initialProvider : 'spaylater');
    _landNameController.text = widget.targetLand?.name ?? _defaultLandName;
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkVisionStatus());
  }

  @override
  void dispose() {
    _activeScan?.complete();
    _refresh?.cancel();
    _scroll.dispose();
    _rawTextController.dispose();
    _landNameController.dispose();
    super.dispose();
  }

  Future<void> _checkVisionStatus() async {
    if (!mounted) return;
    final controller = LoanOwnerScope.of(context);
    final version = ++_statusVersion;
    final status = await controller.scannerStatus();
    if (mounted && version == _statusVersion && status != null) {
      setState(() {
        _visionAvailable = status.configured;
        _setUsage(status.usage);
      });
    }
  }

  void _setUsage(ScannerUsage? usage, {bool limited = false}) {
    _refresh?.cancel();
    _usage = usage;
    final seconds = usage?.retryAfterSeconds ?? 0;
    _limited = limited || seconds > 0;
    final now = DateTime.now();
    _retryAt = seconds > 0 ? now.add(Duration(seconds: seconds)) : null;
    final next = _retryAt ?? usage?.resetAt;
    if (next == null || !next.isAfter(now)) return;
    _refresh = Timer(next.difference(now), () {
      if (!mounted) return;
      setState(() {
        _retryAt = null;
        _limited = false;
        _usage = null;
      });
      _checkVisionStatus();
    });
  }

  Future<void> _pickScreenshot() async {
    final slots = _maxScreenshots - _screenshots.length;
    if (slots <= 0 || _picking || _scanning) return;
    final id = ++_pickerId;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _picking = true;
      _error = null;
      _reading = _selected = 0;
    });
    final provider = _provider;
    try {
      final List<XFile> files;
      if (_isTikTok && slots > 1) {
        files = await _picker.pickMultiImage(
          imageQuality: 85, maxWidth: 1080, maxHeight: 2560, limit: slots,
        );
      } else {
        final file = await _picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: _isTikTok ? 85 : 90,
          maxWidth: _isTikTok ? 1080 : _provider == 'gloan' ? 1440 : null,
          maxHeight: _isTikTok ? 2560 : null,
        );
        files = [?file];
      }
      if (!mounted || id != _pickerId || provider != _provider || files.isEmpty) return;
      if (files.length > slots) {
        _showError('Select up to $slots more screenshots for this statement.');
        return;
      }
      final picked = <_PickedScreenshot>[];
      for (final file in files) {
        setState(() {
          _reading = picked.length + 1;
          _selected = files.length;
        });
        final bytes = await file.readAsBytes();
        if (!mounted || id != _pickerId || provider != _provider) return;
        // The picker can re-encode an image without changing its original name.
        final mime = switch (bytes) {
          [0x89, 0x50, 0x4e, 0x47, ...] => 'image/png',
          [0xff, 0xd8, 0xff, ...] => 'image/jpeg',
          [82, 73, 70, 70, _, _, _, _, 87, 69, 66, 80, ...] => 'image/webp',
          _ => null,
        };
        if (mime == null) {
          _showError('Choose a PNG, JPG, or WebP screenshot.');
          return;
        }
        // The Worker accepts up to 12 million base64 characters per image.
        if (bytes.length > 9000000) {
          _showError('This screenshot exceeds 9 MB. Crop it or split it into smaller screenshots.');
          return;
        }
        picked.add(_PickedScreenshot(name: file.name, bytes: bytes, mimeType: mime));
      }
      setState(() {
        _error = null;
        _screenshots.addAll(picked);
      });
    } catch (e) {
      if (!mounted || id != _pickerId) return;
      _showError('Could not read the selected image. Please try another screenshot.');
    } finally {
      if (mounted && id == _pickerId) setState(() => _picking = false);
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _cancelScan() {
    _activeScan?.complete();
    setState(() => _activeScan = null);
  }

  Future<void> _runScan(LoanOwnerController controller, {required bool useImages}) async {
    if (_scanning || _picking || (useImages && _paused)) return;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    FocusScope.of(context).unfocus();
    final scan = Completer<void>();
    setState(() {
      _activeScan = scan;
      _upload = useImages && kIsWeb ? 0 : null;
      if (useImages) _limited = false;
      _error = null;
    });
    try {
      if (useImages) {
        // Paint the busy state before the synchronous encoding of large images.
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || scan.isCompleted) return;
      }
      final result = await controller.scanBill(
        onUpload: (value) {
          if (mounted && _activeScan == scan) setState(() => _upload = value);
        },
        cancelScan: scan.future,
        providerHint: _provider,
        rawText: useImages ? null : _rawTextController.text,
        images: useImages
            ? _screenshots.map((s) => (base64: base64Encode(s.bytes), mimeType: s.mimeType)).toList()
            : const [],
      );
      if (!mounted || scan.isCompleted) return;
      if ((_isTikTok || result.provider == 'tiktok') && result.provider != _provider) {
        _showError('This statement does not match the selected provider.');
        return;
      }
      if (result.items.isEmpty && result.bills.isEmpty && result.loans.isEmpty) {
        _showError(_isTikTok
            ? 'Check that this is one statement and includes Amount due and the full Due date.'
            : 'No loan or bill found. Include the due date, amounts and payment schedule.');
        return;
      }
      if (_scroll.hasClients) _scroll.jumpTo(0);
      final selfId = controller.caretakers.where((c) => c.isSelf).firstOrNull?.id;
      setState(() {
        final useDefaultName =
            _landNameController.text.trim().isEmpty || _landNameController.text == _defaultLandName;
        _scanned = result;
        _provider = result.provider;
        _alreadyListed = 0;
        final hub = widget.targetLand ?? controller.payLaterHub(PayLaterProvider.tiktok);
        final existing = _isTikTok
            ? hub?.bills.where((b) => b.billMonth == result.statementBillMonth).firstOrNull
            : null;
        _hasRecordedPayment = existing != null && (existing.isPaid || existing.paidAmount > 0);
        final matches = <MonthlyBillItem>[...?existing?.items];
        _reviewItems = result.items.map((i) {
          final index = matches.indexWhere((m) => m.name.trim().toLowerCase() == i.name.trim().toLowerCase() &&
              m.installmentIndex == i.currentInstallment && m.totalInstallments == i.totalInstallments &&
              m.monthlyAmount == i.monthlyAmount);
          if (index < 0) return i.copyWith(caretakerId: selfId);
          _alreadyListed++;
          return i.copyWith(caretakerId: matches.removeAt(index).caretakerId, selected: false);
        }).toList();
        // Loan schedules travel with the selected loans. Never import hidden
        // copies as standalone bills when a loan is deselected.
        _reviewBills = result.loans.isEmpty && !_hasRecordedPayment ? List<ScannedMonthlyBill>.from(result.bills) : [];
        _reviewLoans = List<ScannedLoanSummary>.from(result.loans);
        if (widget.targetLand == null && useDefaultName) {
          _landNameController.text = _defaultLandName;
        }
      });
    } catch (e) {
      if (!mounted || scan.isCompleted) return;
      if (useImages && e is ApiException && e.statusCode == 429) {
        ++_statusVersion;
        setState(() => _setUsage(e.usage ?? _usage, limited: true));
        if (_scroll.hasClients) _scroll.jumpTo(0);
        return;
      }
      final msg = e is ApiException ? e.message : 'Unable to scan right now. Try Paste Bill Text.';
      _showError(msg);
    } finally {
      if (mounted && !scan.isCompleted) {
        setState(() => _activeScan = null);
        if (useImages && !_limited) _checkVisionStatus();

      }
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
      _showError(e is ApiException ? e.message : 'Unable to save imported bills.');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  static const _providers = {
    'spaylater': 'Shopee SPayLater',
    'tiktok': 'TikTok PayLater',
    'sloan': 'Shopee SLoan',
    'gloan': 'GCash GLoan',
  };

  void _switchTab(int tab) {
    FocusScope.of(context).unfocus();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _tabIndex = tab;
      _error = null;
    });
  }

  String get _defaultLandName => switch (_provider) {
    'tiktok' => 'TikTok PayLater Hub',
    'gloan' => 'GLoan',
    'sloan' => 'SLoan',
    _ => 'SPayLater Hub',
  };

  void _chooseProvider(String provider) {
    if (provider == _provider) return;
    _switchTab(_tabIndex);
    setState(() {
      _provider = provider;
      if (widget.targetLand == null) _landNameController.text = _defaultLandName;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reviewing = _scanned != null;
    final choosing = !reviewing && !_scanning && !_picking;
    final art = _isTikTok || _provider == 'spaylater'
        ? landStageAssetPath('spaylater', 3)
        : planetStageAssetPath(_provider, 3);
    final title = reviewing
        ? switch (_reviewLoans.length) {
            0 => 'Review bill',
            1 => 'Review loan',
            _ => 'Review loans',
          }
        : _providers[_provider]!;
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Image.asset(
            art,
            width: 52,
            height: 52,
            filterQuality: FilterQuality.none,
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PopupMenuButton<String>(
              enabled: choosing && widget.targetLand == null,
              tooltip: 'Change provider',
              initialValue: _provider,
              position: PopupMenuPosition.under,
              onSelected: _chooseProvider,
              itemBuilder: (_) => [
                for (final p in _providers.entries)
                  CheckedPopupMenuItem(value: p.key, checked: _provider == p.key, child: Text(p.value)),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reviewing ? _providers[_provider]! : 'Import from',
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  Row(
                    children: [
                      Flexible(child: Text(title, style: tt.headlineSmall)),
                      if (choosing && widget.targetLand == null)
                        Icon(Icons.expand_more_rounded, color: cs.primary),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: _importing ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );

    return Dialog(
      backgroundColor: cs.surfaceContainerLowest,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 760),
        child: LayoutBuilder(
          builder: (context, box) {
            // On short screens (especially with the keyboard open), let the
            // header scroll away so that the text field remains usable.
            final compact = box.maxHeight < 420 || MediaQuery.textScalerOf(context).scale(16) > 22;
            final footer = _buildActions(controller);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!compact) header,
                Flexible(
                  child: Scrollbar(
                    controller: _scroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (compact) header,
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (choosing) ...[
                                  _ImportTabs(selected: _tabIndex, onSelected: _switchTab),
                                  const SizedBox(height: 18),
                                ],
                                if (choosing && _tabIndex != 2 && (_limited || (_tabIndex == 1 && _usage != null && _visionAvailable == true))) ...[
                                  _usagePanel(context),
                                  const SizedBox(height: 12),
                                ],
                                if (_error != null) ...[
                                  Semantics(
                                    liveRegion: true,
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: cs.errorContainer,
                                        borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                                      ),
                                      child: Text(
                                        _error!,
                                        style: tt.bodyMedium?.copyWith(color: cs.onErrorContainer),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                if (_picking)
                                  _ScanStatus(
                                    title: _selected == 0 ? 'Choose screenshots' : 'Preparing image $_reading of $_selected',
                                    hint: _selected == 0 ? 'Select images from your device.' : 'Checking file type and size before upload.',
                                    icon: Icons.photo_library_outlined,
                                  )
                                else if (_scanning)
                                  _scanProgress()
                                else if (reviewing)
                                  _buildReviewStep(context, controller)
                                else if (_tabIndex == 0)
                                  _buildCaptureGuideTab(context)
                                else if (_tabIndex == 1)
                                  _buildUploadScreenshotTab(context)
                                else
                                  _buildPasteTextTab(context),
                              ],
                            ),
                          ),
                          if (compact) footer,
                        ],
                      ),
                    ),
                  ),
                ),
                if (!compact) footer,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildActions(LoanOwnerController controller) {
    final loans = _reviewLoans.where((l) => l.selected).length;
    final items = _reviewItems.where((i) => i.selected).length;
    final bills = _reviewBills.where((b) => b.selected).length;
    final count = _screenshots.length;
    final reviewing = _scanned != null;
    final String label;
    final IconData icon;
    final VoidCallback? action;
    if (_picking) {
      label = 'Cancel';
      icon = Icons.close;
      action = () => setState(() {
        ++_pickerId;
        _picking = false;
      });
    } else if (_scanning) {
      label = 'Cancel scan';
      icon = Icons.close;
      action = _cancelScan;
    } else if (reviewing) {
      label = _importing
          ? 'Importing…'
          : _reviewLoans.isNotEmpty
          ? 'Import $loans ${loans == 1 ? 'loan' : 'loans'}'
          : 'Import $items ${items == 1 ? 'item' : 'items'} & $bills ${bills == 1 ? 'bill' : 'bills'}';
      icon = Icons.check_rounded;
      action = _importing || loans + items + bills == 0 ? null : () => _confirmImport(controller);
    } else if (_tabIndex == 2) {
      label = 'Review text';
      icon = Icons.text_snippet_outlined;
      action = _rawTextController.text.trim().isEmpty ? null : () => _runScan(controller, useImages: false);
    } else if (_visionAvailable == false || _paused) {
      label = 'Paste bill text';
      icon = Icons.content_paste_rounded;
      action = () => _switchTab(2);
    } else if (_tabIndex == 0 || count == 0) {
      label = count == 0 ? 'Choose screenshots' : 'View screenshots';
      icon = Icons.add_photo_alternate_outlined;
      action = () {
        _switchTab(1);
        if (count == 0) _pickScreenshot();
      };
    } else {
      label = _error != null ? 'Try again' : 'Scan $count ${count == 1 ? 'screenshot' : 'screenshots'}';
      icon = _error != null ? Icons.refresh_rounded : Icons.document_scanner_outlined;
      action = () => _runScan(controller, useImages: true);
    }

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (reviewing) ...[
            IconButton.outlined(
              tooltip: 'Back to input',
              onPressed: _importing
                  ? null
                  : () {
                      _switchTab(_tabIndex);
                      setState(() => _scanned = null);
                    },
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: _scanning || _picking
                ? OutlinedButton.icon(onPressed: action, icon: Icon(icon, size: 18), label: Text(label))
                : FilledButton.icon(
                    onPressed: action,
                    icon: _importing
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(icon, size: 19),
                    label: Text(label, textAlign: TextAlign.center),
                  ),
          ),
        ],
      ),
    );
  }

  String get _captureTip => switch (_provider) {
    'tiktok' =>
      'Start with Amount due and Due date. Scroll down and overlap one full row between screenshots. Include any Refund labels. Use up to four images of one statement.',
    'gloan' =>
      'Expand “View Breakdown of Charges”. Include the due date, total due, amount paid and payment schedule.',
    'sloan' =>
      'Capture all repayment rows in Loan Details, or use Outstanding Loans to add several loans at once.',
    _ =>
      'Include the installment rows in Bill Details. Add My Bills to capture overdue and upcoming payments.',
  };

  Widget _buildCaptureGuideTab(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('What to capture', style: tt.titleMedium),
        const SizedBox(height: 4),
        Text(_captureTip, style: tt.bodyMedium),
        const SizedBox(height: 14),
        RecommendedScreenshotExamples(provider: _provider),
        const SizedBox(height: 16),
        const _GuideChecklistRow(ok: true, text: 'Check that the dates and centavos are readable.'),
        const _GuideChecklistRow(ok: false, text: 'Hide passwords, PINs, one-time codes and card numbers.'),
      ],
    );
  }

  void _previewScreenshot(_PickedScreenshot shot) {
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.all(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ListTile(
              title: Text(shot.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                tooltip: 'Close preview',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                maxScale: 12,
                child: SizedBox.expand(child: Image.memory(shot.bytes, fit: BoxFit.contain)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scanProgress() {
    if (_tabIndex == 2) {
      return const _ScanStatus(
        title: 'Reading bill text…',
        icon: Icons.text_snippet_outlined,
        hint: 'You’ll review the details before importing.',
      );
    }
    final count = _screenshots.length;
    final what = '$count ${count == 1 ? 'screenshot' : 'screenshots'}';
    final progress = _upload;
    if (progress != null && progress < 1) {
      return _ScanStatus(
        title: 'Uploading $what…',
        icon: Icons.cloud_upload_outlined,
        progress: progress > 0 ? progress : null,
        hint: 'Keep this window open. You can cancel without losing your selection.',
      );
    }
    return _ScanStatus(
      title: progress == null ? 'Uploading and scanning $what…' : 'Scanning $what…',
      icon: Icons.document_scanner_outlined,
      hint: _isTikTok
          ? 'Each screenshot is read separately. Slow pages retry once. You can cancel without losing your selection.'
          : 'You can cancel and retry without choosing your images again.',
    );
  }

  Widget _usagePanel(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final usage = _usage;
    final retry = _retryAt;
    final daily = retry != null && usage != null && retry.difference(usage.resetAt).inSeconds.abs() < 5;
    final time = DateFormat('MMM d, h:mm a');
    final count = _isTikTok ? _screenshots.length : 1;
    final accent = _limited ? cs.error : cs.primary;
    return Semantics(
      liveRegion: _limited,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
          border: Border.all(color: accent.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(_limited ? Icons.hourglass_top_rounded : Icons.speed_rounded, size: 19, color: accent),
              const SizedBox(width: 8),
              Expanded(child: Text(
                daily ? 'Daily scan limit reached' : _limited ? 'Scanner limit reached' : 'Shared scanner limits',
                style: tt.titleSmall?.copyWith(color: accent),
              )),
            ]),
            const SizedBox(height: 5),
            if (usage != null) ...[
              Text('${usage.dailyLimit} requests per day · ${usage.minuteLimit} per minute', style: tt.bodyMedium),
              if (usage.startedAt != null)
                Text('LoanOwner sent ${usage.requests} since ${time.format(usage.startedAt!)}.', style: tt.bodySmall),
              if (!daily) Text('Daily reset · ${time.format(usage.resetAt)}', style: tt.bodySmall),
            ],
            if (_limited) ...[
              const SizedBox(height: 6),
              Text(retry == null
                  ? 'No retry time was provided. Try later or paste the bill text.'
                  : daily ? 'Daily reset · ${time.format(usage.resetAt)}' : 'Try again at ${DateFormat('h:mm:ss a').format(retry)}.',
                  style: tt.bodyMedium),
              if (_screenshots.isNotEmpty) Text('Your screenshots are still selected.', style: tt.bodySmall),
              if (!_paused)
                TextButton(onPressed: () => _switchTab(2), child: const Text('Paste text instead')),
            ] else if (_isTikTok)
              Text(count == 0 ? 'Each screenshot uses one request. Retries use more.'
                  : 'This scan starts with $count ${count == 1 ? 'request' : 'requests'}. Retries use more.',
                  style: tt.bodySmall),
            if (!_limited) Text('Paste text uses no image requests.', style: tt.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadScreenshotTab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (_visionAvailable == false) {
      return Column(
        children: [
          Icon(Icons.content_paste_go_rounded, size: 36, color: cs.primary),
          const SizedBox(height: 12),
          Text('Screenshot scanning is unavailable', textAlign: TextAlign.center, style: tt.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Open your screenshot in Photos or Google Lens and copy the text. You can still review and import the details here.',
            textAlign: TextAlign.center,
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_screenshots.isEmpty)
          Material(
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
              side: BorderSide(color: cs.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _pickScreenshot,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
                child: Column(
                  children: [
                    Icon(Icons.add_photo_alternate_outlined, size: 38, color: cs.primary),
                    const SizedBox(height: 10),
                    Text('Add up to $_maxScreenshots screenshots', style: tt.titleMedium, textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    Text('PNG, JPG or WebP · 9 MB each', style: tt.bodySmall, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          )
        else ...[
          Text('Screenshots (${_screenshots.length}/$_maxScreenshots)', style: tt.titleMedium),
          const SizedBox(height: 4),
          for (final shot in _screenshots)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(LoanOwnerRadius.sm),
                child: Image.memory(shot.bytes, width: 44, height: 56, cacheWidth: 132, fit: BoxFit.cover),
              ),
              title: Text(shot.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleSmall),
              subtitle: Text(
                '${(shot.bytes.length / 1024).ceil()} KB · Preview',
                style: tt.bodySmall?.copyWith(color: cs.primary),
              ),
              onTap: () => _previewScreenshot(shot),
              trailing: IconButton(
                tooltip: 'Remove ${shot.name}',
                onPressed: () => setState(() {
                  _error = null;
                  _screenshots.remove(shot);
                }),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ),
          if (_screenshots.length < _maxScreenshots)
            OutlinedButton.icon(
              onPressed: _pickScreenshot,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add another screenshot'),
            ),
        ],
        const SizedBox(height: 18),
        Text('Before you scan', style: tt.titleSmall),
        const SizedBox(height: 8),
        _GuideChecklistRow(ok: true, text: _captureTip),
        const _GuideChecklistRow(
          ok: false,
          text: 'Gemini processes these images. Hide PINs, one-time codes and card numbers.',
        ),
        if (_error != null)
          TextButton(onPressed: () => _switchTab(2), child: const Text('Paste text instead')),
      ],
    );
  }

  Widget _buildPasteTextTab(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final example = switch (_provider) {
      'tiktok' => 'Amount due ₱125.00\nDue date Jan 5, 2027\nTotal statement ₱125.00\n[2/6] Desk lamp ₱125.00\nOct 9',
      'gloan' =>
        'Loan Due on Dec 29, 2026\nTotal Amount Due ₱314.06\nAmount Paid ₱0.00 out of 2,827.70\nPayment Schedule 0 of 9 paid',
      'sloan' =>
        'Outstanding Loans\nWithdraw Date: 24 May 2026\n₱9,500\n₱1,280.91 due on every 24th\n5/12 unpaid',
      _ =>
        'Dec 2026 Bill Details\nUnpaid Amount ₱5,746.99\nDue Date 15 Jan 2027\n[2/12] Cash Advance ₱225.84',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bill text', style: tt.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Copy the text from your screenshot using Photos or Google Lens. You can check the details before importing.',
          style: tt.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _rawTextController,
          minLines: 5,
          maxLines: 9,
          style: LoanOwnerTheme.monoSm(context),
          onChanged: (_) => setState(() => _error = null),
          decoration: InputDecoration(
            hintText: example,
            hintMaxLines: 7,
            suffixIcon: _rawTextController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear text',
                    onPressed: () => setState(() {
                      _error = null;
                      _rawTextController.clear();
                    }),
                    icon: const Icon(Icons.clear_rounded),
                  ),
          ),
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
    final selectedLoans = _reviewLoans.where((l) => l.selected);
    final selectedItemsMonthly = roundPesos(selectedItems.fold<double>(0.0, (s, i) => s + i.monthlyAmount));
    final selectedBillsTotal = roundPesos(
      selectedBills.where((b) => b.status != 'paid').fold<double>(0.0, (s, b) => s + b.billAmount),
    );
    final selectedLoansRemaining = roundPesos(
      selectedLoans.fold<double>(0.0, (s, l) => s + l.remainingAmount),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_reviewLoans.isNotEmpty) ...[
          Text('Destination · ${planetDisplayName(_reviewLoans.first.provider)}', style: tt.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Check the amounts and due dates. A matching loan ID updates the existing loan.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (_reviewLoans.length > 1) ...[
            const SizedBox(height: 12),
            Text(
              '${selectedLoans.length} of ${_reviewLoans.length} selected · ${formatPeso(selectedLoansRemaining, alwaysShowCentavos: true)} left',
              style: tt.titleSmall?.copyWith(color: cs.primary),
            ),
          ],
        ] else
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              _ReviewStat(label: 'Due day', value: formatOrdinalDay(scanned.billingDay)),
              if (selectedItems.isNotEmpty)
                _ReviewStat(
                  label: 'Items (${selectedItems.length})',
                  value: '${formatPeso(selectedItemsMonthly, alwaysShowCentavos: true)}/mo',
                  valueColor: cs.primary,
                ),
              if (selectedBills.isNotEmpty)
                _ReviewStat(
                  label: _isTikTok ? 'Amount due' : 'Unpaid bills (${selectedBills.where((b) => b.status != 'paid').length})',
                  value: formatPeso(selectedBillsTotal, alwaysShowCentavos: true),
                  valueColor: cs.tertiary,
                ),
            ],
          ),

        if (_isTikTok) ...[
          const SizedBox(height: 8),
          Text('Check the amount due and installment rows. Each selected item also adds its remaining installments.',
              style: tt.bodySmall),
          if (_hasRecordedPayment)
            Text('Payments already recorded for this month. Your saved bill and payments will stay unchanged.',
                style: tt.bodySmall?.copyWith(color: cs.primary)),
          if (_alreadyListed > 0)
            Text('Skipped $_alreadyListed matching items already in this hub. Select only new purchases.',
                style: tt.bodySmall?.copyWith(color: cs.primary)),
          if (selectedBills.isNotEmpty && selectedItems.isNotEmpty && selectedItemsMonthly != selectedBillsTotal)
            Text('The item sum differs from the amount due. Check shared amounts before recording payments.',
                style: tt.bodySmall?.copyWith(color: cs.error)),
        ],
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
              children: [for (final w in scanned.warnings) Text('• $w', style: tt.bodySmall)],
            ),
          ),
        ],

        const SizedBox(height: 12),
        if (_reviewLoans.isNotEmpty) ...[
          for (var i = 0; i < _reviewLoans.length; i++)
            _LoanReviewCard(
              loan: _reviewLoans[i],
              controller: controller,
              existing: matchingLoan(controller.lands, _reviewLoans[i],
                  targetId: _reviewLoans.length == 1 ? widget.targetLand?.id : null),
              onOwner: (id) => setState(() {
                _reviewLoans[i] = _reviewLoans[i].copyWith(caretakerId: id);
              }),
              onSelected: (value) => setState(() {
                _reviewLoans[i] = _reviewLoans[i].copyWith(selected: value);
              }),
            ),
        ] else if (widget.targetLand == null) ...[
          TextField(
            controller: _landNameController,
            decoration: InputDecoration(labelText: 'Land Hub Name', hintText: _defaultLandName),
          ),
          const SizedBox(height: 10),
        ] else if (!_isTikTok) ...[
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

        // PayLater statements can include an exact amount due and individual items.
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
                  color: _reviewBills[i].status == 'overdue'
                      ? cs.error.withValues(alpha: 0.4)
                      : cs.outlineVariant,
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
          Text('Installment Items (${selectedItems.length}/${_reviewItems.length})', style: tt.titleSmall),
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
                                    DropdownMenuItem(value: ct.id, child: Text(ct.isSelf ? 'You' : ct.name)),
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
      ],
    );
  }
}

class _ImportTabs extends StatelessWidget {
  const _ImportTabs({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const labels = ['Guide', 'Upload', 'Paste text'];
    const icons = [Icons.menu_book_outlined, Icons.image_outlined, Icons.content_paste_outlined];
    return Material(
      color: cs.surfaceContainer,
      borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == selected,
                  button: true,
                  child: Material(
                    color: selected == i ? cs.surfaceContainerLowest : Colors.transparent,
                    borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 6,
                          children: [
                            if (MediaQuery.sizeOf(context).width >= 540)
                              Icon(
                                icons[i],
                                size: 18,
                                color: i == selected ? cs.primary : cs.onSurfaceVariant,
                              ),
                            Text(
                              labels[i],
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                color: i == selected ? cs.primary : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScanStatus extends StatelessWidget {
  const _ScanStatus({required this.title, required this.hint, required this.icon, this.progress});
  final String title;
  final String hint;
  final IconData icon;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 10),
      child: Column(
        children: [
          CircleAvatar(radius: 30, backgroundColor: cs.primaryContainer,
              child: Icon(icon, size: 30, color: cs.onPrimaryContainer)),
          const SizedBox(height: 14),
          Semantics(liveRegion: true, child: Text(title, style: tt.titleLarge, textAlign: TextAlign.center)),
          const SizedBox(height: 18),
          LinearProgressIndicator(value: progress, minHeight: 7,
              borderRadius: const BorderRadius.all(Radius.circular(8))),
          if (progress != null) ...[
            const SizedBox(height: 6),
            Text('${(progress! * 100).floor()}%', style: tt.labelLarge),
          ],
          const SizedBox(height: 14),
          Text(hint, textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _LoanReviewCard extends StatelessWidget {
  const _LoanReviewCard({
    required this.loan, required this.onSelected, required this.controller,
    required this.existing, required this.onOwner,
  });

  final LoanOwnerController controller;
  final LandPlot? existing;
  final ValueChanged<String> onOwner;

  final ScannedLoanSummary loan;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    String money(double amount) => formatPeso(amount, alwaysShowCentavos: true);
    final paidOff = loan.remainingAmount == 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: loan.selected ? cs.surfaceContainerLow : cs.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
        border: Border.all(color: loan.selected ? cs.primary.withValues(alpha: .55) : cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckboxListTile(
            controlAffinity: ListTileControlAffinity.trailing,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            value: loan.selected,
            onChanged: (v) => onSelected(v ?? false),
            title: Text(loan.name, style: tt.titleMedium),
            subtitle: Text(
              [
                loan.lenderName,
                if (loan.externalLoanId.isNotEmpty && !loan.name.contains(loan.externalLoanId))
                  'ID ${loan.externalLoanId}',
                if (loan.startDate.isNotEmpty) 'Started ${formatMonthDayYear(loan.startDate)}',
              ].join(' · '),
              style: tt.bodySmall,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LoanOwnerField(
                  controller: controller,
                  enabled: loan.selected,
                  shared: loan.caretakerId == null && (existing?.owners.length ?? 0) > 1,
                  ownerId: loan.caretakerId ?? existing?.soleLoanOwner?.caretakerId ??
                      controller.caretakers.where((c) => c.isSelf).firstOrNull?.id,
                  onSelected: onOwner,
                ),
                const Divider(height: 16),
                Text(
                  paidOff ? 'Paid in full' : 'Due ${formatMonthDayYear(loan.nextDueDate)}',
                  style: tt.titleSmall,
                ),
                if (!paidOff)
                  Text(
                    money(loan.monthlyDue),
                    style: LoanOwnerTheme.headline(context, fontSize: 28, color: cs.primary),
                  ),
                const SizedBox(height: 12),
                Text('${loan.paidInstallments} of ${loan.termMonths} installments paid', style: tt.bodySmall),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: loan.paidInstallments / loan.termMonths,
                  minHeight: 7,
                  color: cs.secondary,
                  backgroundColor: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 22,
                  runSpacing: 10,
                  children: [
                    _ReviewStat(label: 'Paid', value: money(loan.paidAmount), valueColor: cs.secondary),
                    _ReviewStat(label: 'Remaining', value: money(loan.remainingAmount)),
                    _ReviewStat(label: 'Total', value: money(loan.totalPayable)),
                    if (loan.interestRate > 0)
                      _ReviewStat(label: 'Monthly interest', value: formatRate(loan.interestRate)),
                    if (loan.protectionFeeAmount > 0)
                      _ReviewStat(label: 'Protection fee', value: money(loan.protectionFeeAmount)),
                    if (loan.penaltiesAmount > 0)
                      _ReviewStat(label: 'Penalties', value: money(loan.penaltiesAmount)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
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
            color: ok ? cs.secondary : cs.onSurfaceVariant,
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
