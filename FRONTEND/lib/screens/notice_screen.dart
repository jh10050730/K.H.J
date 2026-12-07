import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/app_services.dart';
import '../core/live_app_state.dart';
import '../core/models.dart';
import '../core/time.dart';
import '../widgets.dart';
import 'main_shell.dart';

class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key, this.userState, this.openDrawer});

  /// 왼쪽 위 설정 버튼(없으면 숨김).
  final VoidCallback? openDrawer;

  /// 받은 완료 알림·재알림을 '알림' 탭 맨 위에 보여준다.
  final LiveAppState? userState;

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        if (widget.openDrawer != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ScreenHeader(openDrawer: widget.openDrawer!),
          )
        else
          const Positioned(right: 17, top: 8, child: JhyWordmark()),
        Positioned(
          left: 19,
          top: 60,
          width: 240,
          height: 52,
          child: Row(
            children: [
              _TopTab(
                label: '공지사항',
                selected: _tab == 0,
                onTap: () => setState(() => _tab = 0),
              ),
              _TopTab(
                label: '알림',
                selected: _tab == 1,
                onTap: () {
                  if (_tab == 1) return;
                  setState(() => _tab = 1);
                  widget.userState?.loadNotifications();
                },
              ),
            ],
          ),
        ),
        Positioned(
          left: 12,
          top: 144,
          right: 12,
          bottom: 0,
          child: JhyTabPages(
            index: _tab,
            pages: [
              const _NoticeList(key: ValueKey('notices')),
              _AlertList(
                key: const ValueKey('alerts'),
                userState: widget.userState,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopTab extends StatelessWidget {
  const _TopTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 120,
    height: 52,
    child: InkWell(
      onTap: onTap,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 4,
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              style: TextStyle(
                color: selected ? context.jhy.emphasis : context.jhy.tabMuted,
                fontSize: 24,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              child: Text(label, textAlign: TextAlign.center),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              opacity: selected ? 1 : 0,
              child: ColoredBox(color: context.jhy.emphasis),
            ),
          ),
        ],
      ),
    ),
  );
}

class _NoticeList extends StatefulWidget {
  const _NoticeList({super.key});

  @override
  State<_NoticeList> createState() => _NoticeListState();
}

class _NoticeListState extends State<_NoticeList> {
  List<Notice>? _notices;
  String? _error;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await AppScope.of(context).repo.notices();
      if (mounted) setState(() => _notices = list);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notices = _notices;
    if (notices == null) {
      if (_error == null) {
        return Center(
          child: Text(
            '공지사항을 불러오는 중이에요…',
            style: TextStyle(color: context.jhy.subtle),
          ),
        );
      }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jhy.redText),
            ),
            TextButton(
              key: const Key('retryNotices'),
              onPressed: _load,
              child: const Text('다시 불러오기'),
            ),
          ],
        ),
      );
    }
    if (notices.isEmpty) {
      return Center(
        child: Text(
          '등록된 공지사항이 없어요.',
          style: TextStyle(color: context.jhy.subtle),
        ),
      );
    }
    return JhyListEntrance(
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(4, 4, 4, jhyNavClearance(context)),
        itemCount: notices.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => JhyEntranceRow(
          index: index,
          child: _NoticeRow(
            notice: notices[index],
            onTap: () => showNoticeDetail(context, [notices[index]]),
          ),
        ),
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.notice, required this.onTap});

  final Notice notice;
  final VoidCallback onTap;

  /// 본문 첫 줄 미리보기(줄바꿈은 띄어쓰기로).
  String get _preview => notice.content.replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  Widget build(BuildContext context) => PressableScale(
    child: Material(
      color: context.jhy.raised,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (notice.pinned) ...[
                      const NoticePinBadge(),
                      const SizedBox(height: 8),
                    ],
                    Text(
                      notice.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_preview.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _preview,
                        key: const Key('noticePreview'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.jhy.secondaryText,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      kstDate(notice.createdAt),
                      style: TextStyle(
                        color: context.jhy.subtle,
                        fontSize: 12,
                        height: 1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              // 사진을 올린 공지만 오른쪽에 사진을 보여 준다.
              if (notice.imageUrl != null) ...[
                const SizedBox(width: 12),
                NoticeImage(
                  key: const Key('noticeThumb'),
                  url: notice.imageUrl!,
                  width: 64,
                  height: 64,
                  radius: 12,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _AlertList extends StatelessWidget {
  const _AlertList({required this.userState, super.key});

  final LiveAppState? userState;

  static String _time(DateTime at) {
    final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final minute = at.minute.toString().padLeft(2, '0');
    return '${hour.toString().padLeft(2, '0')}:$minute (${at.hour < 12 ? 'am' : 'pm'})';
  }

  @override
  Widget build(BuildContext context) {
    final state = userState;
    if (state == null) return _buildAlerts(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => _buildAlerts(context),
    );
  }

  Widget _buildAlerts(BuildContext context) {
    final received =
        userState?.inbox.where((n) => n.isReceived).toList() ??
        const <KhjNotification>[];
    if (received.isEmpty) {
      return Center(
        child: Text(
          '받은 알림이 없어요.',
          key: Key('emptyAlerts'),
          style: TextStyle(color: context.jhy.subtle),
        ),
      );
    }
    return Column(
      children: [
        if (received.any((n) => !n.read))
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: userState?.markAllNotificationsRead,
              child: const Text('모두 읽음'),
            ),
          ),
        Expanded(child: _buildRows(context, received)),
      ],
    );
  }

  Widget _buildRows(BuildContext context, List<KhjNotification> received) =>
      JhyListEntrance(
        child: ListView.separated(
          padding: EdgeInsets.only(bottom: jhyNavClearance(context)),
          itemCount: received.length,
          // Figma 370:1766: 행 사이 #808080 1px 구분선
          separatorBuilder: (_, _) => Padding(
            padding: EdgeInsets.symmetric(horizontal: 5, vertical: 13),
            child: Divider(
              height: 1,
              thickness: 1,
              color: context.jhy.noticeDivider,
            ),
          ),
          itemBuilder: (context, index) => JhyEntranceRow(
            index: index,
            child: SizedBox(
              height: 53,
              child: Semantics(
                button: true,
                label: '알림 ${index + 1}',
                child: PressableScale(
                  child: InkWell(
                    key: Key('alertRow$index'),
                    onTap: () =>
                        userState?.markNotificationRead(received[index]),
                    child: AnimatedOpacity(
                      opacity: received[index].read ? .56 : 1,
                      duration: jhyMotion(context, 180),
                      curve: Curves.easeOutCubic,
                      child: Stack(
                        children: [
                          Positioned(
                            left: 8,
                            top: 6,
                            child: Text(
                              received[index].title,
                              style: const TextStyle(
                                fontSize: 16,
                                height: 1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Positioned(
                            left: 8,
                            top: 32,
                            child: Text(
                              '받은 시간  ${_time(received[index].receivedAt)}',
                              style: TextStyle(
                                color: context.jhy.subtle,
                                fontSize: 12,
                                height: 1,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
