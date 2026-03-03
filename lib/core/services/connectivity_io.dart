import 'dart:io';

/// Mesurer la latence sur mobile/desktop via Socket
Future<int> measureLatency() async {
  try {
    final stopwatch = Stopwatch()..start();
    
    final socket = await Socket.connect(
      '8.8.8.8',
      53,
      timeout: const Duration(seconds: 3),
    );
    socket.destroy();
    
    stopwatch.stop();
    return stopwatch.elapsedMilliseconds;
  } catch (e) {
    return -1;
  }
}
