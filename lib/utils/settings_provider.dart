import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flame_audio/flame_audio.dart';

enum HapticStrength { light, medium, heavy }

class SettingsProvider extends ChangeNotifier {
  static final SettingsProvider instance = SettingsProvider._internal();
  factory SettingsProvider() => instance;
  SettingsProvider._internal();

  bool _musicEnabled = true;
  bool _sfxEnabled = true;
  bool _vibrationEnabled = true;

  bool get musicEnabled => _musicEnabled;
  bool get sfxEnabled => _sfxEnabled;
  bool get vibrationEnabled => _vibrationEnabled;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _musicEnabled = prefs.getBool('music_enabled') ?? true;
    _sfxEnabled = prefs.getBool('sfx_enabled') ?? true;
    _vibrationEnabled = prefs.getBool('vibration_enabled') ?? true;
    notifyListeners();
  }

  Future<void> toggleMusic() async {
    _musicEnabled = !_musicEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('music_enabled', _musicEnabled);
    notifyListeners();

    // Toggle background music instantly
    if (_musicEnabled) {
      FlameAudio.bgm.play('bgm.mp3', volume: 0.5);
    } else {
      FlameAudio.bgm.stop();
    }
  }

  Future<void> toggleSfx() async {
    _sfxEnabled = !_sfxEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('sfx_enabled', _sfxEnabled);
    notifyListeners();
  }

  Future<void> toggleVibration() async {
    _vibrationEnabled = !_vibrationEnabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('vibration_enabled', _vibrationEnabled);
    notifyListeners();
    if (_vibrationEnabled) haptic(HapticStrength.medium);
  }

  /// Vibrates the phone, if the player hasn't turned vibration off.
  void haptic(HapticStrength strength) {
    if (!_vibrationEnabled) return;
    switch (strength) {
      case HapticStrength.light:
        HapticFeedback.lightImpact();
      case HapticStrength.medium:
        HapticFeedback.mediumImpact();
      case HapticStrength.heavy:
        HapticFeedback.heavyImpact();
    }
  }
}
