import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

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

/// 서버가 받는 공지 사진 크기 상한(BACKEND notices.MAX_IMAGE_BYTES와 같다).
const kNoticeImageMaxBytes = 3 * 1024 * 1024;

/// 갤러리에서 공지 사진을 고른다. 긴 변 1280px, JPEG 품질 80으로 줄여 올린다.
/// 고르지 않으면 null. 테스트는 이 함수를 바꿔 끼운다.
Future<Uint8List?> Function() pickNoticeImage = () async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: 1280,
    maxHeight: 1280,
    imageQuality: 80,
  );
  return file?.readAsBytes();
};

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.initialIndex = 1,
    this.showErrorOnStart = false,
    this.showLookupErrorOnStart = false,
  });

  final int initialIndex;

  /// 미리보기용: 시작하자마자 서버 통신 실패 안내를 띄운다.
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
  bool _settingsOpen = false;
  bool _deleteMode = false;
  bool _errorShown = false;
  _AdminOverlay? _overlay;
  Inquiry? _activeInquiry;
  DryerRef? _activeMachine;
  final _writeKey = GlobalKey<_AdminWriteScreenState>();

  List<Notice> _notices = const [];
  List<Inquiry> _inquiries = const [];
  bool _loaded = false;
  bool _loading = false;
  String? _loadError;
  AppServices? _services;

  /// 늦게 끝난 이전 조회가 최신 결과를 덮지 않도록 조회마다 올린다.
  int _reloadSeq = 0;
  final Set<String> _deletingNotices = {};
  String? _statusBusyId;

  Future<void> _reload() async {
    final admin = _services!.admin;
    final seq = ++_reloadSeq;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      // 공지와 문의를 동시에 받는다(잠든 서버에서 순서대로 받으면 두 배 걸린다).
      final results = await Future.wait<Object>([
        admin.notices(),
        admin.inquiries(),
      ]);
      if (!mounted || seq != _reloadSeq) return;
      setState(() {
        _notices = results[0] as List<Notice>;
        _inquiries = results[1] as List<Inquiry>;
        _loaded = true;
        final active = _activeInquiry;
        if (active != null) {
          for (final item in _inquiries) {
            if (item.id == active.id) _activeInquiry = item;
          }
        }
      });
    } on ApiException catch (error) {
      if (!mounted || seq != _reloadSeq) return;
      if (_loaded) {
        // 이미 보여 준 목록은 두고, 새로 못 불러온 것만 알린다.
        _toast('목록을 새로 불러오지 못했어요. ${error.message}');
      } else {
        setState(() => _loadError = error.message);
      }
    } finally {
      if (mounted && seq == _reloadSeq) setState(() => _loading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showJhySnackBar(context, SnackBar(content: Text(message)));
  }

  Future<String?> _createNotice(
    String title,
    String body,
    bool pinned,
    Uint8List? image,
  ) async {
    String? imageError;
    try {
      final created = await _services!.admin.createNotice(
        title: title,
        content: body,
        pinned: pinned,
      );
      if (image != null) {
        try {
          await _services!.admin.setNoticeImage(created.id, image);
        } on ApiException catch (error) {
          // 공지는 올라갔다. 사진만 다시 넣을 수 있게 알려 준다.
          imageError = error.message;
        }
      }
    } on ApiException catch (error) {
      if (error.network) {
        // 응답만 늦었을 수 있다. 목록을 다시 받아 중복 게시를 막도록 안내한다.
        unawaited(_reload());
        return '${error.message} 이미 게시됐을 수 있으니 목록을 확인해 주세요.';
      }
      return error.message;
    }
    if (!mounted) return null;
    setState(() {
      _index = 0;
      _noticeTab = 0;
      _overlay = null;
    });
    _toast(
      imageError != null
          ? '공지는 게시했지만 사진을 올리지 못했어요. 공지를 눌러 사진을 다시 넣어 주세요. ($imageError)'
          : pinned
          ? '공지를 게시하고 홈 화면에 고정했어요.'
          : '공지를 게시했어요.',
    );
    unawaited(_reload());
    unawaited(_services!.state.loadHomeNotices());
    return null;
  }

  /// 공지를 홈 화면에 고정하거나 푼다.
  Future<void> _togglePin(Notice notice) async {
    final pinned = !notice.pinned;
    try {
      await _services!.admin.setNoticePinned(notice.id, pinned);
    } on ApiException catch (error) {
      _toast(error.message);
      return;
    }
    _toast(pinned ? '홈 화면에 고정했어요. 새 공지보다 먼저 보여요.' : '홈 고정을 풀었어요.');
    unawaited(_reload());
    unawaited(_services!.state.loadHomeNotices());
  }

  /// 이미 올린 공지에 사진을 넣거나(바꾸거나) 뺀다.
  Future<void> _editNoticeImage(Notice notice) async {
    final admin = _services!.admin;
    try {
      if (notice.imageUrl != null) {
        await admin.deleteNoticeImage(notice.id);
        _toast('공지 사진을 뺐어요.');
      } else {
        final image = await pickNoticeImage();
        if (image == null) return;
        if (image.length > kNoticeImageMaxBytes) {
          _toast('사진이 너무 커요. 3MB 이하 사진을 골라 주세요.');
          return;
        }
        await admin.setNoticeImage(notice.id, image);
        _toast('공지에 사진을 넣었어요.');
      }
    } on ApiException catch (error) {
      _toast(error.message);
      return;
    }
    unawaited(_reload());
    unawaited(_services!.state.loadHomeNotices());
  }

  Future<void> _deleteNotice(Notice notice) async {
    if (_deletingNotices.contains(notice.id)) return;
    final confirmed = await showJhyDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.jhy.surface,
        title: const Text('공지를 삭제할까요?'),
        content: Text('“${notice.title}”\n삭제하면 되돌릴 수 없어요.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('취소'),
          ),
          TextButton(
            key: const Key('adminConfirmDelete'),
            style: TextButton.styleFrom(
              foregroundColor: dialogContext.jhy.redText,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deletingNotices.add(notice.id));
    try {
      await _services!.admin.deleteNotice(notice.id);
      _toast('공지를 삭제했어요.');
    } on ApiException catch (error) {
      _toast(error.status == 404 ? '이미 삭제된 공지예요.' : error.message);
    } finally {
      if (mounted) setState(() => _deletingNotices.remove(notice.id));
    }
    if (mounted) await _reload();
  }

  Future<void> _setInquiryStatus(Inquiry inquiry, String status) async {
    if (inquiry.status == status || _statusBusyId != null) return;
    setState(() => _statusBusyId = inquiry.id);
    try {
      await _services!.admin.setInquiryStatus(inquiry.id, status);
      if (!mounted) return;
      final updated = inquiry.withStatus(status);
      setState(() {
        _inquiries = [
          for (final item in _inquiries) item.id == inquiry.id ? updated : item,
        ];
        // 기다리는 동안 다른 문의를 열었으면 그 화면은 건드리지 않는다.
        if (_activeInquiry?.id == inquiry.id) _activeInquiry = updated;
      });
      _toast("상태를 '${_statusLabel(status)}'으로 바꿨어요.");
    } on ApiException catch (error) {
      _toast(error.message);
    } finally {
      if (mounted) setState(() => _statusBusyId = null);
    }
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

  /// 글쓰기 화면을 떠날 때 작성 중인 내용이 있으면 먼저 묻는다.
  Future<void> _leaveWrite(VoidCallback then, {String? question}) async {
    final writer = _writeKey.currentState;
    final ok = writer == null || await writer.confirmLeave(question: question);
    if (ok && mounted) then();
  }

  void _applySelect(int index) => setState(() {
    _index = index;
    _overlay = null;
    _settingsOpen = false;
    if (index != 0) _deleteMode = false;
  });

  void _select(int index) {
    if (_overlay == _AdminOverlay.write) {
      _leaveWrite(() => _applySelect(index));
    } else {
      _applySelect(index);
    }
  }

  void _openSettings() => setState(() => _settingsOpen = true);

  void _closeSettings() => setState(() => _settingsOpen = false);

  void _showWrite() => setState(() {
    _settingsOpen = false;
    _overlay = _AdminOverlay.write;
  });

  void _showInquiry(Inquiry inquiry) => setState(() {
    _activeInquiry = inquiry;
    _overlay = _AdminOverlay.inquiryDetail;
  });

  void _showLog(DryerRef machine) => setState(() {
    _activeMachine = machine;
    _overlay = _AdminOverlay.machineLog;
  });

  void _closeOverlay() => setState(() => _overlay = null);

  /// 첫 화면(건조기 현황)에서 아무것도 열려 있지 않을 때만 앱을 닫는다.
  bool get _canPop =>
      !_settingsOpen && _overlay == null && !_deleteMode && _index == 1;

  void _handleBack() {
    if (_settingsOpen) {
      _closeSettings();
    } else if (_overlay == _AdminOverlay.write) {
      _leaveWrite(_closeOverlay);
    } else if (_overlay != null) {
      _closeOverlay();
    } else if (_deleteMode) {
      setState(() => _deleteMode = false);
    } else if (_index != 1) {
      _select(1);
    }
  }

  Widget? _buildOverlay() {
    if (_settingsOpen) {
      return SettingsScreen(
        openDrawer: _closeSettings,
        userState: _services!.state,
        adminMode: true,
        onSelectTab: _select,
      );
    }
    if (_overlay == _AdminOverlay.write) {
      return AdminWriteScreen(
        key: _writeKey,
        onBack: () => _leaveWrite(_closeOverlay),
        onOpenInquiries: () => setState(() {
          _index = 0;
          _noticeTab = 1;
          _overlay = null;
        }),
        onSubmit: _createNotice,
      );
    }
    if (_overlay == _AdminOverlay.inquiryDetail && _activeInquiry != null) {
      final inquiry = _activeInquiry!;
      return AdminInquiryDetailScreen(
        inquiry: inquiry,
        busy: _statusBusyId == inquiry.id,
        onBack: _closeOverlay,
        onStatus: (status) => _setInquiryStatus(inquiry, status),
      );
    }
    if (_overlay == _AdminOverlay.machineLog) {
      return AdminMachineLogScreen(
        machine: _activeMachine!.number,
        deviceId: _services != null
            ? _services!.state.deviceIdOf(_activeMachine!)
            : deviceIdFor(_activeMachine!),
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
        deleting: _deletingNotices,
        onTabChanged: (value) => setState(() {
          _noticeTab = value;
          _deleteMode = false;
        }),
        onWrite: _showWrite,
        onInquiry: _showInquiry,
        onDelete: _deleteNotice,
        onTogglePin: _togglePin,
        onEditImage: _editNoticeImage,
        openDrawer: _openSettings,
      ),
      HomeScreen(
        openDrawer: _openSettings,
        adminMode: true,
        userState: _services?.state,
        onOpenLog: _showLog,
      ),
      AdminMyScreen(
        openDrawer: _openSettings,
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
  Widget build(BuildContext context) {
    final overlay = _buildOverlay();
    // 글쓰기·설정 화면에서는 하단 메뉴를 숨긴다(키보드 위로 떠올라 입력칸을 가리지 않게).
    final showNav = !_settingsOpen && _overlay != _AdminOverlay.write;
    return PopScope(
      canPop: _canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            // 폰 폭 전체를 쓴다. 태블릿처럼 아주 넓으면 가운데에 폰 폭만큼만 쓴다.
            // 실제 폰은 시스템 상태 표시줄 높이만큼, 상태 표시줄이 없는 미리보기·테스트는 44만큼 비운다.
            final systemTop = MediaQuery.viewPaddingOf(context).top;
            final statusBar = systemTop > 0 ? systemTop : 44.0;
            final canvasWidth = constraints.maxWidth.clamp(
              0.0,
              DesignCanvas.width * DesignCanvas.maxScale,
            );
            return Center(
              child: SizedBox(
                width: canvasWidth,
                height: constraints.maxHeight,
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: statusBar,
                      child: const FigmaStatusBar(),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      top: statusBar,
                      bottom: 0,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Offstage(
                            offstage: overlay != null,
                            child: _buildTabs(),
                          ),
                          ?overlay,
                        ],
                      ),
                    ),
                    if (showNav)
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
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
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
    this.deleting = const {},
    this.openDrawer,
    this.onTogglePin,
    this.onEditImage,
    super.key,
  });

  /// 공지를 홈 화면에 고정하거나 푼다(공지를 눌러 연 창에서).
  final ValueChanged<Notice>? onTogglePin;

  /// 공지 사진을 넣거나 뺀다(공지를 눌러 연 창에서).
  final ValueChanged<Notice>? onEditImage;

  /// 왼쪽 위 설정 버튼(없으면 숨김).
  final VoidCallback? openDrawer;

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

  /// 삭제 요청 중인 공지 id(휴지통 대신 진행 표시).
  final Set<String> deleting;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Stack(
      children: [
        if (openDrawer != null)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: ScreenHeader(openDrawer: openDrawer!),
          )
        else
          const Positioned(right: 22, top: 8, child: JhyWordmark()),
        // 탭과 '글 작성'을 한 줄에 두어 좁은 화면에서도 겹치지 않게 한다.
        Positioned(
          left: 20,
          right: 20,
          top: 62,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: _AdminTab(
                        label: '공지사항',
                        selected: tab == 0,
                        onTap: () => onTabChanged(0),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: _AdminTab(
                        label: '문의사항',
                        selected: tab == 1,
                        onTap: () => onTabChanged(1),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _AdminPillButton(
                key: const Key('adminWriteButton'),
                label: '글 작성',
                onPressed: onWrite,
              ),
            ],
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
                        keepWords(error!),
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
                                    deleting: deleting.contains(notice.id),
                                    onDelete: () => onDelete(notice),
                                    onTogglePin: onTogglePin == null
                                        ? null
                                        : () => onTogglePin!(notice),
                                    onEditImage: onEditImage == null
                                        ? null
                                        : () => onEditImage!(notice),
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
            top: 113,
            child: Text(
              keepWords('삭제할 공지의 휴지통 버튼을 눌러주세요.'),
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
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    child: _AdminTabStatic(label: label, selected: selected),
  );
}

class _AdminNoticeRow extends StatelessWidget {
  const _AdminNoticeRow({
    required this.notice,
    required this.deleteMode,
    required this.onDelete,
    this.deleting = false,
    this.onTogglePin,
    this.onEditImage,
  });

  final Notice notice;
  final bool deleteMode;
  final bool deleting;
  final VoidCallback onDelete;
  final VoidCallback? onTogglePin;
  final VoidCallback? onEditImage;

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
                content: SingleChildScrollView(
                  child: NoticeBody(
                    content: notice.content,
                    imageUrl: notice.imageUrl,
                  ),
                ),
                actions: [
                  if (onEditImage != null)
                    TextButton(
                      key: const Key('adminEditNoticeImage'),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        onEditImage!();
                      },
                      child: Text(notice.imageUrl == null ? '사진 넣기' : '사진 빼기'),
                    ),
                  if (onTogglePin != null)
                    TextButton(
                      key: const Key('adminTogglePin'),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        onTogglePin!();
                      },
                      child: Text(notice.pinned ? '홈 고정 풀기' : '홈에 고정하기'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('확인'),
                  ),
                ],
              ),
            ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    notice.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            if (notice.imageUrl != null)
              Padding(
                padding: const EdgeInsets.only(left: 10, right: 4),
                child: NoticeImage(
                  url: notice.imageUrl!,
                  width: 40,
                  height: 40,
                  radius: 4,
                ),
              ),
            if (deleteMode)
              deleting
                  ? const SizedBox.square(
                      dimension: 48,
                      child: Padding(
                        padding: EdgeInsets.all(14),
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      key: Key('deleteNotice${notice.id}'),
                      tooltip: '공지 삭제',
                      onPressed: onDelete,
                      icon: Icon(
                        Icons.delete_outline,
                        color: context.jhy.redText,
                      ),
                    )
            else
              Icon(Icons.chevron_right, color: context.jhy.subtle),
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
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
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
                    '${inquiry.reporter?.name ?? '알 수 없음'}님 · ${kstLabel(inquiry.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.jhy.subtle, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _InquiryStatusPill(status: inquiry.status),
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

  /// 게시. [image]는 고른 사진(없으면 null). 실패하면 보여 줄 문구를 돌려준다.
  final Future<String?> Function(
    String title,
    String body,
    bool pinned,
    Uint8List? image,
  )
  onSubmit;
  final VoidCallback onOpenInquiries;

  @override
  State<AdminWriteScreen> createState() => _AdminWriteScreenState();
}

class _AdminWriteScreenState extends State<AdminWriteScreen> {
  // 서버 검증(Schemas/application.py)과 같은 길이 제한.
  static const _titleMax = 200;
  static const _bodyMax = 10000;

  final _title = TextEditingController();
  final _body = TextEditingController();

  /// 홈 화면에 고정할지. 새 공지는 기본으로 고정한다(체크를 풀면 목록에만 올라간다).
  bool _pinned = true;
  bool _busy = false;

  /// 고른 공지 사진(선택).
  Uint8List? _image;

  Future<void> _pickImage() async {
    final Uint8List? image;
    try {
      image = await pickNoticeImage();
    } on Exception {
      if (mounted) {
        showJhySnackBar(
          context,
          const SnackBar(content: Text('사진을 불러오지 못했어요. 다시 골라 주세요.')),
        );
      }
      return;
    }
    if (image == null || !mounted) return;
    if (image.length > kNoticeImageMaxBytes) {
      showJhySnackBar(
        context,
        const SnackBar(content: Text('사진이 너무 커요. 3MB 이하 사진을 골라 주세요.')),
      );
      return;
    }
    setState(() => _image = image);
  }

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
      _image != null;

  /// 작성 중인 글이 있으면 떠나도 되는지 묻는다. 떠나도 되면 true.
  Future<bool> confirmLeave({String? question}) async {
    if (!_hasDraft) return true;
    final leave = await showJhyDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.jhy.surface,
        title: const Text('작성 중인 글이 사라져요'),
        content: Text(keepWords(question ?? '작성을 그만둘까요?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('계속 작성'),
          ),
          TextButton(
            key: const Key('adminLeaveWrite'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('나가기'),
          ),
        ],
      ),
    );
    return leave == true && mounted;
  }

  Future<void> _openInquiries() async {
    if (await confirmLeave(question: '문의사항으로 이동할까요?')) {
      widget.onOpenInquiries();
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_canSubmit) {
      showJhySnackBar(
        context,
        const SnackBar(content: Text('제목과 본문을 모두 입력해 주세요.')),
      );
      return;
    }
    setState(() => _busy = true);
    String? error;
    try {
      error = await widget.onSubmit(
        _title.text.trim(),
        _body.text.trim(),
        _pinned,
        _image,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (error != null && mounted) {
      showJhySnackBar(context, SnackBar(content: Text(error)));
    }
  }

  // 고정 캔버스(_AdminCanvas)를 쓰지 않는다. 키보드가 올라오면 화면 전체가
  // 작게 줄어들던 문제를 피하고, 본문 칸만 남은 높이에 맞춰 줄어들게 한다.
  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          keyboardOpen ? 12 : jhyFooterHeight(context) + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 56,
              child: Row(
                children: [
                  TextButton.icon(
                    key: const Key('adminWriteBack'),
                    onPressed: widget.onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: context.jhy.emphasis,
                      padding: const EdgeInsets.only(right: 12),
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.chevron_left, size: 31),
                    label: const Text(
                      '글쓰기',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const JhyWordmark(),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Flexible(
                        child: _AdminTabStatic(label: '공지사항', selected: true),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: _AdminTab(
                          label: '문의사항',
                          selected: false,
                          onTap: _openInquiries,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                // 목록 화면의 '글 작성'(쓰기 화면 열기)과 헷갈리지 않게 '게시하기'로 쓰고,
                // 제목과 본문이 다 차기 전에는 흐리게 둔다.
                _AdminPillButton(
                  key: const Key('adminSubmitNotice'),
                  label: '게시하기',
                  busy: _busy,
                  onPressed: _canSubmit && !_busy ? _submit : null,
                ),
              ],
            ),
            const SizedBox(height: 22),
            TextField(
              key: const Key('adminNoticeTitle'),
              controller: _title,
              textInputAction: TextInputAction.next,
              inputFormatters: [LengthLimitingTextInputFormatter(_titleMax)],
              style: const TextStyle(fontSize: 16),
              decoration: _adminInputDecoration(context, '제목'),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _PinCheck(
                    value: _pinned,
                    onChanged: (value) => setState(() => _pinned = value),
                  ),
                ),
                TextButton.icon(
                  key: const Key('adminNoticeAddImage'),
                  onPressed: _busy ? null : _pickImage,
                  style: TextButton.styleFrom(
                    foregroundColor: JhyColors.purple,
                  ),
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 20,
                  ),
                  label: Text(_image == null ? '사진 추가' : '사진 바꾸기'),
                ),
              ],
            ),
            if (_image != null)
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 4),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.memory(
                        _image!,
                        key: const Key('adminNoticeImagePreview'),
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        cacheWidth: 192,
                        errorBuilder: (_, _, _) => const SizedBox.square(
                          dimension: 64,
                          child: Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '사진 1장 · ${(_image!.length / 1024).ceil()}KB',
                        style: TextStyle(
                          color: context.jhy.secondaryText,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('adminNoticeRemoveImage'),
                      tooltip: '사진 빼기',
                      onPressed: _busy
                          ? null
                          : () => setState(() => _image = null),
                      icon: Icon(Icons.close, color: context.jhy.subtle),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: TextField(
                key: const Key('adminNoticeBody'),
                controller: _body,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                inputFormatters: [LengthLimitingTextInputFormatter(_bodyMax)],
                style: const TextStyle(fontSize: 16, height: 1.45),
                decoration: _adminInputDecoration(context, '본문'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 관리자 화면 오른쪽 위의 보라색 알약 버튼('글 작성', '게시하기').
/// 디자인(78×29)보다 키워 손가락으로 누르기 쉽게 했다.
class _AdminPillButton extends StatelessWidget {
  const _AdminPillButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) => PressableScale(
    enabled: onPressed != null,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(92, 40),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        backgroundColor: JhyColors.purple,
        foregroundColor: Colors.white,
        disabledBackgroundColor: JhyColors.purple.withValues(alpha: .35),
        disabledForegroundColor: Colors.white.withValues(alpha: .7),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: busy
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(
              label,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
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
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOutCubic,
    constraints: const BoxConstraints(maxWidth: 120, minHeight: 46),
    alignment: Alignment.topCenter,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(
          color: selected ? context.jhy.emphasis : Colors.transparent,
          width: 2,
        ),
      ),
    ),
    // 큰 글자 설정에서도 줄바꿈 없이 칸 안에 들어가게 줄인다.
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        // DefaultTextStyle을 통째로 바꾸므로 앱 글꼴을 직접 적는다.
        style: TextStyle(
          fontFamily: 'Pretendard',
          color: selected ? context.jhy.emphasis : context.jhy.adminTabMuted,
          fontSize: 24,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          letterSpacing: -.8,
        ),
        child: Text(label, maxLines: 1),
      ),
    ),
  );
}

/// 문의 처리 상태 표시(목록 오른쪽).
class _InquiryStatusPill extends StatelessWidget {
  const _InquiryStatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'resolved' => context.jhy.greenText,
      'reviewing' => context.jhy.cyanText,
      _ => context.jhy.redText,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        border: Border.all(color: color.withValues(alpha: .7)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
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
    this.busy = false,
    super.key,
  });

  final Inquiry inquiry;

  /// 상태 변경 요청 중(칩을 잠근다).
  final bool busy;
  final VoidCallback onBack;
  final ValueChanged<String> onStatus;

  @override
  Widget build(BuildContext context) => Padding(
    // 아래 메뉴에 가리지 않게 메뉴 높이만큼 비운다. 내용이 길면 본문 칸 안에서 스크롤된다.
    padding: EdgeInsets.fromLTRB(18, 6, 14, jhyNavClearance(context)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            TextButton.icon(
              onPressed: onBack,
              style: TextButton.styleFrom(
                foregroundColor: context.jhy.emphasis,
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.chevron_left, size: 31),
              label: const Text(
                '문의사항',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: JhyWordmark(),
            ),
          ],
        ),
        const SizedBox(height: 30),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 52),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(color: context.jhy.adminBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              keepWords(inquiry.title),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(height: 17),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Container(
              width: double.infinity,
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
                      keepWords(inquiry.content),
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
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final status in const ['unread', 'reviewing', 'resolved'])
                ChoiceChip(
                  key: Key('inquiryStatus_$status'),
                  label: Text(_statusLabel(status)),
                  selected: inquiry.status == status,
                  // 이미 고른 칩을 다시 누르거나 요청 중이면 아무것도 하지 않는다.
                  onSelected: busy || inquiry.status == status
                      ? null
                      : (_) => onStatus(status),
                ),
              if (busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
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
            right: 24,
            top: 78,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'M - ${widget.machine}의 건조 로그',
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1.2,
                ),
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
                          keepWords(_error ?? '불러오는 중이에요…'),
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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ScreenHeader(openDrawer: openDrawer),
      Expanded(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(22, 21, 22, jhyNavClearance(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'MY',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 90,
                child: _AdminProfileCard(
                  name: AppScope.of(context).session.user?.name ?? '',
                  email: AppScope.of(context).session.user?.email ?? '',
                  onProfile: () => Navigator.of(context).push(
                    JhyPageRoute<void>(
                      context: context,
                      builder: (_) => ProfileEditScreen(
                        userState: AppScope.of(context).state,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  color: context.jhy.raised,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    _AdminMenuRow(label: '공지사항 작성', onTap: onWriteNotice),
                    _AdminMenuRow(label: '공지사항 삭제', onTap: onDeleteNotices),
                    _AdminMenuRow(label: '문의사항 내역', onTap: onOpenInquiries),
                    _AdminMenuRow(
                      label: '비밀번호 변경',
                      onTap: () => Navigator.of(context).push(
                        JhyPageRoute<void>(
                          context: context,
                          builder: (_) => const PasswordChangeScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 45),
              SizedBox(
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
        ),
      ),
    ],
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
          width: 84,
          height: 34,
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
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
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
  // 한 줄 높이를 정해 두어(예전 고정 상자 198 ÷ 4) 스크롤 안에서도 그대로 쌓인다.
  Widget build(BuildContext context) => SizedBox(
    height: 46.5,
    child: PressableScale(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: context.jhy.muted,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

// 지금은 미리보기 플래그(showErrorOnStart)에서만 띄운다. 실제 통신 실패는
// 목록 화면의 오류 문구와 '다시 불러오기'로 보여 준다. 버튼은 창을 닫기만 한다.
Future<void> showAdminServerErrorDialog(BuildContext context) =>
    _showAdminErrorDialog(
      context,
      title: '서버와 통신하지 못했어요',
      body: '서버 연결이 불안정해요.\n인터넷 연결을 확인해 주세요.',
      buttonLabel: '확인',
      buttonKey: const Key('adminRetryButton'),
    );

// 지금은 미리보기 플래그(showLookupErrorOnStart)에서만 띄운다. 실제 건조 로그
// 404는 로그 화면의 오류 문구와 '다시 불러오기'로 보여 준다.
Future<void> showAdminLookupErrorDialog(BuildContext context) =>
    _showAdminErrorDialog(
      context,
      title: '건조기를 찾지 못했어요 (404)',
      body: '건조기 조회에 실패했어요.\n잠시 후 다시 조회해 주세요.',
      buttonLabel: '확인',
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
        constraints: const BoxConstraints(minHeight: 250),
        padding: const EdgeInsets.fromLTRB(18, 28, 18, 20),
        decoration: BoxDecoration(
          color: dialogContext.jhy.surface,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: dialogContext.jhy.overlayBorder, width: .7),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: dialogContext.jhy.redText,
              size: 39,
            ),
            const SizedBox(height: 15),
            Text(
              keepWords(title),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dialogContext.jhy.redText,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 13),
            Text(
              keepWords(body),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: dialogContext.jhy.secondaryText,
                fontSize: 13,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 24),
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

/// 공지 작성 화면의 '홈 화면에 고정' 체크. 처음부터 켜져 있다.
class _PinCheck extends StatelessWidget {
  const _PinCheck({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    label: '홈 화면에 고정',
    excludeSemantics: true,
    child: InkWell(
      key: const Key('adminNoticePinned'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: value ? JhyColors.purple : Colors.transparent,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: value ? JhyColors.purple : context.jhy.muted,
                  width: 1.6,
                ),
              ),
              child: value
                  ? const Icon(Icons.check, size: 15, color: Colors.white)
                  : null,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '홈 화면에 고정',
                style: TextStyle(
                  color: value ? context.jhy.text : context.jhy.secondaryText,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
