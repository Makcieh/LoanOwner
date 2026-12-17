import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../theme/loanowner_theme.dart';
import '../utils/apk_downloader.dart';
import 'tactile_components.dart';

/// Configuration and URL resolution for the official LoanOwner Android APK download.
class ApkDownloadConfig {
  ApkDownloadConfig._();

  static const String appVersion = '0.1.0';
  static const String apkFileName = 'loanowner-v$appVersion.apk';

  /// Optional compile-time override:
  /// `flutter build web --dart-define=APK_DOWNLOAD_URL=https://...`
  static const String configuredUrl = String.fromEnvironment('APK_DOWNLOAD_URL');

  /// Default public Google Drive share link for the Android APK.
  static const String googleDriveUrl =
      'https://drive.google.com/file/d/1vgUe-YTpFHx0_Ije3Qg189csgTl76Jnw/view?usp=sharing';

  /// Allows widget tests running on the VM to exercise the web-only QR widgets.
  @visibleForTesting
  static bool forceShowForTest = false;

  static bool get shouldShowWebQr => kIsWeb || forceShowForTest;

  /// Primary download URL encoded in the QR code and used by Download buttons.
  static String defaultDownloadUrl() {
    if (configuredUrl.isNotEmpty) return configuredUrl;
    return googleDriveUrl;
  }
}

/// Tactile inline QR card shown on Web Sign In / Sign Up views so desktop visitors
/// can scan and install the Android APK right away.
class ApkDownloadQrCard extends StatelessWidget {
  const ApkDownloadQrCard({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!ApkDownloadConfig.shouldShowWebQr) {
      return const SizedBox.shrink();
    }

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final downloadUrl = ApkDownloadConfig.defaultDownloadUrl();
    final qrSize = compact ? 76.0 : 92.0;

    return OrchardCard(
      padding: EdgeInsets.all(compact ? 12 : 14),
      borderRadius: LoanOwnerRadius.lg,
      backgroundColor: cs.surfaceContainerLowest,
      borderColor: cs.outlineVariant,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          InkWell(
            onTap: () => showApkDownloadDialog(context),
            borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
            child: Tooltip(
              message: 'Click to enlarge QR code',
              child: _QrBadgeBox(
                data: downloadUrl,
                size: qrSize,
                showCenterLogo: false,
              ),
            ),
          ),
          const SizedBox(width: 14),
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
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: cs.secondaryContainer,
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.android, size: 13, color: cs.onSecondaryContainer),
                          const SizedBox(width: 4),
                          Text(
                            'v${ApkDownloadConfig.appVersion} APK',
                            style: tt.labelSmall?.copyWith(
                              color: cs.onSecondaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Get the Android App', style: tt.titleSmall),
                const SizedBox(height: 2),
                Text(
                  'Scan the QR code with your phone to download and install LoanOwner.',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        final started = triggerApkDownload(
                          downloadUrl,
                          fileName: ApkDownloadConfig.apkFileName,
                        );
                        if (!started) {
                          showApkDownloadDialog(context);
                        }
                      },
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Download APK'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showApkDownloadDialog(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.qr_code_2, size: 16),
                      label: const Text('Enlarge QR'),
                    ),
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

/// Opens the full-size Android APK QR download dialog on Web.
Future<void> showApkDownloadDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => const _ApkDownloadDialog(),
  );
}

class _ApkDownloadDialog extends StatelessWidget {
  const _ApkDownloadDialog();

  Future<void> _copyLink(BuildContext context, String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('APK download link copied to clipboard.')),
    );
  }

  void _downloadDirectly(BuildContext context, String url) {
    final started = triggerApkDownload(
      url,
      fileName: ApkDownloadConfig.apkFileName,
    );
    if (!started && context.mounted) {
      _copyLink(context, url);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final url = ApkDownloadConfig.defaultDownloadUrl();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LoanOwnerRadius.xl),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const LoanOwnerLogo(size: 40, borderRadius: 10),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Download Android APK', style: tt.headlineSmall),
                        Text(
                          'LoanOwner v${ApkDownloadConfig.appVersion} · Google Drive',
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Center(
                child: _QrBadgeBox(
                  data: url,
                  size: 206,
                  showCenterLogo: true,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Point your Android camera or QR scanner above to download ${ApkDownloadConfig.apkFileName} from Google Drive.',
                textAlign: TextAlign.center,
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Text(
                  url,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LoanOwnerTheme.monoSm(context, color: cs.onSurfaceVariant),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => _copyLink(context, url),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy Link'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _downloadDirectly(context, url),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('Download APK'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Tip: On Android, allow "Install unknown apps" for your browser when opening the downloaded APK.',
                textAlign: TextAlign.center,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QrBadgeBox extends StatelessWidget {
  const _QrBadgeBox({
    required this.data,
    required this.size,
    required this.showCenterLogo,
  });

  final String data;
  final double size;
  final bool showCenterLogo;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all(showCenterLogo ? 12 : 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
        border: Border.all(color: cs.outlineVariant, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          QrImageView(
            data: data,
            version: QrVersions.auto,
            size: size,
            padding: EdgeInsets.zero,
            backgroundColor: Colors.white,
            errorCorrectionLevel: QrErrorCorrectLevel.H,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Color(0xFF231914),
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Color(0xFF231914),
            ),
          ),
          if (showCenterLogo)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const LoanOwnerLogo(size: 34, borderRadius: 8),
            ),
        ],
      ),
    );
  }
}
