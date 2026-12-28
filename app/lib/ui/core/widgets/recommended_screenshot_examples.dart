import 'package:flutter/material.dart';
import '../theme/loanowner_theme.dart';

/// Crisp, zoom-sharp phone-frame visual examples showing the exact recommended
/// screenshots to capture for supported PayLater and loan providers.
/// Uses safe dummy numbers only (never real user Loan IDs).
class RecommendedScreenshotExamples extends StatelessWidget {
  const RecommendedScreenshotExamples({super.key, required this.provider});

  final String provider; // spaylater | tiktok | sloan | gloan

  @override
  Widget build(BuildContext context) {
    return switch (provider) {
      'tiktok' => const _PhoneMockupFrame(
        badge: 'One statement · Up to 4 images',
        badgeColor: Color(0xFFB40D42),
        title: 'TikTok PayLater statement',
        path: 'Open your monthly statement and scroll through All transactions.',
        appBarColor: Color(0xFF161616),
        appBarFg: Colors.white,
        appBarTitle: 'December statement',
        callouts: [
          _CalloutChip(ok: true, text: 'First image includes Amount due and Due date'),
          _CalloutChip(ok: true, text: 'Repeat the last row in the next image'),
        ],
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MockCenterAmount(label: 'Amount due', amount: '₱175.00', sub: 'Due date Jan 5, 2027', highlight: true),
            _MockRow(left: 'Total statement', right: '₱175.00'),
            _MockRow(left: '[2/6] Desk lamp', right: '₱125.00'),
            _MockRow(left: '[1/3] Notebook', right: '₱50.00', highlight: true),
            _MockScrollHint(text: '↓ Next image starts with Notebook'),
            _MockRow(left: '[1/3] Notebook', right: '₱50.00', highlight: true),
            _MockRow(left: '[3/6] Pencil case', right: 'Refund'),
          ],
        ),
      ),
      'gloan' => const _GLoanScreenshotExamples(),
      'sloan' => const _SLoanScreenshotExamples(),
      _ => const _SpayLaterScreenshotExamples(),
    };
  }
}

class _SpayLaterScreenshotExamples extends StatelessWidget {
  const _SpayLaterScreenshotExamples();

  @override
  Widget build(BuildContext context) {
    const shopeeOrange = Color(0xFFEE4D2D);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 500;
        final card1 = _PhoneMockupFrame(
          badge: 'Screen 1 · Required',
          badgeColor: shopeeOrange,
          title: 'Bill Details (Scroll Capture)',
          path: 'Shopee → SPayLater → Tap Current Month → Scroll Capture',
          appBarColor: Colors.white,
          appBarFg: const Color(0xFF222222),
          appBarTitle: 'Dec 2026 Bill Details',
          callouts: const [
            _CalloutChip(ok: true, text: 'Header + Unpaid Amount + Due Date'),
            _CalloutChip(ok: true, text: 'Scroll down so ALL [k/n] items show'),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              _MockCenterAmount(
                label: 'Unpaid Amount',
                amount: '₱5,240.50',
                sub: 'Due Date 15 Jan 2027 · 05 Dec - 04 Jan',
                highlight: true,
              ),
              SizedBox(height: 6),
              _MockRow(left: '[2/12] Cash Advance (SLoan)', right: '₱220.00', highlight: true),
              _MockRow(left: '[3/6] Wireless Mouse', right: '₱450.25'),
              _MockRow(left: '[6/6] Desk Lamp LED', right: '₱124.96'),
              _MockScrollHint(text: '↓ Continue scrolling to the last item'),
            ],
          ),
        );

        final card2 = _PhoneMockupFrame(
          badge: 'Screen 2 · Recommended',
          badgeColor: const Color(0xFF2E7D32),
          title: 'My Bills — Unpaid Tab',
          path: 'Shopee → SPayLater → My Bills → Unpaid → Scroll Capture',
          appBarColor: Colors.white,
          appBarFg: const Color(0xFF222222),
          appBarTitle: 'My Bills',
          callouts: const [
            _CalloutChip(ok: true, text: 'Captures Overdue carry-over months'),
            _CalloutChip(ok: true, text: 'Captures future stepping-down totals'),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              _MockSubheader(text: 'Current Bills'),
              _MockBillRow(
                month: 'Nov',
                status: 'Overdue',
                statusColor: Color(0xFFD32F2F),
                due: 'Due Date 15 Dec 2026',
                amount: '₱4,180.00',
                highlight: true,
              ),
              SizedBox(height: 5),
              _MockSubheader(text: 'Upcoming Bill'),
              _MockBillRow(
                month: 'Dec',
                status: 'Unpaid',
                statusColor: shopeeOrange,
                due: 'Due Date 15 Jan 2027',
                amount: '₱5,240.50',
              ),
              _MockBillRow(
                month: 'Jan',
                status: 'Unpaid',
                statusColor: shopeeOrange,
                due: 'Due Date 15 Feb 2027',
                amount: '₱5,115.54',
              ),
            ],
          ),
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: card1),
              const SizedBox(width: 10),
              Expanded(child: card2),
            ],
          );
        }
        return Column(
          children: [
            card1,
            const SizedBox(height: 10),
            card2,
          ],
        );
      },
    );
  }
}

