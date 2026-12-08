import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/app_services.dart';
import '../core/auth_repository.dart';
import '../core/models.dart';
import '../widgets.dart';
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

  bool _loading = false;
  String? _error;

  /// 자동 로그인 체크(지난번 선택을 기억한다).
  late bool _remember = AppScope.of(context).state.autoLogin ?? false;

  /// 회원가입을 마치면 가입한 이메일을 채우고 비밀번호를 입력받는다.
  Future<void> _openSignup() async {
    final email = await Navigator.of(context).push<String>(
      JhyPageRoute<String>(
        context: context,
        builder: (_) => const SignupScreen(),
      ),
    );
    if (email == null || !mounted) return;
    setState(() {
      _id.text = email;
      _password.clear();
      _error = null;
    });
  }

  Future<void> _login() async {
    if (_loading || !(_formKey.currentState?.validate() ?? false)) return;
    final session = AppScope.of(context).session;
    setState(() {
      _loading = true;
      _error = null;
    });
    // 성공하면 루트가 알아서 홈 화면으로 바꾼다.
    final error = await session.login(
      _id.text,
      _password.text,
      remember: _remember,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
    // 관리자는 이메일로 받은 인증번호까지 확인해야 로그인된다.
    final codeEmail = session.pendingCodeEmail;
    if (error == null && codeEmail != null) {
      // 다이얼로그가 다시 그려질 때 이미 비워진 세션 값을 읽지 않도록 지금 값을 붙잡아 둔다.
      final options = List<String>.of(session.pendingCodeOptions);
      final password = _password.text;
      final done = await showJhyDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _LoginCodeDialog(options: options, password: password),
      );
      if (done != true) session.cancelLoginCode();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.jhy.authBackground,
      resizeToAvoidBottomInset: false,
      body: DesignCanvas(
        minHeight: 852,
        builder: (context, canvasHeight, scale) => Form(
          key: _formKey,
          child: Stack(
            children: [
              const FigmaStatusBar(),
              const Positioned(left: 22, top: 52, child: JhyWordmark()),
              Positioned(
                left: 20,
                top: 120,
                width: 353,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '기숙사 세탁물 관리 시스템',
                      style: TextStyle(
                        color: context.jhy.brandText,
                        fontSize: 16,
                        height: 1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '건조기가 끝나는 순간,\n바로 알려드릴게요.',
                      style: TextStyle(
                        color: context.jhy.emphasis,
                        fontSize: 24,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 36),
                    _LoginField(
                      label: '이메일',
                      controller: _id,
                      fieldKey: const Key('loginId'),
                      keyboardType: TextInputType.emailAddress,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? '이메일을 입력해 주세요.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    _LoginField(
                      label: '비밀번호',
                      controller: _password,
                      obscure: true,
                      fieldKey: const Key('loginPassword'),
                      validator: (value) => value == null || value.isEmpty
                          ? '비밀번호를 입력해 주세요.'
                          : null,
                    ),
                    // 자동 로그인 줄과 오류 문구도 같은 세로 흐름에 둔다. 칸 아래 오류 문구가
                    // 생겨 칸이 내려가도 겹치지 않고 함께 밀려 내려간다.
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Transform.translate(
                          offset: const Offset(-8, 0),
                          child: _AutoLoginCheck(
                            value: _remember,
                            onChanged: (value) =>
                                setState(() => _remember = value),
                          ),
                        ),
                        const Spacer(),
                        // 좁은 폰에서는 줄을 넘치지 않도록 글자를 조금 줄인다.
                        Flexible(
                          flex: 100,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => Navigator.of(context).push(
                                JhyPageRoute<void>(
                                  context: context,
                                  builder: (_) => const ForgotPasswordScreen(),
                                ),
                              ),
                              // 왼쪽 '자동 로그인' 줄(높이 44)과 글자 높이를 맞춘다.
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: const Size(48, 44),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text.rich(
                                TextSpan(
                                  text: '비밀번호를 잊으셨다면? ',
                                  style: TextStyle(
                                    color: context.jhy.secondaryText,
                                    fontSize: 14,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: '비밀번호 찾기',
                                      style: TextStyle(
                                        color: context.jhy.brandText,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_error != null)
                      Padding(
                        key: const Key('loginError'),
                        padding: const EdgeInsets.only(left: 4, top: 4),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: context.jhy.redText,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top:
                    canvasHeight -
                    126 -
                    DesignCanvas.footerLift(context, scale),
                child: Center(
                  child: TextButton(
                    key: const Key('openSignup'),
                    onPressed: _openSignup,
                    child: Text.rich(
                      TextSpan(
                        text: '만약 계정이 없으시다면? ',
                        style: TextStyle(
                          color: context.jhy.secondaryText,
                          fontSize: 14,
                        ),
                        children: [
                          TextSpan(
                            text: '회원가입',
                            style: TextStyle(
                              color: context.jhy.brandText,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 22,
                top:
                    canvasHeight - 89 - DesignCanvas.footerLift(context, scale),
                width: 349,
                height: 57,
                child: PressableScale(
                  enabled: !_loading,
                  child: FilledButton(
                    key: const Key('loginButton'),
                    onPressed: _loading ? null : _login,
                    style: FilledButton.styleFrom(
                      backgroundColor: JhyColors.purple,
                      disabledBackgroundColor: JhyColors.purple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(50),
                      ),
                    ),
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Text(
                            '로그인',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 32,
                child: FigmaHomeIndicator(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoginField extends StatefulWidget {
  const _LoginField({
    required this.label,
    required this.controller,
    required this.fieldKey,
    required this.validator,
    this.obscure = false,
    this.keyboardType,
  });

  final String label;
  final TextEditingController controller;
  final Key fieldKey;
  final String? Function(String?) validator;
  final bool obscure;
  final TextInputType? keyboardType;

  @override
  State<_LoginField> createState() => _LoginFieldState();
}

class _LoginFieldState extends State<_LoginField> {
  // 비밀번호 칸은 처음에 가리고, 눈 버튼으로 보이기/숨기기를 바꾼다.
  late bool _obscure = widget.obscure;

  @override
  Widget build(BuildContext context) {
    final label = widget.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 16,
            height: 1,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        // 높이를 SizedBox로 고정하면 오류 문구가 칸 안을 차지해 칸이 납작해진다.
        // 안쪽 여백으로 입력 칸을 48로 맞추고, 오류 문구는 칸 아래에 붙인다.
        TextFormField(
          key: widget.fieldKey,
          controller: widget.controller,
          obscureText: _obscure,
          keyboardType: widget.keyboardType,
          validator: widget.validator,
          style: const TextStyle(
            fontSize: 18,
            height: 1,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            suffixIcon: widget.obscure
                ? PasswordEyeButton(
                    key: const Key('loginPasswordEye'),
                    obscured: _obscure,
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
            hintText: '$label${_objectParticle(label)} 입력해 주세요',
            hintStyle: TextStyle(
              color: context.jhy.authLabel,
              fontSize: 18,
              height: 1,
            ),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            errorStyle: const TextStyle(fontSize: 12, height: 1),
            filled: true,
            fillColor: context.jhy.inputFill,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              // .7이면 축소된 화면에서 위쪽 선이 흐려져 잘린 것처럼 보인다.
              borderSide: BorderSide(color: context.jhy.authBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: JhyColors.purple),
            ),
          ),
        ),
      ],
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
  String? _grade;
  String? _classroom;
  String? _number;

  /// 성별에 따라 앱이 남자·여자 세탁실 중 하나만 보여 준다.
  Gender? _gender;
  final _name = TextEditingController();
  final _password = TextEditingController();
  final _passwordConfirm = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  late final _countdown = _CodeCountdown(_refreshValidation);

  /// 서버 요청 중이거나 서버가 돌려준 오류 문구.
  bool _busy = false;
  String? _error;

  List<TextEditingController> get _controllers => [
    _name,
    _password,
    _passwordConfirm,
    _email,
    _code,
  ];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_refreshValidation);
    }
  }

  /// 인증번호를 보낸 이메일. 이메일 칸을 고치면 그 번호는 쓸 수 없으니 바로 새로 보낼 수 있게 한다.
  String? _sentEmail;

  void _refreshValidation() {
    final sent = _sentEmail;
    if (sent != null && _email.text.trim().toLowerCase() != sent) {
      _sentEmail = null;
      _countdown.stop();
      _code.clear();
    }
    if (mounted) setState(() {});
  }

  /// 다음 버튼을 눌렀을 때 보여 줄 입력 문제. 없으면 null.
  String? get _problem {
    switch (_step) {
      case 0:
        return _grade != null && _classroom != null && _number != null
            ? null
            : '학년·반·번호를 모두 골라 주세요.';
      case 1:
        if (_name.text.trim().isEmpty) return '이름을 입력해 주세요.';
        return _gender == null ? '성별을 골라 주세요.' : null;
      case 2:
        if (_password.text.length < 8) return '비밀번호는 8자 이상이어야 해요.';
        if (_password.text != _passwordConfirm.text) return '비밀번호가 서로 달라요.';
        return null;
      default:
        if (!isValidEmail(_email.text.trim())) return '이메일 형식이 올바르지 않아요.';
        if (!isSchoolEmail(_email.text)) return kSchoolEmailMessage;
        if (!_countdown.running) {
          return _countdown.expired
              ? _CodeCountdown.expiredMessage
              : '먼저 인증번호를 받아 주세요.';
        }
        if (_code.text.trim().isEmpty) return '인증번호를 입력해 주세요.';
        return null;
    }
  }

  @override
  void dispose() {
    _countdown.stop();
    for (final controller in _controllers) {
      controller.removeListener(_refreshValidation);
      controller.dispose();
    }
    super.dispose();
  }

  // 스낵바는 하단 '인증 하기' 버튼을 가려서 띄우지 않는다. 버튼의 카운트다운이 안내 역할을 한다.
  Future<void> _sendCode() async {
    if (_busy) return;
    if (!isValidEmail(_email.text.trim())) {
      setState(() => _error = '이메일 형식이 올바르지 않아요.');
      return;
    }
    if (!isSchoolEmail(_email.text)) {
      setState(() => _error = kSchoolEmailMessage);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim().toLowerCase();
    try {
      await AppScope.of(context).auth.sendSignupCode(email);
      if (mounted) {
        _sentEmail = email;
        _code.clear();
        _countdown.start();
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _next() async {
    if (_busy) return;
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (_step < 3) {
      setState(() {
        _error = null;
        _step++;
      });
      return;
    }
    final auth = AppScope.of(context).auth;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.verifySignupCode(email, _code.text.trim());
      await auth.signup(
        email: email,
        name: _name.text.trim(),
        number: studentNumber(
          grade: _grade!.replaceAll(RegExp(r'\D'), ''),
          classroom: _classroom!.replaceAll(RegExp(r'\D'), ''),
          number: _number!.replaceAll(RegExp(r'\D'), ''),
        ),
        gender: _gender!,
        password: _password.text,
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    // 가입만 하고 자동으로 로그인하지 않는다. 로그인 화면으로 돌아가 직접 로그인해야 끝난다.
    final navigator = Navigator.of(context);
    await showJhyDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        key: const Key('signupDoneDialog'),
        backgroundColor: context.jhy.surface,
        title: const Text('가입이 완료됐어요'),
        content: const Text('로그인 화면에서 방금 만든 계정으로 로그인해 주세요.'),
        actions: [
          TextButton(
            key: const Key('signupGoLogin'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('로그인하러 가기'),
          ),
        ],
      ),
    );
    // 로그인 화면에 가입한 이메일을 채워 준다.
    navigator.pop(email);
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      '학년, 반, 번호를 알려주세요.',
      '이름과 성별을 알려주세요',
      '비밀번호를 입력해주세요',
      '이메일 인증을 완료해주세요',
    ];
    return Scaffold(
      backgroundColor: context.jhy.authBackground,
      resizeToAvoidBottomInset: false,
      body: DesignCanvas(
        minHeight: 852,
        builder: (context, canvasHeight, scale) => Stack(
          children: [
            const FigmaStatusBar(),
            Positioned(
              left: 12,
              top: 52,
              width: 32,
              height: 32,
              child: IconButton(
                key: const Key('signupBack'),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () {
                  if (_step == 0) {
                    Navigator.of(context).pop();
                  } else {
                    setState(() => _step--);
                  }
                },
                icon: RotatedBox(
                  quarterTurns: 2,
                  child: SvgPicture.asset(
                    'assets/figma/signup_back.svg',
                    colorFilter: ColorFilter.mode(
                      context.jhy.emphasis,
                      BlendMode.srcIn,
                    ),
                    width: 16,
                    height: 32,
                  ),
                ),
              ),
            ),
            const Positioned(left: 306, top: 52, child: JhyWordmark()),
            Positioned(
              left: 20,
              top: 119,
              child: Row(
                children: List.generate(
                  4,
                  (index) => Container(
                    width: 21,
                    height: 5,
                    margin: EdgeInsets.only(right: index == 3 ? 0 : 4),
                    decoration: BoxDecoration(
                      color: index == _step
                          ? const Color(0xFF9E54F9)
                          : context.jhy.text,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              top: 136,
              width: 353,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '기숙사 세탁물 관리 시스템',
                    style: TextStyle(
                      color: context.jhy.brandText,
                      fontSize: 18,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    titles[_step],
                    style: const TextStyle(
                      fontSize: 24,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 28),
                  AnimatedSwitcher(
                    duration: jhyMotion(context, 180),
                    child: _buildSignupFields(),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: canvasHeight - 127 - DesignCanvas.footerLift(context, scale),
              child: Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text.rich(
                    TextSpan(
                      text: '만약 계정이 있으신가요? ',
                      style: TextStyle(
                        color: context.jhy.secondaryText,
                        fontSize: 14,
                      ),
                      children: [
                        TextSpan(
                          text: '로그인',
                          style: TextStyle(
                            color: context.jhy.brandText,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 22,
              top: canvasHeight - 89 - DesignCanvas.footerLift(context, scale),
              width: 349,
              height: 57,
              child: PressableScale(
                enabled: !_busy,
                child: FilledButton(
                  key: const Key('signupNext'),
                  onPressed: _busy ? null : _next,
                  style: FilledButton.styleFrom(
                    backgroundColor: JhyColors.purple,
                    disabledBackgroundColor: JhyColors.purple,
                    disabledForegroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                  child: Text(
                    _step == 3 ? '인증 하기' : '다음',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 32,
              child: FigmaHomeIndicator(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSignupFields() {
    switch (_step) {
      case 0:
        return Column(
          key: const ValueKey(0),
          children: [
            _SignupSelectField(
              fieldKey: const Key('signupGrade'),
              label: '학년',
              value: _grade,
              options: const ['1학년', '2학년', '3학년'],
              onChanged: (value) => setState(() => _grade = value),
            ),
            const SizedBox(height: 12),
            _SignupSelectField(
              fieldKey: const Key('signupClassroom'),
              label: '반',
              value: _classroom,
              options: const ['1반', '2반', '3반', '4반'],
              onChanged: (value) => setState(() => _classroom = value),
            ),
            const SizedBox(height: 12),
            _SignupSelectField(
              fieldKey: const Key('signupNumber'),
              label: '번호',
              value: _number,
              options: List.generate(20, (index) => '${index + 1}번'),
              onChanged: (value) => setState(() => _number = value),
            ),
            _FieldMessage(error: _error),
          ],
        );
      case 1:
        return Column(
          key: const ValueKey(1),
          children: [
            _SignupTextField(
              fieldKey: const Key('signupName'),
              label: '이름',
              hint: '이름을 입력해주세요',
              controller: _name,
            ),
            const SizedBox(height: 12),
            GenderPicker(
              value: _gender,
              onChanged: (value) => setState(() {
                _gender = value;
                if (_error == '성별을 골라 주세요.') _error = null;
              }),
            ),
            _FieldMessage(error: _error),
          ],
        );
      case 2:
        final messages = _passwordMessages(
          _password.text,
          _passwordConfirm.text,
        );
        return Column(
          key: const ValueKey(2),
          children: [
            _SignupTextField(
              fieldKey: const Key('signupPassword'),
              label: '비밀번호',
              hint: '비밀번호를 입력해주세요',
              controller: _password,
              obscure: true,
              fieldHeight: 54,
              errorText: messages.passwordError,
            ),
            const SizedBox(height: 12),
            _SignupTextField(
              fieldKey: const Key('signupPasswordConfirm'),
              label: '비밀번호 확인',
              hint: '비밀번호를 입력해주세요',
              controller: _passwordConfirm,
              obscure: true,
              fieldHeight: 54,
              errorText: messages.confirmError,
              successText: messages.confirmSuccess,
            ),
          ],
        );
      default:
        return Column(
          key: const ValueKey(3),
          children: [
            _SignupTextField(
              fieldKey: const Key('signupEmail'),
              label: '이메일',
              hint: '이메일을 입력해주세요',
              controller: _email,
              keyboardType: TextInputType.emailAddress,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _SignupTextField(
                    fieldKey: const Key('signupCode'),
                    label: '인증번호',
                    hint: '인증번호를 입력해주세요',
                    controller: _code,
                    keyboardType: TextInputType.number,
                    inputFormatters: codeInputFormatters,
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 74,
                  height: 48,
                  child: FilledButton(
                    key: const Key('sendSignupCode'),
                    // 보낸 뒤 30초 동안만 막고, 그 뒤로는 유효 시간이 남아 있어도 재전송할 수 있다.
                    onPressed: _countdown.canResend && !_busy
                        ? _sendCode
                        : null,
                    style: FilledButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: const Color(0xFF9E54F9),
                      disabledBackgroundColor: const Color(0xFF9E54F9),
                      disabledForegroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      !_countdown.canResend
                          ? '${_countdown.resendWait}초'
                          : _countdown.running || _countdown.expired
                          ? '재전송'
                          : '인증',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            _FieldMessage(
              error:
                  _error ??
                  (_countdown.expired ? _CodeCountdown.expiredMessage : null),
              info: _countdown.running ? _countdown.remainingMessage : null,
            ),
          ],
        );
    }
  }
}

class _SignupSelectField extends StatelessWidget {
  const _SignupSelectField({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 48,
        child: DropdownButtonFormField<String>(
          key: fieldKey,
          initialValue: value,
          isExpanded: true,
          icon: SvgPicture.asset(
            'assets/figma/signup_dropdown.svg',
            colorFilter: ColorFilter.mode(
              context.jhy.authIcon,
              BlendMode.srcIn,
            ),
            width: 24,
            height: 24,
          ),
          hint: Text('선택해 주세요', style: TextStyle(color: context.jhy.authHint)),
          dropdownColor: context.jhy.raised,
          // 글자색을 정하지 않으면 라이트 모드에서 흰 글자가 되어 보이지 않는다.
          // 이 style은 글꼴까지 바꾸므로 앱 글꼴을 직접 적는다.
          style: TextStyle(
            fontFamily: 'Pretendard',
            color: context.jhy.text,
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
          decoration: _signupInputDecoration(context),
          items: options
              .map(
                (option) => DropdownMenuItem(
                  value: option,
                  child: Text(
                    option,
                    style: TextStyle(color: context.jhy.text),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    ],
  );
}

/// 인증번호 칸: 메일에서 복사해 붙여 넣은 공백이나 줄바꿈은 지우고 숫자 6자리만 남긴다.
final codeInputFormatters = <TextInputFormatter>[
  FilteringTextInputFormatter.digitsOnly,
  LengthLimitingTextInputFormatter(6),
];

class _SignupTextField extends StatefulWidget {
  const _SignupTextField({
    required this.fieldKey,
    required this.label,
    required this.hint,
    required this.controller,
    super.key,
    this.obscure = false,
    this.fieldHeight = 48,
    this.keyboardType,
    this.inputFormatters,
    this.errorText,
    this.successText,
  });

  final Key fieldKey;
  final String label;
  final String hint;
  final TextEditingController controller;
  final bool obscure;
  final double fieldHeight;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  /// 칸 아래 빨간 안내. 있으면 테두리도 빨갛게 바뀐다.
  final String? errorText;

  /// 칸 아래 초록 안내. [errorText]가 없을 때만 보인다.
  final String? successText;

  @override
  State<_SignupTextField> createState() => _SignupTextFieldState();
}

class _SignupTextFieldState extends State<_SignupTextField> {
  late bool _obscure = widget.obscure;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        widget.label,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: widget.fieldHeight,
        child: TextFormField(
          key: widget.fieldKey,
          controller: widget.controller,
          keyboardType: widget.keyboardType,
          inputFormatters: widget.inputFormatters,
          obscureText: _obscure,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
          decoration: _signupInputDecoration(
            context,
            hint: widget.hint,
            error: widget.errorText != null,
            suffixIcon: widget.obscure
                ? PasswordEyeButton(
                    obscured: _obscure,
                    color: context.jhy.authIcon,
                    onPressed: () => setState(() => _obscure = !_obscure),
                  )
                : null,
          ),
        ),
      ),
      AnimatedSize(
        duration: jhyMotion(context, 180),
        curve: Curves.easeOut,
        alignment: Alignment.topLeft,
        child: _FieldMessage(
          error: widget.errorText,
          success: widget.successText,
        ),
      ),
    ],
  );
}

class _FieldMessage extends StatelessWidget {
  const _FieldMessage({this.error, this.success, this.info});

  final String? error;
  final String? success;

  /// 오류도 성공도 아닌 회색 안내(예: 인증번호 남은 시간).
  final String? info;

  @override
  Widget build(BuildContext context) {
    final text = error ?? success ?? info;
    if (text == null) return const SizedBox(width: double.infinity);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.only(left: 4, top: 6),
      child: Text(
        text,
        style: TextStyle(
          color: error != null
              ? context.jhy.redText
              : success != null
              ? context.jhy.greenText
              : context.jhy.secondaryText,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// 인증번호 유효 시간(3분) 카운트다운. 1초마다 [onTick]을 불러 화면을 갱신한다.
class _CodeCountdown {
  _CodeCountdown(this.onTick);

  static const limit = Duration(minutes: 3);

  /// 서버는 같은 이메일로 30초에 한 번만 보낸다. 그 뒤로는 유효 시간이 남아 있어도 재전송할 수 있다.
  static const resendDelay = Duration(seconds: 30);
  static const expiredMessage = '인증 시간이 만료됐어요. 다시 요청해 주세요.';

  final VoidCallback onTick;
  Timer? _timer;
  int _remaining = 0;

  bool _expired = false;

  /// 한 번이라도 보냈으면 true. 만료 뒤에도 true로 남는다.
  bool get started => _timer != null;
  bool get running => _timer?.isActive ?? false;
  bool get expired => _expired;

  String get label {
    final minutes = (_remaining ~/ 60).toString().padLeft(2, '0');
    final seconds = (_remaining % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// 재전송까지 남은 초. 0이면 지금 다시 보낼 수 있다.
  int get resendWait =>
      running ? math.max(0, _remaining - (limit - resendDelay).inSeconds) : 0;

  bool get canResend => resendWait == 0;

  /// 인증번호 칸 아래 안내: 남은 유효 시간.
  String get remainingMessage => '인증번호를 보냈어요. 남은 시간 $label';

  void start() {
    _timer?.cancel();
    _expired = false;
    _remaining = limit.inSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _remaining--;
      if (_remaining <= 0) {
        _remaining = 0;
        _expired = true;
        timer.cancel();
      }
      onTick();
    });
    onTick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _remaining = 0;
    _expired = false;
  }
}

/// 비밀번호와 확인 칸에 띄울 안내. 입력 전에는 아무것도 띄우지 않는다.
({String? passwordError, String? confirmError, String? confirmSuccess})
_passwordMessages(String password, String confirm) {
  final tooShort = password.isNotEmpty && password.length < 8;
  final mismatch = confirm.isNotEmpty && confirm != password;
  return (
    passwordError: tooShort ? '비밀번호는 8자 이상 입력해 주세요.' : null,
    confirmError: mismatch ? '비밀번호가 일치하지 않습니다.' : null,
    confirmSuccess: confirm.isNotEmpty && !mismatch && !tooShort
        ? '비밀번호 일치'
        : null,
  );
}

InputDecoration _signupInputDecoration(
  BuildContext context, {
  String? hint,
  Widget? suffixIcon,
  bool error = false,
}) => InputDecoration(
  hintText: hint,
  hintStyle: TextStyle(color: context.jhy.authHint, fontSize: 18),
  filled: true,
  fillColor: context.jhy.inputFill,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
  suffixIcon: suffixIcon,
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: error
        ? BorderSide(color: context.jhy.redText)
        // .7이면 축소된 화면에서 위아래 선 굵기가 달라 잘린 것처럼 보인다.
        : BorderSide(color: context.jhy.authBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(
      color: error ? context.jhy.redText : JhyColors.purple,
    ),
  ),
);

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _step = 0;
  bool _accountNotFound = false;
  final _grade = TextEditingController();
  final _classroom = TextEditingController();
  final _number = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _code = TextEditingController();
  late final _countdown = _CodeCountdown(_refresh);
  bool _busy = false;
  String? _error;

  String get _studentNumber => studentNumber(
    grade: _grade.text.trim(),
    classroom: _classroom.text.trim(),
    number: _number.text.trim(),
  );

  Future<void> _submit() async {
    if (_busy) return;
    final problem = _problem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final auth = AppScope.of(context).auth;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_step == 0) {
        await auth.forgotPassword(
          email: email,
          name: _name.text.trim(),
          number: _studentNumber,
        );
        if (!mounted) return;
        setState(() => _step = 1);
        _countdown.start();
      } else {
        await auth.verifyForgotCode(email, _code.text.trim());
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          JhyPageRoute<void>(
            context: context,
            builder: (_) =>
                const PasswordChangeScreen(skipCurrentPassword: true),
          ),
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      // 서버가 계정을 못 찾은 경우(404 또는 success:false)는 안내 시트를 띄운다.
      final notFound =
          _step == 0 &&
          !error.network &&
          (error.status == null || error.status == 404);
      setState(() {
        if (notFound) {
          _accountNotFound = true;
        } else {
          _error = error.message;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    final auth = AppScope.of(context).auth;
    try {
      await auth.forgotPassword(
        email: _email.text.trim().toLowerCase(),
        name: _name.text.trim(),
        number: _studentNumber,
      );
      if (!mounted) return;
      _code.clear();
      setState(() => _error = null);
      _countdown.start();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  void initState() {
    super.initState();
    for (final controller in [
      _grade,
      _classroom,
      _number,
      _name,
      _email,
      _code,
    ]) {
      controller.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _countdown.stop();
    for (final controller in [
      _grade,
      _classroom,
      _number,
      _name,
      _email,
      _code,
    ]) {
      controller.removeListener(_refresh);
      controller.dispose();
    }
    super.dispose();
  }

  /// 버튼을 눌렀을 때 보여 줄 입력 문제. 없으면 null.
  String? get _problem {
    if (_step == 0) {
      final fields = [_grade, _classroom, _number, _name, _email];
      if (fields.any((c) => c.text.trim().isEmpty)) return '모든 칸을 입력해 주세요.';
      final digit1 = RegExp(r'^[0-9]$');
      if (!digit1.hasMatch(_grade.text.trim()) ||
          !digit1.hasMatch(_classroom.text.trim()) ||
          !RegExp(r'^[0-9]{1,2}$').hasMatch(_number.text.trim())) {
        return '학년·반은 숫자 1자리, 번호는 1~2자리로 입력해 주세요.';
      }
      if (!isValidEmail(_email.text.trim())) return '이메일 형식이 올바르지 않아요.';
      return null;
    }
    if (!_countdown.running) return '인증 시간이 끝났어요. 인증번호를 다시 받아 주세요.';
    if (_code.text.trim().isEmpty) return '인증번호를 입력해 주세요.';
    return null;
  }

  @override
  Widget build(BuildContext context) => _FixedAuthFlow(
    step: _step,
    stepCount: 3,
    title: _step == 0 ? '비밀번호를 잊으셨나요?' : '인증번호로 변경을 완수하세요.',
    description: _step == 0
        ? '비밀번호를 찾기 위해 학번, 이름과 이메일을 입력해 주세요'
        : '인증번호를 보냈습니다.\n인증을 모두 완성해주세요.',
    overlay: _accountNotFound
        ? _AccountNotFoundSheet(
            onBack: () => setState(() => _accountNotFound = false),
          )
        : null,
    buttonLabel: _step == 0 ? '인증 번호 발송' : '비밀번호 변경',
    // 눌렀을 때 무엇이 잘못됐는지 알려 주기 위해 항상 누를 수 있게 둔다.
    buttonEnabled: !_busy,
    onBack: () {
      if (_step == 0) {
        Navigator.of(context).pop();
      } else {
        _countdown.stop();
        setState(() => _step = 0);
      }
    },
    onLogin: () => Navigator.of(context).pop(),
    onSubmit: _submit,
    child: _step == 0
        ? Column(
            key: const ValueKey(0),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _SignupTextField(
                      fieldKey: const Key('findGrade'),
                      label: '학년',
                      hint: '예: 2',
                      controller: _grade,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _SignupTextField(
                      fieldKey: const Key('findClassroom'),
                      label: '반',
                      hint: '예: 4',
                      controller: _classroom,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _SignupTextField(
                      fieldKey: const Key('findNumber'),
                      label: '번호',
                      hint: '예: 16',
                      controller: _number,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SignupTextField(
                fieldKey: const Key('findName'),
                label: '이름',
                hint: '이름을 입력해주세요',
                controller: _name,
              ),
              const SizedBox(height: 12),
              _SignupTextField(
                fieldKey: const Key('findEmail'),
                label: '이메일',
                hint: '이메일을 입력해주세요',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
              ),
              _FieldMessage(error: _error),
            ],
          )
        : Column(
            key: const ValueKey(1),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: _SignupTextField(
                      fieldKey: const Key('findCode'),
                      label: '인증번호 확인',
                      hint: '메일로 받은 인증번호',
                      controller: _code,
                      keyboardType: TextInputType.number,
                      inputFormatters: codeInputFormatters,
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    width: 74,
                    height: 48,
                    child: FilledButton(
                      key: const Key('resendFindCode'),
                      // 보낸 뒤 30초가 지나면 유효 시간이 남아 있어도 재전송할 수 있다.
                      onPressed: _countdown.canResend && !_busy
                          ? _resend
                          : null,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        backgroundColor: const Color(0xFF9E54F9),
                        disabledBackgroundColor: const Color(0xFF9E54F9),
                        disabledForegroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(
                        _countdown.canResend
                            ? '재전송'
                            : '${_countdown.resendWait}초',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              _FieldMessage(
                error:
                    _error ??
                    (_countdown.expired ? _CodeCountdown.expiredMessage : null),
                info: _countdown.running ? _countdown.remainingMessage : null,
              ),
            ],
          ),
  );
}

class PasswordChangeScreen extends StatefulWidget {
  const PasswordChangeScreen({super.key, this.skipCurrentPassword = false});

  final bool skipCurrentPassword;

  @override
  State<PasswordChangeScreen> createState() => _PasswordChangeScreenState();
}

class _PasswordChangeScreenState extends State<PasswordChangeScreen> {
  late int _step = widget.skipCurrentPassword ? 1 : 0;
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_valid || _busy) return;
    final auth = AppScope.of(context).auth;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_step == 0) {
        await auth.changePasswordAuth(_current.text);
        if (mounted) setState(() => _step = 1);
      } else {
        await auth.changePassword(_password.text);
        if (!mounted) return;
        showJhySnackBar(context, const SnackBar(content: Text('비밀번호가 변경됐어요.')));
        navigator.pop();
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    for (final controller in [_current, _password, _confirm]) {
      controller.addListener(_refresh);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final controller in [_current, _password, _confirm]) {
      controller.removeListener(_refresh);
      controller.dispose();
    }
    super.dispose();
  }

  bool get _valid => _step == 0
      ? _current.text.isNotEmpty
      : _password.text.length >= 8 && _password.text == _confirm.text;

  @override
  Widget build(BuildContext context) => _FixedAuthFlow(
    step: _step,
    stepCount: 3,
    showLoginLink: false,
    title: '비밀번호를 변경하시겠습니까?',
    description: _step == 0
        ? '비밀번호를 변경하기 위해 이전 비밀번호를 입력해주세요'
        : '새로 변경할 비밀번호를 입력해주세요.',
    buttonLabel: _step == 0 ? '다음으로' : '변경하기',
    buttonEnabled: _valid,
    onBack: () {
      if (_step == 1 && !widget.skipCurrentPassword) {
        setState(() => _step = 0);
      } else {
        Navigator.of(context).pop();
      }
    },
    onLogin: () {},
    onSubmit: _submit,
    child: _step == 0
        ? _SignupTextField(
            key: const ValueKey(0),
            fieldKey: const Key('currentPassword'),
            label: '비밀번호',
            hint: '지금 쓰는 비밀번호',
            controller: _current,
            obscure: true,
            errorText: _error,
          )
        : Column(
            key: const ValueKey(1),
            children: [
              _SignupTextField(
                fieldKey: const Key('newPassword'),
                label: '새로운 비밀번호',
                hint: '새 비밀번호를 입력해 주세요',
                controller: _password,
                obscure: true,
                errorText: _passwordMessages(
                  _password.text,
                  _confirm.text,
                ).passwordError,
              ),
              const SizedBox(height: 12),
              _SignupTextField(
                fieldKey: const Key('newPasswordConfirm'),
                label: '비밀번호 확인',
                hint: '새 비밀번호를 한 번 더 입력해 주세요',
                controller: _confirm,
                obscure: true,
                errorText: _passwordMessages(
                  _password.text,
                  _confirm.text,
                ).confirmError,
                successText: _passwordMessages(
                  _password.text,
                  _confirm.text,
                ).confirmSuccess,
              ),
              _FieldMessage(error: _error),
            ],
          ),
  );
}

/// 이메일 형식 검사(서버 EmailStr과 비슷하게 도메인에 점이 있어야 한다).
bool isValidEmail(String email) =>
    RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);

/// 가입할 수 있는 학교 이메일 도메인. 서버(ALLOWED_EMAIL_DOMAINS)가 실제로 막는다.
const kSchoolEmailDomain = 'dsm.hs.kr';
const kSchoolEmailMessage = '학교 이메일(@$kSchoolEmailDomain)만 사용할 수 있어요.';

bool isSchoolEmail(String email) =>
    isValidEmail(email) &&
    email.trim().toLowerCase().endsWith('@$kSchoolEmailDomain');

class _FixedAuthFlow extends StatelessWidget {
  const _FixedAuthFlow({
    required this.step,
    required this.stepCount,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.buttonEnabled,
    required this.onBack,
    required this.onLogin,
    required this.onSubmit,
    required this.child,
    this.showLoginLink = true,
    this.overlay,
  });

  final int step;
  final int stepCount;
  final String title;
  final String description;
  final String buttonLabel;
  final bool buttonEnabled;
  final VoidCallback onBack;
  final VoidCallback onLogin;
  final VoidCallback onSubmit;
  final Widget child;
  final bool showLoginLink;

  /// 화면 위에 덮는 시트(예: 계정 없음 안내). 393×852 좌표계를 그대로 쓴다.
  final Widget? overlay;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.jhy.authBackground,
    resizeToAvoidBottomInset: false,
    body: DesignCanvas(
      minHeight: 852,
      builder: (context, canvasHeight, scale) => Stack(
        children: [
          const FigmaStatusBar(),
          Positioned(
            left: 12,
            top: 52,
            width: 32,
            height: 32,
            child: IconButton(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: onBack,
              icon: RotatedBox(
                quarterTurns: 2,
                child: SvgPicture.asset(
                  'assets/figma/signup_back.svg',
                  colorFilter: ColorFilter.mode(
                    context.jhy.emphasis,
                    BlendMode.srcIn,
                  ),
                  width: 16,
                  height: 32,
                ),
              ),
            ),
          ),
          const Positioned(left: 306, top: 52, child: JhyWordmark()),
          Positioned(
            left: 20,
            top: 119,
            child: Row(
              children: List.generate(
                stepCount,
                (index) => Container(
                  width: 21,
                  height: 5,
                  margin: EdgeInsets.only(
                    right: index == stepCount - 1 ? 0 : 4,
                  ),
                  decoration: BoxDecoration(
                    color: index == step
                        ? const Color(0xFF9E54F9)
                        : context.jhy.text,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 20,
            top: 141,
            width: 353,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 24,
                    height: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  keepWords(description),
                  style: TextStyle(
                    color: context.jhy.secondaryText,
                    fontSize: 16,
                    height: 1.45,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 26),
                AnimatedSwitcher(
                  duration: jhyMotion(context, 180),
                  child: child,
                ),
              ],
            ),
          ),
          if (showLoginLink)
            Positioned(
              left: 0,
              right: 0,
              top: canvasHeight - 127 - DesignCanvas.footerLift(context, scale),
              child: Center(
                child: TextButton(
                  onPressed: onLogin,
                  child: Text.rich(
                    TextSpan(
                      text: '만약 계정이 있으신가요? ',
                      style: TextStyle(
                        color: context.jhy.secondaryText,
                        fontSize: 14,
                      ),
                      children: [
                        TextSpan(
                          text: '로그인',
                          style: TextStyle(
                            color: context.jhy.brandText,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 22,
            top: canvasHeight - 89 - DesignCanvas.footerLift(context, scale),
            width: 349,
            height: 57,
            child: FilledButton(
              onPressed: buttonEnabled ? onSubmit : null,
              style: FilledButton.styleFrom(
                backgroundColor: JhyColors.purple,
                disabledBackgroundColor: JhyColors.purple,
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              child: Text(
                buttonLabel,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 32,
            child: FigmaHomeIndicator(),
          ),
          if (overlay != null) Positioned.fill(child: overlay!),
        ],
      ),
    ),
  );
}

/// Figma 251:1023 — 비밀번호 찾기에서 일치하는 계정이 없을 때의 하단 시트.
class _AccountNotFoundSheet extends StatelessWidget {
  const _AccountNotFoundSheet({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: const ColoredBox(color: Color(0x14FF2020)),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: 551,
        bottom: 0,
        child: Container(
          decoration: BoxDecoration(
            color: context.jhy.authBackground,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            border: Border(top: BorderSide(color: context.jhy.authSheetBorder)),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 27,
                child: Icon(
                  Icons.warning_amber_rounded,
                  color: context.jhy.redText,
                  size: 44,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 84,
                child: Text(
                  '해당 정보와 일치하는 계정이 없습니다',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.jhy.redText,
                    fontSize: 18,
                    height: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 123,
                child: Text(
                  '입력을 올바르게 하였는 지 다시 확인하세요.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.jhy.secondaryText,
                    fontSize: 14,
                    height: 1,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Positioned(
                left: 22,
                top: 212,
                width: 349,
                height: 57,
                child: FilledButton(
                  onPressed: onBack,
                  style: FilledButton.styleFrom(
                    backgroundColor: JhyColors.purple,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                  child: const Text(
                    '되돌아 가기',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// 받침이 있으면 '을', 없으면 '를'(예: 이메일을, 비밀번호를).
String _objectParticle(String word) {
  if (word.isEmpty) return '을';
  final code = word.codeUnitAt(word.length - 1);
  if (code < 0xAC00 || code > 0xD7A3) return '을';
  return (code - 0xAC00) % 28 == 0 ? '를' : '을';
}

/// 성별 고르기(회원가입·프로필 설정). 남자면 남자 세탁실만, 여자면 여자 세탁실만 보인다.
class GenderPicker extends StatelessWidget {
  const GenderPicker({
    required this.value,
    required this.onChanged,
    this.locked = false,
    super.key,
  });

  final Gender? value;
  final ValueChanged<Gender> onChanged;

  /// 이미 정한 성별(바꿀 수 없음)을 보여 줄 때.
  final bool locked;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        '성별',
        style: TextStyle(fontSize: 16, height: 1, fontWeight: FontWeight.w500),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final gender in Gender.values) ...[
            if (gender != Gender.values.first) const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: locked && value != gender ? .4 : 1,
                child: _GenderOption(
                  gender: gender,
                  selected: value == gender,
                  onTap: locked ? null : () => onChanged(gender),
                ),
              ),
            ),
          ],
        ],
      ),
      const SizedBox(height: 6),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1, right: 4),
            child: Icon(
              locked ? Icons.lock_outline : Icons.info_outline,
              size: 14,
              color: context.jhy.authHint,
            ),
          ),
          Expanded(
            child: Text(
              locked
                  ? '가입할 때 정한 성별은 바꿀 수 없어요.'
                  : '성별에 맞는 세탁실(남자·여자)의 건조기만 보여 드려요. '
                        '정한 뒤에는 바꿀 수 없어요.',
              key: const Key('genderNote'),
              style: TextStyle(color: context.jhy.authHint, fontSize: 12),
            ),
          ),
        ],
      ),
    ],
  );
}

class _GenderOption extends StatelessWidget {
  const _GenderOption({
    required this.gender,
    required this.selected,
    required this.onTap,
  });

  final Gender gender;
  final bool selected;

  /// null이면 누를 수 없다(이미 정한 성별).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: gender.label,
    excludeSemantics: true,
    child: Material(
      color: selected
          ? JhyColors.purple.withValues(alpha: .16)
          : context.jhy.inputFill,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: selected ? JhyColors.purple : context.jhy.authBorder,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        key: Key('signupGender_${gender.api}'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                size: 20,
                color: selected ? JhyColors.purple : context.jhy.authIcon,
              ),
              const SizedBox(width: 8),
              Text(
                gender.label,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? context.jhy.brandText : context.jhy.text,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 관리자 로그인 2단계: 인증번호를 받을 이메일을 고르고, 받은 6자리를 입력한다.
class _LoginCodeDialog extends StatefulWidget {
  const _LoginCodeDialog({required this.options, required this.password});

  /// 인증번호를 받을 수 있는 이메일(일부 가림).
  final List<String> options;
  final String password;

  @override
  State<_LoginCodeDialog> createState() => _LoginCodeDialogState();
}

class _LoginCodeDialogState extends State<_LoginCodeDialog> {
  final _code = TextEditingController();
  int _choice = 0;
  bool _sent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final session = AppScope.of(context).session;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await session.requestLoginCode(widget.password, _choice);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) _sent = true;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_code.text.trim().isEmpty) {
      setState(() => _error = '인증번호를 입력해 주세요.');
      return;
    }
    final session = AppScope.of(context).session;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await session.verifyLoginCode(_code.text);
    if (!mounted) return;
    if (error == null) {
      navigator.pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(color: context.jhy.secondaryText, fontSize: 14);
    return AlertDialog(
      backgroundColor: context.jhy.surface,
      title: const Text('관리자 로그인 인증'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_sent) ...[
            Text('인증번호를 받을 이메일을 골라 주세요.', style: secondary),
            const SizedBox(height: 8),
            for (var i = 0; i < widget.options.length; i++)
              RadioListTile<int>(
                key: Key('loginCodeEmail$i'),
                value: i,
                groupValue: _choice,
                onChanged: _busy ? null : (v) => setState(() => _choice = v!),
                title: Text(widget.options[i]),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
          ] else ...[
            Text(
              '${widget.options[_choice]}(으)로 보낸 6자리 인증번호를 입력해 주세요. '
              '5분 동안 쓸 수 있어요.',
              style: secondary,
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('loginCode'),
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: codeInputFormatters,
              maxLength: 6,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                hintText: '인증번호 6자리',
                counterText: '',
              ),
            ),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _error!,
                key: const Key('loginCodeError'),
                style: TextStyle(color: context.jhy.redText, fontSize: 12),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('취소'),
        ),
        if (_sent)
          TextButton(
            key: const Key('loginCodeResend'),
            onPressed: _busy
                ? null
                : () => setState(() {
                    _sent = false;
                    _error = null;
                    _code.clear();
                  }),
            child: const Text('다른 이메일'),
          ),
        TextButton(
          key: Key(_sent ? 'loginCodeSubmit' : 'loginCodeSend'),
          onPressed: _busy ? null : (_sent ? _submit : _send),
          child: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_sent ? '확인' : '인증번호 보내기'),
        ),
      ],
    );
  }
}

/// 로그인 화면의 '자동 로그인' 체크박스. 켜면 앱을 다시 켜도 90일 동안 로그인이 유지된다.
class _AutoLoginCheck extends StatelessWidget {
  const _AutoLoginCheck({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    label: '자동 로그인',
    excludeSemantics: true,
    child: InkWell(
      key: const Key('autoLoginCheck'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 10, 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? JhyColors.purple : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: value ? JhyColors.purple : context.jhy.authBorder,
                  width: 1.6,
                ),
              ),
              child: value
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 8),
            Text(
              '자동 로그인',
              style: TextStyle(
                color: value ? context.jhy.text : context.jhy.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
