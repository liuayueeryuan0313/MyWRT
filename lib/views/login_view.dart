import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' as ui;
import 'package:prism_ui/prism_ui.dart' as ui;

import '../data/router_store.dart';
import '../ui/app_icons.dart';
import '../ui/dashboard_chrome.dart';

class LoginView extends StatefulWidget {
  const LoginView({super.key, required this.store});

  final RouterStore store;

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  bool _remember = true;

  @override
  void initState() {
    super.initState();
    _hostCtrl = TextEditingController(text: widget.store.host);
    _userCtrl = TextEditingController(text: widget.store.username);
    _passCtrl = TextEditingController(text: widget.store.savedPassword);
    _remember = widget.store.rememberPassword;
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await widget.store.login(
      baseUrl: _hostCtrl.text,
      user: _userCtrl.text,
      password: _passCtrl.text,
      remember: _remember,
    );
    if (mounted && !res.ok) {
      showToast(context, res.message, level: ui.BannerLevel.error);
    }
  }

  Future<void> _enterDemo() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final res = await widget.store.enterDemoMode();
    if (mounted) {
      showActionToast(context, res);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final store = widget.store;
    return ui.Surface(
      color: ui.SurfaceLevel.page.colorOf(cs),
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: ShapeDecoration(
                        color: cs.primaryContainer,
                        shape: ui.AppShape.all(22),
                      ),
                      alignment: Alignment.center,
                      child: ui.GlyphIcon(
                        AppIcons.router,
                        size: 32,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'MyWRT',
                    textAlign: TextAlign.center,
                    style: ui.AppTextStyle.title1.of(context, emphasized: true),
                  ),
                  const SizedBox(height: 22),
                  DashboardCard(
                    padding: const EdgeInsets.all(20),
                    child: ui.FilledInputTheme(
                      borderRadius: ui.AppRadius.all(16),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 13,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: [
                          _FieldGroup(
                            label: '路由器地址',
                            child: ui.TextField(
                              controller: _hostCtrl,
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.next,
                              decoration: const ui.InputDecoration(
                                hintText: 'http://10.0.0.1',
                              ),
                            ),
                          ),
                          _FieldGroup(
                            label: '账号',
                            child: ui.TextField(
                              controller: _userCtrl,
                              textInputAction: TextInputAction.next,
                              decoration: const ui.InputDecoration(
                                hintText: 'root',
                              ),
                            ),
                          ),
                          _FieldGroup(
                            label: '密码',
                            child: ui.SecretTextFormField(
                              controller: _passCtrl,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) => _submit(),
                              decoration: const ui.InputDecoration(
                                hintText: '输入管理员密码',
                              ),
                            ),
                          ),
                          DashboardBlock(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '记住密码并自动登录',
                                    style: ui.AppTextStyle.subheadline.of(
                                      context,
                                      emphasized: true,
                                    ),
                                  ),
                                ),
                                ui.Switch(
                                  value: _remember,
                                  onChanged: (v) =>
                                      setState(() => _remember = v),
                                ),
                              ],
                            ),
                          ),
                          if (store.loginError != null &&
                              store.loginError!.isNotEmpty)
                            DashboardBlock(
                              fill: cs.errorContainer,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Text(
                                store.loginError!,
                                style: ui.AppTextStyle.footnote
                                    .of(context)
                                    .copyWith(color: cs.onErrorContainer),
                              ),
                            ),
                          SizedBox(
                            height: 48,
                            child: ui.FilledButton(
                              onPressed: store.loggingIn ? null : _submit,
                              child: store.loggingIn
                                  ? const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      spacing: 10,
                                      children: [
                                        ui.ActivityIndicator(size: 18),
                                        Text('连接中…'),
                                      ],
                                    )
                                  : const Text('连接'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in const [
                        'http://10.0.0.1',
                        'http://192.168.1.1',
                      ])
                        ui.Chip(
                          label: preset.replaceFirst('http://', ''),
                          selected: _hostCtrl.text.trim() == preset,
                          onPressed: () {
                            setState(() => _hostCtrl.text = preset);
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: ui.TonalButton(
                      label: '体验测试模式（模拟路由器）',
                      glyph: AppIcons.flask,
                      onPressed: store.loggingIn ? null : _enterDemo,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldGroup extends StatelessWidget {
  const _FieldGroup({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            label,
            style: ui.AppTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        child,
      ],
    );
  }
}
