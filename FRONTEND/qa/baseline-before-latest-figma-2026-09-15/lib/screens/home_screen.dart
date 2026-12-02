import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../mock_app_state.dart';
import 'main_shell.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    required this.openDrawer,
    super.key,
    this.adminMode = false,
    this.onOpenLog,
    this.userState,
  });

  final VoidCallback openDrawer;
  final bool adminMode;
  final ValueChanged<int>? onOpenLog;
  final MockAppState? userState;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _room = 0;
  final List<bool> _secondFloors = [false, false, false];
  int? _selectedMachine;
  final Map<String, bool> _adminUnavailableOverrides = {};
  late final PageController _roomController = PageController();

  static const _rooms = ['남자 세탁실 1', '남자 세탁실 2', '여자 세탁실'];

  int _mapRoomFor(int room) {
    if (!widget.adminMode) return room;
    if (room == 0) return 1;
    if (room == 1) return 0;
    return 2;
  }

  int get _mapRoom {
    return _mapRoomFor(_room);
  }

  @override
  void dispose() {
    _roomController.dispose();
    super.dispose();
  }

  void _selectRoom(int room) {
    if (room == _room) return;
    _roomController.animateToPage(
      room,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _onRoomChanged(int room) {
    setState(() {
      _room = room;
      _selectedMachine = null;
    });
  }

  _Cell? get _selectedCell {
    final machine = _selectedMachine;
    if (machine == null) return null;
    final cells = [
      ..._LaundryMap._cells(_mapRoom, front: true, adminMode: widget.adminMode),
      ..._LaundryMap._cells(
        _mapRoom,
        front: false,
        adminMode: widget.adminMode,
      ),
    ];
    for (final cell in cells) {
      if (cell.number == machine) return cell;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ClipRect(
        child: FittedBox(
          alignment: Alignment.topCenter,
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: 393,
            height: constraints.maxHeight < 808 ? 808 : constraints.maxHeight,
            child: Stack(
              children: [
                ScreenHeader(openDrawer: widget.openDrawer),
                const Positioned(
                  left: 16,
                  top: 58,
                  child: Text(
                    '건조기 현황',
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.7,
                    ),
                  ),
                ),
                const Positioned(
                  left: 17,
                  top: 91,
                  child: Text(
                    '사용 가능한 세탁기를 확인하고 이용해보세요.',
                    style: TextStyle(
                      color: Color(0xFFB2B2B2),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const Positioned(
                  left: 17,
                  top: 121,
                  child: Row(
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
                  top: 153,
                  width: 360,
                  height: 26,
                  child: Row(
                    children: List.generate(
                      _rooms.length,
                      (index) => SizedBox(
                        width: 120,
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
                                      ? Colors.white
                                      : const Color(0xFF808080),
                                  fontSize: _room == index ? 16 : 14,
                                  fontWeight: _room == index
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              if (_room == index)
                                const Positioned(
                                  bottom: 0,
                                  width: 84,
                                  height: 2,
                                  child: ColoredBox(color: Colors.white),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 179,
                  height: 430,
                  child: PageView.builder(
                    key: const Key('roomPager'),
                    controller: _roomController,
                    itemCount: _rooms.length,
                    onPageChanged: _onRoomChanged,
                    itemBuilder: (context, room) {
                      final mapRoom = _mapRoomFor(room);
                      return _LaundryMap(
                        room: mapRoom,
                        secondFloor: _secondFloors[room],
                        onFloorChanged: (second) => setState(() {
                          _secondFloors[room] = second;
                          _selectedMachine = null;
                        }),
                        adminMode: widget.adminMode,
                        unavailableOverrides: {
                          for (final entry
                              in _adminUnavailableOverrides.entries)
                            if (entry.key.startsWith('$mapRoom:'))
                              int.parse(entry.key.split(':').last): entry.value,
                        },
                        onSelected: (machine) => setState(() {
                          _selectedMachine = machine;
                        }),
                      );
                    },
                  ),
                ),
                if (_selectedMachine != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 329,
                    bottom: 0,
                    child: widget.adminMode
                        ? _AdminMachineDetail(
                            machine: _selectedMachine!,
                            unavailable: _isAdminUnavailable(_selectedMachine!),
                            onClose: () =>
                                setState(() => _selectedMachine = null),
                            onToggleAvailability: () {
                              final machine = _selectedMachine!;
                              final unavailable = _isAdminUnavailable(machine);
                              setState(() {
                                _adminUnavailableOverrides['$_mapRoom:$machine'] =
                                    !unavailable;
                              });
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    unavailable
                                        ? 'M - $machine 건조기를 재사용 가능 상태로 변경했어요.'
                                        : 'M - $machine 건조기를 이용 불가 상태로 변경했어요.',
                                  ),
                                ),
                              );
                            },
                            onOpenLog: () =>
                                widget.onOpenLog?.call(_selectedMachine!),
                          )
                        : _MachineDetail(
                            dryer: DryerRef(_room, _selectedMachine!),
                            state:
                                _selectedCell?.state ?? _MachineState.available,
                            alertEnabled:
                                widget.userState?.hasAlert(
                                  DryerRef(_room, _selectedMachine!),
                                ) ??
                                false,
                            favorite:
                                widget.userState?.isFavorite(
                                  DryerRef(_room, _selectedMachine!),
                                ) ??
                                false,
                            reported:
                                widget.userState?.isReported(
                                  DryerRef(_room, _selectedMachine!),
                                ) ??
                                false,
                            onClose: () =>
                                setState(() => _selectedMachine = null),
                            onFavorite: () {
                              widget.userState?.toggleFavorite(
                                DryerRef(_room, _selectedMachine!),
                              );
                              setState(() {});
                            },
                            onReport: () {
                              widget.userState?.report(
                                DryerRef(_room, _selectedMachine!),
                              );
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('고장 신고가 접수됐어요.')),
                              );
                            },
                            onAlert: () {
                              final dryer = DryerRef(_room, _selectedMachine!);
                              widget.userState?.toggleAlert(dryer);
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    widget.userState?.hasAlert(dryer) ?? false
                                        ? '완료 알림을 신청했어요.'
                                        : '완료 알림을 해제했어요.',
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isAdminUnavailable(int machine) {
    final override = _adminUnavailableOverrides['$_mapRoom:$machine'];
    if (override != null) return override;
    final cells = [
      ..._LaundryMap._cells(_mapRoom, front: true, adminMode: true),
      ..._LaundryMap._cells(_mapRoom, front: false, adminMode: true),
    ];
    return cells.any(
      (cell) =>
          cell.number == machine && cell.state == _MachineState.unavailable,
    );
  }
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
    this.unavailableOverrides = const {},
  });

  final int room;
  final bool secondFloor;
  final ValueChanged<bool> onFloorChanged;
  final ValueChanged<int> onSelected;
  final bool adminMode;
  final Map<int, bool> unavailableOverrides;

  @override
  Widget build(BuildContext context) {
    final reversed = (room == 1) != secondFloor;
    final rearLeft = reversed ? 36.0 : 113.0;
    final rearTop = 67.0;
    final frontLeft = reversed ? 113.0 : 36.0;
    const frontTop = 19.0;
    return Stack(
      children: [
        Positioned(
          left: rearLeft,
          top: rearTop,
          width: 245,
          height: 348,
          child: GestureDetector(
            key: const Key('rearFloor'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onFloorChanged(!secondFloor),
            child: IgnorePointer(
              child: Opacity(
                opacity: .5,
                child: _RoomPlate(
                  cells: _cells(room, front: secondFloor, adminMode: adminMode),
                  unavailableOverrides: unavailableOverrides,
                  onSelected: onSelected,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: frontLeft,
          top: frontTop,
          width: 245,
          height: 348,
          child: _RoomPlate(
            key: ValueKey('activeFloor${secondFloor ? 2 : 1}'),
            cells: _cells(room, front: !secondFloor, adminMode: adminMode),
            unavailableOverrides: unavailableOverrides,
            onSelected: onSelected,
          ),
        ),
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

class _RoomPlate extends StatelessWidget {
  const _RoomPlate({
    super.key,
    required this.cells,
    required this.onSelected,
    required this.unavailableOverrides,
  });

  final List<_Cell> cells;
  final ValueChanged<int> onSelected;
  final Map<int, bool> unavailableOverrides;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(24, 19, 23, 18),
    decoration: BoxDecoration(
      color: const Color(0xFF262626),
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
        final override = unavailableOverrides[source.number];
        final cell = override == null || source.number == 0
            ? source
            : _Cell.machine(
                source.number,
                override ? _MachineState.unavailable : _MachineState.available,
              );
        return _MachineDot(cell: cell, onTap: onSelected);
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

enum _MachineState { empty, washer, available, using, unavailable }

class _MachineDot extends StatelessWidget {
  const _MachineDot({required this.cell, required this.onTap});

  final _Cell cell;
  final ValueChanged<int> onTap;

  Color get _color => switch (cell.state) {
    _MachineState.empty => const Color(0xFF414141),
    _MachineState.washer => const Color(0xFF7E22F4),
    _MachineState.available => JhyColors.green,
    _MachineState.using => JhyColors.cyan,
    _MachineState.unavailable => JhyColors.red,
  };

  @override
  Widget build(BuildContext context) {
    final label = cell.number == 0 ? '' : 'M${cell.number}';
    return Semantics(
      button: cell.number != 0,
      label: cell.number == 0 ? '세탁기' : '$label 건조기',
      child: GestureDetector(
        onTap: cell.number == 0 ? null : () => onTap(cell.number),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 16,
              height: 1,
              fontWeight: FontWeight.w500,
              color: Colors.white,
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
    required this.alertEnabled,
    required this.favorite,
    required this.reported,
    required this.onClose,
    required this.onReport,
    required this.onAlert,
    required this.onFavorite,
  });

  final DryerRef dryer;
  final _MachineState state;
  final bool alertEnabled;
  final bool favorite;
  final bool reported;
  final VoidCallback onClose;
  final VoidCallback onReport;
  final VoidCallback onAlert;
  final VoidCallback onFavorite;

  Color get _stateColor => switch (state) {
    _MachineState.available => JhyColors.green,
    _MachineState.using => JhyColors.cyan,
    _MachineState.unavailable => JhyColors.red,
    _ => const Color(0xFF8E8E93),
  };

  String get _stateLabel => switch (state) {
    _MachineState.available => '사용 가능',
    _MachineState.using => '사용 중',
    _MachineState.unavailable => '사용 불가',
    _ => '상태 확인 중',
  };

  @override
  Widget build(BuildContext context) {
    final isUsing = state == _MachineState.using;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(44)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 136),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xE6262626), Color(0xE6262626)],
            ),
            border: Border(
              top: BorderSide(color: Color(0xFF5C5C5C), width: .7),
            ),
          ),
          child: SingleChildScrollView(
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      height: 32,
                      child: OutlinedButton(
                        key: const Key('machineReportButton'),
                        onPressed: reported ? null : onReport,
                        style: OutlinedButton.styleFrom(
                          disabledForegroundColor: const Color(0xFF8E8E93),
                          foregroundColor: JhyColors.red,
                          side: BorderSide(
                            color: reported
                                ? const Color(0xFF666666)
                                : JhyColors.red,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          reported ? '신고 완료' : '신고 하기',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Semantics(
                      button: true,
                      label: favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                      child: IconButton(
                        key: const Key('machineFavoriteButton'),
                        tooltip: favorite ? '즐겨찾기 해제' : '즐겨찾기 추가',
                        onPressed: onFavorite,
                        icon: Icon(
                          favorite ? Icons.star : Icons.star_border,
                          size: 29,
                          color: favorite ? JhyColors.purple : Colors.white,
                        ),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(width: 12),
                    IconButton(
                      tooltip: '상세 닫기',
                      onPressed: onClose,
                      icon: const Icon(Icons.close, size: 29),
                      padding: EdgeInsets.zero,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'M - ${dryer.number}',
                      key: const Key('machineDetailTitle'),
                      style: const TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB2B2B2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      key: const Key('machineDetailStatusDot'),
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: _stateColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    text: '현재 상태 : ',
                    children: [
                      TextSpan(
                        text: _stateLabel,
                        style: TextStyle(color: _stateColor),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 26),
                SizedBox(
                  width: 322,
                  child: Text(
                    isUsing ? '26분 째 사용 중' : _stateLabel,
                    style: const TextStyle(
                      color: Color(0xFFB2B2B2),
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 322,
                    height: 20,
                    child: Stack(
                      children: [
                        const Positioned.fill(
                          child: ColoredBox(color: Color(0xFF4C4C4C)),
                        ),
                        Positioned.fill(
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: isUsing ? .67 : 1,
                            child: DecoratedBox(
                              key: const Key('machineProgressFill'),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [_stateColor, Colors.white],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Center(
                          child: Text(
                            isUsing ? '진행 중' : _stateLabel,
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 18,
                              height: 1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                SizedBox(
                  width: 322,
                  height: 55,
                  child: FilledButton(
                    key: const Key('machineAlertButton'),
                    onPressed: isUsing ? onAlert : null,
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: const Color(0xFFB9B9BB),
                      disabledForegroundColor: Colors.white,
                      backgroundColor: JhyColors.purple,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      isUsing
                          ? alertEnabled
                                ? '알림 해제하기'
                                : '알림 보내기'
                          : _stateLabel,
                      style: const TextStyle(
                        fontSize: 16,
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
  }
}

class _AdminMachineDetail extends StatelessWidget {
  const _AdminMachineDetail({
    required this.machine,
    required this.unavailable,
    required this.onClose,
    required this.onToggleAvailability,
    required this.onOpenLog,
  });

  final int machine;
  final bool unavailable;
  final VoidCallback onClose;
  final VoidCallback onToggleAvailability;
  final VoidCallback onOpenLog;

  @override
  Widget build(BuildContext context) {
    final stateColor = unavailable ? JhyColors.red : JhyColors.cyan;
    final actionColor = unavailable ? JhyColors.green : JhyColors.red;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(42)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 175),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xD926183A), Color(0xD016282B), Color(0xEB000000)],
              stops: [0, .38, 1],
            ),
            border: Border(
              top: BorderSide(color: Color(0xFF67606E), width: .7),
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
                    color: const Color(0xFFC8C8C8),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              const Text(
                '건조기 ID : 12937912',
                style: TextStyle(
                  color: Color(0xFF8E8E93),
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 20),
              Text.rich(
                TextSpan(
                  text: '현재 상태 : ',
                  children: [
                    TextSpan(
                      text: unavailable ? '이용 불가' : '사용 중',
                      style: TextStyle(color: stateColor),
                    ),
                  ],
                ),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.4,
                ),
              ),
              const SizedBox(height: 24),
              Center(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('사용 중인 사용자 : ${unavailable ? 'OOO' : 'OOO'}님'),
                    const SizedBox(height: 10),
                    Text('마지막 상태 변경 시간 : ${unavailable ? 0 : 28}분'),
                    const SizedBox(height: 10),
                    Text('알림 신청 중인 인원 : ${unavailable ? 0 : 2}명'),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: OutlinedButton(
                        key: const Key('adminAvailabilityButton'),
                        onPressed: onToggleAvailability,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: actionColor.withValues(alpha: .14),
                          side: BorderSide(color: actionColor),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          unavailable ? '재사용 가능 설정' : '이용 불가 설정',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: OutlinedButton(
                        key: const Key('adminMachineLogButton'),
                        onPressed: onOpenLog,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF8E8E93)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text(
                          '건조기 사용 로그 보기 →',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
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
