import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  final _name = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _codeSent = false;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_email.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.requestRegisterCode(_email.text.trim());
      if (!mounted) return;
      setState(() => _codeSent = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Код отправлен на email')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: HubTheme.primary),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<Session>().register(
            email: _email.text.trim(),
            password: _password.text,
            code: _code.text.trim(),
            name: _name.text.trim().isEmpty ? null : _name.text.trim(),
          );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: HubTheme.primary),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Car Soul Free')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Создай аккаунт Free — тот же backend, что в Android.',
                      style: TextStyle(color: HubTheme.mutedTextOf(context)),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _name,
                      decoration: const InputDecoration(labelText: 'Имя'),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Email' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Пароль'),
                      validator: (v) =>
                          (v == null || v.length < 6) ? 'Минимум 6 символов' : null,
                    ),
                    const SizedBox(height: 12),
                    if (_codeSent)
                      TextFormField(
                        controller: _code,
                        decoration:
                            const InputDecoration(labelText: 'Код из письма'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Код' : null,
                      ),
                    const SizedBox(height: 20),
                    if (!_codeSent)
                      FilledButton(
                        onPressed: _busy ? null : _sendCode,
                        child: const Text('Прислать код на почту'),
                      )
                    else
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text('Создать аккаунт Free'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Уже есть аккаунт — войти'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
