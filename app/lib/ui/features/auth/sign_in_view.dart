import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../data/repositories/loanowner_controller.dart';
import '../../core/theme/loanowner_theme.dart';
import '../../core/widgets/app_shell.dart';
import '../../core/widgets/tactile_components.dart';

class SignInView extends StatefulWidget {
  const SignInView({super.key});

  @override
  State<SignInView> createState() => _SignInViewState();
}

class _SignInViewState extends State<SignInView> {
  final _emailController = TextEditingController(text: 'maya@loanowner.app');
  final _passwordController = TextEditingController(text: 'password123');
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final controller = LoanOwnerScope.of(context);
    final ok = await controller.signIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
    );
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
                const Expanded(flex: 11, child: _SignInShowcasePane()),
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
                      const _AuthBrandHeader(),
                      const SizedBox(height: 24),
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
          Text('Welcome back', style: tt.headlineMedium),
          const SizedBox(height: 6),
          Text(
            isDesktop
                ? 'Sign in to tend your lands, log payments, and check upcoming quests.'
                : 'Sign in to tend your lands, log payments, and level up your plots.',
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          if (controller.errorMessage != null) ...[
            const SizedBox(height: 14),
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
          const SizedBox(height: 20),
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
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text('Password', style: tt.labelLarge),
              TextButton(
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Use maya@loanowner.app / password123 for demo sign-in.'),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Forgot password?'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            decoration: InputDecoration(
              hintText: 'Enter your password',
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
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: controller.isLoading ? null : _submit,
            icon: const Icon(Icons.login, size: 18),
            label: Text(controller.isLoading ? 'Signing in...' : 'Sign In to Your World'),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(child: Divider()),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Or continue with',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              Text('New to LoanOwner?', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
              TextButton(
                onPressed: () => context.go('/sign-up'),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Create an account'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AuthBrandHeader extends StatelessWidget {
  const _AuthBrandHeader();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(LoanOwnerRadius.lg),
          child: Image.asset(
            'assets/images/loanowner_logo.jpg',
            width: 84,
            height: 84,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              width: 84,
              height: 84,
              color: cs.primary,
              child: Icon(Icons.landscape, color: cs.onPrimary, size: 40),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('LoanOwner', style: tt.headlineLarge),
        const SizedBox(height: 4),
        Text(
          'Every payment builds your world — turn loans into living land.',
          textAlign: TextAlign.center,
          style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _SignInShowcasePane extends StatelessWidget {
  const _SignInShowcasePane();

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
                  'Transform every loan and savings goal into a growing Farm, House, Hotel, or Orchard—and celebrate every payoff milestone with co-owners.',
                  style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: _ShowcaseMiniPlot(
                        title: 'SLoan Farm',
                        subtitle: '68% Paid · Lvl 4',
                        asset: 'assets/images/land_farm_stage3.png',
                        accentColor: cs.primary,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _ShowcaseMiniPlot(
                        title: 'Savings Orchard',
                        subtitle: '80% Saved · Lvl 5',
                        asset: 'assets/images/land_orchard_stage3.png',
                        accentColor: cs.secondary,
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

class _ShowcaseMiniPlot extends StatelessWidget {
  const _ShowcaseMiniPlot({
    required this.title,
    required this.subtitle,
    required this.asset,
    required this.accentColor,
  });

  final String title;
  final String subtitle;
  final String asset;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return OrchardCard(
      padding: const EdgeInsets.all(14),
      borderRadius: LoanOwnerRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Image.asset(
              asset,
              height: 110,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox(height: 110),
            ),
          ),
          const SizedBox(height: 8),
          Text(title, style: tt.titleMedium),
          Text(subtitle, style: tt.labelMedium?.copyWith(color: accentColor)),
        ],
      ),
    );
  }
}
