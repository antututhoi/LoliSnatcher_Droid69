import 'dart:io';

import 'package:flutter/services.dart';

import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/utils/logger.dart';

/// 69 mod: keeps downloads running while another app is open (Android foreground service)
/// and shows them in one notification: "3 of 20", a bar, and a Stop button.
class Mod69DownloadNotifier {
  Mod69DownloadNotifier._();

  static const MethodChannel _channel = MethodChannel('com.noaisu.loliSnatcher/mod69_downloads');

  static bool _running = false;
  static DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);
  static int _handled = 0;
  static int _saved = 0;
  static int _exists = 0;
  static int _failed = 0;
  static int _cancelled = 0;

  static void start() {
    if (!Platform.isAndroid || _running) return;
    _running = true;
    _handled = _saved = _exists = _failed = _cancelled = 0;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'stop') SnatchHandler.instance.mod69StopAll();
    });
    update(force: true);
  }

  static void itemHandled() {
    if (!_running) return;
    _handled++;
    update(force: true);
  }

  static void groupDone({required int all, required int exists, required int failed, required int cancelled}) {
    _saved += (all - exists - failed - cancelled).clamp(0, all);
    _exists += exists;
    _failed += failed;
    _cancelled += cancelled;
  }

  static void update({bool force = false}) {
    if (!_running) return;
    final now = DateTime.now();
    // Android drops notification updates that come too fast
    if (!force && now.difference(_last).inMilliseconds < 800) return;
    _last = now;

    final h = SnatchHandler.instance;
    final inGroup = h.current.value?.booruItems.length ?? 0;
    final leftInGroup = (inGroup - h.queueProgress.value).clamp(0, inGroup);
    final waiting = h.queuedList.fold<int>(0, (sum, q) => sum + q.booruItems.length);
    final all = _handled + leftInGroup + waiting;
    final got = h.received.value;
    final size = h.total.value;
    final saving = size > 0 && got >= size;
    _send('update', {
      'number': (_handled + 1).clamp(1, all < 1 ? 1 : all),
      'all': all < 1 ? 1 : all,
      // -1 = no percent known (starting, converting, saving)
      'percent': size > 0 && !saving ? (got * 100 ~/ size).clamp(0, 100) : -1,
      'saving': saving,
      'got': got,
      'size': size,
    });
  }

  static void finish() {
    if (!_running) return;
    _running = false;
    _send('finish', {'ok': _saved, 'exists': _exists, 'failed': _failed, 'cancelled': _cancelled});
  }

  static Future<void> _send(String method, Map<String, dynamic> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (e, s) {
      Logger.Inst().log(e.toString(), 'Mod69DownloadNotifier', method, LogTypes.exception, s: s);
    }
  }
}
