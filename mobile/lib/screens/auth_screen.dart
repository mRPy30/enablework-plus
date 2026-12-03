import 'fsl_section_guide.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../models/account_profile.dart';
import '../widgets/workspace_widgets.dart';
import '../widgets/brand_identity.dart';
import '../widgets/voice_guidance.dart';
import '../widgets/account_gesture_guide.dart';

/// Auth gate for the protected job-seeker workspace.
class AuthScreen extends StatefulWidget {
  const AuthScreen({
    required this.service,
    this.authenticatedBuilder,
    this.onDisplay,
    this.accountVoice = false,
    this.onAccountVoice,
    super.key,
  });
  final bool accountVoice;
  final ValueChanged<bool>? onAccountVoice;
  final AuthService service;
  final VoidCallback? onDisplay;
  final Widget Function(BuildContext, VoidCallback)? authenticatedBuilder;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formScroll = ScrollController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  StreamSubscription<AuthState>? _subscription;
  Future<bool>? _access;
  String? _message;
  bool _busy = false;
  bool _recovering = false;
  bool _registering = false;
  bool _showPassword = false;

  final _emailFocus = FocusNode();
  final _nameFocus = FocusNode();
  final _passwordFocus = FocusNode();

  void _guideField() {
    if (!mounted || !widget.accountVoice) return;
    final String hint;
    if (_emailFocus.hasFocus) {
      hint = 'Email. Enter your email address.';
    } else if (_nameFocus.hasFocus) {
      hint = 'Full name. Enter the name for your account.';
    } else if (_passwordFocus.hasFocus) {
      hint = _registering || _recovering
          ? 'Password. Enter at least twelve characters.'
          : 'Password. Enter your account password.';
    } else {
      return;
    }
    speakVoice(context, hint, automatic: true);
  }

