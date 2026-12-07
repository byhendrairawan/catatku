import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';

/// Menyediakan Repository ke seluruh pohon widget.
class AppScope extends InheritedNotifier<Repository> {
  const AppScope({super.key, required Repository repo, required super.child})
    : super(notifier: repo);

  static Repository repo(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Seperti [repo] tanpa mendaftar sebagai dependen; aman dipanggil di
  /// initState dan callback.
  static Repository read(BuildContext c) =>
      c.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Seperti [repo], tapi null bila tidak ada (mis. di uji widget).
  static Repository? maybeRepo(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;
}

extension Ctx on BuildContext {
  Repository get repo => AppScope.repo(this);

  /// Pakai sidebar (tablet landscape/portrait besar, desktop, web).
  bool get wide => MediaQuery.sizeOf(this).width >= 720;

  /// Sidebar ringkas (ikon saja) di tablet; sidebar penuh di layar lebar.
  bool get rail => MediaQuery.sizeOf(this).width < 1200;

  /// Konten dua kolom bila ruangnya cukup.
  bool get twoCol => MediaQuery.sizeOf(this).width >= 1080;
}
