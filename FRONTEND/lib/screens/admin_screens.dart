import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/app_services.dart';
import '../core/layout.dart';
import '../core/models.dart';
import '../core/time.dart';
import '../widgets.dart';
import 'auth_screens.dart';
import 'home_screen.dart';
import 'main_shell.dart';
import 'my_screens.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.initialIndex = 1,
    this.showErrorOnStart = false,
    this.showLookupErrorOnStart = false,
  });

  final int initialIndex;

  /// 미리보기용: 시작하자마자 서버 통신 실패(201) 안내를 띄운다.
  final bool showErrorOnStart;

  /// 미리보기용: 시작하자마자 건조기 조회 실패(404) 안내를 띄운다.
  final bool showLookupErrorOnStart;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

enum _AdminOverlay { write, inquiryDetail, machineLog }

class _AdminShellState extends State<AdminShell> {
  late int _index = widget.initialIndex;
  int _noticeTab = 0;
  bool _drawerOpen = false;
  bool _deleteMode = false;
  bool _errorShown = false;
  _AdminOverlay? _overlay;
  Inquiry? _activeInquiry;
  DryerRef? _activeMachine;

  List<Notice> _notices = const [];
  List<Inquiry> _inquiries = const [];
  bool _loaded = false;
  bool _loading = false;
  String? _loadError;
  AppServices? _services;

