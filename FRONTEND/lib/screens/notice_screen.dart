import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
              // DefaultTextStyle을 통째로 바꾸므로 앱 글꼴을 직접 적는다.
              style: TextStyle(
                fontFamily: 'Pretendard',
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
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Icon(Icons.campaign_outlined, size: 44, color: context.jhy.subtle),
            const SizedBox(height: 12),
            Text(
              '등록된 공지사항이 없어요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jhy.subtle),
            ),
          ],
        ),
      );
    }
    // 서버는 고정 공지를 먼저, 그다음 최신순으로 준다. 고정 공지가 있으면 두 묶음으로 나눈다.
    final pinned = notices.where((n) => n.pinned).toList();
    final others = notices.where((n) => !n.pinned).toList();
    final rows = <Widget>[
      _NoticeCount(total: notices.length),
      if (pinned.isNotEmpty) ...[
        const _NoticeSection(label: '고정 공지', icon: Icons.push_pin_rounded),
        for (final notice in pinned) _card(notices, notice),
        if (others.isNotEmpty)
          const _NoticeSection(label: '전체 공지', icon: Icons.notes_rounded),
      ],
      for (final notice in others) _card(notices, notice),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: JhyListEntrance(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(4, 0, 4, jhyNavClearance(context)),
          itemCount: rows.length,
          itemBuilder: (context, index) =>
              JhyEntranceRow(index: index, child: rows[index]),
        ),
      ),
    );
  }

  /// 카드를 누르면 공지 상세 화면으로 들어간다. 상세 화면에서 좌우로 넘겨 다른 공지도 본다.
  Widget _card(List<Notice> all, Notice notice) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: NoticeCard(
      notice: notice,
      onTap: () =>
          showNoticeDetail(context, all, initialIndex: all.indexOf(notice)),
    ),
  );
}

class _NoticeCount extends StatelessWidget {
  const _NoticeCount({required this.total});

  final int total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
    child: Text.rich(
      TextSpan(
        text: '전체 ',
        children: [
          TextSpan(
            text: '$total',
            style: TextStyle(
              color: context.jhy.brandText,
              fontWeight: FontWeight.w700,
            ),
          ),
          const TextSpan(text: '개'),
        ],
      ),
      key: const Key('noticeCount'),
      style: TextStyle(
        color: context.jhy.secondaryText,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    ),
  );
}

