import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../data/sync.dart';

/// Menyediakan Repository & SyncService ke seluruh pohon widget.
class AppScope extends InheritedNotifier<Repository> {
  const AppScope({super.key, required Repository repo, required this.sync, required super.child}) : super(notifier: repo);
  final SyncService sync;

  static AppScope _of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!;
  static Repository repo(BuildContext c) => _of(c).notifier!;
  static SyncService syncOf(BuildContext c) => _of(c).sync;
}

extension Ctx on BuildContext {
  Repository get repo => AppScope.repo(this);
  SyncService get sync => AppScope.syncOf(this);
  bool get wide => MediaQuery.sizeOf(this).width >= 900;
}
