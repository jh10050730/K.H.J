import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../widgets.dart';
import 'admin_screens.dart';
import 'main_shell.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _password = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    _password.dispose();
    super.dispose();
  }

  void _login() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final isAdmin =
        _id.text.trim().toLowerCase() == 'admin' ||
        _id.text.trim().toLowerCase() == 'admin@dsm.hs.kr';
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => isAdmin ? const AdminShell() : const MainShell(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 46,
              ),
              child: IntrinsicHeight(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const JhyBrand(),
                      const SizedBox(height: 68),
                      const SectionIntro(
                        eyebrow: '기숙사 세탁물 관리 시스템',
                        title: '건조기가 끝나는 순간,\n바로 알려드릴게요.',
                      ),
                      const SizedBox(height: 30),
                      JhyField(
                        label: '아이디',
                        hint: '아이디를 입력해 주세요',
                        controller: _id,
                        fieldKey: const Key('loginId'),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? '아이디를 입력해 주세요.'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      JhyField(
                        label: '비밀번호',
                        hint: '비밀번호를 입력해 주세요',
                        controller: _password,
                        obscure: true,
                        fieldKey: const Key('loginPassword'),
                        validator: (value) => value == null || value.isEmpty
                            ? '비밀번호를 입력해 주세요.'
                            : null,
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ForgotPasswordScreen(),
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: JhyColors.muted,
                            padding: const EdgeInsets.only(top: 12),
                          ),
                          child: const Text.rich(
                            TextSpan(
                              text: '비밀번호를 잊으셨다면? ',
                              style: TextStyle(fontSize: 11),
                              children: [
                                TextSpan(
                                  text: '비밀번호 찾기',
                                  style: TextStyle(
                                    color: Color(0xFFBA83FF),
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Center(
                        child: TextButton(
                          key: const Key('openSignup'),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const SignupScreen(),
                            ),
                          ),
                          child: const Text.rich(
                            TextSpan(
                              text: '아직 계정이 없으시다면? ',
                              style: TextStyle(
                                color: JhyColors.muted,
                                fontSize: 11,
                              ),
                              children: [
                                TextSpan(
                                  text: '회원가입',
                                  style: TextStyle(
                                    color: Color(0xFFBA83FF),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      JhyPrimaryButton(
                        key: const Key('loginButton'),
                        label: '로그인',
                        onPressed: _login,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  int _step = 0;
  final _grade = TextEditingController();
  final _room = TextEditingController();
  final _id = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();

  List<TextEditingController> get _controllers => [
    _grade,
    _room,
    _id,
    _password,
    _phone,
    _email,
  ];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_refreshValidation);
    }
  }

  void _refreshValidation() {
    if (mounted) setState(() {});
  }

  bool get _valid {
    if (_step == 0) return _grade.text.isNotEmpty && _room.text.isNotEmpty;
    if (_step == 1) return _id.text.isNotEmpty && _password.text.length >= 8;
    return _phone.text.isNotEmpty && _email.text.contains('@');
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_refreshValidation);
      controller.dispose();
    }
    super.dispose();
  }

  void _next() {
    if (!_valid) return;
    if (_step < 2) {
      setState(() => _step++);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: JhyColors.surface,
        title: const Text('가입이 완료됐어요'),
        content: const Text('이제 건조기 상태와 완료 알림을 확인할 수 있어요.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              Navigator.of(context).pop();
            },
            child: const Text('로그인하러 가기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['학년, 반, 번호를 알려주세요.', '아이디와 비밀번호를 입력해주세요', '연락처를 확인해 주세요.'];
    return Scaffold(
      appBar: AppBar(leading: const BackButton(), title: const JhyBrand()),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: List.generate(
                  3,
                  (index) => Expanded(
                    child: Container(
                      height: 3,
                      margin: EdgeInsets.only(right: index == 2 ? 0 : 6),
                      color: index <= _step
                          ? JhyColors.purple
                          : JhyColors.border,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SectionIntro(eyebrow: '기숙사 세탁물 관리 시스템', title: titles[_step]),
              const SizedBox(height: 30),
              Expanded(
                child: SingleChildScrollView(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: _step == 0
                        ? Column(
                            key: const ValueKey(0),
                            children: [
                              JhyField(
                                label: '학년',
                                hint: '학년을 입력해 주세요',
                                controller: _grade,
                                fieldKey: const Key('signupGrade'),
                                keyboardType: TextInputType.number,
                              ),
                              const SizedBox(height: 18),
                              JhyField(
                                label: '반·번호',
                                hint: '예: 3반 12번',
                                controller: _room,
                                fieldKey: const Key('signupRoom'),
                              ),
                            ],
                          )
                        : _step == 1
                        ? Column(
                            key: const ValueKey(1),
                            children: [
                              JhyField(
                                label: '아이디',
                                hint: '아이디를 입력해 주세요',
                                controller: _id,
                                fieldKey: const Key('signupId'),
                              ),
                              const SizedBox(height: 18),
                              JhyField(
                                label: '비밀번호',
                                hint: '비밀번호를 입력해 주세요',
                                controller: _password,
                                fieldKey: const Key('signupPassword'),
                                obscure: true,
                              ),
                            ],
                          )
                        : Column(
                            key: const ValueKey(2),
                            children: [
                              JhyField(
                                label: '전화번호',
                                hint: '010-1234-5678',
                                controller: _phone,
                                fieldKey: const Key('signupPhone'),
                                keyboardType: TextInputType.phone,
                              ),
                              const SizedBox(height: 18),
                              JhyField(
                                label: '이메일',
                                hint: 'example@school.kr',
                                controller: _email,
                                fieldKey: const Key('signupEmail'),
                                keyboardType: TextInputType.emailAddress,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
              JhyPrimaryButton(
                key: const Key('signupNext'),
                label: _step == 2 ? '가입 완료' : '다음',
                onPressed: _next,
                enabled: _valid,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _step = 0;
  final _id = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    for (final controller in [_id, _email, _code, _password, _confirm]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _step == 0
        ? _id.text.isNotEmpty &&
              _email.text.contains('@') &&
              _code.text.isNotEmpty
        : _password.text.length >= 8 && _password.text == _confirm.text;
    return Scaffold(
      appBar: AppBar(title: const Text('비밀번호 찾기')),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionIntro(
              eyebrow: _step == 0 ? '본인 확인' : '새 비밀번호',
              title: _step == 0 ? '가입한 정보를\n확인해 주세요.' : '새로운 비밀번호를\n설정해 주세요.',
              description: _step == 0
                  ? '가입할 때 사용한 이메일로 인증번호를 보내드려요.'
                  : '영문과 숫자를 조합해 8자 이상 입력해 주세요.',
            ),
            const SizedBox(height: 30),
            Expanded(
              child: SingleChildScrollView(
                child: _step == 0
                    ? Column(
                        children: [
                          JhyField(label: '아이디', hint: '아이디', controller: _id),
                          const SizedBox(height: 18),
                          JhyField(
                            label: '이메일',
                            hint: 'example@school.kr',
                            controller: _email,
                            keyboardType: TextInputType.emailAddress,
                          ),
                          const SizedBox(height: 18),
                          JhyField(
                            label: '인증번호',
                            hint: '6자리 인증번호',
                            controller: _code,
                            keyboardType: TextInputType.number,
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          JhyField(
                            label: '새 비밀번호',
                            hint: '새 비밀번호',
                            controller: _password,
                            obscure: true,
                          ),
                          const SizedBox(height: 18),
                          JhyField(
                            label: '새 비밀번호 확인',
                            hint: '한 번 더 입력',
                            controller: _confirm,
                            obscure: true,
                          ),
                        ],
                      ),
              ),
            ),
            ListenableBuilder(
              listenable: Listenable.merge([
                _id,
                _email,
                _code,
                _password,
                _confirm,
              ]),
              builder: (_, _) => JhyPrimaryButton(
                label: _step == 0 ? '인증하고 계속' : '비밀번호 변경',
                enabled: valid,
                onPressed: () {
                  if (_step == 0) {
                    setState(() => _step = 1);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('비밀번호가 변경됐어요.')),
                    );
                    Navigator.of(context).pop();
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
