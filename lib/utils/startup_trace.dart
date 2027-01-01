import 'dart:developer';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

/// Opt-in profile markers. Never record account, amounts, or transaction data.
class StartupTrace {
  static const enabled = kProfileMode || bool.fromEnvironment('FLUID_TRACE');
  static bool _painted = false;
  static void mark(String label) {
    if (enabled) Timeline.instantSync('Fluid.$label');
  }

  static Future<T> measure<T>(String label, Future<T> Function() op) async {
    if (!enabled) return op();
    final task = TimelineTask()..start('Fluid.$label');
    try {
      return await op();
    } finally {
      task.finish();
    }
  }

  static void dashboardFrame() {
    if (!enabled || _painted) return;
    _painted = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      mark('localDashboardBuilt');
    });
  }
}
