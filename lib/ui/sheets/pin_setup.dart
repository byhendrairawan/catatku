import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../widgets/common.dart';
import '../widgets/pin_pad.dart';
import 'form_parts.dart';

class PinSetup extends StatefulWidget {
  const PinSetup({super.key});
  @override
  State<PinSetup> createState() => _PinSetupState();
}

class _PinSetupState extends State<PinSetup> {
  String a = '', first = '';
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(first.isEmpty ? 'Atur PIN baru' : 'Ulangi PIN'),
        panelBody([
          PinPad(
            value: a,
            onChanged: (v) {
              setState(() => a = v);
              if (v.length < 4) return;
              if (first.isEmpty) {
                setState(() {
                  first = v;
                  a = '';
                });
              } else if (v == first) {
                r.settings.pin = v;
                r.saveSettings();
                Navigator.pop(context);
                toast(context, 'PIN aktif');
              } else {
                setState(() {
                  first = '';
                  a = '';
                });
                toast(context, 'PIN tidak sama, ulangi');
              }
            },
          ),
          if (r.settings.pin.isNotEmpty)
            TextButton(
              onPressed: () {
                r.settings
                  ..pin = ''
                  ..biometric = false;
                r.saveSettings();
                Navigator.pop(context);
                toast(context, 'PIN dimatikan');
              },
              child: const Text('Matikan PIN'),
            ),
        ]),
      ],
    );
  }
}
