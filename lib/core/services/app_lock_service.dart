import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppLockBridge {
  AppLockBridge._();

  static const MethodChannel _channel =
      MethodChannel('com.zapi.chat/media_bridge');

  static bool isPromptActive = false;

  static Future<bool> isDeviceAuthAvailable() async {
    if (!Platform.isAndroid) return false;
    try {
      final result =
          await _channel.invokeMethod<bool>('isDeviceAuthAvailable');
      return result == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> authenticateWithDevice({
    String title = 'Desbloquear Zapi',
    String subtitle = 'Confirme sua biometria ou senha do celular',
  }) async {
    if (!Platform.isAndroid) return false;
    isPromptActive = true;
    try {
      final result = await _channel.invokeMethod<bool>(
        'authenticateWithDevice',
        {
          'title': title,
          'subtitle': subtitle,
        },
      );
      return result == true;
    } catch (_) {
      return false;
    } finally {
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        isPromptActive = false;
      });
    }
  }

  static Future<void> setScreenSecure(bool enabled) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>(
        'setScreenSecure',
        {'enabled': enabled},
      );
    } catch (_) {}
  }

  static Future<Map<String, dynamic>?> readSecureLockData() async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel.invokeMethod<dynamic>('readSecureLockData');
      if (raw is Map) {
        return raw.map((key, value) => MapEntry(key.toString(), value));
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> writeSecureLockData(Map<String, dynamic> data) async {
    if (!Platform.isAndroid) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('writeSecureLockData', data);
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearSecureLockData() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<bool>('clearSecureLockData');
    } catch (_) {}
  }
}

class AppLockController extends Notifier<bool> {
  @override
  bool build() => false;

  void lock() {
    if (!state) state = true;
  }

  void unlock() {
    if (state) state = false;
  }
}

final appLockControllerProvider =
    NotifierProvider<AppLockController, bool>(AppLockController.new);
