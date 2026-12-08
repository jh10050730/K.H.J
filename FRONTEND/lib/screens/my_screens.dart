import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/app_services.dart';
import '../core/app_update.dart';
import '../core/live_app_state.dart';
import '../core/models.dart';
import '../widgets.dart';
import 'auth_screens.dart';
import 'main_shell.dart';

class MyScreen extends StatelessWidget {
  const MyScreen({
    required this.openDrawer,
    required this.onLogout,
    required this.userState,
    this.onOpenDryer,
    super.key,
  });

  final VoidCallback openDrawer;
  final VoidCallback onLogout;
  final LiveAppState userState;
  final ValueChanged<DryerRef>? onOpenDryer;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: userState,
    builder: (context, _) => Column(
      children: [
        ScreenHeader(openDrawer: openDrawer),
        Expanded(
          child: JhyListEntrance(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                22,
                14,
                22,
                jhyNavClearance(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AccountHeading(
                    title: 'MY',
                    description: '내 계정과 건조기 이용 현황을 확인해요.',
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('계정'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 0,
                    child: _ProfileCard(
                      userState: userState,
                      onTap: () => Navigator.of(context).push(
                        JhyPageRoute<void>(
                          context: context,
                          builder: (_) =>
                              ProfileEditScreen(userState: userState),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('이용 현황'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 1,
                    child: _StatsCard(
                      alertCount: userState.receivedAlertCount,
                      subscribedCount: userState.alerts.length,
                      favoriteCount: userState.favorites.length,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('알림 받는 중'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 2,
                    child: _DryerListCard(
                      userState: userState,
                      dryers: userState.alerts.toList(),
                      emptyText: '신청한 완료 알림이 없어요.',
                      onOpenDryer: onOpenDryer,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('즐겨찾는 건조기'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 3,
                    child: _DryerListCard(
                      userState: userState,
                      dryers: userState.favorites.toList(),
                      emptyText: '즐겨찾는 건조기가 없어요.',
                      onOpenDryer: onOpenDryer,
                    ),
                  ),
                  const SizedBox(height: 24),
                  JhyEntranceRow(
                    index: 4,
                    child: AccountCard(
                      child: PressableScale(
                        child: TextButton.icon(
                          key: const Key('logoutButton'),
                          onPressed: onLogout,
                          icon: const Icon(Icons.logout, size: 19),
                          label: const Text('로그아웃'),
                          style: TextButton.styleFrom(
                            foregroundColor: context.jhy.redText,
                            minimumSize: const Size(0, 54),
                            textStyle: const TextStyle(
                              fontFamily: 'Pretendard',
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

Divider accountDivider(BuildContext context) => Divider(
  height: 1,
  thickness: 1,
  indent: 20,
  endIndent: 20,
  color: context.jhy.accountDivider,
);

class AccountHeading extends StatelessWidget {
  const AccountHeading({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 32,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -.7,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        keepWords(description),
        style: TextStyle(
          color: context.jhy.secondaryText,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );
}

class AccountCard extends StatelessWidget {
  const AccountCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.jhy.raised,
    borderRadius: BorderRadius.circular(20),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.userState, required this.onTap});

  final LiveAppState userState;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AccountCard(
    child: PressableScale(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: JhyColors.purple.withValues(alpha: .17),
                foregroundColor: context.jhy.brandText,
                child: const Icon(Icons.person_outline, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userState.profileName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      userState.profileEmail,
                      style: TextStyle(color: context.jhy.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: context.jhy.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.alertCount,
    required this.subscribedCount,
    required this.favoriteCount,
  });

  final int alertCount;
  final int subscribedCount;
  final int favoriteCount;

  @override
  Widget build(BuildContext context) => AccountCard(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
      child: Row(
        children: [
          _Stat(value: '$alertCount건', label: '받은 알림'),
          const _StatDivider(),
          _Stat(value: '$subscribedCount대', label: '알림 신청'),
          const _StatDivider(),
          _Stat(value: '$favoriteCount대', label: '즐겨찾기'),
        ],
      ),
    ),
  );
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 30,
    child: VerticalDivider(
      width: 1,
      thickness: 1,
      color: context.jhy.accountDivider,
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.jhy.muted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          JhyValueTransition(
            child: Text(
              value,
              key: ValueKey(value),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: Text(
      label,
      style: TextStyle(
        color: context.jhy.muted,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// 알림 신청과 즐겨찾기에 표시할 건조기 상태는 서버 값에서 가져온다.
class _DryerListCard extends StatelessWidget {
  const _DryerListCard({
    required this.userState,
    required this.dryers,
    required this.emptyText,
    required this.onOpenDryer,
  });

  final LiveAppState userState;
  final List<DryerRef> dryers;
  final String emptyText;
  final ValueChanged<DryerRef>? onOpenDryer;

  static (String, Color) _status(MachineView view, JhyPalette palette) =>
      switch (view) {
        MachineView.available => ('사용 가능', palette.greenText),
        MachineView.using => ('사용 중', palette.cyanText),
        MachineView.unavailable => ('사용 불가', palette.redText),
        MachineView.commError => ('통신 오류', palette.redText),
        MachineView.unlinked => ('미연결', palette.muted),
      };

  @override
  Widget build(BuildContext context) => AccountCard(
    child: dryers.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Text(
              emptyText,
              style: TextStyle(color: context.jhy.muted, fontSize: 12),
            ),
          )
        : Column(
            children: [
              for (var i = 0; i < dryers.length; i++) ...[
                if (i > 0) accountDivider(context),
                _DryerRow(
                  machine: dryers[i].displayCode,
                  room: dryers[i].roomName,
                  status: _status(userState.viewOf(dryers[i]), context.jhy),
                  onTap: onOpenDryer == null
                      ? null
                      : () => onOpenDryer!(dryers[i]),
                ),
              ],
            ],
          ),
  );
}

class _DryerRow extends StatelessWidget {
  const _DryerRow({
    required this.machine,
    required this.room,
    required this.status,
    this.onTap,
  });

  final String machine;
  final String room;
  final (String, Color) status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PressableScale(
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      machine,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      room,
                      style: TextStyle(color: context.jhy.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: status.$2,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          status.$1,
                          style: TextStyle(
                            color: status.$2,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.chevron_right, color: context.jhy.muted),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.openDrawer,
    required this.userState,
    required this.onSelectTab,
    this.adminMode = false,
    super.key,
  });

  final VoidCallback openDrawer;
  final LiveAppState userState;
  final ValueChanged<int> onSelectTab;

  /// 관리자는 건조 알림을 받지 않으므로 화면 모드와 계정 항목만 보여 준다.
  final bool adminMode;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) => Column(
    children: [
      ScreenHeader(openDrawer: widget.openDrawer, showBack: true),
      Expanded(
        child: JhyListEntrance(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              22,
              14,
              22,
              jhyFooterHeight(context) + 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AccountHeading(
                  title: '설정',
                  description: widget.adminMode
                      ? '화면과 계정을 관리해요.'
                      : '화면, 알림과 계정을 관리해요.',
                ),
                const SizedBox(height: 24),
                const SectionLabel('화면'),
                const SizedBox(height: 10),
                JhyEntranceRow(
                  index: 0,
                  child: AccountCard(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '화면 모드',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          // 좁은 화면에서도 줄이 넘어가지 않게 한 줄에 나눠 담는다.
                          Row(
                            children: [
                              for (final (i, (mode, label, flex)) in const [
                                (ThemeMode.system, '시스템 설정 따름', 5),
                                (ThemeMode.light, '라이트', 3),
                                (ThemeMode.dark, '다크', 3),
                              ].indexed) ...[
                                if (i > 0) const SizedBox(width: 8),
                                Expanded(
                                  flex: flex,
                                  child: SettingChip(
                                    tapKey: Key('themeMode_${mode.name}'),
                                    label: label,
                                    fill: true,
                                    selected:
                                        widget.userState.themeMode == mode,
                                    onTap: () =>
                                        widget.userState.setThemeMode(mode),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (!widget.adminMode) ...[
                  const SizedBox(height: 24),
                  const SectionLabel('알림'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 1,
                    child: AccountCard(
                      child: Column(
                        children: [
                          _SettingSwitch(
                            title: '앱 안 건조 완료 알림',
                            subtitle: '백그라운드 푸시는 기기 알림 설정에서 변경해요',
                            value: widget.userState.completeNotifications,
                            onChanged: (value) => setState(
                              () => widget.userState.setCompleteNotifications(
                                value,
                              ),
                            ),
                          ),
                          accountDivider(context),
                          _SettingSwitch(
                            title: '알람음',
                            subtitle: '시스템 알림 소리는 기기 설정에서 변경해요',
                            value: widget.userState.notificationSound,
                            onChanged: (value) => setState(
                              () =>
                                  widget.userState.setNotificationSound(value),
                            ),
                          ),
                          accountDivider(context),
                          _SettingSwitch(
                            title: '진동',
                            subtitle: '시스템 알림 진동은 기기 설정에서 변경해요',
                            value: widget.userState.vibration,
                            onChanged: (value) => setState(
                              () => widget.userState.setVibration(value),
                            ),
                          ),
                          accountDivider(context),
                          _SettingSwitch(
                            title: '방해 금지 시간',
                            subtitle: '선택은 저장되며 알림에는 아직 적용되지 않아요',
                            value: widget.userState.quietHours,
                            onChanged: (value) => setState(
                              () => widget.userState.setQuietHours(value),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const SectionLabel('알림 타이밍'),
                  const SizedBox(height: 10),
                  JhyEntranceRow(
                    index: 2,
                    child: AccountCard(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              '재알림',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${widget.userState.reminderMinutes}분으로 저장 · 재알림 미지원',
                              style: TextStyle(
                                color: context.jhy.muted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final minute in const [3, 5, 10])
                                  SettingChip(
                                    tapKey: Key('reminderChip$minute'),
                                    label: '$minute분',
                                    semanticsLabel: '재알림 $minute분',
                                    selected:
                                        widget.userState.reminderMinutes ==
                                        minute,
                                    onTap: () => setState(
                                      () => widget.userState.setReminderMinutes(
                                        minute,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                const SectionLabel('기타'),
                const SizedBox(height: 10),
                JhyEntranceRow(
                  index: 3,
                  child: AccountCard(
                    child: Column(
                      children: [
                        SettingsLink(
                          label: '프로필 설정',
                          onTap: () => Navigator.of(context).push(
                            JhyPageRoute<void>(
                              context: context,
                              builder: (_) => ProfileEditScreen(
                                userState: widget.userState,
                              ),
                            ),
                          ),
                        ),
                        accountDivider(context),
                        if (widget.adminMode)
                          SettingsLink(
                            label: '비밀번호 변경',
                            onTap: () => Navigator.of(context).push(
                              JhyPageRoute<void>(
                                context: context,
                                builder: (_) => const PasswordChangeScreen(),
                              ),
                            ),
                          )
                        else ...[
                          SettingsLink(
                            label: '공지사항',
                            onTap: () => widget.onSelectTab(0),
                          ),
                          accountDivider(context),
                          SettingsLink(
                            label: '문의하기',
                            onTap: () => Navigator.of(context).push(
                              JhyPageRoute<void>(
                                context: context,
                                builder: (_) => const InquiryScreen(),
                              ),
                            ),
                          ),
                        ],
                        accountDivider(context),
                        const _VersionLink(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class SettingChip extends StatelessWidget {
  const SettingChip({
    required this.tapKey,
    required this.label,
    this.semanticsLabel,
    required this.selected,
    required this.onTap,
    this.fill = false,
  });

  final Key tapKey;
  final String label;
  final String? semanticsLabel;
  final bool selected;
  final VoidCallback onTap;

  /// 주어진 폭을 채우고 글자를 가운데에 둔다(넘치면 글자를 조금 줄인다).
  final bool fill;

  Widget _fit(Widget text) =>
      fill ? FittedBox(fit: BoxFit.scaleDown, child: text) : text;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: semanticsLabel ?? label,
    child: GestureDetector(
      key: tapKey,
      onTap: onTap,
      child: AnimatedContainer(
        duration: jhyMotion(context, 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.symmetric(horizontal: fill ? 10 : 16, vertical: 11),
        alignment: fill ? Alignment.center : null,
        // 글자가 줄어도 세 버튼 높이를 같게 둔다.
        height: fill ? 42 : null,
        decoration: BoxDecoration(
          color: selected ? JhyColors.purple : context.jhy.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? JhyColors.purple : context.jhy.border,
          ),
        ),
        child: ExcludeSemantics(
          child: _fit(
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: selected ? Colors.white : context.jhy.muted,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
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
    hint: subtitle,
    onTap: () => onChanged(!value),
    excludeSemantics: true,
    child: InkWell(
      onTap: () => onChanged(!value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      keepWords(subtitle),
                      style: TextStyle(color: context.jhy.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _SlidingSwitch(value: value),
            ],
          ),
        ),
      ),
    ),
  );
}

/// 설정 토글: 누르면 동그라미가 미끄러지고 바탕색이 서서히 바뀐다(시안 switch_on/off.svg와 같은 모양·색).
/// 동작 줄이기 설정이면 jhyMotion이 0이 되어 바로 바뀐다.
class _SlidingSwitch extends StatelessWidget {
  const _SlidingSwitch({required this.value});

  final bool value;

  static const _width = 44.0;
  static const _height = 26.0;
  static const _inset = 3.0;

  @override
  Widget build(BuildContext context) {
    final duration = jhyMotion(context, 200);
    const curve = Curves.easeOutCubic;
    return AnimatedContainer(
      key: const Key('settingSwitchTrack'),
      duration: duration,
      curve: curve,
      width: _width,
      height: _height,
      padding: const EdgeInsets.all(_inset),
      decoration: BoxDecoration(
        color: value ? JhyPalette.light.switchOn : JhyPalette.light.switchOff,
        borderRadius: BorderRadius.circular(_height / 2),
      ),
      child: AnimatedAlign(
        duration: duration,
        curve: curve,
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: _height - _inset * 2,
          height: _height - _inset * 2,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .12),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 설치된 앱 버전(pubspec의 version). 새 버전 안내와 같은 값을 보여 준다.
class _VersionLink extends StatelessWidget {
  const _VersionLink();

  static final Future<String> _version = installedAppVersion();

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _version,
    builder: (context, snapshot) => SettingsLink(
      key: const Key('appVersion'),
      label: '버전 정보',
      trailing: snapshot.hasData && snapshot.data!.isNotEmpty
          ? 'v${snapshot.data}'
          : '',
    ),
  );
}

class SettingsLink extends StatelessWidget {
  const SettingsLink({
    required this.label,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String label;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PressableScale(
    enabled: onTap != null,
    child: InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: TextStyle(
                    color: context.jhy.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                )
              else
                Icon(Icons.chevron_right, color: context.jhy.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

class _AccountFormPage extends StatelessWidget {
  const _AccountFormPage({required this.heading, required this.children});

  final AccountHeading heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: JhyPhoneWidth(
        child: Column(
          children: [
            ScreenHeader(
              openDrawer: () => Navigator.of(context).pop(),
              showBack: true,
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, const SizedBox(height: 24), ...children],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _formActionShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(14)),
);
ButtonStyle _formPrimaryStyle(BuildContext context) => FilledButton.styleFrom(
  backgroundColor: JhyColors.purple,
  foregroundColor: Colors.white,
  disabledBackgroundColor: context.jhy.raised,
  disabledForegroundColor: context.jhy.muted,
  minimumSize: const Size(0, 52),
  shape: _formActionShape,
);
ButtonStyle _formCancelStyle(BuildContext context) => OutlinedButton.styleFrom(
  backgroundColor: Colors.transparent,
  foregroundColor: context.jhy.emphasis,
  side: BorderSide(color: context.jhy.accountDivider),
  minimumSize: const Size(0, 52),
  shape: _formActionShape,
);

class InquiryScreen extends StatefulWidget {
  const InquiryScreen({super.key});

  @override
  State<InquiryScreen> createState() => _InquiryScreenState();
}

class _InquiryScreenState extends State<InquiryScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => _AccountFormPage(
    heading: const AccountHeading(
      title: '문의하기',
      description: '궁금한 점이나 이용 중 불편했던 점을 알려 주세요.',
    ),
    children: [
      AccountCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              _AccountInput(
                fieldKey: const Key('inquiryTitle'),
                label: '제목',
                hint: '제목을 입력해 주세요',
                controller: _title,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 14),
              _AccountInput(
                fieldKey: const Key('inquiryBody'),
                label: '본문',
                hint: '문의 내용을 입력해 주세요',
                controller: _body,
                maxLines: 8,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 20),
      PressableScale(
        enabled: _canSubmit && !_busy,
        child: FilledButton(
          key: const Key('submitInquiry'),
          onPressed: _canSubmit && !_busy ? _submit : null,
          style: _formPrimaryStyle(context),
          child: const Text('문의 보내기'),
        ),
      ),
    ],
  );

  Future<void> _submit() async {
    if (_busy || !_canSubmit) return;
    final repo = AppScope.of(context).repo;
    final route = ModalRoute.of(context);
    setState(() => _busy = true);
    try {
      await repo.createInquiry(
        errorType: '문의',
        title: _title.text.trim(),
        content: _body.text.trim(),
      );
      if (!mounted || route?.isCurrent != true) return;
      showJhySnackBar(context, const SnackBar(content: Text('문의사항이 등록됐어요.')));
      Navigator.of(context).pop();
    } on ApiException catch (error) {
      if (!mounted || route?.isCurrent != true) return;
      showJhySnackBar(context, SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({this.userState, super.key});

  final LiveAppState? userState;

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  late final _name = TextEditingController(text: widget.userState?.profileName);
  bool _saving = false;

  /// 고른 성별(아직 저장 전). null이면 서버 값 그대로.
  Gender? _gender;

  Gender? _savedGender(BuildContext context) =>
      AppScope.of(context).session.user?.gender;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AccountFormPage(
    heading: const AccountHeading(
      title: '프로필 설정',
      description: '이름과 비밀번호를 바꿀 수 있어요.',
    ),
    children: [
      AccountCard(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Column(
                children: [
                  ValueListenableBuilder(
                    valueListenable: _name,
                    builder: (context, value, _) {
                      final name = value.text.trim();
                      return CircleAvatar(
                        radius: 36,
                        backgroundColor: JhyColors.purple.withValues(
                          alpha: .17,
                        ),
                        foregroundColor: context.jhy.chipTintText,
                        child: name.isEmpty
                            ? const Icon(Icons.person_outline, size: 30)
                            : Text(
                                name.characters.first,
                                style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      );
                    },
                  ),
                  const SizedBox(height: 18),
                  _AccountInput(
                    fieldKey: const Key('profileNickname'),
                    label: '이름',
                    hint: '이름을 입력해 주세요',
                    controller: _name,
                    textInputAction: TextInputAction.done,
                  ),
                  // 관리자는 모든 세탁실을 보므로 성별을 고르지 않는다.
                  if (AppScope.of(context).session.user?.isAdmin != true) ...[
                    const SizedBox(height: 16),
                    // 성별은 가입 때 정하면 바꿀 수 없다. 성별 도입 전에 가입해
                    // 비어 있는 계정만 여기서 한 번 정할 수 있다.
                    GenderPicker(
                      value: _gender ?? _savedGender(context),
                      locked: _savedGender(context) != null,
                      onChanged: _saving
                          ? (_) {}
                          : (value) => setState(() => _gender = value),
                    ),
                  ],
                ],
              ),
            ),
            accountDivider(context),
            SettingsLink(
              key: const Key('profilePassword'),
              label: '비밀번호 변경',
              onTap: _saving
                  ? null
                  : () => Navigator.of(context).push(
                      JhyPageRoute<void>(
                        context: context,
                        builder: (_) => const PasswordChangeScreen(),
                      ),
                    ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _saving ? null : () => Navigator.of(context).pop(),
              style: _formCancelStyle(context),
              child: const Text('취소'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: PressableScale(
              enabled: !_saving,
              child: FilledButton(
                key: const Key('saveProfile'),
                onPressed: _saving ? null : _save,
                style: _formPrimaryStyle(context),
                child: const Text('저장'),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Future<void> _save() async {
    if (_saving) return;
    final enteredName = _name.text.trim();
    final session = AppScope.of(context).session;
    final route = ModalRoute.of(context);
    final nameChanged =
        enteredName.isNotEmpty && enteredName != session.user?.name;
    final gender = _gender;
    final genderChanged = gender != null && session.user?.gender == null;
    if (genderChanged && !await _confirmGender(gender)) return;
    if (!mounted) return;
    if (nameChanged || genderChanged) {
      setState(() => _saving = true);
      final error = await session.updateProfile(
        name: nameChanged ? enteredName : null,
        gender: genderChanged ? gender : null,
      );
      if (!mounted) return;
      setState(() => _saving = false);
      if (route?.isCurrent != true) return;
      if (error != null) {
        showJhySnackBar(context, SnackBar(content: Text(error)));
        return;
      }
    }
    Navigator.of(context).pop();
  }

  /// 성별은 한 번 정하면 바꿀 수 없으니 저장 전에 확인한다.
  Future<bool> _confirmGender(Gender gender) async {
    final ok = await showJhyDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.jhy.surface,
        title: Text('성별을 ${gender.label}로 정할까요?'),
        content: const Text('한 번 정하면 바꿀 수 없어요. 성별에 맞는 세탁실만 보이게 돼요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            key: const Key('confirmGender'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('정하기'),
          ),
        ],
      ),
    );
    return ok == true;
  }
}

class _AccountInput extends StatelessWidget {
  const _AccountInput({
    required this.fieldKey,
    required this.label,
    required this.hint,
    required this.controller,
    this.maxLines = 1,
    this.textInputAction,
    this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final String hint;
  final TextEditingController controller;
  final int maxLines;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(14)),
      borderSide: BorderSide(color: context.jhy.accountDivider),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: SectionLabel(label)),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: TextField(
              key: fieldKey,
              controller: controller,
              maxLines: maxLines,
              textInputAction: textInputAction,
              onChanged: onChanged,
              style: const TextStyle(fontSize: 16),
              decoration: InputDecoration(
                hintText: hint,
                filled: true,
                fillColor: context.jhy.surface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 15,
                ),
                border: border,
                enabledBorder: border,
                focusedBorder: border.copyWith(
                  borderSide: const BorderSide(color: JhyColors.purple),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
