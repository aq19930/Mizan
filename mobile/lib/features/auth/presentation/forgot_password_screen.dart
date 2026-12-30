import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/dio_client.dart';
import 'package:flutter/material.dart';
import 'package:mobile/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/mizan_app_bar.dart';
import '../../../shared/widgets/mizan_button.dart';
import '../../../shared/widgets/mizan_text_field.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final code = TextEditingController(), password = TextEditingController();
  bool _isSent = false;
  bool _isLoading = false;

  @override
  void dispose() {
    code.dispose();
    password.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _sendReset() async {
    final email = _emailController.text.trim();
    if (!email.contains('@')) return;

    setState(() => _isLoading = true);
    try {
      final dio = ref.read(dioProvider);
      if (!_isSent) {
        await dio.post('/auth/forgot-password', data: {'email': email});
        if (mounted) setState(() => _isSent = true);
      } else {
        await dio.post(
          '/auth/reset-password',
          data: {'code': code.text.trim(), 'password': password.text},
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isSent
                  ? 'تحقق من الرمز وكلمة المرور'
                  : 'تعذر طلب الرمز، حاول لاحقاً',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: MizanAppBar(title: l10n.forgotPasswordTitle),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: _isSent
              ? ListView(
                  children: [
                    const Text('أدخل الرمز المرسل إلى بريدك إذا كان مسجلاً'),
                    TextField(
                      controller: code,
                      decoration: const InputDecoration(
                        labelText: 'رمز الاستعادة',
                      ),
                    ),
                    TextField(
                      controller: password,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'كلمة مرور جديدة (8 أحرف على الأقل)',
                      ),
                    ),
                    const SizedBox(height: 24),
                    MizanButton(
                      text: 'تغيير كلمة المرور',
                      isLoading: _isLoading,
                      onPressed: _sendReset,
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'أدخل بريدك لاستلام رمز إعادة التعيين',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: isDark
                            ? AppColors.darkTextSecondary
                            : AppColors.lightTextSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 28),
                    MizanTextField(
                      controller: _emailController,
                      label: l10n.email,
                      hint: 'name@example.com',
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: const Icon(Icons.email_outlined, size: 20),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: MizanButton(
                        text: 'إرسال الرمز',
                        isLoading: _isLoading,
                        onPressed: _sendReset,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
