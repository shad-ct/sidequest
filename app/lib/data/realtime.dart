import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../core/config.dart';

class RealtimeEvent {
  const RealtimeEvent(this.name, this.data);
  final String name;
  final Map<String, dynamic> data;
}

/// Socket.IO connection for registered users. Silent no-op when offline.
class RealtimeService {
  io.Socket? _socket;
  String? _userId;
  String? Function()? _token;
  Timer? _retry;
  final _events = StreamController<RealtimeEvent>.broadcast();

  static const eventNames = [
    'discovery:nearby',
    'encounter:request',
    'encounter:update',
    'friend:request',
    'friend:update',
    'adventure:progress',
    'adventure:participant',
    'adventure:invite',
  ];

  Stream<RealtimeEvent> get events => _events.stream;
  bool get connected => _socket?.connected ?? false;

  void ensureConnected(String userId, String? Function() token) {
    _token = token;
    if (_socket != null && _userId == userId) return;
    _connect(userId);
  }

  void _connect(String userId) {
    disconnect();
    final t = _token?.call();
    if (t == null) return;
    _userId = userId;
    final s = io.io(
      AppConfig.apiBaseUrl,
      io.OptionBuilder().setTransports(['websocket']).setAuth({'token': t}).disableAutoConnect().enableReconnection().build(),
    );
    for (final name in eventNames) {
      s.on(name, (data) => _events.add(RealtimeEvent(name, data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{})));
    }
    // Access tokens are short-lived; on an auth failure rebuild the socket with the latest token.
    s.onConnectError((_) {
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 10), () {
        final id = _userId;
        if (id != null) _connect(id);
      });
    });
    s.connect();
    _socket = s;
  }

  void subscribeAdventure(String id) => _socket?.emit('adventure:subscribe', {'adventureId': id});
  void unsubscribeAdventure(String id) => _socket?.emit('adventure:unsubscribe', {'adventureId': id});

  void disconnect() {
    _retry?.cancel();
    _socket?.dispose();
    _socket = null;
    _userId = null;
  }

  void dispose() {
    disconnect();
    _events.close();
  }
}
