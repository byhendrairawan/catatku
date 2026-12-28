import 'dart:io';

import 'package:home_widget/home_widget.dart';

bool get supported => Platform.isAndroid;

Future<void> update({
  required String label,
  required String amount,
  required String today,
  required String day,
  required String until,
}) async {
  if (!supported) return;
  try {
    await HomeWidget.saveWidgetData<String>('label', label);
    await HomeWidget.saveWidgetData<String>('amount', amount);
    await HomeWidget.saveWidgetData<String>('today', today);
    await HomeWidget.saveWidgetData<String>('day', day);
    await HomeWidget.saveWidgetData<String>('until', until);
    await HomeWidget.updateWidget(androidName: 'CatatkuWidget');
  } catch (_) {
    // Widget tidak boleh mengganggu aplikasi.
  }
}

void listen(void Function(Uri uri) onLaunch) {
  if (!supported) return;
  HomeWidget.initiallyLaunchedFromHomeWidget()
      .then((u) {
        if (u != null) onLaunch(u);
      })
      .catchError((_) {});
  HomeWidget.widgetClicked.listen((u) {
    if (u != null) onLaunch(u);
  }, onError: (_) {});
}
