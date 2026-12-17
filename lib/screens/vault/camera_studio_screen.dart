import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:x_browser/models/app_settings.dart';
import 'package:x_browser/models/recording_status.dart';
import 'package:x_browser/services/native_camera_service.dart';
import 'package:x_browser/widgets/dark_shield_overlay.dart';

class CameraStudioScreen extends StatefulWidget {
  const CameraStudioScreen({
    super.key,
    required this.cameraService,
    required this.settings,
    required this.recordingStatus,
    required this.isActiveTab,
    required this.onSuppressedChanged,
    required this.onLockToBrowser,
    required this.onMediaCaptured,
  });

  final NativeCameraService cameraService;
  final AppSettings settings;
  final RecordingStatus recordingStatus;
  final bool isActiveTab;
  final ValueChanged<bool> onSuppressedChanged;
  final VoidCallback onLockToBrowser;
  final VoidCallback onMediaCaptured;

  @override
  State<CameraStudioScreen> createState() => _CameraStudioScreenState();
}

class _CameraStudioScreenState extends State<CameraStudioScreen>
    with WidgetsBindingObserver {
  CameraPreviewInfo? _previewInfo;
  String? _previewError;
  bool _hasPermission = false;
  bool _busy = false;
  bool _takingPhoto = false;

  late String _lensFacing;
  late String _quality;
  late bool _enableAudio;
  List<VideoResolutionOption> _supportedResolutions =
      VideoResolutionOption.defaultFallbackOptions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lensFacing = widget.settings.defaultLens;
    _quality = widget.settings.defaultQuality;
    _enableAudio = widget.settings.enableAudio;
    _loadSupportedResolutions();
    _initCamera();
  }

  Future<void> _loadSupportedResolutions() async {
    final options = await widget.cameraService.getSupportedVideoResolutions(
      lensFacing: _lensFacing,
    );
    if (!mounted) return;
    setState(() {
      _supportedResolutions = options;
      if (!_supportedResolutions.any((o) => o.key == _quality)) {
        _quality = _supportedResolutions.last.key;
      }
    });
  }

  @override
  void didUpdateWidget(covariant CameraStudioScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveTab != widget.isActiveTab) {
      if (widget.isActiveTab && !widget.recordingStatus.isRecording) {
        _startPreviewIfReady();
      } else if (!widget.isActiveTab) {
        _stopPreview();
      }
    }
    if (oldWidget.recordingStatus.isRecording &&
        !widget.recordingStatus.isRecording &&
        widget.isActiveTab) {
      _startPreviewIfReady();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.isActiveTab &&
        !widget.recordingStatus.isRecording &&
        _hasPermission) {
      _startPreviewIfReady();
    } else if (state == AppLifecycleState.paused) {
      if (!widget.recordingStatus.isRecording) {
        _stopPreview();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPreview();
    super.dispose();
  }

  Future<void> _initCamera() async {
    final granted = await _ensurePermissions(needAudio: _enableAudio);
    if (!mounted) return;
    setState(() => _hasPermission = granted);
    if (granted && widget.isActiveTab && !widget.recordingStatus.isRecording) {
      await _startPreviewIfReady();
    }
  }

  Future<bool> _ensurePermissions({required bool needAudio}) async {
    widget.onSuppressedChanged(true);
    try {
      final camStatus = await Permission.camera.request();
      if (!camStatus.isGranted) {
        return false;
      }
      if (needAudio) {
        await Permission.microphone.request();
      }
      await Permission.notification.request();
      return true;
    } on MissingPluginException {
      return false;
    } finally {
      widget.onSuppressedChanged(false);
    }
  }

  Future<void> _startPreviewIfReady() async {
    if (_busy || widget.recordingStatus.isRecording || !_hasPermission) return;
    setState(() {
      _busy = true;
      _previewError = null;
    });
    try {
      final info = await widget.cameraService.startPreview(
        lensFacing: _lensFacing,
      );
      if (mounted) {
        setState(() => _previewInfo = info);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _previewError = '预览初始化失败: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopPreview() async {
    if (_previewInfo != null) {
      setState(() => _previewInfo = null);
    }
    await widget.cameraService.stopPreview();
  }

  Future<void> _toggleLens() async {
    if (widget.recordingStatus.isRecording) return;
    setState(() {
      _lensFacing = _lensFacing == 'back' ? 'front' : 'back';
    });
    await _loadSupportedResolutions();
    await _startPreviewIfReady();
  }

  Future<void> _takePhoto() async {
    if (_takingPhoto) return;
    if (!_hasPermission) {
      await _initCamera();
      if (!_hasPermission) return;
    }
    setState(() => _takingPhoto = true);
    try {
      final media = await widget.cameraService.takePhoto(
        lensFacing: _lensFacing,
      );
      widget.onMediaCaptured();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('已保存私密照片 (${media.formattedSize})，已自动抹除 EXIF'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('拍照失败: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _takingPhoto = false);
    }
  }

  Future<void> _startRecording() async {
    final granted = await _ensurePermissions(needAudio: _enableAudio);
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('需要相机权限才能录像')),
      );
      return;
    }
    setState(() => _hasPermission = true);
    await _stopPreview();
    try {
      await widget.cameraService.startVideoRecording(
        lensFacing: _lensFacing,
        quality: _quality,
        enableAudio: _enableAudio,
        nightMode: widget.settings.nightModeEnabled,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('启动后台录像失败: $e')),
        );
        await _startPreviewIfReady();
      }
    }
  }

  Future<void> _stopRecording() async {
    try {
      await widget.cameraService.stopVideoRecording();
      widget.onMediaCaptured();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('停止录像失败: $e')),
        );
      }
    }
  }

  void _openDarkShield() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: true,
        pageBuilder: (_, _, _) => const DarkShieldOverlay(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.recordingStatus.isRecording) {
      return _buildActiveRecordingView();
    }
    if (!_hasPermission) {
      return _buildPermissionView();
    }
    return _buildIdleCameraView();
  }

  Widget _buildPermissionView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_off_outlined,
                size: 56, color: Colors.white54),
            const SizedBox(height: 14),
            const Text(
              '需要相机权限以进行私密拍照与后台录像',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(
              '所有媒体文件仅保存在应用私有沙盒目录，不会进入系统相册。',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 13),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _initCamera,
              icon: const Icon(Icons.security),
              label: const Text('授予权限'),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: openAppSettings,
              child: const Text('前往系统设置'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdleCameraView() {
    return Column(
      children: [
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_previewInfo != null && _previewInfo!.textureId >= 0)
                  Center(
                    child: AspectRatio(
                      aspectRatio: _previewInfo!.displayAspectRatio,
                      child: Texture(textureId: _previewInfo!.textureId),
                    ),
                  )
                else
                  Center(
                    child: _previewError != null
                        ? Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _previewError!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.white70),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: _startPreviewIfReady,
                                  child: const Text('重试预览'),
                                ),
                              ],
                            ),
                          )
                        : const CircularProgressIndicator(),
                  ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock,
                            size: 14, color: Colors.tealAccent),
                        const SizedBox(width: 6),
                        Text(
                          '沙盒隔离 · ${_lensFacing == 'back' ? '后置' : '前置'}${widget.settings.nightModeEnabled ? ' · 夜景视频' : ''}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: IconButton.filledTonal(
                    onPressed: _toggleLens,
                    icon: const Icon(Icons.cameraswitch_outlined),
                    tooltip: '切换镜头',
                  ),
                ),
              ],
            ),
          ),
        ),
        _buildIdleControlPanel(),
      ],
    );
  }

  Widget _buildIdleControlPanel() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: const BoxDecoration(
        color: Color(0xFF171A21),
        border: Border(top: BorderSide(color: Colors.white10)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Text('画质:', style: TextStyle(color: Colors.white70)),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _supportedResolutions.map((option) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(option.label),
                          selected: _quality == option.key,
                          onSelected: (_) =>
                              setState(() => _quality = option.key),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              FilterChip(
                avatar: Icon(
                  _enableAudio ? Icons.mic : Icons.mic_off,
                  size: 16,
                ),
                label: Text(_enableAudio ? '录音' : '静音'),
                selected: _enableAudio,
                onSelected: (v) => setState(() => _enableAudio = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _takingPhoto ? null : _takePhoto,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: Colors.white24),
                  ),
                  icon: _takingPhoto
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.camera_alt_outlined),
                  label: const Text('私密拍照'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: _startRecording,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent.shade400,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.fiber_manual_record),
                  label: const Text('开始息屏/后台录像'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveRecordingView() {
    final status = widget.recordingStatus;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1E26),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: const BoxDecoration(
                            color: Colors.redAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          '前台服务后台录像运行中',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.redAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      status.formattedDuration,
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${status.formattedSize} · ${status.lensFacing == 'front' ? '前置' : '后置'} · ${status.quality.toUpperCase()} · ${status.enableAudio ? '含音频' : '静音'} · ${status.nightMode ? '夜景视频' : '白天模式'}',
                      style: const TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline,
                              size: 18, color: Colors.tealAccent),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '支持直接按电源键息屏、切回桌面或伪装返回 X Browser，录像将在后台持续写入私密沙盒。',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.white70),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openDarkShield,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.nights_stay_outlined),
                      label: const Text('暗屏省电'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: widget.onLockToBrowser,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.public),
                      label: const Text('伪装后台'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _takingPhoto ? null : _takePhoto,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('录像中抓拍照片'),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _stopRecording,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('停止并保存到私密相册'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
