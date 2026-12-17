import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Pure black OLED-friendly overlay used during active background recording.
class DarkShieldOverlay extends StatefulWidget {
  const DarkShieldOverlay({super.key});

  @override
  State<DarkShieldOverlay> createState() => _DarkShieldOverlayState();
}

class _DarkShieldOverlayState extends State<DarkShieldOverlay> {
  bool _showHint = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    Future<void>.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _showHint = false);
      }
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _exitShield() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _exitShield,
      onLongPress: _exitShield,
      onTap: () {
        setState(() => _showHint = true);
        Future<void>.delayed(const Duration(seconds: 2), () {
          if (mounted) setState(() => _showHint = false);
        });
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: AnimatedOpacity(
            opacity: _showHint ? 0.38 : 0.0,
            duration: const Duration(milliseconds: 250),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.nights_stay_outlined, color: Colors.white54, size: 28),
                SizedBox(height: 10),
                Text(
                  '暗屏省电录制中\n双击或长按屏幕退出暗屏',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white54, fontSize: 13, height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