class _SLoanScreenshotExamples extends StatelessWidget {
  const _SLoanScreenshotExamples();

  @override
  Widget build(BuildContext context) {
    const shopeeOrange = Color(0xFFEE4D2D);
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 500;
        final card1 = _PhoneMockupFrame(
          badge: 'Best · Per Loan Land',
          badgeColor: shopeeOrange,
          title: 'Loan Details (Scroll Capture)',
          path: 'Shopee → SLoan → Outstanding Loans → Tap Loan → Scroll Capture',
          appBarColor: Colors.white,
          appBarFg: const Color(0xFF222222),
          appBarTitle: 'Loan Details',
          callouts: const [
            _CalloutChip(ok: true, text: 'Top summary + Loan Protection Fee'),
            _CalloutChip(ok: true, text: 'Scroll to 1/12 so Paid months auto-credit!'),
            _CalloutChip(ok: false, text: 'Loan ID optional (auto-prevents duplicates)'),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              _MockCenterAmount(
                label: 'Total loan amount',
                amount: '₱10,000',
                sub: 'Start 04 Aug 2026 · 12 mos · 3.95%/mo',
                highlight: true,
              ),
              SizedBox(height: 4),
              _MockRow(left: 'Total Fee for Loan Protection', right: '₱240.00'),
              SizedBox(height: 5),
              _MockSubheader(text: 'Monthly Repayment Details'),
              _MockBillRow(
                month: '12/12',
                status: 'Unpaid',
                statusColor: shopeeOrange,
                due: 'Due Date: 04 Aug 2027',
                amount: '₱1,248.40',
                highlight: true,
              ),
              _MockBillRow(
                month: '4/12',
                status: 'Paid',
                statusColor: Color(0xFF2E7D32),
                due: 'Due Date: 04 Dec 2026',
                amount: '₱1,248.33',
              ),
              _MockScrollHint(text: '↓ Include all rows down to 1/12'),
            ],
          ),
        );

        final card2 = _PhoneMockupFrame(
          badge: 'Quick · All Loans at Once',
          badgeColor: const Color(0xFF2E7D32),
          title: 'Outstanding Loans List',
          path: 'Shopee → SLoan → Outstanding Loans',
          appBarColor: Colors.white,
          appBarFg: const Color(0xFF222222),
          appBarTitle: 'Outstanding Loans',
          callouts: const [
            _CalloutChip(ok: true, text: 'Plants ALL SLoans on SLoan Planet in 1 tap'),
            _CalloutChip(ok: true, text: 'Re-scan Loan Details later to sync exact rates'),
          ],
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: const [
              _MockSubheader(text: 'Withdraw Date: 24 May 2026'),
              _MockRow(left: '₱9,500 · ₱1,280.91/mo', right: '5/12 unpaid >', highlight: true),
              SizedBox(height: 5),
              _MockSubheader(text: 'Withdraw Date: 04 Aug 2026'),
              _MockRow(left: '₱10,000 · ₱1,248.33/mo', right: '8/12 unpaid >'),
              SizedBox(height: 5),
              _MockSubheader(text: 'Withdraw Date: 08 Aug 2026'),
              _MockRow(left: '₱6,600 · ₱823.90/mo', right: '8/12 unpaid >'),
            ],
          ),
        );

        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: card1),
              const SizedBox(width: 10),
              Expanded(child: card2),
            ],
          );
        }
        return Column(
          children: [
            card1,
            const SizedBox(height: 10),
            card2,
          ],
        );
      },
    );
  }
}

class _GLoanScreenshotExamples extends StatelessWidget {
  const _GLoanScreenshotExamples();

