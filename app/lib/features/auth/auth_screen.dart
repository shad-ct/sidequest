import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/remote/api_client.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../state/sync.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  bool _register = true;
  bool _busy = false;
  String? _error;
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final _username = TextEditingController(text: ref.read(settingsProvider).localName);

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _username.dispose();
    super.dispose();
  }

  String _friendly(ApiException e) => switch (e.code) {
        'email_taken' => 'That email is already registered. Try signing in.',
        'username_taken' => 'That username is taken. Try another one.',
        'invalid_credentials' => 'Email or password is incorrect.',
        'validation_error' => 'Please check your details. Passwords need at least 8 characters; usernames 3-24 letters, numbers, _ . or -.',
        'account_suspended' => 'This account has been suspended.',
        'rate_limited' => 'Too many attempts. Please wait a few minutes.',
        _ => e.message,
      };

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    try {
      if (_register) {
        await auth.register(email: _email.text.trim(), password: _password.text, username: _username.text.trim());
      } else {
        await auth.login(email: _email.text.trim(), password: _password.text);
      }
      await ref.read(syncControllerProvider.notifier).syncNow();
      if (mounted && context.canPop()) context.pop();
    } on NetworkException {
      setState(() => _error = 'You need an internet connection to sign in.');
    } on ApiException catch (e) {
      setState(() => _error = _friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isGuestSession = ref.watch(authControllerProvider)?.isGuest ?? false;
    final hasLocalProgress = (ref.watch(progressProvider).valueOrNull?.completions ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(title: Text(_register ? 'Create account' : 'Sign in')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        SegmentedButton<bool>(
          segments: const [ButtonSegment(value: true, label: Text('Register')), ButtonSegment(value: false, label: Text('Sign in'))],
          selected: {_register},
          onSelectionChanged: (v) => setState(() => _register = v.first),
        ),
        const SizedBox(height: 20),
        if (_register && (isGuestSession || hasLocalProgress))
          const Card(child: ListTile(leading: Icon(Icons.inventory_2_rounded), title: Text('Your guest progress comes with you'), subtitle: Text('Everything you completed on this phone will sync to your new account.'))),
        if (_register) ...[
          TextField(controller: _username, maxLength: 24, decoration: const InputDecoration(labelText: 'Username (public)', border: OutlineInputBorder())),
          const SizedBox(height: 8),
        ],
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email (never shown to anyone)', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (8+ characters)', border: OutlineInputBorder())),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _submit, child: _busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_register ? 'Create account' : 'Sign in')),
        const SizedBox(height: 16),
        const Text('We never show your email, phone number or social accounts to other players.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
      ]),
    );
  }
}
