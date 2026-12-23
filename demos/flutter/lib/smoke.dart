import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:openwalnut_voice_ring/openwalnut_voice_ring.dart';

/// Offline packaged-app check. Never requests radio access.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final ring = await OpenWalnutVoiceRing.open('offline');
    final state = await ring.call('state') as Map;
    if (state['connected'] != false || await ring.call('clips') is! List) {
      throw StateError('Unexpected offline response');
    }
    await ring.close();
    stdout.writeln('Desktop session passed');
    exit(0);
  } catch (error) {
    stderr.writeln(error);
    exit(1);
  }
}
