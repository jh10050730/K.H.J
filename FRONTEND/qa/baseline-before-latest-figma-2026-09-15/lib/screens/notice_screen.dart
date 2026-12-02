import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'main_shell.dart';

class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key});

  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  int _tab = 0;
  final Set<int> _readAlerts = {};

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
                        onTap: () => setState(() => _tab = 1),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 12,
                  top: 144,
                  width: 369,
                  height: 540,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: _tab == 0
                        ? const _NoticeList(key: ValueKey('notices'))
                        : _AlertList(
                            key: const ValueKey('alerts'),
                            readAlerts: _readAlerts,
                            onRead: (index) =>
                                setState(() => _readAlerts.add(index)),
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
            top: 4,
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : const Color(0xFF4C4C4C),
                fontSize: 24,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (selected)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 2,
              child: ColoredBox(color: Colors.white),
            ),
        ],
      ),
    ),
  );
}

class _NoticeList extends StatelessWidget {
  const _NoticeList({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      5,
      (index) => Padding(
        padding: EdgeInsets.only(bottom: index == 4 ? 0 : 24),
        child: _NoticeRow(
          onTap: () => showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              backgroundColor: JhyColors.raised,
              title: const Text('세탁기 사용 관련 공지'),
              content: const Text('세탁이 끝난 뒤에는 다음 사용자를 위해 세탁물을 빠르게 회수해 주세요.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('확인'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 53,
    child: InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          const Positioned(
            left: 8,
            top: 6,
            child: Text(
              '세탁기 사용 관련 공지',
              style: TextStyle(
                fontSize: 16,
                height: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const Positioned(
            left: 8,
            top: 32,
            child: Text(
              '황지후님 26.08.30  조회 13',
              style: TextStyle(
                color: Color(0xFF808080),
                fontSize: 12,
                height: 1,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Positioned(
            right: 8,
            top: 3,
            width: 46,
            height: 47,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: Image.asset(
                'assets/figma/notice_thumb.png',
                fit: BoxFit.cover,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AlertList extends StatelessWidget {
  const _AlertList({required this.readAlerts, required this.onRead, super.key});

  final Set<int> readAlerts;
  final ValueChanged<int> onRead;

  @override
  Widget build(BuildContext context) => Column(
    children: List.generate(
      5,
      (index) => Padding(
        padding: EdgeInsets.only(bottom: index == 4 ? 0 : 24),
        child: SizedBox(
          height: 53,
          child: Semantics(
            button: true,
            label: '알림 ${index + 1}',
            child: InkWell(
              key: Key('alertRow$index'),
              onTap: () => onRead(index),
              child: AnimatedOpacity(
                opacity: readAlerts.contains(index) ? .56 : 1,
                duration: const Duration(milliseconds: 160),
                child: Stack(
                  children: [
                    const Positioned(
                      left: 8,
                      top: 6,
                      child: Text(
                        '세탁기가 전부 돌아갔습니다',
                        style: TextStyle(
                          fontSize: 16,
                          height: 1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Positioned(
                      left: 8,
                      top: 32,
                      child: Text(
                        '돌아간 시간  08:38 (pm)',
                        style: TextStyle(
                          color: Color(0xFF808080),
                          fontSize: 12,
                          height: 1,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 11,
                      width: 78,
                      height: 28,
                      child: FilledButton(
                        key: Key('alertConfirm$index'),
                        onPressed: () => onRead(index),
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          backgroundColor: JhyColors.purple,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: Text(
                          readAlerts.contains(index) ? '확인 완료' : '알림 확인하기',
                          style: const TextStyle(
                            fontSize: 10,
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
        ),
      ),
    ),
  );
}
