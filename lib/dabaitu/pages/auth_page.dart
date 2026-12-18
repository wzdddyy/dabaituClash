import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:flutter/material.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _session = DaBaiTuSession.instance;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _refController = TextEditingController();

  bool _register = false;
  bool _obscure = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _refController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    setState(() {
      _register = !_register;
    });
    _session.clearNotice();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      _session.showNotice('请输入正确的邮箱地址');
      return;
    }
    if (password.length < 8) {
      _session.showNotice('密码长度至少 8 位');
      return;
    }
    if (_register) {
      await _session.register(
        email: email,
        password: password,
        ref: _refController.text,
      );
      return;
    }
    await _session.login(email, password);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _session,
      builder: (context, _) {
        return DaBaiTuBackground(
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: DaBaiTuLogo(size: 78)),
                      const SizedBox(height: 18),
                      const Text(
                        'DaBaiTu',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: DaBaiTuColors.text,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          _register ? '创建 dabaitu.org 账号' : '登录 dabaitu.org 账号',
                          style: const TextStyle(
                            fontSize: 14,
                            color: DaBaiTuColors.muted,
                          ),
                        ),
                      ),
                      const SizedBox(height: 26),
                      if (_session.notice != null) ...[
                        NoticeBanner(
                          message: _session.notice!,
                          onDismiss: _session.clearNotice,
                        ),
                        const SizedBox(height: 14),
                      ],
                      GlassCard(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              style: const TextStyle(color: DaBaiTuColors.text),
                              decoration: daBaiTuInputDecoration(
                                hint: '邮箱 Email',
                                prefixIcon: const Icon(
                                  Icons.alternate_email,
                                  size: 20,
                                  color: DaBaiTuColors.muted,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _passwordController,
                              obscureText: _obscure,
                              textInputAction: _register
                                  ? TextInputAction.next
                                  : TextInputAction.done,
                              onSubmitted: (_) {
                                if (!_register) _submit();
                              },
                              style: const TextStyle(color: DaBaiTuColors.text),
                              decoration: daBaiTuInputDecoration(
                                hint: '密码 Password（至少 8 位）',
                                prefixIcon: const Icon(
                                  Icons.lock_outline,
                                  size: 20,
                                  color: DaBaiTuColors.muted,
                                ),
                                suffixIcon: IconButton(
                                  onPressed: () {
                                    setState(() => _obscure = !_obscure);
                                  },
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                    size: 20,
                                    color: DaBaiTuColors.muted,
                                  ),
                                ),
                              ),
                            ),
                            if (_register) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: _refController,
                                style: const TextStyle(
                                  color: DaBaiTuColors.text,
                                ),
                                decoration: daBaiTuInputDecoration(
                                  hint: '推广码（选填，填写好友的推广码）',
                                  prefixIcon: const Icon(
                                    Icons.card_giftcard_outlined,
                                    size: 20,
                                    color: DaBaiTuColors.muted,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            GradientButton(
                              label: _register ? '注册并登录' : '登 录',
                              loading: _session.busy,
                              onPressed: _session.busy ? null : _submit,
                            ),
                            const SizedBox(height: 14),
                            Center(
                              child: TextButton(
                                onPressed: _session.busy ? null : _toggleMode,
                                child: Text(
                                  _register ? '已有账号？返回登录' : '没有账号？立即注册',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 26),
                      const Center(
                        child: Text(
                          '世界那么大，我也想去看看',
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0x669AA6D4),
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
