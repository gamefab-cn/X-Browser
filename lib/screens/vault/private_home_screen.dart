import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:x_browser/models/app_settings.dart';
import 'package:x_browser/models/recording_status.dart';
import 'package:x_browser/screens/vault/camera_studio_screen.dart';
import 'package:x_browser/screens/vault/gallery_screen.dart';
import 'package:x_browser/screens/vault/settings_screen.dart';
import 'package:x_browser/services/auth_service.dart';
import 'package:x_browser/services/native_camera_service.dart';
import 'package:x_browser/widgets/recording_status_banner.dart';

class PrivateHomeScreen extends StatefulWidget {
  const PrivateHomeScreen({
    super.key,
    required this.authService,
    required this.cameraService,
    required this.settings,
    required this.onSettingsChanged,
    required this.onSuppressedChanged,
    required this.onLockToBrowser,
  });

  final AuthService authService;
  final NativeCameraService cameraService;
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;
  final ValueChanged<bool> onSuppressedChanged;
  final VoidCallback onLockToBrowser;

  @override
  State<PrivateHomeScreen> createState() => _PrivateHomeScreenState();
}

class _PrivateHomeScreenState extends State<PrivateHomeScreen> {
  int _tabIndex = 0;
  int _galleryRefreshSignal = 0;
  RecordingStatus _recordingStatus = const RecordingStatus();
  StreamSubscription<RecordingStatus>? _statusSub;

  @override
  void initState() {
    super.initState();
    _syncRecordingStatus();
    _statusSub = widget.cameraService.statusStream.listen((status) {
      if (!mounted) return;
      final wasRecording = _recordingStatus.isRecording;
      setState(() => _recordingStatus = status);
      if (wasRecording && !status.isRecording) {
        setState(() => _galleryRefreshSignal++);
        if (status.error != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('录像异常: ${status.error}')),
          );
        } else if (status.savedPath != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('后台录像已保存到私密相册')),
          );
        }
      }
    });
  }

  Future<void> _syncRecordingStatus() async {
    try {
      final status = await widget.cameraService.getRecordingStatus();
      if (mounted) {
        setState(() => _recordingStatus = status);
      }
    } catch (_) {
      // Ignore in widget test environments
    }
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final darkTheme = ThemeData(
      brightness: Brightness.dark,
      colorSchemeSeed: Colors.teal,
      useMaterial3: true,
      scaffoldBackgroundColor: const Color(0xFF0F1115),
    );

    return Theme(
      data: darkTheme,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF151820),
          title: const Row(
            children: [
              Icon(Icons.shield, color: Colors.tealAccent, size: 20),
              SizedBox(width: 8),
              Text('私密空间', style: TextStyle(fontSize: 18)),
            ],
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.tonalIcon(
                onPressed: widget.onLockToBrowser,
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: const Text('伪装返回'),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            RecordingStatusBanner(
              status: _recordingStatus,
              onStop: () => widget.cameraService.stopVideoRecording(),
            ),
            Expanded(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  CameraStudioScreen(
                    cameraService: widget.cameraService,
                    settings: widget.settings,
                    recordingStatus: _recordingStatus,
                    isActiveTab: _tabIndex == 0,
                    onSuppressedChanged: widget.onSuppressedChanged,
                    onLockToBrowser: widget.onLockToBrowser,
                    onMediaCaptured: () {
                      setState(() => _galleryRefreshSignal++);
                    },
                  ),
                  GalleryScreen(
                    cameraService: widget.cameraService,
                    refreshSignal: _galleryRefreshSignal,
                  ),
                  SettingsScreen(
                    settings: widget.settings,
                    authService: widget.authService,
                    cameraService: widget.cameraService,
                    onSettingsChanged: widget.onSettingsChanged,
                    onWipedAll: () {
                      setState(() => _galleryRefreshSignal++);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) {
            setState(() {
              _tabIndex = i;
              if (i == 1) {
                _galleryRefreshSignal++;
              }
            });
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.camera_outlined),
              selectedIcon: Icon(Icons.camera),
              label: '私密拍摄',
            ),
            NavigationDestination(
              icon: Icon(Icons.photo_library_outlined),
              selectedIcon: Icon(Icons.photo_library),
              label: '私密相册',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune),
              label: '隐私设置',
            ),
          ],
        ),
      ),
    );
  }
}
