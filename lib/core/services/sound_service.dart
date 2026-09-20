import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_constants.dart';

/// Service for handling in-app sound playback
class SoundService {
  static final AudioPlayer _player = AudioPlayer();

  /// Play a specific sound by name (e.g. 'sounda')
  static Future<void> playSound(String soundName) async {
    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/$soundName.mp3'));
    } catch (e) {
      debugPrint('Error playing sound: $e');
    }
  }

  /// Play the currently configured notification sound
  static Future<void> playCurrentNotificationSound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentSound = prefs.getString('notification_sound') ?? AppConstants.notificationSound;
      await playSound(currentSound);
    } catch (e) {
      debugPrint('Error playing current sound: $e');
    }
  }

  /// Play the currently configured chat notification sound
  static Future<void> playChatNotificationSound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final chatSound = prefs.getString('chat_notification_sound') ?? AppConstants.chatNotificationSound;
      await playSound(chatSound);
    } catch (e) {
      debugPrint('Error playing chat notification sound: $e');
    }
  }

  /// Play a subtle in-screen message received chime (when user is inside the chat room)
  static Future<void> playChatInScreenSound() async {
    try {
      await playSound('soundc');
    } catch (e) {
      debugPrint('Error playing chat in-screen sound: $e');
    }
  }

  /// Stop any currently playing sound
  static Future<void> stop() async {
    await _player.stop();
  }
}