  @override
  Widget build(BuildContext context) {
    const gcashBlue = Color(0xFF007DFE);
    return _PhoneMockupFrame(
      badge: 'One screenshot',
      badgeColor: Theme.of(context).colorScheme.tertiary,
      title: 'GLoan Account (Breakdown Expanded)',
      path: 'GCash / Borrow / GLoan / Your loan',
      appBarColor: gcashBlue,
      appBarFg: Colors.white,
      appBarTitle: 'GLoan',
      callouts: const [
        _CalloutChip(ok: true, text: 'Keep the principal and interest rows visible.'),
        _CalloutChip(ok: true, text: 'Scroll down to include the number of installments paid.'),
        _CalloutChip(ok: false, text: 'Crop out your phone number and the legal footer.'),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _MockRow(left: 'Loan Account ID: DEMO1234', right: '4.59% · Fuse'),
          const SizedBox(height: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: gcashBlue,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: const [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Loan Due on Dec 29, 2026',
                      style: TextStyle(color: Colors.white70, fontSize: 9.5),
                    ),
                    Text(
                      '₱314.06',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                Text(
                  'Include',
                  style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const _MockSubheader(text: 'Breakdown of Charges'),
          const _MockRow(left: 'Principal Amount', right: 'PHP 163.26', highlight: true),
          const _MockRow(left: 'Interest Due', right: '150.80', highlight: true),
          const _MockRow(left: 'Penalties Due', right: '0.00'),
          const _MockRow(left: 'Amount Paid', right: '₱0.00 out of 2,827.70', highlight: true),
          const _MockRow(left: 'Payment Schedule', right: '0 of 9 paid  >', highlight: true),
        ],
      ),
    );
  }
}

class _PhoneMockupFrame extends StatelessWidget {
  const _PhoneMockupFrame({
    required this.badge,
    required this.badgeColor,
    required this.title,
    required this.path,
    required this.appBarColor,
    required this.appBarFg,
    required this.appBarTitle,
    required this.callouts,
    required this.body,
  });

  final String badge;
  final Color badgeColor;
  final String title;
  final String path;
  final Color appBarColor;
  final Color appBarFg;
  final String appBarTitle;
  final List<_CalloutChip> callouts;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(LoanOwnerRadius.full),
              ),
              child: Text(
                badge,
                style: tt.labelSmall?.copyWith(color: badgeColor, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(title, style: tt.titleSmall),
          Text(
            path,
            style: tt.labelSmall?.copyWith(color: cs.primary, fontSize: 10.5),
          ),
          const SizedBox(height: 10),

          // Mini phone screen frame (always light mode inside to show real Shopee/GCash look!)
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FA),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF2D2D2D), width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Simulated app bar
                Container(
                  color: appBarColor,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(
                    children: [
                      Icon(Icons.arrow_back, size: 12, color: appBarFg),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          appBarTitle,
                          style: TextStyle(
                            color: appBarFg,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFE5E7EB)),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: body,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          for (final c in callouts) ...[
            c,
            const SizedBox(height: 4),
          ],
        ],
      ),
    );
  }
}

class _CalloutChip extends StatelessWidget {
  const _CalloutChip({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          ok ? Icons.check_circle : Icons.info_outline,
          size: 14,
          color: ok ? cs.secondary : cs.primary,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

class _MockCenterAmount extends StatelessWidget {
  const _MockCenterAmount({
    required this.label,
    required this.amount,
    required this.sub,
    this.highlight = false,
  });

  final String label;
  final String amount;
  final String sub;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlight ? const Color(0xFF2E7D32) : const Color(0xFFE5E7EB),
          width: highlight ? 1.4 : 1,
        ),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 9.5)),
          Text(
            amount,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(color: Color(0xFF6B7280), fontSize: 9),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _MockSubheader extends StatelessWidget {
  const _MockSubheader({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF4B5563),
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _MockRow extends StatelessWidget {
  const _MockRow({
    required this.left,
    required this.right,
    this.highlight = false,
  });

  final String left;
  final String right;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFE8F5E9) : Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: highlight ? const Color(0xFF66BB6A) : const Color(0xFFE5E7EB),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 2,
        children: [
          Text(
            left,
            style: const TextStyle(color: Color(0xFF1F2937), fontSize: 9.5),
          ),
          Text(
            right,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MockBillRow extends StatelessWidget {
  const _MockBillRow({
    required this.month,
    required this.status,
    required this.statusColor,
    required this.due,
    required this.amount,
    this.highlight = false,
  });

  final String month;
  final String status;
  final Color statusColor;
  final String due;
  final String amount;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: highlight ? const Color(0xFFE8F5E9) : Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: highlight ? const Color(0xFF66BB6A) : const Color(0xFFE5E7EB),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      month,
                      style: const TextStyle(
                        color: Color(0xFF111827),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(due, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 8.5)),
              ],
            ),
          ),
          Text(
            amount,
            style: const TextStyle(
              color: Color(0xFF111827),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MockScrollHint extends StatelessWidget {
  const _MockScrollHint({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Center(
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFF2E7D32),
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
