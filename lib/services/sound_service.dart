import 'dart:async';

import 'package:audioplayers/audioplayers.dart';

import '../models/app_settings.dart';
import 'photo_service.dart';

/// Проигрывание сигнала оповещения: системные звуки из assets или свой файл.
class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  final AudioPlayer _player = AudioPlayer();
  Timer? _stopTimer;

  /// Системные звуки (из assets, так как flutter_ringtone_player убран).
  static const _systemSounds = {
    'alarm': 'lib/assets/sounds/alarm.wav',
    'ringtone': 'lib/assets/sounds/ringtone.wav',
    'notification': 'lib/assets/sounds/notification.wav',
  };

  Future<void> play(AppSettings settings) async {
    await stop();
    switch (settings.ringtone) {
      case RingtoneKind.alarm:
      case RingtoneKind.ringtone:
      case RingtoneKind.notification:
        final asset =
            _systemSounds[settings.ringtone.name] ??
            _systemSounds['notification']!;
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.play(AssetSource(asset));
        _stopTimer = Timer(const Duration(seconds: 8), () => _player.stop());
        break;
      case RingtoneKind.file:
        final name = settings.soundFile;
        if (name == null || name.isEmpty) {
          await _playSystem('notification');
          break;
        }
        final file = await PhotoService.instance.soundFile(name);
        if (!await file.exists()) {
          await _playSystem('notification');
          break;
        }
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.play(DeviceFileSource(file.path));
        _stopTimer = Timer(const Duration(seconds: 8), () => _player.stop());
        break;
    }
  }

  Future<void> _playSystem(String kind) async {
    final asset = _systemSounds[kind] ?? _systemSounds['notification']!;
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.play(AssetSource(asset));
    _stopTimer = Timer(const Duration(seconds: 8), () => _player.stop());
  }

  Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    await _player.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
