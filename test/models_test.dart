import 'package:flutter_test/flutter_test.dart';
import 'package:x_browser/models/recording_status.dart';
import 'package:x_browser/models/vault_media.dart';

void main() {
  test('VaultMedia parses map and formats size and duration', () {
    final video = VaultMedia.fromMap({
      'path': '/data/user/0/com.xbrowser.app/files/private_vault/VID_1.mp4',
      'name': 'VID_1.mp4',
      'isVideo': true,
      'sizeBytes': 5 * 1024 * 1024,
      'modifiedAtMs': 1700000000000,
      'durationMs': 125000,
      'thumbnailPath': '/tmp/thumb.jpg',
    });

    expect(video.isVideo, isTrue);
    expect(video.formattedSize, '5.0 MB');
    expect(video.formattedDuration, '02:05');
  });

  test('RecordingStatus parses map and formats timer and bytes', () {
    final status = RecordingStatus.fromMap({
      'isRecording': true,
      'startedAtMs': 1700000000000,
      'durationSec': 3665,
      'fileSizeBytes': 12 * 1024 * 1024,
      'lensFacing': 'back',
      'quality': 'hd',
      'enableAudio': true,
    });

    expect(status.isRecording, isTrue);
    expect(status.formattedDuration, '01:01:05');
    expect(status.formattedSize, '12.0 MB');
  });
}