  String _authMessage(Object error) {
    if (error is AuthException) {
      final message = error.message.toLowerCase();
      if (message.contains('invalid login credentials')) {
        return 'Incorrect email or password. Check both fields and try again.';
      }
      if (message.contains('email not confirmed')) {
        return 'Confirm your email before signing in. Check your Inbox and Spam folder.';
      }
      if (message.contains('user already registered')) {
        return 'This email is already registered. Use Sign in instead.';
      }
      if (message.contains('password')) {
        return 'Password must meet the account requirements.';
      }
      return 'Authentication error: ${error.message}';
    }
    if (error is StateError) return error.message.toString();
    if (error is PostgrestException) {
      return 'Account access could not be verified. Please try again.';
    }
    if (error is FormatException) return error.message;
    if (error is TimeoutException) {
      return 'EnableWork+ could not reach the account service. Check your connection and try again.';
    }
    return 'Something went wrong. Check your connection and try again.';
  }

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(() {
      if (_emailFocus.hasFocus) _guideField();
    });
    _nameFocus.addListener(() {
      if (_nameFocus.hasFocus) _guideField();
    });
    _passwordFocus.addListener(() {
      if (_passwordFocus.hasFocus) _guideField();
    });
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
      onError: (Object _) {
        if (mounted) {
          setState(() {
            _access = Future.value(false);
            _message = 'Session unavailable. Please sign in again.';
          });
        }
      },
    );
  }

  Future<bool> _checkAccess() async {
    if (!widget.service.hasSession) return false;
    try {
      final account = await widget.service.requireAccess().timeout(
        const Duration(seconds: 12),
        onTimeout: () => throw TimeoutException('Account check timed out'),
      );
      return account.role == AppRole.jobSeeker;
    } catch (error) {
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            _message = error is TimeoutException
                ? 'Account check timed out. Check your connection, then sign in again.'
                : 'Your saved session could not be verified. Please sign in again.';
          });
        });
      }
      return false;
    }
  }

  Future<void> _perform(
    Future<void> Function() operation, {
    String? success,
  }) async {
    var completed = false;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await operation();
      completed = true;
      if (mounted) {
        setState(() {
          _message = success;
          _access = _checkAccess();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _message = _authMessage(error);
        });
      }
    } finally {
      if (mounted) {
        if (completed) _password.clear();
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _formScroll.dispose();
    _emailFocus.dispose();
    _email.dispose();
    _passwordFocus.dispose();
    _password.dispose();
    _nameFocus.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _access,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: BusyIndicator(label: 'Checking account access'),
        );
      }
      final authenticated = snapshot.data ?? false;
      if (authenticated &&
          !_recovering &&
          widget.authenticatedBuilder != null) {
        return widget.authenticatedBuilder!(context, () {
          if (mounted) {
            setState(() {
              _access = Future.value(false);
              _message = 'Your account access changed. Please sign in again.';
            });
          }
        });
      }
      final form = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            controller: _formScroll,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: [
                        Theme.of(context).colorScheme.surface,
                        Theme.of(context).colorScheme.primaryContainer,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 188),
                        child: const BrandIdentity(),
                      ),
                    ),
                  ),
                ),
                const FslSectionGuide(GuideSection.account),
                const SizedBox(height: 12),
                CareerHeading(
                  _recovering
                      ? 'Reset your password'
                      : _registering
                      ? 'Create your account'
                      : 'Welcome back',
                  icon: _recovering
                      ? Icons.lock_reset
                      : Icons.account_circle_outlined,
                ),
                const SizedBox(height: 8),
                Text(
                  _recovering
                      ? 'Create a new password to keep your account secure.'
                      : _registering
                      ? 'Register as a PWD Job Seeker. We will send a confirmation link to your email.'
                      : 'Find work that works for you, with an experience shaped around your access needs.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 22),
                if (authenticated && !_recovering) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'PWD Job Seeker',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Authentication verified. Your protected workspace is ready.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _busy
                        ? null
                        : () => _perform(widget.service.signOut),
                    child: const Text('Sign out'),
                  ),
                ] else ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!_recovering)
                            Text(
                              _registering
                                  ? 'Job seeker registration'
                                  : 'PWD Job Seeker',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          if (!_recovering) const SizedBox(height: 16),
                          if (!_recovering)
                            TextField(
                              controller: _email,
                              focusNode: _emailFocus,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon: Icon(Icons.mail_outline),
                              ),
                            ),
                          if (_registering) const SizedBox(height: 12),
                          if (_registering)
                            TextField(
                              controller: _name,
                              focusNode: _nameFocus,
                              decoration: const InputDecoration(
                                labelText: 'Full name',
                                prefixIcon: Icon(Icons.person_outline),
                              ),
                              maxLength: 120,
                            ),
                          if (!_recovering) const SizedBox(height: 12),
                          TextField(
                            controller: _password,
                            focusNode: _passwordFocus,
                            obscureText: !_showPassword,
                            enableSuggestions: false,
                            autocorrect: false,
                            decoration: InputDecoration(
                              labelText: _recovering
                                  ? 'New password (at least 12 characters)'
                                  : _registering
                                  ? 'Create password (at least 12 characters)'
                                  : 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                tooltip: _showPassword
                                    ? 'Hide password'
                                    : 'Show password',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                onPressed: () => setState(() {
                                  _showPassword = !_showPassword;
                                }),
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_recovering)
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(() async {
                              await widget.service.updatePassword(
                                _password.text,
                              );
                              if (mounted) {
                                setState(() {
                                  _recovering = false;
                                });
                              }
                            }, success: 'Password updated.'),
                      child: const Text('Update password'),
                    )
                  else if (_registering) ...[
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(
                              () async {
                                if (_email.text.trim().isEmpty ||
                                    _name.text.trim().isEmpty ||
                                    _password.text.length < 12) {
                                  throw const FormatException(
                                    'Enter your email and full name, then use a password with at least 12 characters.',
                                  );
                                }
                                await widget.service.signUp(
                                  _email.text,
                                  _password.text,
                                  _name.text,
                                );
                              },
                              success: 'Registration submitted. Check your email inbox and Spam folder for the confirmation link.',
                            ),
                      child: const Text('Create job seeker account'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _registering = false;
                              _message = null;
                              _name.clear();
                              _password.clear();
                            }),
                      child: const Text('Back to sign in'),
                    ),
                  ] else ...[
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(
                              () => widget.service.signIn(
                                _email.text,
                                _password.text,
                              ),
                            ),
                      child: const Text('Sign in'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _registering = true;
                              _message = null;
                              _password.clear();
                            }),
                      child: const Text('Register as a job seeker'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(
                              () => widget.service.requestPasswordReset(
                                _email.text,
                              ),
                              success: 'If the account exists, recovery instructions have been sent.',
                            ),
                      child: const Text('Forgot password'),
                    ),
                  ],
                  if (widget.service.hasSession)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _perform(widget.service.signOut),
                      child: const Text('Clear session'),
                    ),
                ],
                if (_message != null)
                  Container(
                    margin: const EdgeInsets.only(top: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color:
                          _message!.startsWith('Authentication') ||
                              _message!.startsWith('Incorrect') ||
                              _message!.startsWith('Something') ||
                              _message!.startsWith('EnableWork+')
                          ? Theme.of(context).colorScheme.errorContainer
                          : Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _message!,
                        semanticsLabel: _message,
                        style: TextStyle(
                          color:
                              _message!.startsWith('Authentication') ||
                                  _message!.startsWith('Incorrect') ||
                                  _message!.startsWith('Something') ||
                                  _message!.startsWith('EnableWork+')
                              ? Theme.of(context).colorScheme.onErrorContainer
                              : Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!androidVoice ||
          widget.onAccountVoice == null ||
          (authenticated && !_recovering)) {
        return form;
      }
      final instructions = _recovering
          ? 'Reset password. Enter your new password, then select Update password.'
          : _registering
          ? 'Create an account. Enter your email, then your full name, then a password of at least twelve characters. Select Create job seeker account. Check your email for the confirmation link.'
          : 'Welcome to EnableWork Plus. Enter your email and password, then select Sign in. For a new account, select Register as a job seeker. To recover access, enter your email and select Forgot password.';
      final gestureHints = MediaQuery.accessibleNavigationOf(context)
          ? ''
          : ' Slide one finger over text and buttons to hear them. Double tap to activate. Drag two fingers to scroll.';
      return AccountGestureGuide(
        enabled: widget.accountVoice,
        readContent: true,
        page: instructions,
        scroll: _formScroll,
        child: Column(
          children: [
            Expanded(child: form),
            _AccountVoiceControl(
              enabled: widget.accountVoice,
              instructions: instructions + gestureHints,
              message: _message,
              change: widget.onAccountVoice!,
            ),
          ],
        ),
      );
    },
  );
}

