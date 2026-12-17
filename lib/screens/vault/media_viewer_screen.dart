import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';
import 'package:x_browser/models/vault_media.dart';
import 'package:x_browser/services/native_camera_service.dart';

class MediaViewerScreen extends StatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.media,
    required this.cameraService,
  });

  final VaultMedia media;
  final NativeCameraService cameraService;

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  String? _videoError;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    if (widget.media.isVideo) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.file(File(widget.media.path));
    _videoController = controller;
    try {
      await controller.initialize();
      controller.addListener(() {
        if (mounted) setState(() {});
      });
      if (mounted) {
        setState(() => _videoReady = true);
        await controller.play();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _videoError = '无法播放该视频: $e');
      }
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('导出到系统相册'),
        content: const Text('导出后该文件将对系统相册和其他应用可见，确认导出？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认导出'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _exporting = true);
    final ok = await widget.cameraService.exportToGallery(widget.media);
    if (!mounted) return;
    setState(() => _exporting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '已导出到系统相册 DCIM/XBrowser' : '导出失败')),
    );
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('彻底删除'),
        content: const Text('文件将从私密沙盒永久删除且无法恢复，确认删除？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await widget.cameraService.deleteMedia(widget.media.path);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('删除失败')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          widget.media.name,
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          IconButton(
            onPressed: _exporting ? null : _export,
            icon: _exporting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
            tooltip: '导出到系统相册',
          ),
          IconButton(
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            tooltip: '永久删除',
          ),
        ],
      ),
      body: widget.media.isVideo ? _buildVideoBody() : _buildPhotoBody(),
    );
  }

  Widget _buildPhotoBody() {
    return Center(
      child: InteractiveViewer(
        minScale: 0.8,
        maxScale: 4.0,
        child: Image.file(
          File(widget.media.path),
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildVideoBody() {
    if (_videoError != null) {
      return Center(
        child: Text(
          _videoError!,
          style: const TextStyle(color: Colors.white70),
        ),
      );
    }
    final controller = _videoController;
    if (!_videoReady || controller == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final value = controller.value;
    return Column(
      children: [
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio:
                  value.aspectRatio > 0 ? value.aspectRatio : (16 / 9),
              child: VideoPlayer(controller),
            ),
          ),
        ),
        Container(
          color: const Color(0xFF14161B),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            children: [
              VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: Colors.tealAccent,
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white12,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (value.isPlaying) {
                        controller.pause();
                      } else {
                        controller.play();
                      }
                    },
                    icon: Icon(
                      value.isPlaying ? Icons.pause_circle : Icons.play_circle,
                      size: 34,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '${_fmt(value.position)} / ${_fmt(value.duration)}',
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                  const Spacer(),
                  Text(
                    widget.media.formattedSize,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}
