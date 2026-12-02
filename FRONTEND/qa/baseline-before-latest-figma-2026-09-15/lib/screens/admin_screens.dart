import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'auth_screens.dart';
import 'home_screen.dart';
import 'main_shell.dart';
import 'my_screens.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    this.initialIndex = 1,
    this.showErrorOnStart = false,
  });

  final int initialIndex;
  final bool showErrorOnStart;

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
  AdminInquiry? _activeInquiry;
  int _activeMachine = 8;

  final List<AdminNotice> _notices = [
    const AdminNotice(
      title: '세탁기 사용 관련 공지',
      body: '세탁이 끝난 뒤에는 다음 사용자를 위해 세탁물을 빠르게 회수해 주세요.',
      author: '황지후님',
      date: '26.08.30',
      views: 13,
      hasImage: true,
    ),
    const AdminNotice(
      title: '세탁기 사용 관련 공지',
      body: '건조기 이용 전 주머니 속 물건을 확인해 주세요.',
      author: '황지후님',
      date: '26.08.30',
      views: 13,
      hasImage: true,
    ),
    const AdminNotice(
      title: '세탁기 사용 관련 공지',
      body: '필터 청소 후 건조기를 사용해 주세요.',
      author: '황지후님',
      date: '26.08.30',
      views: 13,
      hasImage: true,
    ),
    const AdminNotice(
      title: '세탁기 사용 관련 공지',
      body: '분실물은 기숙사 사감실에 맡겨 주세요.',
      author: '황지후님',
      date: '26.08.30',
      views: 13,
      hasImage: true,
    ),
    const AdminNotice(
      title: '세탁기 사용 관련 공지',
      body: '건조기 문을 끝까지 닫은 후 시작해 주세요.',
      author: '황지후님',
      date: '26.08.30',
      views: 13,
      hasImage: true,
    ),
  ];

  static const _inquiries = [
    AdminInquiry(
      title: '먼저 알림 했는 데 뺏겼어요',
      author: '황지후님',
      date: '26.08.30',
      time: '01:04 (am)',
      body: '먼저 완료 알림을 신청했는데 다른 사용자가 세탁물을 꺼냈어요. 확인 부탁드립니다.',
    ),
    AdminInquiry(
      title: '딸기가 직장을 잃으면? 딸기 시럽',
      author: '유예선님',
      date: '26.08.31',
      time: '02:04 (pm)',
      body:
          '딸기 시럽은 개발 직장을 잃으면 고3 유예선 222기\n저 취직하고 싶어요 취직하고 싶어요 취직하고 싶어요\n취직하고 싶어요 취직하고 싶어요\n네오위즈 갈래 네오위즈 갈래 네오위즈 갈래',
      showNeowiz: true,
    ),
    AdminInquiry(
      title: '건조기가 고장 났어요',
      author: '김승수님',
      date: '26.09.01',
      time: '08:29 (pm)',
      body: '건조기에서 이상한 소리가 나고 작동이 멈췄습니다. 점검 부탁드립니다.',
    ),
    AdminInquiry(
      title: '그라가스 민건이',
      author: '이수영님',
      date: '26.09.01',
      time: '01:29 (am)',
      body: '세탁실 이용과 관련하여 문의드립니다.',
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.showErrorOnStart && !_errorShown) {
      _errorShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showAdminServerErrorDialog(context);
      });
    }
  }

  void _select(int index) => setState(() {
    _index = index;
    _overlay = null;
    _drawerOpen = false;
    if (index != 0) _deleteMode = false;
  });

  void _showWrite() => setState(() => _overlay = _AdminOverlay.write);

  void _showInquiry(AdminInquiry inquiry) => setState(() {
    _activeInquiry = inquiry;
    _overlay = _AdminOverlay.inquiryDetail;
  });

  void _showLog(int machine) => setState(() {
    _activeMachine = machine;
    _overlay = _AdminOverlay.machineLog;
  });

  void _closeOverlay() => setState(() => _overlay = null);

  Widget _buildPage() {
    if (_overlay == _AdminOverlay.write) {
      return AdminWriteScreen(
        onBack: _closeOverlay,
        onSubmit: (notice) {
          setState(() {
            _notices.insert(0, notice);
            _index = 0;
            _noticeTab = 0;
            _overlay = null;
          });
        },
      );
    }
    if (_overlay == _AdminOverlay.inquiryDetail && _activeInquiry != null) {
      return AdminInquiryDetailScreen(
        inquiry: _activeInquiry!,
        onBack: _closeOverlay,
      );
    }
    if (_overlay == _AdminOverlay.machineLog) {
      return AdminMachineLogScreen(
        machine: _activeMachine,
        onBack: _closeOverlay,
      );
    }

    return IndexedStack(
      index: _index,
      children: [
        AdminNoticeScreen(
          notices: _notices,
          inquiries: _inquiries,
          tab: _noticeTab,
          deleteMode: _deleteMode,
          onTabChanged: (value) => setState(() {
            _noticeTab = value;
            _deleteMode = false;
          }),
          onWrite: _showWrite,
          onInquiry: _showInquiry,
          onDelete: (notice) => setState(() => _notices.remove(notice)),
        ),
        HomeScreen(
          openDrawer: () => setState(() => _drawerOpen = true),
          adminMode: true,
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
          onLogout: () => Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            (_) => false,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, constraints) {
        final canvasWidth = constraints.maxWidth.clamp(0.0, 393.0);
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
                  child: _buildPage(),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 32,
                  child: Center(
                    child: JhyBottomNav(index: _index, onSelect: _select),
                  ),
                ),
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 32,
                  child: FigmaHomeIndicator(),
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

class AdminNotice {
  const AdminNotice({
    required this.title,
    required this.body,
    required this.author,
    required this.date,
    required this.views,
    required this.hasImage,
  });

  final String title;
  final String body;
  final String author;
  final String date;
  final int views;
  final bool hasImage;
}

class AdminInquiry {
  const AdminInquiry({
    required this.title,
    required this.author,
    required this.date,
    required this.time,
    required this.body,
    this.showNeowiz = false,
  });

  final String title;
  final String author;
  final String date;
  final String time;
  final String body;
  final bool showNeowiz;
}

class AdminNoticeScreen extends StatelessWidget {
  const AdminNoticeScreen({
    required this.notices,
    required this.inquiries,
    required this.tab,
    required this.deleteMode,
    required this.onTabChanged,
    required this.onWrite,
    required this.onInquiry,
    required this.onDelete,
    super.key,
  });

  final List<AdminNotice> notices;
  final List<AdminInquiry> inquiries;
  final int tab;
  final bool deleteMode;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onWrite;
  final ValueChanged<AdminInquiry> onInquiry;
  final ValueChanged<AdminNotice> onDelete;

  @override
  Widget build(BuildContext context) => _AdminCanvas(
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
          child: FilledButton(
            key: const Key('adminWriteButton'),
            onPressed: onWrite,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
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
        Positioned(
          left: 20,
          right: 20,
          top: 137,
          bottom: 124,
          child: tab == 0
              ? ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: notices.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 22),
                  itemBuilder: (context, index) {
                    final notice = notices[index];
                    return _AdminNoticeRow(
                      notice: notice,
                      deleteMode: deleteMode,
                      onDelete: () => onDelete(notice),
                    );
                  },
                )
              : ListView.separated(
                  padding: EdgeInsets.zero,
                  itemCount: inquiries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 22),
                  itemBuilder: (context, index) => _AdminInquiryRow(
                    inquiry: inquiries[index],
                    onTap: () => onInquiry(inquiries[index]),
                  ),
                ),
        ),
        if (deleteMode)
          const Positioned(
            left: 20,
            top: 112,
            child: Text(
              '삭제할 공지의 휴지통 버튼을 눌러주세요.',
              style: TextStyle(color: JhyColors.red, fontSize: 11),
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
            color: selected ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : const Color(0xFF3B3B3B),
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

  final AdminNotice notice;
  final bool deleteMode;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: deleteMode
        ? null
        : () => showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: JhyColors.raised,
              title: Text(notice.title),
              content: Text(notice.body),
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
                  '${notice.author} ${notice.date}   조회 ${notice.views}',
                  style: const TextStyle(
                    color: Color(0xFF808080),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (deleteMode)
            IconButton(
              key: Key('deleteNotice${notice.hashCode}'),
              tooltip: '공지 삭제',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, color: JhyColors.red),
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
  );
}

class _AdminInquiryRow extends StatelessWidget {
  const _AdminInquiryRow({required this.inquiry, required this.onTap});

  final AdminInquiry inquiry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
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
                  '${inquiry.author} ${inquiry.date}  ${inquiry.time}',
                  style: const TextStyle(
                    color: Color(0xFF808080),
                    fontSize: 12,
                  ),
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
  );
}

class AdminWriteScreen extends StatefulWidget {
  const AdminWriteScreen({
    required this.onBack,
    required this.onSubmit,
    super.key,
  });

  final VoidCallback onBack;
  final ValueChanged<AdminNotice> onSubmit;

  @override
  State<AdminWriteScreen> createState() => _AdminWriteScreenState();
}

class _AdminWriteScreenState extends State<AdminWriteScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  bool _attached = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _submit() {
    if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('제목과 본문을 모두 입력해 주세요.')));
      return;
    }
    widget.onSubmit(
      AdminNotice(
        title: _title.text.trim(),
        body: _body.text.trim(),
        author: 'admin',
        date: '26.09.14',
        views: 0,
        hasImage: _attached,
      ),
    );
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
              foregroundColor: Colors.white,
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
        const Positioned(
          left: 31,
          top: 67,
          child: Row(
            children: [
              _AdminTabStatic(label: '공지 사항', selected: true),
              SizedBox(width: 17),
              _AdminTabStatic(label: '문의 사항', selected: false),
            ],
          ),
        ),
        Positioned(
          right: 22,
          top: 68,
          width: 78,
          height: 29,
          child: FilledButton(
            key: const Key('adminSubmitNotice'),
            onPressed: _submit,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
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
        Positioned(
          left: 32,
          right: 32,
          top: 137,
          height: 50,
          child: TextField(
            key: const Key('adminNoticeTitle'),
            controller: _title,
            style: const TextStyle(fontSize: 16),
            decoration: _adminInputDecoration('제목'),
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
            decoration: _adminInputDecoration('본문'),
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
              color: _attached ? JhyColors.purple : Colors.white,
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

InputDecoration _adminInputDecoration(String hint) => InputDecoration(
  hintText: hint,
  hintStyle: const TextStyle(color: Color(0xFF8E8E93), fontSize: 16),
  filled: true,
  fillColor: Colors.black,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  enabledBorder: OutlineInputBorder(
    borderSide: const BorderSide(color: Color(0xFF9A9A9A)),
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
          color: selected ? Colors.white : Colors.transparent,
          width: 2,
        ),
      ),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: selected ? Colors.white : const Color(0xFF3B3B3B),
        fontSize: 24,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    ),
  );
}

class AdminInquiryDetailScreen extends StatelessWidget {
  const AdminInquiryDetailScreen({
    required this.inquiry,
    required this.onBack,
    super.key,
  });

  final AdminInquiry inquiry;
  final VoidCallback onBack;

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
              foregroundColor: Colors.white,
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
              border: Border.all(color: const Color(0xFF9A9A9A)),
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
          height: 392,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xFF9A9A9A)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inquiry.body,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (inquiry.showNeowiz) ...[
                  const SizedBox(height: 31),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      color: Colors.white,
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE31837),
                              shape: BoxShape.circle,
                            ),
                            child: const Text(
                              '✣',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'NEOWIZ',
                            style: TextStyle(
                              color: Color(0xFF777777),
                              fontSize: 32,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 2.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class AdminMachineLogScreen extends StatelessWidget {
  const AdminMachineLogScreen({
    required this.machine,
    required this.onBack,
    super.key,
  });

  final int machine;
  final VoidCallback onBack;

  static const _users = ['황지후', '유예선', '김예준', '김예준', '김예준', '김예준', '김예준'];

  @override
  Widget build(BuildContext context) => _AdminCanvas(
    child: Stack(
      children: [
        Positioned(
          left: 21,
          top: 7,
          child: IconButton(
            tooltip: '뒤로',
            onPressed: onBack,
            icon: const Icon(Icons.chevron_left, size: 31),
          ),
        ),
        const Positioned(right: 22, top: 8, child: JhyWordmark()),
        Positioned(
          left: 24,
          top: 78,
          child: Text(
            'M - $machine의 건조 로그',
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
          bottom: 124,
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: _users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 25),
            itemBuilder: (context, index) => SizedBox(
              height: 52,
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${_users[index]} 님이 건조기를 사용하셨습니다',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          index == 0
                              ? '26.08.30  12:44 (pm)'
                              : index == 1
                              ? '26.08.30  08:56 (pm)'
                              : '26.08.29  07:21 (am)',
                          style: const TextStyle(
                            color: Color(0xFF808080),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ClipOval(
                    child: Image.asset(
                      'assets/figma/notice_thumb.png',
                      width: 47,
                      height: 47,
                      fit: BoxFit.cover,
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
            onProfile: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ProfileEditScreen(),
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
              color: JhyColors.raised,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _AdminMenuRow(label: '공지사항 삭제', onTap: onDeleteNotices),
                _AdminMenuRow(
                  label: '비밀번호 변경',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ForgotPasswordScreen(),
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
              foregroundColor: JhyColors.red,
              backgroundColor: const Color(0x1AFF0000),
              side: const BorderSide(color: JhyColors.red),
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
  const _AdminProfileCard({required this.onProfile});

  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: JhyColors.raised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      children: [
        const SizedBox(width: 20),
        const CircleAvatar(
          radius: 20,
          backgroundColor: Color(0xFF2B3038),
          child: Text('황', style: TextStyle(fontSize: 19)),
        ),
        const SizedBox(width: 20),
        const Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'admin',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              SizedBox(height: 7),
              Text(
                '20261416@dsm.hs.kr',
                style: TextStyle(color: Color(0xFF8E8E93), fontSize: 11.4),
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
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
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
    color: Colors.black,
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
          const Divider(color: Color(0xFF4C4C4C)),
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
  Widget build(BuildContext context) => InkWell(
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

Future<void> showAdminServerErrorDialog(BuildContext context) =>
    showDialog<void>(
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
              color: const Color(0xFF171717),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: const Color(0xFF666666), width: .7),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: JhyColors.red,
                  size: 39,
                ),
                const SizedBox(height: 15),
                const Text(
                  '서버와 통신에 실패하였습니다 (201: error)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: JhyColors.red,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  '서버와 통신이 불안정 합니다.\n인터넷 통신이 연결됐는 지 확인해 주십시오.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xFFB2B2B2),
                    fontSize: 13,
                    height: 1.7,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton(
                    key: const Key('adminRetryButton'),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: JhyColors.purple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    child: const Text(
                      '다시 하기',
                      style: TextStyle(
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
