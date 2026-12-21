import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ccc/config.dart';
import '../../ccc/icons.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class UuLoginPage extends StatefulWidget {
  const UuLoginPage({super.key, required this.state});
  final UuMobileState state;

  @override
  State<UuLoginPage> createState() => _UuLoginPageState();
}

class _UuLoginPageState extends State<UuLoginPage> {
  late final TextEditingController _phone;
  final TextEditingController _password = TextEditingController();
  final TextEditingController _nickname = TextEditingController();
  late final TextEditingController _server;
  bool _busy = false;
  bool _showServer = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _phone = TextEditingController(text: widget.state.lastPhone);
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
    final mode = widget.state.loginMode;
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
    FocusScope.of(context).unfocus();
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
    return Material(
      color: UuColors.bg,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: widget.state,
          builder: (context, _) {
            final isRegister = widget.state.loginMode == 'register';
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                  24, 8, 24, 24 + MediaQuery.of(context).viewInsets.bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Spacer(),
                      GestureDetector(
                        onTap: widget.state.closeLogin,
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 8),
                          child: Text('暂不登录',
                              style: uuText(size: 13, color: UuColors.text3)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF4D8DFF), UuColors.blue, Color(0xFF1C4FE0)],
                        ),
                        boxShadow: const [
                          BoxShadow(
                              color: Color(0x4D2F6BFF),
                              blurRadius: 14,
                              offset: Offset(0, 6)),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: const AppIcon('logo', size: 31, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: Text('Ccc Desk',
                        style: uuText(size: 24, weight: FontWeight.w700)),
                  ),
                  const SizedBox(height: 6),
                  Center(
                    child: Text('手机号登录，远程控制自己的电脑',
                        style: uuText(size: 13, color: UuColors.text3)),
                  ),
                  const SizedBox(height: 28),
                  UuCard(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        UuInputField(
                          label: '手机号',
                          controller: _phone,
                          hintText: '请输入手机号码',
                          keyboardType: TextInputType.phone,
                          maxLength: 11,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 14),
                        UuInputField(
                          label: '密码',
                          controller: _password,
                          hintText: '请输入密码（至少 6 位）',
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                        ),
                        if (isRegister) ...[
                          const SizedBox(height: 14),
                          UuInputField(
                            label: '昵称（可选）',
                            controller: _nickname,
                            hintText: '用于设备列表显示',
                            maxLength: 30,
                          ),
                        ],
                        if (_error.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(_error,
                              style: uuText(size: 12.5, color: UuColors.red)),
                        ],
                        const SizedBox(height: 18),
                        UuPrimaryButton(
                          label: isRegister ? '注册并登录' : '登录',
                          busy: _busy,
                          onPressed: _submit,
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(isRegister ? '已有账号？' : '没有账号？',
                                style: uuText(size: 13, color: UuColors.text3)),
                            GestureDetector(
                              onTap: () => widget.state
                                  .setLoginMode(isRegister ? 'login' : 'register'),
                              behavior: HitTestBehavior.opaque,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 2, vertical: 4),
                                child: Text(isRegister ? '去登录' : '立即注册',
                                    style: uuText(
                                        size: 13,
                                        weight: FontWeight.w600,
                                        color: UuColors.blue)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: BoxDecoration(
                      color: UuColors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: UuColors.line),
                    ),
                    child: Column(
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => setState(() => _showServer = !_showServer),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              child: Row(
                                children: [
                                  const AppIcon('globe',
                                      size: 16, color: UuColors.text2),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text('服务器设置',
                                        style: uuText(
                                            size: 13.5,
                                            weight: FontWeight.w500)),
                                  ),
                                  Text(
                                    _showServer ? '收起' : '展开',
                                    style: uuText(
                                        size: 12, color: UuColors.text3),
                                  ),
                                  const SizedBox(width: 4),
                                  Transform.rotate(
                                    angle: _showServer ? 1.5707963 : 0,
                                    child: const AppIcon('chevron-right',
                                        size: 14, color: UuColors.text3),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        if (_showServer)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                            child: UuInputField(
                              controller: _server,
                              hintText: kCccDefaultSignalingUrl.isEmpty
                                  ? 'wss://desk.example.com'
                                  : kCccDefaultSignalingUrl,
                              keyboardType: TextInputType.url,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Center(
                    child: Text(
                      '登录即表示同意使用 Ccc Desk 账号服务',
                      style: uuText(size: 11.5, color: UuColors.text3),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
