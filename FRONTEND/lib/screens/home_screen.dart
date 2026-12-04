import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_theme.dart';
import '../core/api_client.dart';
import '../core/app_services.dart';
import '../core/layout.dart';
import '../core/live_app_state.dart';
import '../core/models.dart';
import '../core/time.dart';
import '../widgets.dart';
import 'main_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.openDrawer,
    super.key,
    this.adminMode = false,
    this.onOpenLog,
    this.userState,
    this.focusRequest,
    this.reserveBottomNav = false,
    this.gender,
  });

  final VoidCallback openDrawer;

  /// 사용자 성별. 남자면 남자 세탁실 1·2만, 여자면 여자 세탁실만 보여 준다.
  /// null(관리자, 성별을 아직 안 정한 계정)이면 세탁실을 모두 보여 준다.
  final Gender? gender;
  final bool adminMode;
  final ValueChanged<DryerRef>? onOpenLog;
  final LiveAppState? userState;
  final ValueNotifier<DryerRef?>? focusRequest;
  final bool reserveBottomNav;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// 실제 세탁실 번호(0·1 남자, 2 여자). 페이지 번호와 다를 수 있다.
  late int _room = _visibleRooms.first;
  final List<bool> _secondFloors = [false, false, false];
  int? _selectedMachine;
  bool _togglingAvailability = false;
  late final PageController _roomController = PageController();

  static const _rooms = ['남자 세탁실 1', '남자 세탁실 2', '여자 세탁실'];

  /// 화면에 보여 줄 세탁실 번호(페이지 순서).
  List<int> get _visibleRooms => switch (widget.adminMode ? null : widget.gender) {
    Gender.male => const [0, 1],
    Gender.female => const [2],
    null => const [0, 1, 2],
  };

  /// 지도 배치는 사용자 화면과 같다(서버 건조기 대응표도 같은 방 번호를 쓴다).
  int _mapRoomFor(int room) => room;

  @override
  void initState() {
    super.initState();
    widget.userState?.addListener(_onUserStateChanged);
    widget.focusRequest?.addListener(_onFocusRequested);
    _onFocusRequested();
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userState != widget.userState) {
      oldWidget.userState?.removeListener(_onUserStateChanged);
      widget.userState?.addListener(_onUserStateChanged);
    }
    if (oldWidget.focusRequest != widget.focusRequest) {
      oldWidget.focusRequest?.removeListener(_onFocusRequested);
      widget.focusRequest?.addListener(_onFocusRequested);
      _onFocusRequested();
    }
    if (oldWidget.gender != widget.gender && !_visibleRooms.contains(_room)) {
      // 프로필에서 성별을 바꾸면 그 성별의 첫 세탁실로 간다.
      _room = _visibleRooms.first;
      _selectedMachine = null;
      if (_roomController.hasClients) _roomController.jumpToPage(0);
    }
  }

  void _onUserStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.userState?.removeListener(_onUserStateChanged);
    widget.focusRequest?.removeListener(_onFocusRequested);
    _roomController.dispose();
    super.dispose();
  }

  void _selectRoom(int room) {
    if (room == _room) return;
    final page = _visibleRooms.indexOf(room);
    if (page < 0) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _roomController.jumpToPage(page);
      return;
    }
    _roomController.animateToPage(
      page,
      duration: jhyMotion(context, 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _onFocusRequested() {
    if (widget.focusRequest?.value == null) return;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      if (!mounted || !_roomController.hasClients) return;
      final request = widget.focusRequest;
      final dryer = request?.value;
      if (request == null || dryer == null) return;
      request.value = null;
      final page = _visibleRooms.indexOf(dryer.room);
      // 다른 성별 세탁실의 건조기(예: 성별을 바꾸기 전 즐겨찾기)는 열지 않는다.
      if (page < 0 || dryer.number < 1) return;

      // 진행 중인 페이지 이동을 끝낸 후 상세 시트의 대상을 지정한다.
      _roomController.jumpToPage(page);
      setState(() {
        _room = dryer.room;
        _secondFloors[dryer.room] = _LaundryMap.isSecondFloor(
          _mapRoomFor(dryer.room),
          dryer.number,
        );
        _selectedMachine = dryer.number;
      });
    });
    binding.ensureVisualUpdate();
  }

  void _onRoomChanged(int page) {
    final room = _visibleRooms[page];
    if (_room == room) return;
    setState(() {
      _room = room;
      _selectedMachine = null;
    });
  }

  /// 지도 한 자리의 색·상태. 서버 상태가 없으면 미연결(회색).
  _MachineState _stateFor(int room, int machine) {
    final state = widget.userState;
    if (state == null) return _MachineState.unlinked;
    return switch (state.viewOf(DryerRef(room, machine))) {
      MachineView.available => _MachineState.available,
      MachineView.using => _MachineState.using,
      MachineView.unavailable => _MachineState.unavailable,
      MachineView.commError => _MachineState.commError,
      MachineView.unlinked => _MachineState.unlinked,
    };
  }

  /// 홈 위쪽에 띄울 공지. 불러오는 중이거나 오류가 있으면 그 안내를 먼저 보여 준다.
  List<Notice> get _homeNotices {
    final state = widget.userState;
    if (state == null || state.loading || state.loadError != null) {
      return const [];
    }
    return state.homeNotices;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    showJhySnackBar(context, SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    // 시스템 뒤로 가기는 열린 상세 시트를 먼저 닫는다(앱이 꺼지지 않게).
    return PopScope(
      canPop: _selectedMachine == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedMachine != null) {
          setState(() => _selectedMachine = null);
        }
      },
      child: _buildMap(context),
    );
  }

  Widget _buildMap(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final designHeight = math.max(808.0, constraints.maxHeight);
        final scale = math.min(
          constraints.maxWidth / 393,
          constraints.maxHeight / designHeight,
        );
        final navClearance = widget.reserveBottomNav
            ? jhyNavClearance(context) - 8
            : 0.0;
        final contentBottom = scale > 0
            ? (constraints.maxHeight - navClearance) / scale
            : designHeight;
        // 공지 띠가 있으면 맨 위에 두고 제목부터 아래 내용을 내린다(아래 공간은 넉넉하다).
        final notices = _homeNotices;
        final shift = notices.isEmpty ? 0.0 : 46.0;
        final sheetTop = widget.adminMode
            ? 329.0
            : math.min(329.0, math.max(190.0, contentBottom - 322));
        return ClipRect(
          child: FittedBox(
            alignment: Alignment.topCenter,
            fit: BoxFit.scaleDown,
            child: SizedBox(
              width: 393,
              height: designHeight,
              child: Stack(
                children: [
                  ScreenHeader(openDrawer: widget.openDrawer),
                  // 공지 띠는 맨 위(제목 위)에 두어 '건조기 현황' 흐름을 끊지 않는다.
                  if (notices.isNotEmpty)
                    Positioned(
                      left: 16,
                      right: 16,
                      top: 56,
                      height: 38,
                      child: _HomeNoticeBanner(notices: notices),
                    ),
                  Positioned(
                    left: 16,
                    top: 58 + shift,
                    child: const Text(
                      '건조기 현황',
                      style: TextStyle(
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.7,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 17,
                    right: 17,
                    top: 91 + shift,
                    child: Text(
                      widget.userState?.loadError ??
                          (widget.userState?.loading ?? false
                              ? '건조기 상태를 불러오는 중이에요…'
                              : '사용 가능한 세탁기를 확인하고 이용해보세요.'),
                      key: const Key('homeSubtitle'),
                      style: TextStyle(
                        color: widget.userState?.loadError != null
                            ? context.jhy.redText
                            : context.jhy.secondaryText,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 17,
                    top: 121 + shift,
                    child: const Row(
                      children: [
                        _Legend(color: JhyColors.green, label: '사용 가능'),
                        SizedBox(width: 16),
                        _Legend(color: JhyColors.cyan, label: '사용 중'),
                        SizedBox(width: 16),
                        _Legend(color: JhyColors.red, label: '사용 불가'),
                        SizedBox(width: 16),
                        _Legend(color: JhyColors.purple, label: '세탁기'),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 17,
                    top: 153 + shift,
                    width: 360,
                    height: 26,
                    child: Row(
                      children: [
                        for (final index in _visibleRooms)
                        SizedBox(
                          width: 360 / _visibleRooms.length,
                          child: InkWell(
                            key: Key('roomTab$index'),
                            overlayColor: const WidgetStatePropertyAll(
                              Colors.transparent,
                            ),
                            onTap: () => _selectRoom(index),
                            child: Stack(
                              alignment: Alignment.topCenter,
                              children: [
                                Text(
                                  _rooms[index],
                                  style: TextStyle(
                                    color: _room == index
                                        ? context.jhy.emphasis
                                        : context.jhy.subtle,
                                    fontSize: _room == index ? 16 : 14,
                                    fontWeight: _room == index
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (_room == index)
                                  Positioned(
                                    bottom: 0,
                                    width: 84,
                                    height: 2,
                                    child: ColoredBox(
                                      color: context.jhy.emphasis,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 179 + shift,
                    height: 430,
                    child: PageView.builder(
                      key: const Key('roomPager'),
                      controller: _roomController,
                      itemCount: _visibleRooms.length,
                      onPageChanged: _onRoomChanged,
                      itemBuilder: (context, page) {
                        final room = _visibleRooms[page];
                        final mapRoom = _mapRoomFor(room);
                        return _LaundryMap(
                          room: mapRoom,
                          secondFloor: _secondFloors[room],
                          onFloorChanged: (second) => setState(() {
                            _secondFloors[room] = second;
                            _selectedMachine = null;
                          }),
                          adminMode: widget.adminMode,
                          stateOf: (machine) => _stateFor(room, machine),
                          selectedMachine: room == _room
                              ? _selectedMachine
                              : null,
                          onSelected: (machine) => setState(() {
                            _selectedMachine = machine;
                          }),
                        );
                      },
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: _selectedMachine == null,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(() => _selectedMachine = null),
                        child: AnimatedOpacity(
                          opacity: _selectedMachine == null ? 0 : 1,
                          duration: jhyMotion(context, 220),
                          curve: Curves.easeOutCubic,
                          child: const ColoredBox(color: Color(0x24000000)),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: sheetTop,
                    bottom: 0,
                    child: AnimatedSwitcher(
                      duration: jhyMotion(context, 280),
                      reverseDuration: jhyMotion(context, 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, .085),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      // 사라지는 시트는 _selectedMachine이 이미 null이라 눌리면 안 된다.
                      layoutBuilder: (current, previous) => Stack(
                        fit: StackFit.expand,
                        children: [
                          for (final child in previous)
                            IgnorePointer(child: child),
                          ?current,
                        ],
                      ),
                      child: _selectedMachine == null
                          ? const SizedBox.shrink(key: ValueKey('noDetail'))
                          : KeyedSubtree(
                              key: ValueKey('detail$_room:$_selectedMachine'),
                              child: _buildDetail(
                                context,
                                designHeight - contentBottom,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDetail(BuildContext context, double navClearance) {
    final machine = _selectedMachine!;
    final dryer = DryerRef(_room, machine);
    final state = widget.userState;
    final machineState = _stateFor(_room, machine);
    if (widget.adminMode) {
      final adminStatus = state?.statusOf(dryer);
      final deviceId = deviceIdFor(dryer);
      final unavailable = adminStatus?.unavailable ?? false;
      return _AdminMachineDetail(
        navClearance: navClearance,
        machine: machine,
        deviceId: deviceId,
        status: adminStatus,
        view: machineState,
        unavailable: unavailable,
        busy: _togglingAvailability,
        onClose: () => setState(() => _selectedMachine = null),
        onToggleAvailability: () async {
          if (_togglingAvailability) return;
          if (deviceId == null) {
            _toast('아직 서버에 연결되지 않은 건조기예요.');
            return;
          }
          if (adminStatus == null) {
            _toast('건조기 상태를 확인하는 중이에요. 잠시 후 다시 눌러 주세요.');
            return;
          }
          final admin = AppScope.of(context).admin;
          setState(() => _togglingAvailability = true);
          try {
            await admin.setAvailability(deviceId, unavailable: !unavailable);
            _toast(
              unavailable
                  ? 'M - $machine 건조기를 재사용 가능 상태로 변경했어요.'
                  : 'M - $machine 건조기를 이용 불가 상태로 변경했어요.',
            );
          } on ApiException catch (error) {
            // 409: 다른 관리자가 먼저 바꿨거나 화면 상태가 늦었다.
            _toast(
              error.status == 409
                  ? '이미 그 상태예요. 최신 상태로 다시 불러올게요.'
                  : error.message,
            );
          } finally {
            if (mounted) setState(() => _togglingAvailability = false);
          }
          await state?.refresh(force: true);
        },
        onOpenLog: () {
          if (widget.onOpenLog == null) return;
          setState(() => _selectedMachine = null);
          widget.onOpenLog!(dryer);
        },
      );
    }
    final status = state?.statusOf(dryer);
    return _MachineDetail(
      dryer: dryer,
      state: machineState,
      description: _describe(machineState, status),
      alertEnabled: state?.hasAlert(dryer) ?? false,
      reported: state?.isReported(dryer) ?? false,
      favorite: state?.isFavorite(dryer) ?? false,
      onClose: () => setState(() => _selectedMachine = null),
      onReport: state == null
          ? null
          : () async {
              final submitted = await showJhyDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _MachineReportDialog(
                  dryer: dryer,
                  onSubmit: (reason) => state.report(dryer, reason: reason),
                ),
              );
              if (submitted == true) _toast('고장 신고가 접수됐어요.');
            },
      // 신청·해제 안내는 화면 위 K.H.J 알림 배너로 뜬다(MainShell).
      onAlert: () async {
        final error = await state?.toggleAlert(dryer);
        if (error != null) _toast(error);
      },
      onFavorite: () async {
        final error = await state?.toggleFavorite(dryer);
        if (error != null) _toast(error);
      },
    );
  }

  String _describe(_MachineState state, DeviceStatus? status) =>
      switch (state) {
        _MachineState.available => '사용 가능',
        _MachineState.using => '사용 중',
        _MachineState.unavailable =>
          status?.unavailableReason ?? status?.sensorError ?? '사용 불가',
        _MachineState.commError => '통신 오류 · 잠시 후 다시 확인해 주세요',
        _MachineState.unlinked => '아직 서버에 연결되지 않았어요',
        _ => '상태 확인 중',
      };
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 16,
        height: 16,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 7),
      Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
    ],
  );
}

class _LaundryMap extends StatelessWidget {
  const _LaundryMap({
    required this.room,
    required this.onSelected,
    required this.adminMode,
    required this.secondFloor,
    required this.onFloorChanged,
    required this.stateOf,
    this.selectedMachine,
  });

  final int room;

  /// true면 2층 판을 앞에 보여 준다. 처음에는 모든 세탁실이 1층을 앞에 둔다.
  final bool secondFloor;
  final ValueChanged<bool> onFloorChanged;
  final ValueChanged<int> onSelected;
  final bool adminMode;
  final _MachineState Function(int machine) stateOf;
  final int? selectedMachine;

  /// 여자 세탁실은 1층만 있다.
  static bool hasSecondFloor(int room) => room != 2;

  /// 1층 건조기가 담긴 판 번호(1번 판 = _cells(front: true), M1부터 시작).
  /// 실제 층 배치는 백엔드 위치 정보가 오면 맞춘다. 지금은 모든 세탁실을 같게 둔다.
  static int _firstFloorPlate(int room) => 1;

  /// 이 건조기가 2층에 있는지.
  static bool isSecondFloor(int room, int machine) {
    if (!hasSecondFloor(room)) return false;
    final plate = _cells(room, front: true).any((c) => c.number == machine)
        ? 1
        : 2;
    return plate != _firstFloorPlate(room);
  }

  @override
  Widget build(BuildContext context) {
    // 앞 판은 항상 왼쪽 위, 뒤 판은 오른쪽 아래(세탁실마다 같은 배치).
    const frontLeft = 36.0;
    const frontTop = 19.0;
    const rearLeft = 113.0;
    const rearTop = 67.0;
    final firstPlate = _firstFloorPlate(room);
    final secondPlate = 3 - firstPlate;
    final activePlate = secondFloor ? secondPlate : firstPlate;
    int floorOf(int plate) => plate == firstPlate ? 1 : 2;

    // 층을 바꾸면 두 판이 서로 자리를 바꾸며 미끄러진다. 판마다 키를 고정해야
    // Stack 순서가 바뀌어도 같은 판이 이어서 움직인다.
    Widget plate(int plate) {
      final active = plate == activePlate;
      final cells = _cells(room, front: plate == 1, adminMode: adminMode);
      return AnimatedPositioned(
        key: ValueKey('floorPlate${floorOf(plate)}'),
        duration: jhyMotion(context, 320),
        curve: Curves.easeOutCubic,
        left: active ? frontLeft : rearLeft,
        top: active ? frontTop : rearTop,
        width: 245,
        height: 348,
        child: AnimatedOpacity(
          duration: jhyMotion(context, 320),
          curve: Curves.easeOutCubic,
          opacity: active ? 1 : .5,
          child: active
              ? _RoomPlate(
                  key: ValueKey('activeFloor${floorOf(plate)}'),
                  cells: cells,
                  stateOf: stateOf,
                  selectedMachine: selectedMachine,
                  onSelected: onSelected,
                )
              : GestureDetector(
                  key: const Key('rearFloor'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onFloorChanged(!secondFloor),
                  child: IgnorePointer(
                    child: _RoomPlate(
                      cells: cells,
                      stateOf: stateOf,
                      onSelected: onSelected,
                    ),
                  ),
                ),
        ),
      );
    }

    // 각 판이 몇 층인지 판 오른쪽 위 모서리에 표시한다.
    Widget tag(int plate) {
      final active = plate == activePlate;
      return AnimatedPositioned(
        key: ValueKey('floorTag${floorOf(plate)}'),
        duration: jhyMotion(context, 320),
        curve: Curves.easeOutCubic,
        left: (active ? frontLeft : rearLeft) + 245 - 12 - _FloorTag.width,
        top: (active ? frontTop : rearTop) - _FloorTag.height / 2,
        child: GestureDetector(
          onTap: active ? null : () => onFloorChanged(!secondFloor),
          child: _FloorTag(floor: floorOf(plate), active: active),
        ),
      );
    }

    if (!hasSecondFloor(room)) {
      // 판이 하나뿐이면 두 판 묶음의 가운데(가로·세로)에 놓는다.
      const left = (frontLeft + rearLeft) / 2;
      const top = (frontTop + rearTop) / 2;
      return Stack(
        children: [
          Positioned(
            key: const ValueKey('floorPlate1'),
            left: left,
            top: top,
            width: 245,
            height: 348,
            child: _RoomPlate(
              key: const ValueKey('activeFloor1'),
              cells: _cells(room, front: true, adminMode: adminMode),
              stateOf: stateOf,
              selectedMachine: selectedMachine,
              onSelected: onSelected,
            ),
          ),
          Positioned(
            key: const ValueKey('floorTag1'),
            left: left + 245 - 12 - _FloorTag.width,
            top: top - _FloorTag.height / 2,
            child: const _FloorTag(floor: 1, active: true),
          ),
        ],
      );
    }
    final rearPlate = 3 - activePlate;
    return Stack(
      children: [
        plate(rearPlate),
        plate(activePlate),
        tag(rearPlate),
        tag(activePlate),
      ],
    );
  }

  static List<_Cell> _cells(
    int room, {
    required bool front,
    bool adminMode = false,
  }) {
    return _rawCells(room, front: front);
  }

  static List<_Cell> _rawCells(int room, {required bool front}) {
    return List.generate(32, (index) {
      final column = index % 4;
      final row = index ~/ 4;
      if (room == 0 && front) {
        if (column == 0 && row <= 5 || column == 3 && row <= 5) {
          return const _Cell.washer();
        }
        if (column == 0 && row == 6) {
          return const _Cell.machine(2, _MachineState.using);
        }
        if (column == 0 && row == 7) {
          return const _Cell.machine(1, _MachineState.unavailable);
        }
        if (column == 3 && row == 6) {
          return const _Cell.machine(4, _MachineState.available);
        }
        if (column == 3 && row == 7) {
          return const _Cell.machine(3, _MachineState.available);
        }
      }
      if (room == 0 && !front) {
        if (column == 0 && row == 0) {
          return const _Cell.machine(9, _MachineState.using);
        }
        if (column == 0 && row == 3) {
          return const _Cell.machine(8, _MachineState.using);
        }
        if (column == 0 && row == 5) {
          return const _Cell.machine(7, _MachineState.using);
        }
        if (column == 0 && row == 6) {
          return const _Cell.machine(6, _MachineState.using);
        }
        if (column == 0 && row < 7) return const _Cell.washer();
        if (column == 0 && row == 7) {
          return const _Cell.machine(5, _MachineState.using);
        }
        if (column == 3 && row == 0) {
          return const _Cell.machine(13, _MachineState.using);
        }
        if (column == 3 && row >= 1 && row <= 4) return const _Cell.washer();
        if (column == 3 && row == 5) {
          return const _Cell.machine(12, _MachineState.using);
        }
        if (column == 3 && row == 6) {
          return const _Cell.machine(11, _MachineState.using);
        }
        if (column == 3 && row == 7) {
          return const _Cell.machine(10, _MachineState.using);
        }
      }
      if (room == 1 && front) {
        if (column == 0 && row == 0) {
          return const _Cell.machine(9, _MachineState.using);
        }
        if (column == 0 && (row == 1 || row == 2 || row == 4)) {
          return const _Cell.washer();
        }
        if (column == 0 && row == 3) {
          return const _Cell.machine(8, _MachineState.using);
        }
        if (column == 0 && row == 5) {
          return const _Cell.machine(7, _MachineState.using);
        }
        if (column == 0 && row == 6) {
          return const _Cell.machine(6, _MachineState.using);
        }
        if (column == 0 && row == 7) {
          return const _Cell.machine(5, _MachineState.available);
        }
        if (column == 3 && row == 0) {
          return const _Cell.machine(13, _MachineState.unavailable);
        }
        if (column == 3 && row >= 1 && row <= 4) return const _Cell.washer();
        if (column == 3 && row == 5) {
          return const _Cell.machine(12, _MachineState.available);
        }
        if (column == 3 && row == 6) {
          return const _Cell.machine(11, _MachineState.using);
        }
        if (column == 3 && row == 7) {
          return const _Cell.machine(10, _MachineState.using);
        }
      }
      if (room == 1 && !front) {
        if (column == 3 && row <= 5) return const _Cell.washer();
        if (column == 3 && row == 6) {
          return const _Cell.machine(4, _MachineState.using);
        }
        if (column == 0 && row <= 5) return const _Cell.washer();
        if (column == 0 && row == 6) {
          return const _Cell.machine(2, _MachineState.using);
        }
        if (column == 0 && row == 7) {
          return const _Cell.machine(1, _MachineState.using);
        }
        if (column == 3 && row == 7) {
          return const _Cell.machine(3, _MachineState.using);
        }
      }
      if (room == 2 && front) {
        if ((column == 0 || column == 3) && row < 5) {
          return const _Cell.washer();
        }
        if (column == 0 && row == 5) {
          return const _Cell.machine(6, _MachineState.using);
        }
        if (column == 0 && row == 6) {
          return const _Cell.machine(4, _MachineState.available);
        }
        if (column == 0 && row == 7) {
          return const _Cell.machine(2, _MachineState.using);
        }
        if (column == 3 && row == 5) {
          return const _Cell.machine(11, _MachineState.using);
        }
        if (column == 3 && row == 6) {
          return const _Cell.machine(9, _MachineState.unavailable);
        }
        if (column == 3 && row == 7) {
          return const _Cell.machine(8, _MachineState.using);
        }
      }
      return const _Cell.empty();
    });
  }
}

class _FloorTag extends StatelessWidget {
  const _FloorTag({required this.floor, required this.active});

  static const width = 34.0;
  static const height = 20.0;

  final int floor;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$floor층${active ? ' (보는 중)' : ''}',
    excludeSemantics: true,
    child: AnimatedContainer(
      duration: jhyMotion(context, 320),
      curve: Curves.easeOutCubic,
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? JhyColors.purple : context.jhy.floorSurface,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: AnimatedDefaultTextStyle(
        duration: jhyMotion(context, 320),
        style: TextStyle(
          color: active ? Colors.white : context.jhy.floorLabel,
          fontSize: 12,
          height: 1,
          fontWeight: FontWeight.w700,
        ),
        child: Text('${floor}F'),
      ),
    ),
  );
}

class _RoomPlate extends StatelessWidget {
  const _RoomPlate({
    super.key,
    required this.cells,
    required this.onSelected,
    required this.stateOf,
    this.selectedMachine,
  });

  final List<_Cell> cells;
  final ValueChanged<int> onSelected;
  final _MachineState Function(int machine) stateOf;
  final int? selectedMachine;

  @override
  Widget build(BuildContext context) => Container(
    // 8줄 높이(약 314)가 들어가도록 위아래 여백을 잡는다. 19/18이면 마지막 줄이
    // 약 3px 잘린다.
    padding: const EdgeInsets.fromLTRB(24, 17, 23, 16),
    decoration: BoxDecoration(
      color: context.jhy.raised,
      borderRadius: BorderRadius.circular(12),
    ),
    child: GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 16.84,
        mainAxisSpacing: 2.7,
        childAspectRatio: 1,
      ),
      itemCount: 32,
      itemBuilder: (context, index) {
        final source = cells[index];
        // 배치(자리·번호)는 고정이고, 색은 서버 상태로 정한다.
        final cell = source.number == 0
            ? source
            : _Cell.machine(source.number, stateOf(source.number));
        return _MachineDot(
          cell: cell,
          selected: cell.number == selectedMachine,
          onTap: onSelected,
        );
      },
    ),
  );
}

class _Cell {
  const _Cell(this.number, this.state);
  const _Cell.empty() : this(0, _MachineState.empty);
  const _Cell.washer() : this(0, _MachineState.washer);
  const _Cell.machine(int number, _MachineState state) : this(number, state);

  final int number;
  final _MachineState state;
}

enum _MachineState {
  empty,
  washer,
  available,
  using,
  unavailable,
  commError,
  unlinked,
}

class _MachineDot extends StatelessWidget {
  const _MachineDot({
    required this.cell,
    required this.selected,
    required this.onTap,
  });

  final _Cell cell;
  final bool selected;
  final ValueChanged<int> onTap;

  Color _color(BuildContext context) => switch (cell.state) {
    _MachineState.empty => context.jhy.mapEmpty,
    _MachineState.washer => const Color(0xFF7E22F4),
    _MachineState.available => JhyColors.green,
    _MachineState.using => JhyColors.cyan,
    _MachineState.unavailable => JhyColors.red,
    _MachineState.commError => JhyColors.red,
    _MachineState.unlinked => context.jhy.mapUnlinked,
  };

  @override
  Widget build(BuildContext context) {
    final label = cell.number == 0 ? '' : 'M${cell.number}';
    return Semantics(
      button: cell.number != 0,
      label: cell.number == 0 ? '세탁기' : '$label 건조기',
      child: PressableScale(
        enabled: cell.number != 0,
        onTap: cell.number == 0 ? null : () => onTap(cell.number),
        child: AnimatedContainer(
          duration: jhyMotion(context, 300),
          curve: Curves.easeOutCubic,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _color(context),
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? context.jhy.emphasis : Colors.transparent,
              width: 2,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 18,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: cell.state == _MachineState.unlinked
                      ? Colors.white
                      : context.jhy.mapOnStatus,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MachineDetail extends StatelessWidget {
  const _MachineDetail({
    required this.dryer,
    required this.state,
    required this.description,
    required this.alertEnabled,
    required this.reported,
    required this.favorite,
    required this.onClose,
    required this.onReport,
    required this.onAlert,
    required this.onFavorite,
  });

  final DryerRef dryer;
  final _MachineState state;

  /// 상태 설명 한 줄(서버 값으로 만든다).
  final String description;
  final bool alertEnabled;
  final bool reported;
  final bool favorite;
  final VoidCallback onClose;
  final VoidCallback? onReport;
  final VoidCallback onAlert;
  final VoidCallback onFavorite;

  Color _progressTint(BuildContext context) => switch (state) {
    _MachineState.available => JhyColors.green,
    _MachineState.using => JhyColors.cyan,
    _MachineState.unavailable || _MachineState.commError => JhyColors.red,
    _ => context.jhy.muted,
  };

  static Color _progressTrack(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? Colors.white
      : const Color(0xFFE3E3E8);

  Color _stateColor(BuildContext context) => switch (state) {
    _MachineState.available => context.jhy.greenText,
    _MachineState.using => context.jhy.cyanText,
    _MachineState.unavailable => context.jhy.redText,
    _MachineState.commError => context.jhy.redText,
    _ => context.jhy.muted,
  };

  String get _stateLabel => switch (state) {
    _MachineState.available => '사용 가능',
    _MachineState.using => '사용 중',
    _MachineState.unavailable => '사용 불가',
    _MachineState.commError => '통신 오류',
    _MachineState.unlinked => '미연결',
    _ => '상태 확인 중',
  };

  String get _detailLabel => description;

  String get _progressLabel => switch (state) {
    _MachineState.using => '진행 중',
    _ => _stateLabel,
  };

  @override
  Widget build(BuildContext context) {
    final stateColor = _stateColor(context);
    final isUsing = state == _MachineState.using;
    // 신고는 서버에 연결된 건조기만 할 수 있다.
    final isUnavailable =
        state == _MachineState.unavailable || state == _MachineState.unlinked;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(44)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          // 위쪽은 뒤 배경이 흐리게 비치고, 아래로 갈수록 불투명해진다.
          decoration: BoxDecoration(
            gradient: context.jhy.sheetGradient,
            border: Border(
              top: BorderSide(color: context.jhy.sheetBorder, width: .7),
            ),
          ),
          child: Stack(
            children: [
              Positioned(
                left: 20,
                top: 20,
                height: 44,
                child: PressableScale(
                  enabled: onReport != null && !reported && !isUnavailable,
                  child: OutlinedButton.icon(
                    key: const Key('machineReportButton'),
                    onPressed: reported || isUnavailable ? null : onReport,
                    style: OutlinedButton.styleFrom(
                      disabledForegroundColor: context.jhy.secondaryText,
                      disabledBackgroundColor: context.jhy.reportDisabledFill,
                      foregroundColor: context.jhy.errorSoft,
                      backgroundColor: const Color(0x26FF3B30),
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.flag_outlined, size: 19),
                    label: JhyValueTransition(
                      scale: false,
                      child: Text(reported ? '신고 완료' : '신고하기'),
                    ),
                  ),
                ),
              ),
              if (state != _MachineState.unlinked)
                Positioned(
                  right: 70,
                  top: 18,
                  width: 52,
                  height: 52,
                  child: Semantics(
                    button: true,
                    label: favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                    child: IconButton(
                      key: const Key('machineFavoriteButton'),
                      tooltip: favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                      padding: EdgeInsets.zero,
                      onPressed: onFavorite,
                      icon: JhyValueTransition(
                        child: _FavoriteStar(
                          key: ValueKey(favorite),
                          filled: favorite,
                        ),
                      ),
                    ),
                  ),
                ),
              // 닫기는 별과 떨어뜨리고, 누르는 영역을 52로 넓힌다(아이콘은 28).
              Positioned(
                right: 14,
                top: 18,
                width: 52,
                height: 52,
                child: Semantics(
                  button: true,
                  label: '상세 닫기',
                  child: Tooltip(
                    message: '상세 닫기',
                    child: InkWell(
                      key: const Key('machineCloseButton'),
                      customBorder: const CircleBorder(),
                      onTap: onClose,
                      child: Center(
                        child: SvgPicture.asset(
                          'assets/figma/detail_close.svg',
                          width: 28,
                          height: 28,
                          colorFilter: ColorFilter.mode(
                            context.jhy.secondaryText,
                            BlendMode.srcIn,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 68,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'M - ${dryer.number}',
                      key: const Key('machineDetailTitle'),
                      style: TextStyle(
                        fontSize: 48,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: isUnavailable
                            ? context.jhy.subtle
                            : context.jhy.text,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // Figma: 점은 제목 글자 윗선보다 살짝 위(시트 y=72)
                    Container(
                      key: const Key('machineDetailStatusDot'),
                      margin: const EdgeInsets.only(top: 4),
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: stateColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 129,
                child: JhyValueTransition(
                  scale: false,
                  child: Text.rich(
                    TextSpan(
                      text: '현재 상태 : ',
                      children: [
                        TextSpan(
                          text: _stateLabel,
                          style: TextStyle(color: stateColor),
                        ),
                      ],
                    ),
                    key: ValueKey(state),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 182,
                child: JhyValueTransition(
                  scale: false,
                  child: KeyedSubtree(
                    key: ValueKey(_detailLabel),
                    child: Text(
                      _detailLabel,
                      key: const Key('machineDetailDescription'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.jhy.text,
                        fontSize: 20,
                        height: 1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 37,
                top: 218,
                width: 320,
                height: 21,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        key: const Key('machineProgressFill'),
                        child: TweenAnimationBuilder<double>(
                          duration: jhyMotion(context, 300),
                          curve: Curves.easeOutCubic,
                          // This is a state accent; the device does not report duration.
                          tween: Tween(begin: 0, end: isUsing ? .14 : .15),
                          builder: (context, fill, _) =>
                              TweenAnimationBuilder<Color?>(
                                duration: jhyMotion(context, 280),
                                curve: Curves.easeOutCubic,
                                tween: ColorTween(end: _progressTint(context)),
                                builder: (context, tint, _) => DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      // 라이트 모드의 흰 시트 위에서도 바가 보이게 연회색 바탕을 쓴다.
                                      colors: [
                                        tint!,
                                        _progressTrack(context),
                                        _progressTrack(context),
                                      ],
                                      stops: [0, fill, 1],
                                    ),
                                  ),
                                ),
                              ),
                        ),
                      ),
                      Center(
                        child: JhyValueTransition(
                          scale: false,
                          child: KeyedSubtree(
                            key: ValueKey(_progressLabel),
                            child: Text(
                              _progressLabel,
                              key: const Key('machineProgressLabel'),
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 18,
                                height: 1,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: 37,
                top: 267,
                width: 320,
                height: 55,
                child: PressableScale(
                  enabled: isUsing,
                  child: FilledButton(
                    key: const Key('machineAlertButton'),
                    onPressed: isUsing ? onAlert : null,
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: context.jhy.alertDisabledFill,
                      disabledForegroundColor: context.jhy.alertDisabledText,
                      backgroundColor: alertEnabled
                          ? context.jhy.alertEnabledFill
                          : JhyColors.purple,
                      foregroundColor: alertEnabled
                          ? context.jhy.alertEnabledText
                          : Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      side: isUsing && alertEnabled
                          ? BorderSide(color: context.jhy.alertEnabledBorder)
                          : null,
                    ),
                    child: JhyValueTransition(
                      child: Text(
                        isUsing
                            ? alertEnabled
                                  ? '알림 설정 해제하기'
                                  : '알림 보내기'
                            : _stateLabel,
                        key: ValueKey((isUsing, alertEnabled, state)),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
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
    );
  }
}

/// 즐겨찾기 별. 켜지면 노란 별에 진한 테두리를 덧그려 밝은 배경에서도 보이게 한다.
class _FavoriteStar extends StatelessWidget {
  const _FavoriteStar({required this.filled, super.key});

  final bool filled;

  @override
  Widget build(BuildContext context) {
    const size = 32.0;
    if (!filled) {
      return Icon(
        Icons.star_outline_rounded,
        size: size,
        color: context.jhy.secondaryText,
      );
    }
    final fill = context.jhy.favorite;
    final edge = Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(fill, Colors.white, .35)!
        : Color.lerp(fill, Colors.black, .3)!;
    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.star_rounded, size: size, color: fill),
        Icon(Icons.star_outline_rounded, size: size, color: edge),
      ],
    );
  }
}

class _MachineReportDialog extends StatefulWidget {
  const _MachineReportDialog({required this.dryer, required this.onSubmit});

  final DryerRef dryer;
  final Future<String?> Function(String reason) onSubmit;

  @override
  State<_MachineReportDialog> createState() => _MachineReportDialogState();
}

class _MachineReportDialogState extends State<_MachineReportDialog> {
  final _reason = TextEditingController();
  bool _confirming = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final error = await widget.onSubmit(_reason.text.trim());
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _submitting = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dryer = widget.dryer;
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        backgroundColor: context.jhy.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        scrollable: true,
        title: Text(_confirming ? '이대로 신고할까요?' : '고장 신고'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'M - ${dryer.number} · ${dryer.roomName}',
              style: TextStyle(color: context.jhy.secondaryText),
            ),
            const SizedBox(height: 16),
            AnimatedSwitcher(
              duration: jhyMotion(context, 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [
                  for (final child in previous)
                    ExcludeFocus(
                      child: ExcludeSemantics(
                        child: IgnorePointer(child: child),
                      ),
                    ),
                  ?current,
                ],
              ),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(.035, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _confirming
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.jhy.inputFill,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(_reason.text.trim()),
                    )
                  : TextField(
                      key: const Key('reportReasonField'),
                      controller: _reason,
                      minLines: 3,
                      maxLines: 5,
                      maxLength: 200,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: '어떤 문제가 있나요? (예: 작동이 멈췄어요)',
                      ),
                    ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: context.jhy.errorSoft),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('취소'),
          ),
          if (_confirming) ...[
            TextButton(
              onPressed: _submitting
                  ? null
                  : () => setState(() {
                      _confirming = false;
                      _error = null;
                    }),
              child: const Text('수정'),
            ),
            PressableScale(
              enabled: !_submitting,
              child: FilledButton(
                key: const Key('reportConfirmButton'),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: '신고 접수 중',
                        ),
                      )
                    : const Text('신고 제출'),
              ),
            ),
          ] else
            FilledButton(
              onPressed: _reason.text.trim().isEmpty
                  ? null
                  : () {
                      FocusScope.of(context).unfocus();
                      setState(() => _confirming = true);
                    },
              child: const Text('다음'),
            ),
        ],
      ),
    );
  }
}

class _AdminMachineDetail extends StatelessWidget {
  const _AdminMachineDetail({
    required this.busy,
    required this.machine,
    required this.deviceId,
    required this.status,
    required this.view,
    required this.unavailable,
    required this.onClose,
    required this.onToggleAvailability,
    required this.navClearance,
    required this.onOpenLog,
  });

  /// 이용 가능/불가 변경 요청을 보내는 중(버튼을 막고 진행 표시).
  final bool busy;
  final int machine;
  final String? deviceId;
  final DeviceStatus? status;
  final _MachineState view;
  final bool unavailable;
  final VoidCallback onClose;
  final VoidCallback onToggleAvailability;
  final double navClearance;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    final stateColor = switch (view) {
      _MachineState.using => context.jhy.cyanText,
      _MachineState.available => context.jhy.greenText,
      _MachineState.unavailable ||
      _MachineState.commError => context.jhy.redText,
      _ => context.jhy.muted,
    };
    final stateLabel = switch (view) {
      _MachineState.using => '사용 중',
      _MachineState.available => '사용 가능',
      _MachineState.unavailable => '이용 불가',
      _MachineState.commError => '통신 오류',
      _ => '미연결',
    };
    final actionColor = unavailable
        ? context.jhy.greenText
        : context.jhy.redText;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(42)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: EdgeInsets.fromLTRB(28, 24, 28, math.max(175, navClearance)),
          decoration: BoxDecoration(
            gradient: context.jhy.adminSheetGradient,
            border: Border(
              top: BorderSide(color: context.jhy.adminSheetBorder, width: .7),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'M - $machine',
                    style: const TextStyle(
                      fontSize: 34,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 11,
                    height: 11,
                    margin: const EdgeInsets.only(top: 1),
                    decoration: BoxDecoration(
                      color: stateColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const Key('adminMachineClose'),
                    tooltip: '상세 닫기',
                    onPressed: onClose,
                    icon: const Icon(Icons.close, size: 31),
                    color: context.jhy.sheetClose,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                '건조기 ID : ${deviceId ?? '미연결'}',
                style: TextStyle(
                  color: context.jhy.muted,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              JhyValueTransition(
                scale: false,
                child: Text.rich(
                  TextSpan(
                    text: '현재 상태 : ',
                    children: [
                      TextSpan(
                        text: stateLabel,
                        style: TextStyle(color: stateColor),
                      ),
                    ],
                  ),
                  key: ValueKey(view),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.4,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 서버 last_updated_at은 작동 상태(사용 중·대기)가 바뀐 시각이다.
                    // 이용 불가 설정·해제로는 바뀌지 않으므로 '작동 변경'이라고 쓴다.
                    Text(
                      '마지막 작동 변경 : ${status?.lastUpdatedAt == null ? '-' : kstLabel(status!.lastUpdatedAt!)}',
                    ),
                    const SizedBox(height: 10),
                    Text('알림 신청 중인 인원 : ${status?.subscriberCount ?? 0}명'),
                    if (status?.unavailableReason != null) ...[
                      const SizedBox(height: 10),
                      Text('사유 : ${status!.unavailableReason}'),
                    ],
                  ],
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: PressableScale(
                        enabled: !busy,
                        child: OutlinedButton(
                          key: const Key('adminAvailabilityButton'),
                          onPressed: busy ? null : onToggleAvailability,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.jhy.emphasis,
                            backgroundColor: actionColor.withValues(alpha: .14),
                            side: BorderSide(color: actionColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: busy
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : JhyValueTransition(
                                  child: Text(
                                    unavailable ? '재사용 가능 설정' : '이용 불가 설정',
                                    key: ValueKey(unavailable),
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: PressableScale(
                        child: OutlinedButton(
                          key: const Key('adminMachineLogButton'),
                          onPressed: onOpenLog,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: context.jhy.emphasis,
                            side: BorderSide(color: context.jhy.muted),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '사용 로그 보기 →',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 홈 위쪽의 공지 띠. 가장 최근 공지(관리자가 홈에 고정한 공지가 있으면 그것)를
/// 보여 주고, 누르면 내용을 연다(여러 개면 모두).
class _HomeNoticeBanner extends StatelessWidget {
  const _HomeNoticeBanner({required this.notices});

  final List<Notice> notices;

  void _open(BuildContext context) => showJhyDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: context.jhy.raised,
      title: Text(notices.length == 1 ? notices.first.title : '공지사항'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, notice) in notices.indexed) ...[
              if (i > 0) const Divider(height: 28),
              if (notices.length > 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    notice.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              Text(notice.content, style: const TextStyle(height: 1.45)),
              const SizedBox(height: 6),
              Text(
                kstDate(notice.createdAt),
                style: TextStyle(color: context.jhy.subtle, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('확인'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final first = notices.first;
    final more = notices.length - 1;
    return Semantics(
      button: true,
      label: '공지: ${first.title}${more > 0 ? ' 외 $more건' : ''}',
      excludeSemantics: true,
      child: Material(
        color: JhyColors.purple.withValues(alpha: .13),
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          key: const Key('homeNoticeBanner'),
          borderRadius: BorderRadius.circular(19),
          onTap: () => _open(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.campaign_rounded,
                  size: 18,
                  color: JhyColors.purple,
                ),
                const SizedBox(width: 6),
                Text(
                  '공지',
                  style: TextStyle(
                    color: context.jhy.brandText,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    first.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: context.jhy.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (more > 0)
                  Text(
                    ' 외 $more건',
                    style: TextStyle(
                      color: context.jhy.secondaryText,
                      fontSize: 13,
                    ),
                  ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: context.jhy.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