class _NoticeSection extends StatelessWidget {
  const _NoticeSection({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 6, 4, 10),
    child: Row(
      children: [
        Icon(icon, size: 15, color: context.jhy.brandText),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: context.jhy.emphasis,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// 최근 3일 안에 올라온 공지인지.
bool _isNew(Notice notice, DateTime now) =>
    now.toUtc().difference(notice.createdAt.toUtc()) < const Duration(days: 3);

/// 'NEW' 작은 배지(최근 3일 안의 공지).
class _NewBadge extends StatelessWidget {
  const _NewBadge();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('noticeNewBadge'),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: JhyColors.purple,
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Text(
      'NEW',
      style: TextStyle(
        color: Colors.white,
        fontSize: 10,
        height: 1.1,
        fontWeight: FontWeight.w800,
        letterSpacing: .4,
      ),
    ),
  );
}

/// 공지 목록 카드: 배지, 제목(2줄), 본문 미리보기(2줄), 날짜, 사진 썸네일.
class NoticeCard extends StatelessWidget {
  const NoticeCard({required this.notice, required this.onTap, super.key});

  final Notice notice;
  final VoidCallback onTap;

  /// 본문 미리보기(줄바꿈은 띄어쓰기로).
  String get _preview => notice.content.replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fresh = _isNew(notice, now);
    return Semantics(
      button: true,
      label: '공지: ${notice.title}',
      excludeSemantics: true,
      child: PressableScale(
        child: Material(
          color: context.jhy.raised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: notice.pinned
                  ? JhyColors.purple.withValues(alpha: .45)
                  : context.jhy.bannerBorder,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (notice.pinned || fresh) ...[
                          Row(
                            children: [
                              if (notice.pinned) const NoticePinBadge(),
                              if (notice.pinned && fresh)
                                const SizedBox(width: 6),
                              if (fresh) const _NewBadge(),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                        Text(
                          keepWords(notice.title),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.jhy.emphasis,
                            fontSize: 17,
                            height: 1.35,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_preview.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            keepWords(_preview),
                            key: const Key('noticePreview'),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.jhy.secondaryText,
                              fontSize: 13.5,
                              height: 1.45,
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _NoticeMeta(notice: notice, now: now, compact: true),
                      ],
                    ),
                  ),
                  // 사진을 올린 공지만 오른쪽에 사진을 보여 준다.
                  if (notice.imageUrl != null) ...[
                    const SizedBox(width: 12),
                    NoticeImage(
                      key: const Key('noticeThumb'),
                      url: notice.imageUrl!,
                      width: 76,
                      height: 76,
                      radius: 14,
                    ),
                  ],
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: context.jhy.subtle,
                    size: 22,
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

/// 날짜(한국 시간)와 'n일 전'. 수정한 공지는 '수정됨'을 붙인다.
class _NoticeMeta extends StatelessWidget {
  const _NoticeMeta({
    required this.notice,
    required this.now,
    this.compact = false,
  });

  final Notice notice;
  final DateTime now;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final edited =
        notice.updatedAt.difference(notice.createdAt) >
        const Duration(minutes: 1);
    final style = TextStyle(
      color: context.jhy.subtle,
      fontSize: compact ? 12 : 13,
      height: 1.2,
      fontWeight: FontWeight.w500,
    );
    return Row(
      children: [
        Icon(
          Icons.calendar_today_rounded,
          size: compact ? 12 : 14,
          color: context.jhy.subtle,
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            [
              compact ? kstDate(notice.createdAt) : kstLabel(notice.createdAt),
              agoLabel(notice.createdAt, now),
              if (edited) '수정됨',
            ].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}

/// 공지 상세 화면을 연다(공지 탭·홈 공지 띠 공용). [notices]가 여럿이면
/// [initialIndex]부터 보여 주고 좌우로 넘기거나 아래 이전/다음 버튼으로 옮겨 간다.
Future<void> showNoticeDetail(
  BuildContext context,
  List<Notice> notices, {
  int initialIndex = 0,
}) => Navigator.of(context).push(
  JhyPageRoute<void>(
    context: context,
    builder: (_) => NoticeDetailScreen(
      notices: notices,
      initialIndex: initialIndex.clamp(0, notices.length - 1),
    ),
  ),
);

class NoticeDetailScreen extends StatefulWidget {
  const NoticeDetailScreen({
    required this.notices,
    this.initialIndex = 0,
    super.key,
  });

  final List<Notice> notices;
  final int initialIndex;

  @override
  State<NoticeDetailScreen> createState() => _NoticeDetailScreenState();
}

class _NoticeDetailScreenState extends State<NoticeDetailScreen> {
  late final _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _go(int index) => _pages.animateToPage(
    index,
    duration: jhyMotion(context, 280),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final notices = widget.notices;
    return Scaffold(
      key: const Key('noticeDetail'),
      body: Column(
        children: [
          Expanded(
            // 이전/다음 막대가 있으면 막대가 아래 홈 표시줄 자리까지 덮는다.
            child: SafeArea(
              bottom: notices.length <= 1,
              child: JhyPhoneWidth(
                child: Column(
                  children: [
                    ScreenHeader(
                      openDrawer: () => Navigator.of(context).pop(),
                      showBack: true,
                    ),
                    Expanded(
                      child: PageView.builder(
                        controller: _pages,
                        itemCount: notices.length,
                        onPageChanged: (index) =>
                            setState(() => _index = index),
                        itemBuilder: (context, index) =>
                            _NoticeArticle(notice: notices[index]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (notices.length > 1)
            _NoticePager(
              index: _index,
              count: notices.length,
              previousTitle: _index > 0 ? notices[_index - 1].title : null,
              nextTitle: _index < notices.length - 1
                  ? notices[_index + 1].title
                  : null,
              onPrevious: () => _go(_index - 1),
              onNext: () => _go(_index + 1),
            ),
        ],
      ),
    );
  }
}

/// 공지 한 편: 배지, 큰 제목, 날짜, 사진(누르면 크게), 본문(길게 눌러 복사).
class _NoticeArticle extends StatelessWidget {
  const _NoticeArticle({required this.notice});

  final Notice notice;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fresh = _isNew(notice, now);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    '공지사항',
                    style: TextStyle(
                      color: context.jhy.brandText,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (notice.pinned) ...[
                    const SizedBox(width: 8),
                    const NoticePinBadge(),
                  ],
                  if (fresh) ...[const SizedBox(width: 6), const _NewBadge()],
                ],
              ),
              const SizedBox(height: 10),
              Text(
                keepWords(notice.title),
                key: const Key('noticeDetailTitle'),
                style: TextStyle(
                  color: context.jhy.emphasis,
                  fontSize: 24,
                  height: 1.35,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              _NoticeMeta(notice: notice, now: now),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Divider(height: 1, color: context.jhy.divider),
              ),
              if (notice.imageUrl != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Semantics(
                    button: true,
                    label: '공지 사진 크게 보기',
                    child: GestureDetector(
                      onTap: () => _openImage(context, notice.imageUrl!),
                      child: NoticeImage(
                        key: const Key('noticeImage'),
                        url: notice.imageUrl!,
                        fit: BoxFit.fitWidth,
                        radius: 16,
                      ),
                    ),
                  ),
                ),
              // 단어 단위로 줄바꿈한 글자라 길게 눌러 고르는 대신 아래 '복사' 버튼으로
              // 원래 본문을 복사한다.
              Text(
                keepWords(notice.content),
                key: const Key('noticeDetailBody'),
                style: TextStyle(
                  color: context.jhy.text,
                  fontSize: 16,
                  height: 1.75,
                ),
              ),
              if (notice.content.trim().isNotEmpty) ...[
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const Key('noticeCopy'),
                    onPressed: () => _copy(context),
                    style: TextButton.styleFrom(
                      foregroundColor: context.jhy.secondaryText,
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontFamily: 'Pretendard',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('본문 복사'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: notice.content));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('공지 본문을 복사했어요.')));
  }

  /// 사진을 화면 가득 띄운다. 두 손가락으로 키우고, 누르거나 닫기로 돌아온다.
  void _openImage(BuildContext context, String url) =>
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          opaque: false,
          barrierColor: Colors.black,
          pageBuilder: (context, _, _) => Scaffold(
            key: const Key('noticeImageViewer'),
            backgroundColor: Colors.black,
            body: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: InteractiveViewer(
                      maxScale: 4,
                      child: Center(
                        child: NoticeImage(
                          url: url,
                          fit: BoxFit.contain,
                          radius: 0,
                        ),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  child: Align(
                    alignment: Alignment.topRight,
                    child: IconButton(
                      tooltip: '닫기',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 28,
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

/// 상세 화면 아래 이전/다음 공지 이동 막대.
class _NoticePager extends StatelessWidget {
  const _NoticePager({
    required this.index,
    required this.count,
    required this.previousTitle,
    required this.nextTitle,
    required this.onPrevious,
    required this.onNext,
  });

  final int index;
  final int count;
  final String? previousTitle;
  final String? nextTitle;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.jhy.surface,
      border: Border(top: BorderSide(color: context.jhy.divider)),
    ),
    child: Padding(
      // 아래 홈 표시줄 자리까지 막대 색으로 채운다.
      padding: EdgeInsets.fromLTRB(
        8,
        8,
        8,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: JhyPhoneWidth(
        child: Row(
          children: [
            Expanded(
              child: _PagerButton(
                key: const Key('noticePrevious'),
                label: '이전 공지',
                title: previousTitle,
                onTap: previousTitle == null ? null : onPrevious,
                alignEnd: false,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '${index + 1} / $count',
                key: const Key('noticePageIndicator'),
                style: TextStyle(
                  color: context.jhy.secondaryText,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Expanded(
              child: _PagerButton(
                key: const Key('noticeNext'),
                label: '다음 공지',
                title: nextTitle,
                onTap: nextTitle == null ? null : onNext,
                alignEnd: true,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PagerButton extends StatelessWidget {
  const _PagerButton({
    required this.label,
    required this.title,
    required this.onTap,
    required this.alignEnd,
    super.key,
  });

  final String label;
  final String? title;
  final VoidCallback? onTap;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    // 첫 공지·마지막 공지에서는 갈 곳이 없으니 그쪽 버튼을 비워 둔다.
    if (title == null) return const SizedBox.shrink();
    final enabled = onTap != null;
    final color = enabled ? context.jhy.emphasis : context.jhy.disabledText;
    final arrow = Icon(
      alignEnd ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
      color: color,
      size: 22,
    );
    final text = Expanded(
      child: Column(
        crossAxisAlignment: alignEnd
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: context.jhy.subtle,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            title ?? '없음',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: alignEnd ? TextAlign.end : TextAlign.start,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: title == null ? label : '$label: $title',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(children: alignEnd ? [text, arrow] : [arrow, text]),
        ),
      ),
    );
  }
}

class _AlertList extends StatelessWidget {
  const _AlertList({required this.userState, super.key});

  final LiveAppState? userState;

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
    final refresh = userState?.loadNotifications ?? () async {};
    if (received.isEmpty) {
      return RefreshIndicator(
        onRefresh: refresh,
        child: ListView(
          children: [
            const SizedBox(height: 120),
            Icon(
              Icons.notifications_none_rounded,
              size: 44,
              color: context.jhy.subtle,
            ),
            const SizedBox(height: 12),
            Text(
              '받은 알림이 없어요.',
              key: const Key('emptyAlerts'),
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jhy.subtle),
            ),
            const SizedBox(height: 6),
            Text(
              '건조기 알림을 신청하면 끝났을 때 여기로 알려 드려요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.jhy.subtle, fontSize: 12),
            ),
          ],
        ),
      );
    }
    final now = DateTime.now();
    final unread = received.where((n) => !n.read).length;
    // 받은 날(한국 시간)마다 '오늘', '어제', '12월 2일'로 묶는다(최신이 위).
    final rows = <Widget>[
      _AlertSummary(
        total: received.length,
        unread: unread,
        onReadAll: unread == 0 ? null : userState?.markAllNotificationsRead,
      ),
    ];
    String? day;
    for (final (index, alert) in received.indexed) {
      final label = _dayLabel(alert.receivedAt, now);
      if (label != day) {
        day = label;
        rows.add(_AlertDay(label: label));
      }
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _AlertCard(
            key: Key('alertRow$index'),
            index: index,
            alert: alert,
            now: now,
            onTap: () => userState?.markNotificationRead(alert),
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: refresh,
      child: JhyListEntrance(
        child: ListView.builder(
          padding: EdgeInsets.fromLTRB(4, 0, 4, jhyNavClearance(context)),
          itemCount: rows.length,
          itemBuilder: (context, index) =>
              JhyEntranceRow(index: index, child: rows[index]),
        ),
      ),
    );
  }

  static DateTime _kstDay(DateTime at) {
    final kst = at.toUtc().add(const Duration(hours: 9));
    return DateTime.utc(kst.year, kst.month, kst.day);
  }

  static String _dayLabel(DateTime at, DateTime now) {
    final days = _kstDay(now).difference(_kstDay(at)).inDays;
    if (days <= 0) return '오늘';
    if (days == 1) return '어제';
    final day = _kstDay(at);
    return day.year == _kstDay(now).year
        ? '${day.month}월 ${day.day}일'
        : '${day.year}년 ${day.month}월 ${day.day}일';
  }
}

/// 알림 탭 맨 위: '전체 N개 · 안 읽음 M개'와 '모두 읽음' 버튼.
class _AlertSummary extends StatelessWidget {
  const _AlertSummary({
    required this.total,
    required this.unread,
    required this.onReadAll,
  });

  final int total;
  final int unread;
  final VoidCallback? onReadAll;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 36,
    child: Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: '전체 $total개',
              children: [
                if (unread > 0) ...[
                  const TextSpan(text: '  ·  안 읽음 '),
                  TextSpan(
                    text: '$unread',
                    style: TextStyle(
                      color: context.jhy.brandText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const TextSpan(text: '개'),
                ],
              ],
            ),
            key: const Key('alertCount'),
            style: TextStyle(
              color: context.jhy.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        if (onReadAll != null)
          TextButton.icon(
            onPressed: onReadAll,
            style: TextButton.styleFrom(
              foregroundColor: context.jhy.brandText,
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.done_all_rounded, size: 16),
            label: const Text('모두 읽음'),
          ),
      ],
    ),
  );
}

class _AlertDay extends StatelessWidget {
  const _AlertDay({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Text(
      label,
      style: TextStyle(
        color: context.jhy.emphasis,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// 알림 한 건: 종류 아이콘(완료·중단·신고), 제목, 내용, 받은 시각, 안 읽음 점.
/// 누르면 읽음으로 바뀌고 흐려진다.
class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.index,
    required this.alert,
    required this.now,
    required this.onTap,
    super.key,
  });

  final int index;
  final KhjNotification alert;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final stopped = alert.kind == KhjNotificationKind.stopped;
    final accent = stopped ? context.jhy.redText : context.jhy.brandText;
    final icon = stopped
        ? Icons.error_outline_rounded
        : Icons.check_circle_outline_rounded;
    final subtitle = alert.subtitle?.trim();
    return Semantics(
      button: true,
      label: '알림 ${index + 1}',
      child: PressableScale(
        child: Material(
          color: context.jhy.raised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: alert.read
                  ? context.jhy.bannerBorder
                  : accent.withValues(alpha: .4),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedOpacity(
              opacity: alert.read ? .56 : 1,
              duration: jhyMotion(context, 180),
              curve: Curves.easeOutCubic,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: accent, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            keepWords(alert.title),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.jhy.emphasis,
                              fontSize: 16,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (subtitle != null && subtitle.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              keepWords(subtitle),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.jhy.secondaryText,
                                fontSize: 13.5,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            '${kstLabel(alert.receivedAt).split(' ').last}'
                            '  ·  ${agoLabel(alert.receivedAt, now)}',
                            style: TextStyle(
                              color: context.jhy.subtle,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // 안 읽은 알림은 오른쪽 위에 점을 찍는다.
                    AnimatedScale(
                      scale: alert.read ? 0 : 1,
                      duration: jhyMotion(context, 180),
                      child: Container(
                        key: alert.read ? null : const Key('alertUnreadDot'),
                        margin: const EdgeInsets.only(top: 4, left: 8),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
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
    );
  }
}
