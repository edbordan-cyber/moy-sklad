import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

import '../models/app_settings.dart';
import 'photo_service.dart';

/// Проигрывание сигнала оповещения: системные звуки или свой файл.
class SoundService {
  SoundService._();

  static final SoundService instance = SoundService._();

  final AudioPlayer _player = AudioPlayer();
  final FlutterRingtonePlayer _ringtone = FlutterRingtonePlayer();
  Timer? _stopTimer;

  Future<void> play(AppSettings settings) async {
    await stop();
    switch (settings.ringtone) {
      case RingtoneKind.alarm:
        await _system(AndroidSounds.alarm, asAlarm: true);
        break;
      case RingtoneKind.ringtone:
        await _system(AndroidSounds.ringtone, asAlarm: true);
        break;
      case RingtoneKind.notification:
        await _system(AndroidSounds.notification, asAlarm: true);
        break;
      case RingtoneKind.file:
        final name = settings.soundFile;
        if (name == null || name.isEmpty) {
          await _system(AndroidSounds.notification, asAlarm: true);
          break;
        }
        final file = await PhotoService.instance.soundFile(name);
        if (!await file.exists()) {
          await _system(AndroidSounds.notification, asAlarm: true);
          break;
        }
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.play(DeviceFileSource(file.path));
        _stopTimer = Timer(const Duration(seconds: 8), () => _player.stop());
    }
  }

  Future<void> _system(AndroidSound sound, {required bool asAlarm}) {
    return _ringtone.play(
      android: sound,
      looping: false,
      volume: 1.0,
      asAlarm: asAlarm,
    );
  }

  Future<void> stop() async {
    _stopTimer?.cancel();
    _stopTimer = null;
    await _player.stop();
    await _ringtone.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
