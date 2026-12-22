import 'package:flutter/material.dart';

import '../config.dart';
import '../state.dart';
import '../icons.dart';
import '../theme.dart';
import 'common.dart';

class CccAuthOverlay extends StatefulWidget {
  const CccAuthOverlay({super.key, required this.state});
  final CccState state;

  @override
  State<CccAuthOverlay> createState() => _CccAuthOverlayState();
}

class _CccAuthOverlayState extends State<CccAuthOverlay> {
  late final TextEditingController _phone;
  late final TextEditingController _password;
  late final TextEditingController _nickname;
  late final TextEditingController _server;
  bool _busy = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _phone = TextEditingController(text: widget.state.lastPhone);
    _password = TextEditingController();
    _nickname = TextEditingController();
    _server = TextEditingController(text: widget.state.signalingUrl);
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _nickname.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final mode = widget.state.authMode;
    final phone = _phone.text.trim();
    final password = _password.text;
    if (!RegExp(r'^1\d{10}$').hasMatch(phone)) {
      setState(() => _error = '请输入 11 位手机号');
      return;
    }
    if (password.length < 6 || password.length > 64) {
      setState(() => _error = '密码长度需为 6-64 位');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await widget.state.auth(
        mode: mode,
        phone: phone,
        password: password,
        nickname: _nickname.text.trim(),
        serverUrl: _server.text.trim(),
      );
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final isRegister = state.authMode == 'register';
    return Container(
      color: const Color(0xB30A1220),
      alignment: Alignment.center,
      child: Container(
        width: 432,
        padding: const EdgeInsets.fromLTRB(28, 26, 28, 22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [
            BoxShadow(color: Color(0x4D000000), blurRadius: 60, offset: Offset(0, 24))
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF4D8DFF), CccColors.blue, Color(0xFF1C4FE0)],
                    ),
                    boxShadow: const [
                      BoxShadow(color: Color(0x592F6BFF), blurRadius: 10, offset: Offset(0, 4))
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const AppIcon('logo', size: 21, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Ccc Desk', style: cccText(size: 18, weight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('手机号登录，远程控制自己的设备',
                          style: cccText(size: 12, color: CccColors.text3)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _AuthTab(
                  label: '登录',
                  active: !isRegister,
                  onTap: () => state.setAuthMode('login'),
                ),
                const SizedBox(width: 18),
                _AuthTab(
                  label: '注册',
                  active: isRegister,
                  onTap: () => state.setAuthMode('register'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _FieldLabel('手机号'),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              maxLength: 11,
              style: cccText(size: 13.5),
              decoration: cccInputDecoration(hint: '请输入 11 位手机号')
                  .copyWith(counterText: ''),
            ),
            const SizedBox(height: 12),
            _FieldLabel('密码'),
            TextField(
              controller: _password,
              obscureText: true,
              style: cccText(size: 13.5),
              onSubmitted: (_) => _submit(),
              decoration: cccInputDecoration(hint: '请输入密码（至少 6 位）'),
            ),
            if (isRegister) ...[
              const SizedBox(height: 12),
              _FieldLabel('昵称（可选）'),
              TextField(
                controller: _nickname,
                maxLength: 30,
                style: cccText(size: 13.5),
                decoration: cccInputDecoration(hint: '用于设备列表显示')
                    .copyWith(counterText: ''),
              ),
            ],
            const SizedBox(height: 12),
            _FieldLabel('服务器地址'),
            TextField(
              controller: _server,
              style: cccText(size: 13.5),
              decoration: cccInputDecoration(
                  hint: kCccDefaultSignalingUrl.isNotEmpty
                      ? kCccDefaultSignalingUrl
                      : 'wss://desk.example.com'),
            ),
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(_error, style: cccText(size: 12, color: CccColors.red)),
            ],
            const SizedBox(height: 18),
            CccButton(
              label: isRegister ? '注册并登录' : '登录',
              big: true,
              busy: _busy,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            Center(
              child: GestureDetector(
                onTap: state.skipAuth,
                child: Text(
                  '暂不登录，使用本机模式',
                  style: cccText(size: 12.5, color: CccColors.text3),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text,
          style: cccText(
              size: 12.5, color: CccColors.text2, weight: FontWeight.w500)),
    );
  }
}

class _AuthTab extends StatelessWidget {
  const _AuthTab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
                color: active ? CccColors.blue : Colors.transparent, width: 2),
          ),
        ),
        child: Text(
          label,
          style: cccText(
            size: 14,
            weight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? CccColors.blue : CccColors.text2,
          ),
        ),
      ),
    );
  }
}
