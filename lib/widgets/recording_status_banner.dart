import 'package:material_ui/material_ui.dart';
import 'package:x_browser/models/recording_status.dart';

class RecordingStatusBanner extends StatelessWidget {
  const RecordingStatusBanner({
    super.key,
    required this.status,
    required this.onStop,
  });

  final RecordingStatus status;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    if (!status.isRecording) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF3A1216),
        border: Border(
          bottom: BorderSide(color: Colors.redAccent.withValues(alpha: 0.4)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: Colors.redAccent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '后台录像中 · ${status.formattedDuration} · ${status.formattedSize}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            onPressed: onStop,
            style: TextButton.styleFrom(
              foregroundColor: Colors.redAccent.shade100,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(Icons.stop_circle_outlined, size: 18),
            label: const Text('停止'),
          ),
        ],
      ),
    );
  }
}
