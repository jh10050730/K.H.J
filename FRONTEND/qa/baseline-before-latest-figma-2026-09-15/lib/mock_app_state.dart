import 'package:flutter/foundation.dart';

class DryerRef {
  const DryerRef(this.room, this.number);

  final int room;
  final int number;

  String get key => '$room:$number';

  String get displayCode {
    final prefix = switch (room) {
      0 => 'A',
      1 => 'B',
      _ => 'C',
    };
    return '$prefix - ${number.toString().padLeft(2, '0')}';
  }

  String get roomName => switch (room) {
    0 => '남자 세탁실 1',
    1 => '남자 세탁실 2',
    _ => '여자 세탁실',
  };

  @override
  bool operator ==(Object other) =>
      other is DryerRef && other.room == room && other.number == number;

  @override
  int get hashCode => Object.hash(room, number);
}

class MockAppState extends ChangeNotifier {
  MockAppState()
    : alerts = {const DryerRef(0, 2), const DryerRef(1, 8)},
      favorites = {
        const DryerRef(0, 1),
        const DryerRef(0, 5),
        const DryerRef(1, 2),
      };

  final Set<DryerRef> alerts;
  final Set<DryerRef> favorites;
  final Set<DryerRef> reports = {};

  String profileName = '황지후';
  String profileEmail = '20261416@dsm.hs.kr';

  bool completeNotifications = false;
  bool notificationSound = false;
  bool vibration = true;
  bool quietHours = true;
  int reminderMinutes = 3;

  bool hasAlert(DryerRef dryer) => alerts.contains(dryer);
  bool isFavorite(DryerRef dryer) => favorites.contains(dryer);
  bool isReported(DryerRef dryer) => reports.contains(dryer);

  List<DryerRef> get visibleAlerts => _latest(alerts, 2);
  List<DryerRef> get visibleFavorites => _latest(favorites, 3);

  List<DryerRef> _latest(Set<DryerRef> source, int count) {
    final items = source.toList();
    if (items.length <= count) return items;
    return items.sublist(items.length - count);
  }

  void toggleAlert(DryerRef dryer) {
    if (!alerts.add(dryer)) alerts.remove(dryer);
    notifyListeners();
  }

  void toggleFavorite(DryerRef dryer) {
    if (!favorites.add(dryer)) favorites.remove(dryer);
    notifyListeners();
  }

  void report(DryerRef dryer) {
    reports.add(dryer);
    notifyListeners();
  }

  void updateProfile({required String name, required String email}) {
    profileName = name;
    profileEmail = email;
    notifyListeners();
  }

  void setCompleteNotifications(bool value) {
    completeNotifications = value;
    notifyListeners();
  }

  void setNotificationSound(bool value) {
    notificationSound = value;
    notifyListeners();
  }

  void setVibration(bool value) {
    vibration = value;
    notifyListeners();
  }

  void setQuietHours(bool value) {
    quietHours = value;
    notifyListeners();
  }

  void setReminderMinutes(int value) {
    reminderMinutes = value;
    notifyListeners();
  }
}
