import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:x_browser/models/app_settings.dart';
import 'package:x_browser/models/recording_status.dart';
import 'package:x_browser/services/auth_service.dart';
import 'package:x_browser/services/native_camera_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.authService,
    required this.cameraService,
    required this.onSettingsChanged,
    required this.onWipedAll,
  });

  final AppSettings settings;
  final AuthService authService;
  final NativeCameraService cameraService;
  final ValueChanged<AppSettings> onSettingsChanged;
  final VoidCallback onWipedAll;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _biometricSupported = false;
  bool _batteryIgnored = true;
  bool _accessibilityEnabled = false;
  String _vaultPath = '';
  List<VideoResolutionOption> _supportedResolutions =
      VideoResolutionOption.defaultFallbackOptions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStatus();
    _loadResolutions(widget.settings.defaultLens);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.defaultLens != widget.settings.defaultLens) {
      _loadResolutions(widget.settings.defaultLens);
    }
  }

  Future<void> _loadResolutions(String lensFacing) async {
    final options = await widget.cameraService.getSupportedVideoResolutions(
      lensFacing: lensFacing,
    );
    if (!mounted) return;
    setState(() {
      _supportedResolutions = options;
    });
    if (options.isNotEmpty &&
        !options.any((o) => o.key == widget.settings.defaultQuality)) {
      widget.onSettingsChanged(
        widget.settings.copyWith(defaultQuality: options.last.key),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadStatus();
    }
  }

  Future<void> _loadStatus() async {
    final bio = await widget.authService.isBiometricAvailable();
    final battery = await widget.cameraService.isBatteryOptimizationIgnored();
    final acc = await widget.cameraService.isAccessibilityServiceEnabled();
    final path = await widget.cameraService.getVaultPath();
    if (!mounted) return;
    setState(() {
      _biometricSupported = bio;
      _batteryIgnored = battery;
      _accessibilityEnabled = acc;
      _vaultPath = path;
    });
  }

  Future<void> _changePinDialog() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('修改访问口令'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: '当前口令'),
              ),
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: '新口令（4~6 位数字）'),
              ),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: '确认新口令'),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () async {
                final oldPin = oldCtrl.text.trim();
                final newPin = newCtrl.text.trim();
                final confirmPin = confirmCtrl.text.trim();
                if (!AuthService.isValidPinFormat(newPin)) {
                  setDialogState(() => error = '新口令需为 4~6 位数字');
                  return;
                }
                if (newPin != confirmPin) {
                  setDialogState(() => error = '两次新口令不一致');
                  return;
                }
                final ok = await widget.authService.changePin(oldPin, newPin);
                if (!ok) {
                  setDialogState(() => error = '当前口令错误');
                  return;
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('口令已更新')),
                  );
                }
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _wipeVault() async {
    final first = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空私密空间'),
        content: const Text('这将永久删除沙盒内所有照片与视频文件，不可撤销！'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('继续'),
          ),
        ],
      ),
    );
    if (first != true || !mounted) return;

    await widget.cameraService.wipeAllMedia();
    widget.onWipedAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已清空所有沙盒媒体文件')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        _sectionTitle('应用锁与防窥保护'),
        ListTile(
          leading: const Icon(Icons.pin_outlined),
          title: const Text('修改访问口令'),
          subtitle: const Text('用于浏览器地址栏或安全面板解锁'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _changePinDialog,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.fingerprint),
          title: const Text('启用生物识别解锁'),
          subtitle: Text(
            _biometricSupported ? '长按 X 图标时支持指纹/面容快速解锁' : '当前设备未配置或不支持生物识别',
          ),
          value: s.biometricEnabled && _biometricSupported,
          onChanged: _biometricSupported
              ? (v) => widget.onSettingsChanged(s.copyWith(biometricEnabled: v))
              : null,
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('切后台自动锁定回 X Browser'),
          subtitle: Text(_autoLockLabel(s.autoLockSeconds)),
          trailing: DropdownButton<int>(
            value: s.autoLockSeconds,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 0, child: Text('立即锁定')),
              DropdownMenuItem(value: 30, child: Text('30 秒后')),
              DropdownMenuItem(value: 60, child: Text('60 秒后')),
              DropdownMenuItem(value: -1, child: Text('不自动锁定')),
            ],
            onChanged: (v) {
              if (v != null) {
                widget.onSettingsChanged(s.copyWith(autoLockSeconds: v));
              }
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.screenshot_monitor_outlined),
          title: const Text('私密空间防截屏与任务卡片隐藏'),
          subtitle: const Text('开启 FLAG_SECURE，禁止系统截屏/录屏及最近任务缩略图'),
          value: s.secureFlagEnabled,
          onChanged: (v) =>
              widget.onSettingsChanged(s.copyWith(secureFlagEnabled: v)),
        ),
        const Divider(),
        _sectionTitle('音量键快捷录像'),
        SwitchListTile(
          secondary: const Icon(Icons.volume_up_outlined),
          title: const Text('音量键控制录像（+ 开始 / - 停止保存）'),
          subtitle: const Text('按音量加(+)开始后台录像，按音量减(-)停止并保存至私密相册'),
          value: s.volumeKeyEnabled,
          onChanged: (v) =>
              widget.onSettingsChanged(s.copyWith(volumeKeyEnabled: v)),
        ),
        ListTile(
          leading: Icon(
            _accessibilityEnabled
                ? Icons.accessibility_new
                : Icons.accessibility_new_outlined,
            color: _accessibilityEnabled ? Colors.tealAccent : Colors.amber,
          ),
          title: const Text('后台/息屏音量键监听（无障碍服务）'),
          subtitle: Text(
            _accessibilityEnabled
                ? '已开启：在桌面、其他应用或息屏时按音量+即可开始录像'
                : '未开启：仅应用在前台时有效；开启后支持后台与息屏监听（Android 13+ 侧载安装需先在应用信息右上角点“允许受限设置”）',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: TextButton(
            onPressed: () async {
              await widget.cameraService.openAccessibilitySettings();
            },
            child: Text(_accessibilityEnabled ? '已开启' : '去开启'),
          ),
        ),
        const Divider(),
        _sectionTitle('息屏与后台录像保活'),
        ListTile(
          leading: Icon(
            _batteryIgnored ? Icons.battery_saver : Icons.battery_alert,
            color: _batteryIgnored ? Colors.tealAccent : Colors.amber,
          ),
          title: const Text('忽略电池优化（推荐开启）'),
          subtitle: Text(
            _batteryIgnored ? '已加入系统电池白名单，息屏录像更稳定' : '未关闭电池优化，部分手机息屏后可能中断录像',
          ),
          trailing: TextButton(
            onPressed: () async {
              await widget.cameraService.requestIgnoreBatteryOptimization();
              await Future<void>.delayed(const Duration(milliseconds: 600));
              await _loadStatus();
            },
            child: Text(_batteryIgnored ? '已配置' : '去设置'),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.folder_outlined),
          title: const Text('沙盒存储路径'),
          subtitle: Text(
            _vaultPath.isEmpty ? '应用私有沙盒 (filesDir/private_vault)' : _vaultPath,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        const Divider(),
        _sectionTitle('默认拍摄参数'),
        ListTile(
          leading: const Icon(Icons.camera_front_outlined),
          title: const Text('默认摄像头'),
          trailing: DropdownButton<String>(
            value: s.defaultLens,
            underline: const SizedBox.shrink(),
            items: const [
              DropdownMenuItem(value: 'back', child: Text('后置')),
              DropdownMenuItem(value: 'front', child: Text('前置')),
            ],
            onChanged: (v) {
              if (v != null) {
                widget.onSettingsChanged(s.copyWith(defaultLens: v));
              }
            },
          ),
        ),
        ListTile(
          leading: const Icon(Icons.hd_outlined),
          title: const Text('默认录像分辨率'),
          subtitle: const Text('自动读取当前摄像头支持列表'),
          trailing: DropdownButton<String>(
            value: _supportedResolutions.any((o) => o.key == s.defaultQuality)
                ? s.defaultQuality
                : _supportedResolutions.first.key,
            underline: const SizedBox.shrink(),
            items: _supportedResolutions
                .map(
                  (o) => DropdownMenuItem<String>(
                    value: o.key,
                    child: Text(o.displayText),
                  ),
                )
                .toList(),
            onChanged: (v) {
              if (v != null) {
                widget.onSettingsChanged(s.copyWith(defaultQuality: v));
              }
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.nights_stay_outlined),
          title: const Text('夜间模式（自动开启夜景视频）'),
          subtitle: const Text('与浏览器顶栏白天/夜间切换同步，开启后提升低光录像亮度与降噪'),
          value: s.nightModeEnabled,
          onChanged: (v) async {
            widget.onSettingsChanged(s.copyWith(nightModeEnabled: v));
            await widget.cameraService.setNightMode(v);
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.mic_none_outlined),
          title: const Text('默认开启录音'),
          value: s.enableAudio,
          onChanged: (v) =>
              widget.onSettingsChanged(s.copyWith(enableAudio: v)),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.delete_forever_outlined,
              color: Colors.redAccent),
          title: const Text(
            '清空私密空间所有媒体',
            style: TextStyle(color: Colors.redAccent),
          ),
          onTap: _wipeVault,
        ),
      ],
    );
  }

  Widget _sectionTitle(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.tealAccent,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _autoLockLabel(int seconds) {
    switch (seconds) {
      case 0:
        return '切换应用或锁屏后立即回到 X Browser';
      case -1:
        return '仅手动点击“伪装返回”时锁定';
      default:
        return '离开应用超过 $seconds 秒后自动锁定';
    }
  }
}
