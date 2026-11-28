import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../features/login/presentation/widgets/emotional_slogan.dart';
import '../utils/carsoul_distribution.dart';
import 'car_selection_screen.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Экран входа в систему
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _showPassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (_formKey.currentState!.validate()) {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      
      final success = await authProvider.login(
        _emailController.text.trim(),
        _passwordController.text,
      );

      if (success && mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => const CarSelectionScreen(),
          ),
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(authProvider.error ?? 'Ошибка входа'),
            backgroundColor: Theme.of(context).colorScheme.primary,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final fieldFill = isDark ? cs.surfaceContainerHighest : Colors.white;
    final fieldStyle = TextStyle(color: cs.onSurface);
    final labelColor = cs.onSurfaceVariant;
    final iconColor = cs.onSurfaceVariant;

    InputDecoration fieldDecoration({
      required String label,
      String? hint,
      required IconData icon,
      Widget? suffixIcon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: iconColor, size: 20),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: fieldFill,
        labelStyle: TextStyle(color: labelColor),
        hintStyle: TextStyle(color: labelColor.withValues(alpha: 0.85)),
        floatingLabelStyle: TextStyle(color: labelColor),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Логотип
                  Image.asset(
                    'assets/logo_carsoul.png',
                    height: 100,
                    width: 100,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Окно в мир твоего автомобиля.\nУправляй',
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.35,
                      color: labelColor,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  EmotionalSlogan(bottomMargin: 24),
                  // Поле Email
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    style: fieldStyle,
                    cursorColor: cs.primary,
                    decoration: fieldDecoration(
                      label: 'Email',
                      hint: 'Введите email',
                      icon: Icons.person,
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Введите email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  
                  // Поле Пароль
                  TextFormField(
                    controller: _passwordController,
                    obscureText: !_showPassword,
                    style: fieldStyle,
                    cursorColor: cs.primary,
                    decoration: fieldDecoration(
                      label: 'Пароль',
                      icon: Icons.lock,
                      suffixIcon: IconButton(
                        tooltip: _showPassword ? 'Скрыть пароль' : 'Показать пароль',
                        onPressed: () => setState(() => _showPassword = !_showPassword),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: iconColor,
                          size: 20,
                        ),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Введите пароль';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  Consumer<AuthProvider>(
                    builder: (context, authProvider, child) {
                      return FilledButton(
                        onPressed: authProvider.isLoading ? null : _handleLogin,
                        style: FilledButton.styleFrom(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: authProvider.isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : const Text(
                                'Войти',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                              ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ForgotPasswordScreen(
                              initialEmail: _emailController.text.trim(),
                            ),
                          ),
                        );
                      },
                      child: const Text('Забыли пароль?'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const RegisterScreen()),
                      );
                    },
                    child: const Text('Создать аккаунт Free'),
                  ),
                  if (CarsoulDistribution.showDemoLoginHint) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Для демо-режима можно войти как demo / demo',
                      style: TextStyle(
                        fontSize: 12,
                        color: labelColor.withValues(alpha: 0.9),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Демо-аккаунт'),
                            content: const Text(
                              'Логин demo / demo — Toyota Camry «Ласточка» с демо-данными '
                              'в разделах «История», «Экономика», «Обслуживание», чате и гараже. '
                              'Кнопка «Старт» открывает набор команд без сервера. '
                              'На карте есть демо-трек, в маршрутах — три демо-поездки. '
                              'Данные вымышленные, без реального трекера.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(ctx).pop(),
                                child: const Text('Понятно'),
                              ),
                            ],
                          ),
                        );
                      },
                      child: const Text('Что умеет демо-режим?'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
