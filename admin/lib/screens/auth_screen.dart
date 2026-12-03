import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/auth_callback.dart';
import '../widgets/admin_widgets.dart';
import 'admin_ui.dart';
import '../models/account_profile.dart';
import '../models/console_portal.dart';

/// Authentication foundation only; job, profile and administrative feature screens are deferred.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    required this.service,
    required this.portal,
    this.authenticatedBuilder,
    this.passwordSetup = false,
    this.initialMessage,
    super.key,
  });
  final AuthService service;
  final ConsolePortal portal;
  final bool passwordSetup;
  final String? initialMessage;
  final Widget Function(BuildContext, Future<void> Function())?
  authenticatedBuilder;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  StreamSubscription<AuthState>? _subscription;
  Future<AppRole?>? _access;
  String? _message;
  bool _busy = false;
  bool _recovering = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _recovering = widget.passwordSetup && widget.initialMessage == null;
    _message = widget.initialMessage;
    _access = _checkAccess();
    _subscription = widget.service.authChanges.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          if (event.event == AuthChangeEvent.passwordRecovery) {
            _recovering = true;
          }
          if (event.event == AuthChangeEvent.signedOut) _recovering = false;
          _access = _checkAccess();
        });
      },
      onError: (Object error) {
        if (mounted) {
          setState(() {
            _access = Future.value(null);
            _recovering = false;
            _message = authFailureMessage(error);
          });
        }
      },
    );
  }

  Future<AppRole?> _checkAccess() async {
    if (!widget.service.hasSession) return null;
    return (await widget.service.requireAccess()).role;
  }

  Future<void> _perform(
    Future<void> Function() operation, {
    String? success,
  }) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await operation();
      if (mounted) {
        setState(() {
          _message = success;
          _access = _checkAccess();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = authFailureMessage(error);
        });
      }
    } finally {
      if (mounted) {
        _password.clear();
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  // ───────────────────────── UI ─────────────────────────

  /// Path of the app logo inside the admin project. If the file is missing,
  /// the previous AdminBrand widget is shown instead, so nothing crashes.
  static const _logoAsset = 'assets/branding/enablework-plus-logo.png';

  static const _crimson = Color(0xFFE11D48);

  Future<void> _signIn() =>
      _perform(() => widget.service.signIn(_email.text, _password.text));

  Future<void> _reset() => _perform(
    () => widget.service.requestPasswordReset(_email.text),
    success: 'If the account exists, recovery instructions have been sent.',
  );

  Future<void> _updatePassword() => _perform(() async {
    await widget.service.updatePassword(_password.text);
    if (mounted) {
      setState(() {
        _recovering = false;
      });
    }
  }, success: 'Password updated.');

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: AdminUi.muted, size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: AdminUi.tableHead,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminUi.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminUi.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AdminUi.primary, width: 1.6),
        ),
      );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
        color: AdminUi.ink,
      ),
    ),
  );

  Widget _circle(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _logo(double width) => Image.asset(
    _logoAsset,
    width: width,
    fit: BoxFit.contain,
    semanticLabel: 'EnableWork+ logo',
    errorBuilder: (context, error, stack) => const AdminBrand(),
  );

  Widget _brandPanel({required bool compact}) => Container(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white, Color(0xFFEAF0FC)],
      ),
    ),
    child: Stack(
      children: [
        Positioned(
          bottom: -70,
          left: -70,
          child: _circle(240, AdminUi.primary.withValues(alpha: .07)),
        ),
        Positioned(
          top: -50,
          right: -50,
          child: _circle(180, _crimson.withValues(alpha: .08)),
        ),
        Positioned(
          bottom: 40,
          right: 36,
          child: _circle(56, _crimson.withValues(alpha: .10)),
        ),
        Padding(
          padding: EdgeInsets.all(compact ? 28 : 48),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _logo(compact ? 220 : 340),
                SizedBox(height: compact ? 16 : 32),
                Text.rich(
                  const TextSpan(
                    children: [
                      TextSpan(text: 'Welcome to '),
                      TextSpan(
                        text: 'EnableWork+',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AdminUi.primary,
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 22 : 30,
                    color: AdminUi.ink,
                    letterSpacing: -.3,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.portal == ConsolePortal.employer
                      ? 'Manage your company’s job postings and invite job seekers to apply.'
                      : 'A secure workspace for managing PWD job seekers, employers and job postings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.5,
                    color: AdminUi.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _formPanel(bool authenticated, String? message, bool compact) {
    final signedIn = authenticated && !_recovering;
    return Padding(
      padding: EdgeInsets.all(compact ? 24 : 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.portal.signInLabel,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: AdminUi.primary),
              ),
              const SizedBox(height: 8),
              Text(
                _recovering ? 'Set account password' : 'Welcome back',
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: AdminUi.ink,
                  letterSpacing: -.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _recovering
                    ? 'Create a new password for your secure console access.'
                    : 'Sign in with your ${widget.portal.signInLabel.toLowerCase()} account.',
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.4,
                  color: AdminUi.muted,
                ),
              ),
              const SizedBox(height: 28),
              if (signedIn) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1FAE5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_outlined,
                        color: Color(0xFF047857),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Authentication verified. Your ${widget.portal.signInLabel.toLowerCase()} workspace is ready.',
                          style: TextStyle(
                            color: Color(0xFF065F46),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () => _perform(widget.service.signOut),
                  style: AdminUi.filledButton,
                  child: const Text('Sign out'),
                ),
              ] else ...[
                if (!_recovering) ...[
                  _label('Email'),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: _decoration(
                      'you@example.com',
                      Icons.mail_outline,
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                _label(
                  _recovering
                      ? 'New password (at least 12 characters)'
                      : 'Password',
                ),
                TextField(
                  controller: _password,
                  obscureText: _obscure,
                  enableSuggestions: false,
                  autocorrect: false,
                  onSubmitted: (_) {
                    if (_busy) return;
                    if (_recovering) {
                      if (authenticated) _updatePassword();
                    } else {
                      _signIn();
                    }
                  },
                  decoration: _decoration(
                    '••••••••••••',
                    Icons.lock_outline,
                    suffix: TextButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      child: Text(_obscure ? 'Show' : 'Hide'),
                    ),
                  ),
                ),
                if (!_recovering)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _busy ? null : _reset,
                      child: const Text('Forgot password?'),
                    ),
                  )
                else
                  const SizedBox(height: 8),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : _recovering
                      ? (authenticated ? _updatePassword : null)
                      : _signIn,
                  style: AdminUi.filledButton.copyWith(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : Text(_recovering ? 'Update password' : 'Sign in'),
                ),
                if (widget.service.hasSession)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _perform(widget.service.signOut),
                    child: const Text('Clear session'),
                  ),
              ],
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AdminUi.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: 18,
                          color: AdminUi.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            message,
                            semanticsLabel: message,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              color: AdminUi.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<AppRole?>(
    future: _access,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final authenticated = snapshot.hasData;
      final message = snapshot.hasError
          ? authFailureMessage(snapshot.error!)
          : _message;
      if (authenticated &&
          !_recovering &&
          widget.authenticatedBuilder != null) {
        return widget.authenticatedBuilder!(context, widget.service.signOut);
      }
      return ColoredBox(
        color: AdminUi.bg,
        child: Stack(
          children: [
            Positioned(
              top: -140,
              left: -140,
              child: _circle(420, AdminUi.primary.withValues(alpha: .10)),
            ),
            Positioned(
              bottom: -160,
              right: -120,
              child: _circle(460, _crimson.withValues(alpha: .09)),
            ),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1020),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final wide = box.maxWidth >= 860;
                      return Container(
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: .10),
                              blurRadius: 40,
                              offset: const Offset(0, 16),
                            ),
                          ],
                        ),
                        child: wide
                            ? IntrinsicHeight(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 580,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _brandPanel(compact: false),
                                      ),
                                      Expanded(
                                        child: _formPanel(
                                          authenticated,
                                          message,
                                          false,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _brandPanel(compact: true),
                                  _formPanel(authenticated, message, true),
                                ],
                              ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
