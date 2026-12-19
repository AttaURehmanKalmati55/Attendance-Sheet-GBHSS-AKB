import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'principal_auth_service.dart';

class PrincipalLoginCard extends StatefulWidget {
  final void Function(String username, Map<String, dynamic> configRow) onSuccess;

  const PrincipalLoginCard({
    super.key,
    required this.onSuccess,
  });

  @override
  State<PrincipalLoginCard> createState() => _PrincipalLoginCardState();
}

class _PrincipalLoginCardState extends State<PrincipalLoginCard> {
  final _authService = PrincipalAuthService();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _status;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _emailCtrl.text.trim();
    final password = _passCtrl.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _status = 'Email aur password dono likhein.');
      return;
    }

    setState(() {
      _busy = true;
      _status = null;
    });

    try {
      final row = await _authService.signInPrincipal(
        email: email,
        password: password,
      );
      final username = (row['username'] ?? email).toString();
      if (mounted) widget.onSuccess(username, row);
    } on AuthException catch (e) {
      setState(() => _status = e.message);
    } catch (e) {
      setState(() => _status = 'Login failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showForgotPasswordDialog() async {
    final emailCtrl = TextEditingController(text: _emailCtrl.text.trim());
    String? err;
    bool sending = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModal) => AlertDialog(
            title: const Text('Forgot Password'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Principal Email'),
                ),
                if (err != null) ...[
                  const SizedBox(height: 8),
                  Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: sending ? null : () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: sending
                    ? null
                    : () async {
                        final email = emailCtrl.text.trim();
                        if (!email.contains('@')) {
                          setModal(() => err = 'Valid email likhein.');
                          return;
                        }
                        setModal(() {
                          sending = true;
                          err = null;
                        });
                        try {
                          await _authService.sendPasswordReset(email);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            setState(() => _status = 'Reset link email par bhej diya gaya hai.');
                          }
                        } on AuthException catch (e) {
                          setModal(() {
                            sending = false;
                            err = e.message;
                          });
                        } catch (e) {
                          setModal(() {
                            sending = false;
                            err = 'Error: $e';
                          });
                        }
                      },
                child: Text(sending ? 'Sending...' : 'Send Link'),
              ),
            ],
          ),
        ),
      );
    } finally {
      emailCtrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF2E6B3E);
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: green),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'GBHSS Ahmed Khan Baloch',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: green),
            ),
            const SizedBox(height: 4),
            const Text('District Thatta • Sindh (Live Cloud)', style: TextStyle(color: Colors.black54)),
            const SizedBox(height: 18),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Principal Email',
                prefixIcon: Icon(Icons.email_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Principal Password',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _showForgotPasswordDialog,
                child: const Text('Forgot Password?'),
              ),
            ),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: green, foregroundColor: Colors.white),
                onPressed: _busy ? null : _login,
                icon: const Icon(Icons.login),
                label: Text(_busy ? 'Signing in...' : 'Login as Principal'),
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 10),
              Text(_status!, style: const TextStyle(fontSize: 12, color: Colors.black87)),
            ],
          ],
        ),
      ),
    );
  }
}