class _AccountVoiceControl extends StatefulWidget {
  const _AccountVoiceControl({
    required this.enabled,
    required this.instructions,
    required this.message,
    required this.change,
  });
  final bool enabled;
  final String instructions;
  final String? message;
  final ValueChanged<bool> change;

  @override
  State<_AccountVoiceControl> createState() => _AccountVoiceControlState();
}

class _AccountVoiceControlState extends State<_AccountVoiceControl> {
  void _announce() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.enabled) {
        speakVoice(
          context,
          widget.message ?? widget.instructions,
          automatic: true,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _announce();
  }

  @override
  void didUpdateWidget(_AccountVoiceControl old) {
    super.didUpdateWidget(old);
    if (old.enabled && !widget.enabled) stopVoice();
    if (widget.enabled &&
        (!old.enabled ||
            old.instructions != widget.instructions ||
            (widget.message != null && old.message != widget.message)))
      _announce();
  }

  @override
  void dispose() {
    if (widget.enabled) stopVoice();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    child: Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (widget.enabled)
          IconButton(
            tooltip: 'Repeat account instructions',
            icon: const Icon(Icons.replay),
            onPressed: () => speakVoice(context, widget.instructions),
          ),
        FloatingActionButton.extended(
          heroTag: null,
          onPressed: () => widget.change(!widget.enabled),
          icon: Icon(
            widget.enabled ? Icons.volume_off : Icons.record_voice_over,
          ),
          label: Text(
            widget.enabled ? 'Turn off voice guide' : 'Turn on voice guide',
          ),
        ),
      ],
    ),
  );
}
