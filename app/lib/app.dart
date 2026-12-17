import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'data/repositories/loanowner_controller.dart';
import 'router/app_router.dart';
import 'ui/core/theme/loanowner_theme.dart';

class LoanOwnerApp extends StatefulWidget {
  const LoanOwnerApp({
    super.key,
    this.controller,
    this.initialLocation = '/',
  });

  final LoanOwnerController? controller;
  final String initialLocation;

  @override
  State<LoanOwnerApp> createState() => _LoanOwnerAppState();
}

class _LoanOwnerAppState extends State<LoanOwnerApp> {
  late LoanOwnerController _controller;
  late bool _ownsController;
  late GoRouter _router;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? LoanOwnerController(persist: true);
    if (_ownsController) {
      unawaited(_controller.initialize());
    }
    _router = buildLoanOwnerRouter(_controller, initialLocation: widget.initialLocation);
  }

  @override
  void didUpdateWidget(covariant LoanOwnerApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller ||
        widget.initialLocation != oldWidget.initialLocation) {
      _router.dispose();
      if (_ownsController) {
        _controller.dispose();
      }
      _ownsController = widget.controller == null;
      _controller = widget.controller ?? LoanOwnerController(persist: true);
      if (_ownsController) {
        unawaited(_controller.initialize());
      }
      _router = buildLoanOwnerRouter(_controller, initialLocation: widget.initialLocation);
    }
  }

  @override
  void dispose() {
    _router.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LoanOwnerScope(
      controller: _controller,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          return MaterialApp.router(
            title: 'LoanOwner — Gamified Debt Tracker',
            debugShowCheckedModeBanner: false,
            theme: LoanOwnerTheme.light(),
            darkTheme: LoanOwnerTheme.dark(),
            themeMode: _controller.themeMode,
            routerConfig: _router,
          );
        },
      ),
    );
  }
}
