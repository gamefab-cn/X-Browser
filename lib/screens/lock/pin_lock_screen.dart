import 'package:material_ui/material_ui.dart';
import 'package:x_browser/services/auth_service.dart';

class PinLockScreen extends StatefulWidget {
  const PinLockScreen({
    super.key,
    required this.authService,
    required this.biometricEnabled,
    required this.onSuppressedChanged,
  });

  final AuthService authService;
  final bool biometricEnabled;
  final ValueChanged<bool> onSuppressedChanged;

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  String _input = '';
  String? _error;
  bool _verifying = false;
  bool _biometricSupported = false;

  @override
  void initState() {
    super.initState();
    _initBiometric();
  }

  Future<void> _initBiometric() async {
    if (!widget.biometricEnabled) return;
    final available = await widget.authService.isBiometricAvailable();
    if (!mounted) return;
    setState(() => _biometricSupported = available);
    if (available) {
      await _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    widget.onSuppressedChanged(true);
    try {
      final ok = await widget.authService.authenticateBiometric();
      if (mounted && ok) {
        Navigator.of(context).pop(true);
      }
    } finally {
      widget.onSuppressedChanged(false);
    }
  }

  void _appendDigit(String d) {
    if (_verifying || _input.length >= 6) return;
    setState(() {
      _input += d;
      _error = null;
    });
  }

  void _backspace() {
    if (_verifying || _input.isEmpty) return;
    setState(() {
      _input = _input.substring(0, _input.length - 1);
      _error = null;
    });
  }

  Future<void> _verify() async {
    if (_input.length < 4) {
      setState(() => _error = '请输入 4~6 位数字口令');
      return;
    }
    setState(() => _verifying = true);
    final ok = await widget.authService.verifyPin(_input);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _verifying = false;
        _input = '';
        _error = '口令错误，请重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: ThemeData.dark(useMaterial3: true),
      child: Scaffold(
        backgroundColor: const Color(0xFF0F1115),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          title: const Text('安全验证'),
        ),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),
            const Icon(Icons.shield_outlined, size: 42, color: Colors.tealAccent),
            const SizedBox(height: 14),
            const Text(
              '输入私密空间口令',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(6, (index) {
                final filled = index < _input.length;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? Colors.tealAccent : Colors.white24,
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 22,
              child: Text(
                _error ?? '',
                style: TextStyle(color: theme.colorScheme.error, fontSize: 13),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 36),
              child: Column(
                children: [
                  _buildRow(['1', '2', '3']),
                  const SizedBox(height: 12),
                  _buildRow(['4', '5', '6']),
                  const SizedBox(height: 12),
                  _buildRow(['7', '8', '9']),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _buildIconButton(
                        icon: _biometricSupported
                            ? Icons.fingerprint
                            : Icons.backspace_outlined,
                        onPressed: _biometricSupported
                            ? _tryBiometric
                            : _backspace,
                      ),
                      _buildDigitButton('0'),
                      _buildIconButton(
                        icon: _biometricSupported
                            ? Icons.backspace_outlined
                            : Icons.check_circle_outline,
                        onPressed: _biometricSupported ? _backspace : _verify,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_biometricSupported || _input.length >= 4)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: FilledButton(
                  onPressed: _verifying ? null : _verify,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.tealAccent.shade700,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 40,
                      vertical: 12,
                    ),
                  ),
                  child: const Text('解锁'),
                ),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits.map(_buildDigitButton).toList(),
    );
  }

  Widget _buildDigitButton(String digit) {
    return SizedBox(
      width: 72,
      height: 72,
      child: OutlinedButton(
        onPressed: () => _appendDigit(digit),
        style: OutlinedButton.styleFrom(
          shape: const CircleBorder(),
          side: const BorderSide(color: Colors.white24),
          foregroundColor: Colors.white,
        ),
        child: Text(
          digit,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return SizedBox(
      width: 72,
      height: 72,
      child: IconButton(
        onPressed: onPressed,
        icon: Icon(icon, size: 28, color: Colors.white70),
      ),
    );
  }
}
