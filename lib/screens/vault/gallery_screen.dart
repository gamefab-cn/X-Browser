import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:x_browser/models/vault_media.dart';
import 'package:x_browser/screens/vault/media_viewer_screen.dart';
import 'package:x_browser/services/native_camera_service.dart';

enum _GalleryFilter { all, photos, videos }

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    super.key,
    required this.cameraService,
    required this.refreshSignal,
  });

  final NativeCameraService cameraService;
  final int refreshSignal;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  List<VaultMedia> _allMedia = const [];
  bool _loading = true;
  _GalleryFilter _filter = _GalleryFilter.all;
  final Set<String> _selectedPaths = <String>{};

  bool get _selectionMode => _selectedPaths.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadMedia();
  }

  @override
  void didUpdateWidget(covariant GalleryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadMedia();
    }
  }

  Future<void> _loadMedia() async {
    setState(() => _loading = true);
    try {
      final items = await widget.cameraService.listMedia();
      if (mounted) {
        setState(() {
          _allMedia = items;
          _selectedPaths.removeWhere(
            (p) => !items.any((item) => item.path == p),
          );
        });
      }
    } catch (_) {
      // Ignore transient read failure in non-Android test mode
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<VaultMedia> get _filteredMedia {
    switch (_filter) {
      case _GalleryFilter.all:
        return _allMedia;
      case _GalleryFilter.photos:
        return _allMedia.where((m) => !m.isVideo).toList();
      case _GalleryFilter.videos:
        return _allMedia.where((m) => m.isVideo).toList();
    }
  }

  int get _totalBytes =>
      _allMedia.fold<int>(0, (sum, item) => sum + item.sizeBytes);

  String _formatBytes(int bytes) {
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _deleteSelected() async {
    final count = _selectedPaths.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('删除选中的 $count 项'),
        content: const Text('删除后无法恢复，确认永久删除？'),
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
    if (confirmed != true) return;

    for (final path in _selectedPaths.toList()) {
      await widget.cameraService.deleteMedia(path);
    }
    _selectedPaths.clear();
    await _loadMedia();
  }

  Future<void> _openMedia(VaultMedia item) async {
    if (_selectionMode) {
      setState(() {
        if (_selectedPaths.contains(item.path)) {
          _selectedPaths.remove(item.path);
        } else {
          _selectedPaths.add(item.path);
        }
      });
      return;
    }

    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MediaViewerScreen(
          media: item,
          cameraService: widget.cameraService,
        ),
      ),
    );
    if (deleted == true) {
      await _loadMedia();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _filteredMedia;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: [
              ChoiceChip(
                label: Text('全部 (${_allMedia.length})'),
                selected: _filter == _GalleryFilter.all,
                onSelected: (_) => setState(() => _filter = _GalleryFilter.all),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('照片'),
                selected: _filter == _GalleryFilter.photos,
                onSelected: (_) =>
                    setState(() => _filter = _GalleryFilter.photos),
              ),
              const SizedBox(width: 6),
              ChoiceChip(
                label: const Text('视频'),
                selected: _filter == _GalleryFilter.videos,
                onSelected: (_) =>
                    setState(() => _filter = _GalleryFilter.videos),
              ),
              const Spacer(),
              if (_selectionMode)
                IconButton(
                  onPressed: _deleteSelected,
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.redAccent),
                  tooltip: '删除选中',
                )
              else
                IconButton(
                  onPressed: _loadMedia,
                  icon: const Icon(Icons.refresh),
                  tooltip: '刷新',
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Row(
            children: [
              Text(
                '私有沙盒占用: ${_formatBytes(_totalBytes)}',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const Spacer(),
              if (_selectionMode)
                GestureDetector(
                  onTap: () => setState(() => _selectedPaths.clear()),
                  child: Text(
                    '已选 ${_selectedPaths.length} 项 (点击取消)',
                    style: const TextStyle(
                        color: Colors.tealAccent, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.photo_library_outlined,
                              size: 54, color: Colors.white30),
                          SizedBox(height: 12),
                          Text(
                            '私密相册为空',
                            style: TextStyle(color: Colors.white60),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '拍摄的照片与后台录像将自动存放在此处',
                            style:
                                TextStyle(color: Colors.white38, fontSize: 12),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadMedia,
                      child: GridView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final selected = _selectedPaths.contains(item.path);
                          return _buildGridTile(item, selected);
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildGridTile(VaultMedia item, bool selected) {
    final thumbFilePath = item.isVideo ? item.thumbnailPath : item.path;
    final hasThumb =
        thumbFilePath != null && File(thumbFilePath).existsSync();

    return GestureDetector(
      onTap: () => _openMedia(item),
      onLongPress: () {
        setState(() {
          if (selected) {
            _selectedPaths.remove(item.path);
          } else {
            _selectedPaths.add(item.path);
          }
        });
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: hasThumb
                ? Image.file(
                    File(thumbFilePath),
                    fit: BoxFit.cover,
                    cacheWidth: 360,
                  )
                : Container(
                    color: const Color(0xFF1F242D),
                    child: Icon(
                      item.isVideo
                          ? Icons.videocam_outlined
                          : Icons.image_outlined,
                      color: Colors.white38,
                      size: 32,
                    ),
                  ),
          ),
          if (item.isVideo)
            Positioned(
              left: 6,
              right: 6,
              bottom: 6,
              child: Row(
                children: [
                  const Icon(Icons.play_arrow,
                      size: 15, color: Colors.white),
                  const SizedBox(width: 2),
                  Text(
                    item.formattedDuration,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                    ),
                  ),
                ],
              ),
            ),
          if (selected)
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                color: Colors.tealAccent.withValues(alpha: 0.28),
                border: Border.all(color: Colors.tealAccent, width: 2),
              ),
              alignment: Alignment.topRight,
              padding: const EdgeInsets.all(4),
              child: const Icon(
                Icons.check_circle,
                color: Colors.tealAccent,
                size: 20,
              ),
            ),
        ],
      ),
    );
  }
}