  Future<void> _reload() async {
    final admin = _services!.admin;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final notices = await admin.notices();
      final inquiries = await admin.inquiries();
      if (!mounted) return;
      setState(() {
        _notices = notices;
        _inquiries = inquiries;
        _loaded = true;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showJhySnackBar(context, SnackBar(content: Text(message)));
  }

  Future<String?> _createNotice(String title, String body) async {
    try {
      await _services!.admin.createNotice(title: title, content: body);
    } on ApiException catch (error) {
      return error.message;
    }
    await _reload();
    if (!mounted) return null;
    setState(() {
      _index = 0;
      _noticeTab = 0;
      _overlay = null;
    });
    return null;
  }

  Future<void> _deleteNotice(Notice notice) async {
    try {
      await _services!.admin.deleteNotice(notice.id);
    } on ApiException catch (error) {
      _toast(error.message);
      return;
    }
    await _reload();
  }

  Future<void> _setInquiryStatus(Inquiry inquiry, String status) async {
    try {
      await _services!.admin.setInquiryStatus(inquiry.id, status);
    } on ApiException catch (error) {
      _toast(error.message);
      return;
    }
    await _reload();
    if (!mounted) return;
    setState(() {
      for (final item in _inquiries) {
        if (item.id == inquiry.id) _activeInquiry = item;
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_services == null) {
      _services = AppScope.of(context);
      _services!.state.startPolling();
      _reload();
    }
    if ((widget.showErrorOnStart || widget.showLookupErrorOnStart) &&
        !_errorShown) {
      _errorShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.showLookupErrorOnStart) {
          showAdminLookupErrorDialog(context);
        } else {
          showAdminServerErrorDialog(context);
        }
      });
    }
  }

  @override
  void dispose() {
    _services?.state.stopPolling();
    super.dispose();
  }

  void _select(int index) => setState(() {
    _index = index;
    _overlay = null;
    _drawerOpen = false;
    if (index != 0) _deleteMode = false;
  });

  void _showWrite() => setState(() => _overlay = _AdminOverlay.write);

  void _showInquiry(Inquiry inquiry) => setState(() {
    _activeInquiry = inquiry;
    _overlay = _AdminOverlay.inquiryDetail;
  });

  void _showLog(DryerRef machine) => setState(() {
    _activeMachine = machine;
    _overlay = _AdminOverlay.machineLog;
  });

  void _closeOverlay() => setState(() => _overlay = null);

  Widget? _buildOverlay() {
    if (_overlay == _AdminOverlay.write) {
      return AdminWriteScreen(
        onBack: _closeOverlay,
        onOpenInquiries: () => setState(() {
          _index = 0;
          _noticeTab = 1;
          _overlay = null;
        }),
        onSubmit: _createNotice,
      );
    }
    if (_overlay == _AdminOverlay.inquiryDetail && _activeInquiry != null) {
      return AdminInquiryDetailScreen(
        inquiry: _activeInquiry!,
        onBack: _closeOverlay,
        onStatus: (status) => _setInquiryStatus(_activeInquiry!, status),
      );
    }
    if (_overlay == _AdminOverlay.machineLog) {
      return AdminMachineLogScreen(
        machine: _activeMachine!.number,
        deviceId: deviceIdFor(_activeMachine!),
        onBack: _closeOverlay,
      );
    }

    return null;
  }

  Widget _buildTabs() => JhyTabPages(
    index: _index,
    pages: [
      AdminNoticeScreen(
        notices: _notices,
        inquiries: _inquiries,
        loading: _loading && !_loaded,
        error: _loadError,
        onRetry: _reload,
        tab: _noticeTab,
        deleteMode: _deleteMode,
        onTabChanged: (value) => setState(() {
          _noticeTab = value;
          _deleteMode = false;
        }),
        onWrite: _showWrite,
        onInquiry: _showInquiry,
        onDelete: _deleteNotice,
      ),
      HomeScreen(
        openDrawer: () => setState(() => _drawerOpen = true),
        adminMode: true,
        userState: _services?.state,
        onOpenLog: _showLog,
      ),
      AdminMyScreen(
        openDrawer: () => setState(() => _drawerOpen = true),
        onDeleteNotices: () => setState(() {
          _index = 0;
          _noticeTab = 0;
          _deleteMode = true;
        }),
        onWriteNotice: _showWrite,
        onOpenInquiries: () => setState(() {
          _index = 0;
          _noticeTab = 1;
        }),
        onLogout: () => AppScope.of(context).session.logout(),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, constraints) {
        final canvasWidth = constraints.maxWidth.clamp(0.0, 393.0);
        final overlay = _buildOverlay();
        return Center(
          child: SizedBox(
            width: canvasWidth,
            height: constraints.maxHeight,
            child: Stack(
              children: [
                const Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 44,
                  child: FigmaStatusBar(),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 44,
                  bottom: 0,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Offstage(offstage: overlay != null, child: _buildTabs()),
                      ?overlay,
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: JhyFloatingNav(
                    bottom: jhyNavBottom(context),
                    child: JhyBottomNav(index: _index, onSelect: _select),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: jhyFooterHeight(context),
                  child: const FigmaHomeIndicator(),
                ),
                if (_drawerOpen) ...[
                  Positioned.fill(
                    child: GestureDetector(
                      onTap: () => setState(() => _drawerOpen = false),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                        child: ColoredBox(
                          color: Colors.black.withValues(alpha: .52),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 205,
                    child: _AdminDrawer(
                      selected: _index,
                      onClose: () => setState(() => _drawerOpen = false),
                      onSelect: _select,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

class AdminNoticeScreen extends StatelessWidget {
  const AdminNoticeScreen({
    required this.notices,
    required this.inquiries,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.tab,
    required this.deleteMode,
    required this.onTabChanged,
    required this.onWrite,
    required this.onInquiry,
    required this.onDelete,
    super.key,
  });

  final List<Notice> notices;
  final List<Inquiry> inquiries;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final int tab;
  final bool deleteMode;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onWrite;
  final ValueChanged<Inquiry> onInquiry;
  final ValueChanged<Notice> onDelete;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Stack(
      children: [
        const Positioned(right: 22, top: 8, child: JhyWordmark()),
        Positioned(
          left: 20,
          top: 67,
          child: Row(
            children: [
              _AdminTab(
                label: '공지사항',
                selected: tab == 0,
                onTap: () => onTabChanged(0),
              ),
              const SizedBox(width: 17),
              _AdminTab(
                label: '문의 사항',
                selected: tab == 1,
                onTap: () => onTabChanged(1),
              ),
            ],
          ),
        ),
        Positioned(
          right: 22,
          top: 68,
          width: 78,
          height: 29,
          child: PressableScale(
            child: FilledButton(
              key: const Key('adminWriteButton'),
              onPressed: onWrite,
              style: FilledButton.styleFrom(
                padding: EdgeInsets.only(bottom: jhyNavClearance(context)),
                backgroundColor: JhyColors.purple,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: const Text(
                '글 작성',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: 137,
          bottom: 0,
          child: loading
              ? Center(
                  child: Text(
                    '불러오는 중이에요…',
                    style: TextStyle(color: context.jhy.subtle),
                  ),
                )
              : error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.jhy.redText),
                      ),
                      TextButton(
                        key: const Key('adminReload'),
                        onPressed: onRetry,
                        child: const Text('다시 불러오기'),
                      ),
                    ],
                  ),
                )
              : JhyTabPages(
                  index: tab,
                  pages: [
                    JhyListEntrance(
                      child: notices.isEmpty
                          ? Center(
                              child: Text(
                                '등록된 공지사항이 없어요.',
                                style: TextStyle(color: context.jhy.subtle),
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.only(
                                bottom: jhyNavClearance(context),
                              ),
                              itemCount: notices.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 22),
                              itemBuilder: (context, index) {
                                final notice = notices[index];
                                return JhyEntranceRow(
                                  index: index,
                                  child: _AdminNoticeRow(
                                    notice: notice,
                                    deleteMode: deleteMode,
                                    onDelete: () => onDelete(notice),
                                  ),
                                );
                              },
                            ),
                    ),
                    JhyListEntrance(
                      child: inquiries.isEmpty
                          ? Center(
                              child: Text(
                                '접수된 문의가 없어요.',
                                style: TextStyle(color: context.jhy.subtle),
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.only(
                                bottom: jhyNavClearance(context),
                              ),
                              itemCount: inquiries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 22),
                              itemBuilder: (context, index) => JhyEntranceRow(
                                index: index,
                                child: _AdminInquiryRow(
                                  inquiry: inquiries[index],
                                  onTap: () => onInquiry(inquiries[index]),
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
        ),
        if (deleteMode)
          Positioned(
            left: 20,
            top: 112,
            child: Text(
              '삭제할 공지의 휴지통 버튼을 눌러주세요.',
              style: TextStyle(color: context.jhy.redText, fontSize: 11),
            ),
          ),
      ],
    ),
  );
}

class _AdminTab extends StatelessWidget {
  const _AdminTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      width: 120,
      height: 46,
      alignment: Alignment.topCenter,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: selected ? context.jhy.emphasis : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? context.jhy.emphasis : context.jhy.adminTabMuted,
          fontSize: 24,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: -.8,
        ),
      ),
    ),
  );
}

class _AdminNoticeRow extends StatelessWidget {
  const _AdminNoticeRow({
    required this.notice,
    required this.deleteMode,
    required this.onDelete,
  });

  final Notice notice;
  final bool deleteMode;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => PressableScale(
    child: InkWell(
      onTap: deleteMode
          ? null
          : () => showJhyDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                backgroundColor: context.jhy.raised,
                title: Text(notice.title),
                content: SingleChildScrollView(child: Text(notice.content)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('확인'),
                  ),
                ],
              ),
            ),
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    notice.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${notice.pinned ? '📌 ' : ''}${kstDate(notice.createdAt)}',
                    style: TextStyle(color: context.jhy.subtle, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (deleteMode)
              IconButton(
                key: Key('deleteNotice${notice.id}'),
                tooltip: '공지 삭제',
                onPressed: onDelete,
                icon: Icon(Icons.delete_outline, color: context.jhy.redText),
              )
            else
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Image.asset(
                  'assets/figma/notice_thumb.png',
                  width: 46,
                  height: 47,
                  fit: BoxFit.cover,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _AdminInquiryRow extends StatelessWidget {
  const _AdminInquiryRow({required this.inquiry, required this.onTap});

  final Inquiry inquiry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressableScale(
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    inquiry.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    '${inquiry.reporter?.name ?? '알 수 없음'}님 ${kstLabel(inquiry.createdAt)}  ${_statusLabel(inquiry.status)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.jhy.subtle, fontSize: 12),
                  ),
                ],
              ),
            ),
            ClipOval(
              child: Image.asset(
                'assets/figma/notice_thumb.png',
                width: 46,
                height: 46,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class AdminWriteScreen extends StatefulWidget {
  const AdminWriteScreen({
    required this.onBack,
    required this.onSubmit,
    required this.onOpenInquiries,
    super.key,
  });

  final VoidCallback onBack;
  final Future<String?> Function(String title, String body) onSubmit;
  final VoidCallback onOpenInquiries;

  @override
  State<AdminWriteScreen> createState() => _AdminWriteScreenState();
}

class _AdminWriteScreenState extends State<AdminWriteScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _attached = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_refresh);
    _body.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  bool get _hasDraft =>
      _title.text.trim().isNotEmpty ||
      _body.text.trim().isNotEmpty ||
      _attached;

  Future<void> _openInquiries() async {
    if (_hasDraft) {
      final leave = await showJhyDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: context.jhy.surface,
          title: const Text('작성 중인 글이 사라져요'),
          content: const Text('문의 사항으로 이동할까요?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('계속 작성'),
            ),
            TextButton(
              key: const Key('adminLeaveWrite'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('이동'),
            ),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    widget.onOpenInquiries();
  }

  bool _busy = false;

  Future<void> _submit() async {
    if (_busy) return;
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      showJhySnackBar(
        context,
        const SnackBar(content: Text('제목과 본문을 모두 입력해 주세요.')),
      );
      return;
    }
    setState(() => _busy = true);
    final error = await widget.onSubmit(_title.text.trim(), _body.text.trim());
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      showJhySnackBar(context, SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) => _AdminCanvas(
    child: Stack(
      children: [
        Positioned(
          left: 18,
          top: 7,
          child: TextButton.icon(
            key: const Key('adminWriteBack'),
            onPressed: widget.onBack,
            style: TextButton.styleFrom(
              foregroundColor: context.jhy.emphasis,
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.chevron_left, size: 31),
            label: const Text(
              '글쓰기',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
        ),
        const Positioned(right: 22, top: 8, child: JhyWordmark()),
        Positioned(
          left: 31,
          top: 67,
          child: Row(
            children: [
              const _AdminTabStatic(label: '공지 사항', selected: true),
              const SizedBox(width: 17),
              _AdminTab(label: '문의 사항', selected: false, onTap: _openInquiries),
            ],
          ),
        ),
        // 목록 화면의 '글 작성'(쓰기 화면 열기)과 헷갈리지 않게 '게시하기'로 쓰고,
        // 제목과 본문이 다 차기 전에는 흐리게 둔다.
        Positioned(
          right: 22,
          top: 68,
          width: 78,
          height: 29,
          child: PressableScale(
            enabled: _canSubmit,
            child: FilledButton(
              key: const Key('adminSubmitNotice'),
              onPressed: _canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: JhyColors.purple,
                disabledBackgroundColor: JhyColors.purple.withValues(
                  alpha: .35,
                ),
                disabledForegroundColor: Colors.white.withValues(alpha: .6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: const Text(
                '게시하기',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
        Positioned(
          left: 32,
          right: 32,
          top: 137,
          height: 50,
          child: TextField(
            key: const Key('adminNoticeTitle'),
            controller: _title,
            style: const TextStyle(fontSize: 16),
            decoration: _adminInputDecoration(context, '제목'),
          ),
        ),
        Positioned(
          left: 32,
          right: 32,
          top: 204,
          height: 400,
          child: TextField(
            key: const Key('adminNoticeBody'),
            controller: _body,
            maxLines: null,
            expands: true,
            textAlignVertical: TextAlignVertical.top,
            style: const TextStyle(fontSize: 16, height: 1.45),
            decoration: _adminInputDecoration(context, '본문'),
          ),
        ),
        Positioned(
          left: 32,
          top: 608,
          child: IconButton(
            key: const Key('adminAttachImage'),
            tooltip: '이미지 첨부',
            onPressed: () => setState(() => _attached = !_attached),
            icon: Icon(
              _attached ? Icons.image : Icons.image_outlined,
              color: _attached ? context.jhy.brandText : context.jhy.emphasis,
              size: 26,
            ),
          ),
        ),
        if (_attached)
          Positioned(
            left: 76,
            top: 613,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                'assets/figma/notice_thumb.png',
                width: 34,
                height: 34,
                fit: BoxFit.cover,
              ),
            ),
          ),
      ],
    ),
  );
}

InputDecoration _adminInputDecoration(BuildContext context, String hint) =>
    InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: context.jhy.muted, fontSize: 16),
      filled: true,
      fillColor: context.jhy.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: context.jhy.adminBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: JhyColors.purple),
        borderRadius: BorderRadius.circular(12),
      ),
    );

class _AdminTabStatic extends StatelessWidget {
  const _AdminTabStatic({required this.label, required this.selected});

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 120,
    height: 46,
    alignment: Alignment.topCenter,
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: selected ? context.jhy.emphasis : Colors.transparent,
          width: 2,
        ),
      ),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: selected ? context.jhy.emphasis : context.jhy.adminTabMuted,
        fontSize: 24,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    ),
  );
}

String _statusLabel(String status) => switch (status) {
  'reviewing' => '확인 중',
  'resolved' => '해결됨',
  _ => '읽지 않음',
};

class AdminInquiryDetailScreen extends StatelessWidget {
  const AdminInquiryDetailScreen({
    required this.inquiry,
    required this.onBack,
    required this.onStatus,
    super.key,
  });

  final Inquiry inquiry;
  final VoidCallback onBack;
  final ValueChanged<String> onStatus;

  @override
  Widget build(BuildContext context) => _AdminCanvas(
    child: Stack(
      children: [
        Positioned(
          left: 18,
          top: 6,
          child: TextButton.icon(
            onPressed: onBack,
            style: TextButton.styleFrom(
              foregroundColor: context.jhy.emphasis,
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.chevron_left, size: 31),
            label: const Text(
              '문의 사항',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const Positioned(right: 22, top: 8, child: JhyWordmark()),
        Positioned(
          left: 24,
          right: 14,
          top: 93,
          height: 52,
          child: Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border.all(color: context.jhy.adminBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              inquiry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 14,
          top: 162,
          height: 340,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
            decoration: BoxDecoration(
              border: Border.all(color: context.jhy.adminBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${inquiry.reporter?.name ?? '알 수 없음'}님 · ${kstLabel(inquiry.createdAt)}'
                    '${inquiry.deviceId == null ? '' : ' · ${inquiry.deviceId}'}',
                    style: TextStyle(color: context.jhy.subtle, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    inquiry.content,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 14,
          top: 520,
          child: Row(
            children: [
              for (final status in const ['unread', 'reviewing', 'resolved'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    key: Key('inquiryStatus_$status'),
                    label: Text(_statusLabel(status)),
                    selected: inquiry.status == status,
                    onSelected: (_) => onStatus(status),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class AdminMachineLogScreen extends StatefulWidget {
  const AdminMachineLogScreen({
    required this.machine,
    required this.deviceId,
    required this.onBack,
    super.key,
  });

  final int machine;
  final String? deviceId;
  final VoidCallback onBack;

  @override
  State<AdminMachineLogScreen> createState() => _AdminMachineLogScreenState();
}

class _AdminMachineLogScreenState extends State<AdminMachineLogScreen> {
  List<StateChange>? _history;
  String? _error;
  bool _started = false;

  static String _stateText(String state) => switch (state) {
    'used' => '건조를 시작했어요',
    'not_used' => '사용 가능 상태가 됐어요',
    'paused' => '일시정지됐어요',
    'completed' => '건조가 끝났어요',
    'stopped' => '건조가 중단됐어요',
    'error' => '오류가 발생했어요',
    'unavailable' => '이용 불가로 설정됐어요',
    _ => '상태를 알 수 없어요',
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final id = widget.deviceId;
    if (id == null) {
      setState(() => _error = '아직 서버에 연결되지 않은 건조기예요.');
      return;
    }
    setState(() => _error = null);
    try {
      final list = await AppScope.of(context).admin.history(id);
      if (mounted) setState(() => _history = list);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned(
            left: 21,
            top: 7,
            child: IconButton(
              tooltip: '뒤로',
              onPressed: widget.onBack,
              icon: const Icon(Icons.chevron_left, size: 31),
            ),
          ),
          const Positioned(right: 22, top: 8, child: JhyWordmark()),
          Positioned(
            left: 24,
            top: 78,
            child: Text(
              'M - ${widget.machine}의 건조 로그',
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -1.2,
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 14,
            top: 149,
            bottom: 0,
            child: history == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _error ?? '불러오는 중이에요…',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _error == null
                                ? context.jhy.subtle
                                : context.jhy.redText,
                          ),
                        ),
                        if (_error != null && widget.deviceId != null)
                          TextButton(
                            key: const Key('adminLogRetry'),
                            onPressed: _load,
                            child: const Text('다시 불러오기'),
                          ),
                      ],
                    ),
                  )
                : history.isEmpty
                ? Center(
                    child: Text(
                      '기록이 아직 없어요.',
                      style: TextStyle(color: context.jhy.subtle),
                    ),
                  )
                : JhyListEntrance(
                    child: ListView.separated(
                      padding: EdgeInsets.only(
                        bottom: jhyNavClearance(context),
                      ),
                      itemCount: history.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 25),
                      itemBuilder: (context, index) {
                        final change = history[index];
                        return JhyEntranceRow(
                          index: index,
                          child: SizedBox(
                            height: 52,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  _stateText(change.state),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                Text(
                                  kstLabel(change.createdAt) +
                                      (change.unavailableReason == null
                                          ? ''
                                          : ' · ${change.unavailableReason}'),
                                  style: TextStyle(
                                    color: context.jhy.subtle,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class AdminMyScreen extends StatelessWidget {
  const AdminMyScreen({
    required this.openDrawer,
    required this.onDeleteNotices,
    required this.onWriteNotice,
    required this.onOpenInquiries,
    required this.onLogout,
    super.key,
  });

  final VoidCallback openDrawer;
  final VoidCallback onDeleteNotices;
  final VoidCallback onWriteNotice;
  final VoidCallback onOpenInquiries;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) => _AdminCanvas(
    child: Stack(
      children: [
        ScreenHeader(openDrawer: openDrawer),
        const Positioned(
          left: 22,
          top: 70,
          child: Text(
            'MY',
            style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
          ),
        ),
        Positioned(
          left: 22,
          top: 136,
          width: 350,
          height: 90,
          child: _AdminProfileCard(
            name: AppScope.of(context).session.user?.name ?? '',
            email: AppScope.of(context).session.user?.email ?? '',
            onProfile: () => Navigator.of(context).push(
              JhyPageRoute<void>(
                context: context,
                builder: (_) =>
                    ProfileEditScreen(userState: AppScope.of(context).state),
              ),
            ),
          ),
        ),
        Positioned(
          left: 22,
          top: 246,
          width: 350,
          height: 198,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: context.jhy.raised,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _AdminMenuRow(label: '공지사항 삭제', onTap: onDeleteNotices),
                _AdminMenuRow(
                  label: '비밀번호 변경',
                  onTap: () => Navigator.of(context).push(
                    JhyPageRoute<void>(
                      context: context,
                      builder: (_) => const PasswordChangeScreen(),
                    ),
                  ),
                ),
                _AdminMenuRow(label: '공지사항 작성', onTap: onWriteNotice),
                _AdminMenuRow(label: '문의사항 내역', onTap: onOpenInquiries),
              ],
            ),
          ),
        ),
        Positioned(
          left: 22,
          top: 489,
          width: 350,
          height: 40,
          child: OutlinedButton(
            key: const Key('adminLogoutButton'),
            onPressed: onLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: context.jhy.redText,
              backgroundColor: const Color(0x1AFF0000),
              side: BorderSide(color: context.jhy.redText),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('로그아웃'),
          ),
        ),
      ],
    ),
  );
}

class _AdminProfileCard extends StatelessWidget {
  const _AdminProfileCard({
    required this.name,
    required this.email,
    required this.onProfile,
  });

  final String name;
  final String email;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.jhy.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        const SizedBox(width: 20),
        CircleAvatar(
          radius: 20,
          backgroundColor: context.jhy.avatarSurface,
          child: Text(
            name.isEmpty ? '' : name.characters.first,
            style: const TextStyle(fontSize: 19),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                email,
                style: TextStyle(color: context.jhy.muted, fontSize: 11.4),
              ),
            ],
          ),
        ),
        SizedBox(
          width: 65,
          height: 24,
          child: FilledButton(
            onPressed: onProfile,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              backgroundColor: context.jhy.emphasis,
              foregroundColor: context.jhy.background,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            child: const Text(
              '프로필 설정',
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 22),
      ],
    ),
  );
}

class _AdminMenuRow extends StatelessWidget {
  const _AdminMenuRow({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: PressableScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
        ),
      ),
    ),
  );
}

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer({
    required this.selected,
    required this.onClose,
    required this.onSelect,
  });

  final int selected;
  final VoidCallback onClose;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) => Material(
    color: context.jhy.background,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 46, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: '메뉴 닫기',
              onPressed: onClose,
              icon: const Icon(Icons.close),
            ),
          ),
          const Text('안녕하세요', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 4),
          const Text(
            '관리자님',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 22),
          Divider(color: context.jhy.authBorder),
          const SizedBox(height: 14),
          _AdminDrawerLink(
            label: '건조기 현황',
            selected: selected == 1,
            onTap: () => onSelect(1),
          ),
          _AdminDrawerLink(
            label: '공지 · 문의 관리',
            selected: selected == 0,
            onTap: () => onSelect(0),
          ),
          _AdminDrawerLink(
            label: '마이페이지',
            selected: selected == 2,
            onTap: () => onSelect(2),
          ),
        ],
      ),
    ),
  );
}

class _AdminDrawerLink extends StatelessWidget {
  const _AdminDrawerLink({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressableScale(
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 17,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            decoration: selected ? TextDecoration.underline : null,
            decorationThickness: 2,
          ),
        ),
      ),
    ),
  );
}

class _AdminCanvas extends StatelessWidget {
  const _AdminCanvas({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ClipRect(
      child: FittedBox(
        alignment: Alignment.topCenter,
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 393,
          height: constraints.maxHeight < 808 ? 808 : constraints.maxHeight,
          child: child,
        ),
      ),
    ),
  );
}

// TODO: 서버 연동 시 통신 실패 응답에서 호출한다.
Future<void> showAdminServerErrorDialog(BuildContext context) =>
    _showAdminErrorDialog(
      context,
      title: '서버와 통신에 실패하였습니다 (201! error)',
      body: '서버와 통신이 불안정 합니다.\n인터넷 통신이 연결됐는 지 확인해 주십시오.',
      buttonLabel: '다시 하기',
      buttonKey: const Key('adminRetryButton'),
    );

// TODO: 서버 연동 시 건조기 조회 404 응답에서 호출하고, 버튼에서 다시 조회한다.
Future<void> showAdminLookupErrorDialog(BuildContext context) =>
    _showAdminErrorDialog(
      context,
      title: '건조기 조회에 실패 하였습니다 (404! error)',
      body: '건조기 조회에 실패 하였습니다.\n다시 한 번 조회해 주십시오.',
      buttonLabel: '조회 하기',
      buttonKey: const Key('adminLookupRetryButton'),
    );

Future<void> _showAdminErrorDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String buttonLabel,
  required Key buttonKey,
}) => showJhyDialog<void>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: .60),
  builder: (dialogContext) => BackdropFilter(
    filter: ImageFilter.blur(sigmaX: 4.5, sigmaY: 4.5),
    child: Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36),
      child: Container(
        height: 250,
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 20),
        decoration: BoxDecoration(
          color: dialogContext.jhy.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: dialogContext.jhy.overlayBorder, width: .7),
        ),
        child: Column(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: dialogContext.jhy.redText,
              size: 39,
            ),
            const SizedBox(height: 15),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dialogContext.jhy.redText,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 13),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dialogContext.jhy.secondaryText,
                fontSize: 13,
                height: 1.7,
              ),
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton(
                key: buttonKey,
                onPressed: () => Navigator.of(dialogContext).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: JhyColors.purple,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(28),
                  ),
                ),
                child: Text(
                  buttonLabel,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  ),
);
