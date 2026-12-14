import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class SignUpView extends StatefulWidget {
  const SignUpView({super.key});

  @override
  State<SignUpView> createState() => _SignUpViewState();
}

class _SignUpViewState extends State<SignUpView> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (name.length < 2 || !email.contains('@') || password.length < 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter your name, a valid email, and an 8+ character password.'),
        ),
      );
      return;
    }

    final controller = LoanOwnerScope.of(context);
    final ok = await controller.signUp(fullName: name, email: email, password: password);
    if (!mounted) return;
    if (ok) {
      context.go('/');
    }
  }

  Future<void> _continueDemo() async {
    final controller = LoanOwnerScope.of(context);
    await controller.signInDemo();
    if (!mounted) return;
    context.go('/');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= kDesktopBreakpoint;
          if (isDesktop) {
            return Row(
              children: [
                const Expanded(flex: 11, child: _SignUpShowcasePane()),
                Expanded(
                  flex: 10,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: _buildFormCard(context, isDesktop: true),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
                        child: Image.asset(
                          'assets/images/loanowner_logo.jpg',
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const Icon(Icons.landscape, size: 54),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text('LoanOwner', style: Theme.of(context).textTheme.headlineLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Every payment builds your world — turn loans into living land.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 22),
                      _buildFormCard(context, isDesktop: false),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFormCard(BuildContext context, {required bool isDesktop}) {
    final controller = LoanOwnerScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return OrchardCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Claim your first plot', style: tt.headlineMedium),
          const SizedBox(height: 6),
          Text(
            isDesktop
                ? 'Create your LoanOwner account and start building your world today.'
                : 'Create your account to grow Farms, Houses, Hotels, and Orchards as you pay off goals.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (controller.errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(LoanOwnerRadius.md),
              ),
              child: Text(
                controller.errorMessage!,
                style: tt.bodySmall?.copyWith(color: cs.onErrorContainer),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text('Full name', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              hintText: 'Maya Santos',
              prefixIcon: Icon(Icons.person_outline, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          Text('Email address', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              hintText: 'maya@loanowner.app',
              prefixIcon: Icon(Icons.mail_outline, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          Text('Create password', style: tt.labelLarge),
          const SizedBox(height: 6),
          TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              hintText: 'At least 8 characters',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.group_add_outlined, size: 16, color: cs.secondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Invite co-owners or lenders anytime after setup.',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: controller.isLoading ? null : _submit,
            icon: const Icon(Icons.add_location_alt, size: 18),
            label: Text(
              controller.isLoading ? 'Creating account...' : 'Create Account & Claim Land',
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Or sign up with',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: controller.isLoading ? null : _continueDemo,
                  icon: const Icon(Icons.mail_outline, size: 18),
                  label: const Text('Google'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: controller.isLoading ? null : _continueDemo,
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: const Text('Passkey'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              Text('Already own land?', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              TextButton(
                onPressed: () => context.go('/sign-in'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Sign in'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SignUpShowcasePane extends StatelessWidget {
  const _SignUpShowcasePane();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Container(
      color: cs.surfaceContainerLow,
      padding: const EdgeInsets.all(40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset(
                        'assets/images/loanowner_logo.jpg',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 56,
                          height: 56,
                          color: cs.primary,
                          child: Icon(Icons.landscape, color: cs.onPrimary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('LoanOwner', style: tt.headlineMedium),
                        Text(
                          'Living Loan & Savings World',
                          style: tt.bodySmall?.copyWith(color: cs.primary),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  'Every payment builds your world — turn loans into living land.',
                  style: tt.displayMedium?.copyWith(fontSize: 34, height: 1.18),
                ),
                const SizedBox(height: 14),
                Text(
                  'Start with your first plot in seconds. Watch it evolve from bare earth into a thriving Farm, House, Hotel, or Orchard as your balance shrinks.',
                  style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: OrchardCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: LoanOwnerRadius.lg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Image.asset(
                                'assets/images/land_house_stage3.png',
                                height: 110,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => const SizedBox(height: 110),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('BPI House', style: tt.titleMedium),
                            Text('Co-Owner Ready', style: tt.labelMedium?.copyWith(color: cs.tertiary)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OrchardCard(
                        padding: const EdgeInsets.all(14),
                        borderRadius: LoanOwnerRadius.lg,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Image.asset(
                                'assets/images/land_hotel_stage3.png',
                                height: 110,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => const SizedBox(height: 110),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('GLoan Hotel', style: tt.titleMedium),
                            Text('Quest Streaks', style: tt.labelMedium?.copyWith(color: cs.primary)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
