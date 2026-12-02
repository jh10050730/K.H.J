import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_theme.dart';
import '../mock_app_state.dart';
import '../widgets.dart';
import 'main_shell.dart';

class MyScreen extends StatelessWidget {
  const MyScreen({
    required this.openDrawer,
    required this.onLogout,
    required this.userState,
    super.key,
  });

  final VoidCallback openDrawer;
  final VoidCallback onLogout;
  final MockAppState userState;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: userState,
    builder: (context, _) => SingleChildScrollView(
      child: SizedBox(
        width: 393,
        height: 999,
        child: Stack(
          children: [
            ScreenHeader(openDrawer: openDrawer),
            const Positioned(
              left: 22,
              top: 70,
              child: Text(
                'MY',
                style: TextStyle(
                  fontSize: 32,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Positioned(
              left: 22,
              top: 136,
              width: 350,
              height: 90,
              child: _ProfileCard(userState: userState),
            ),
            Positioned(
              left: 22,
              top: 242,
              width: 350,
              height: 60,
              child: _StatsCard(
                favoriteCount: userState.favorites.length,
                alertCount: userState.alerts.length,
              ),
            ),
            const Positioned(
              left: 22,
              top: 318,
              child: _SectionLabel('알림 받는 중'),
            ),
            Positioned(
              left: 22,
              top: 342,
              width: 350,
              height: 128,
              child: _ReceivingCard(dryers: userState.visibleAlerts),
            ),
            const Positioned(
              left: 22,
              top: 487,
              child: _SectionLabel('즐겨찾는 건조기'),
            ),
            Positioned(
              left: 22,
              top: 511,
              width: 350,
              height: 192,
              child: _FavoriteCard(dryers: userState.visibleFavorites),
            ),
            Positioned(
              left: 22,
              top: 739,
              width: 350,
              height: 40,
              child: OutlinedButton(
                key: const Key('logoutButton'),
                onPressed: onLogout,
                style: OutlinedButton.styleFrom(
                  foregroundColor: JhyColors.red,
                  backgroundColor: const Color(0x1AFF0000),
                  side: const BorderSide(color: JhyColors.red),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  '로그아웃',
                  style: TextStyle(
                    fontSize: 16,
                    height: 1,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.userState});

  final MockAppState userState;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: JhyColors.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Stack(
      children: [
        Positioned(
          left: 20,
          top: 25,
          width: 40,
          height: 40,
          child: CircleAvatar(
            backgroundColor: const Color(0xFF2B3038),
            child: Text(
              userState.profileName.isEmpty
                  ? '?'
                  : userState.profileName.characters.first,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500),
            ),
          ),
        ),
        Positioned(
          left: 80,
          top: 22,
          child: Text(
            userState.profileName,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ),
        Positioned(
          left: 80,
          top: 51,
          child: Text(
            userState.profileEmail,
            style: const TextStyle(
              color: Color(0xFF8E8E93),
              fontSize: 11.4,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Positioned(
          right: 22,
          top: 35,
          width: 56,
          height: 20,
          child: FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ProfileEditScreen(userState: userState),
              ),
            ),
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              textStyle: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('프로필 설정'),
          ),
        ),
      ],
    ),
  );
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.favoriteCount, required this.alertCount});

  final int favoriteCount;
  final int alertCount;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: JhyColors.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        const _Stat(value: '12회', label: '이번 달 사용'),
        _Stat(value: '$alertCount건', label: '알림 받는 중'),
        _Stat(value: '$favoriteCount대', label: '즐겨찾기'),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            height: 1,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 9),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8E8E93),
            fontSize: 12,
            height: 1,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: Color(0xFF808080),
      fontSize: 14,
      height: 1,
      fontWeight: FontWeight.w500,
    ),
  );
}

class _ReceivingCard extends StatelessWidget {
  const _ReceivingCard({required this.dryers});

  final List<DryerRef> dryers;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: JhyColors.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: dryers.isEmpty
        ? const Center(
            child: Text(
              '신청한 완료 알림이 없어요.',
              style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: dryers
                .map(
                  (dryer) => _ReceivingRow(
                    machine: dryer.displayCode,
                    room: dryer.roomName,
                    time: '${3 + dryer.number}분 남음',
                  ),
                )
                .toList(),
          ),
  );
}

class _ReceivingRow extends StatelessWidget {
  const _ReceivingRow({
    required this.machine,
    required this.room,
    required this.time,
  });

  final String machine;
  final String room;
  final String time;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 64,
    child: Row(
      children: [
        const SizedBox(width: 16),
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: JhyColors.cyan,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                machine,
                style: const TextStyle(
                  fontSize: 16,
                  height: 1,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                room,
                style: const TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 12,
                  height: 1,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        Text(
          time,
          style: const TextStyle(
            color: JhyColors.cyan,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 18),
      ],
    ),
  );
}

class _FavoriteCard extends StatelessWidget {
  const _FavoriteCard({required this.dryers});

  final List<DryerRef> dryers;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: JhyColors.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: dryers.isEmpty
        ? const Center(
            child: Text(
              '즐겨찾는 건조기가 없어요.',
              style: TextStyle(color: Color(0xFF8E8E93), fontSize: 12),
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: dryers
                .map(
                  (dryer) => _Favorite(
                    machine: dryer.displayCode,
                    room: dryer.roomName,
                  ),
                )
                .toList(),
          ),
  );
}

class _Favorite extends StatelessWidget {
  const _Favorite({required this.machine, required this.room});

  final String machine;
  final String room;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 64,
    child: Padding(
      padding: const EdgeInsets.only(left: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            machine,
            style: const TextStyle(
              fontSize: 16,
              height: 1,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            room,
            style: const TextStyle(
              color: Color(0xFF8E8E93),
              fontSize: 12,
              height: 1,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    ),
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.openDrawer,
    required this.userState,
    super.key,
  });

  final VoidCallback openDrawer;
  final MockAppState userState;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => FittedBox(
      alignment: Alignment.topCenter,
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: 393,
        height: constraints.maxHeight < 808 ? 808 : constraints.maxHeight,
        child: Stack(
          children: [
            ScreenHeader(openDrawer: widget.openDrawer),
            const Positioned(
              left: 22,
              top: 70,
              child: Text(
                '설정',
                style: TextStyle(
                  fontFamily: 'NotoSansKR',
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const Positioned(
              left: 22,
              top: 127,
              child: _SettingsSectionLabel('알림'),
            ),
            Positioned(
              left: 22,
              top: 153,
              width: 350,
              height: 200,
              child: Container(
                decoration: BoxDecoration(
                  color: JhyColors.raised,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    _SettingSwitch(
                      title: '건조 완료 알림',
                      subtitle: '건조가 끝나면 즉시 푸시로 알려드려요',
                      value: widget.userState.completeNotifications,
                      onChanged: (value) => setState(
                        () => widget.userState.setCompleteNotifications(value),
                      ),
                    ),
                    _SettingSwitch(
                      title: '알림음',
                      subtitle: '알림 도착 시 소리로 알려요',
                      value: widget.userState.notificationSound,
                      onChanged: (value) => setState(
                        () => widget.userState.setNotificationSound(value),
                      ),
                    ),
                    _SettingSwitch(
                      title: '진동',
                      subtitle: '알림 도착 시 진동으로 알려요',
                      value: widget.userState.vibration,
                      onChanged: (value) =>
                          setState(() => widget.userState.setVibration(value)),
                    ),
                    _SettingSwitch(
                      title: '방해 금지 시간',
                      subtitle: '00:00 ~ 07:00 알림을 쉽니다',
                      value: widget.userState.quietHours,
                      onChanged: (value) =>
                          setState(() => widget.userState.setQuietHours(value)),
                    ),
                  ],
                ),
              ),
            ),
            const Positioned(
              left: 22,
              top: 369,
              child: _SettingsSectionLabel('알림 타이밍'),
            ),
            Positioned(
              left: 22,
              top: 395,
              width: 350,
              height: 48,
              child: InkWell(
                onTap: _chooseMinutes,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    color: JhyColors.raised,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 20),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '재알림',
                              style: TextStyle(
                                fontSize: 12,
                                height: 1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              '끝난 뒤 ${widget.userState.reminderMinutes}분 후에 다시 알려드려요',
                              style: const TextStyle(
                                color: Color(0xFFB9B6B6),
                                fontSize: 8.55,
                                height: 1,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${widget.userState.reminderMinutes}분 후',
                        style: const TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 11.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(width: 20),
                    ],
                  ),
                ),
              ),
            ),
            const Positioned(
              left: 22,
              top: 459,
              child: _SettingsSectionLabel('기타'),
            ),
            Positioned(
              left: 22,
              top: 485,
              width: 350,
              height: 152,
              child: Container(
                decoration: BoxDecoration(
                  color: JhyColors.raised,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _SettingsLink(
                      label: '공지사항',
                      onTap: () => _showMessage('공지사항은 알림 탭에서 확인할 수 있어요.'),
                    ),
                    _SettingsLink(
                      label: '문의하기',
                      onTap: () => _showMessage('support@jhy.app 으로 문의해 주세요.'),
                    ),
                    const _SettingsLink(label: '버전 정보', trailing: 'v1.0.0'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _chooseMinutes() async {
    final value = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: JhyColors.raised,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [3, 5, 10]
              .map(
                (minute) => ListTile(
                  title: Text('$minute분 후'),
                  onTap: () => Navigator.of(sheetContext).pop(minute),
                ),
              )
              .toList(),
        ),
      ),
    );
    if (value != null) {
      setState(() => widget.userState.setReminderMinutes(value));
    }
  }

  void _showMessage(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(
      color: Color(0xFFB9B6B6),
      fontSize: 16,
      height: 1,
      fontWeight: FontWeight.w700,
    ),
  );
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    button: true,
    label: title,
    child: InkWell(
      onTap: () => onChanged(!value),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFFE5E5E5),
                      fontSize: 12,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0xFFB9B6B6),
                      fontFamily: 'NotoSansKR',
                      fontSize: 8.55,
                      height: 1,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            SvgPicture.asset(
              value
                  ? 'assets/figma/switch_on.svg'
                  : 'assets/figma/switch_off.svg',
              width: 32,
              height: 18.6,
            ),
            const SizedBox(width: 20),
          ],
        ),
      ),
    ),
  );
}

class _SettingsLink extends StatelessWidget {
  const _SettingsLink({required this.label, this.trailing, this.onTap});

  final String label;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 20),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          if (trailing != null)
            Text(
              trailing!,
              style: const TextStyle(
                color: Color(0xFF8E8E93),
                fontSize: 10.45,
                fontWeight: FontWeight.w500,
              ),
            ),
          const SizedBox(width: 20),
        ],
      ),
    ),
  );
}

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({this.userState, super.key});

  final MockAppState? userState;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final _name = TextEditingController(
    text: widget.userState?.profileName ?? '황지후',
  );
  late final _email = TextEditingController(
    text: widget.userState?.profileEmail ?? '20261416@dsm.hs.kr',
  );

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('프로필 설정')),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          JhyField(label: '이름', hint: '이름', controller: _name),
          const SizedBox(height: 18),
          JhyField(
            label: '이메일',
            hint: '이메일',
            controller: _email,
            keyboardType: TextInputType.emailAddress,
          ),
          const Spacer(),
          JhyPrimaryButton(
            label: '저장',
            onPressed: () {
              widget.userState?.updateProfile(
                name: _name.text.trim(),
                email: _email.text.trim(),
              );
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('프로필이 저장됐어요.')));
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    ),
  );
}
