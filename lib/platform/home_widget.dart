import 'home_widget_io.dart'
    if (dart.library.js_interop) 'home_widget_web.dart'
    as impl;

/// Widget layar utama HP (Android). Di platform lain tidak melakukan apa-apa.
bool get homeWidgetSupported => impl.supported;

/// Perbarui isi widget.
Future<void> updateHomeWidget({
  required String label,
  required String amount,
  required String today,
}) => impl.update(label: label, amount: amount, today: today);

/// Panggil [onLaunch] dengan alamat (mis. catatku://catat) saat aplikasi
/// dibuka dari widget, termasuk bila aplikasi baru dijalankan karenanya.
void listenHomeWidget(void Function(Uri uri) onLaunch) => impl.listen(onLaunch);
