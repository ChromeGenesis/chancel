import 'dart:developer' as dev;
import 'package:flutter/foundation.dart';

class Logger {
  static void info(
    dynamic message, [
    dynamic arg1,
    dynamic arg2,
    dynamic arg3,
    dynamic arg4,
    dynamic arg5,
  ]) {
    _log('[INFO]', message, [arg1, arg2, arg3, arg4, arg5]);
  }

  static void warning(
    dynamic message, [
    dynamic arg1,
    dynamic arg2,
    dynamic arg3,
    dynamic arg4,
    dynamic arg5,
  ]) {
    _log('[WARN]', message, [arg1, arg2, arg3, arg4, arg5]);
  }

  static void error(
    dynamic message, [
    dynamic arg1,
    dynamic arg2,
    dynamic arg3,
    dynamic arg4,
    dynamic arg5,
  ]) {
    _log('[ERROR]', message, [arg1, arg2, arg3, arg4, arg5]);
  }

  static void debug(
    dynamic message, [
    dynamic arg1,
    dynamic arg2,
    dynamic arg3,
    dynamic arg4,
    dynamic arg5,
  ]) {
    _log('[DEBUG]', message, [arg1, arg2, arg3, arg4, arg5]);
  }

  static void _log(String prefix, dynamic message, List<dynamic> args) {
    final sArgs = args.where((a) => a != null).toList();
    final formatted =
        '$prefix ${sArgs.isEmpty ? message : [message, ...sArgs].join(' | ')}';
    dev.log(formatted);
    debugPrint(formatted);
  }
}
