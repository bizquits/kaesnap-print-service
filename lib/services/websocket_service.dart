import 'dart:async';
import 'dart:convert';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../core/constants.dart';
import '../core/logger.dart';
import '../data/models/print_command.dart';
import 'print_queue_service.dart';

enum WsStatus { disconnected, connecting, connected, error }

class WebSocketService {
  final PrintQueueService _queueService;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _reconnectTimer;
  Timer? _pingTimer;

  WsStatus _status = WsStatus.disconnected;
  WsStatus get status => _status;

  String? _url;
  int _reconnectAttempts = 0;
  bool _shouldReconnect = true;

  final _statusController = StreamController<WsStatus>.broadcast();
  Stream<WsStatus> get statusStream => _statusController.stream;

  WebSocketService(this._queueService);

  Future<void> connect(String url) async {
    _url = url;
    _shouldReconnect = true;
    _reconnectAttempts = 0;
    await _connect();
  }

  Future<void> _connect() async {
    if (_status == WsStatus.connecting) return;

    _setStatus(WsStatus.connecting);
    AppLogger.info('WebSocket connecting to $_url');

    try {
      _channel = WebSocketChannel.connect(Uri.parse(_url!));
      await _channel!.ready;

      _setStatus(WsStatus.connected);
      _reconnectAttempts = 0;
      AppLogger.info('WebSocket connected!');

      // Start ping timer
      _startPingTimer();

      // Listen for messages
      _subscription = _channel!.stream.listen(
        _onMessage,
        onError: _onError,
        onDone: _onDone,
        cancelOnError: false,
      );

      // Send hello
      _sendJson({'type': 'hello', 'service': 'thermal_print', 'version': '1.0.0'});

    } catch (e) {
      AppLogger.error('WebSocket connect failed', e);
      _setStatus(WsStatus.error);
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic message) {
    try {
      final data = jsonDecode(message as String) as Map<String, dynamic>;
      AppLogger.debug('WS received: ${data['action']}');

      switch (data['action'] as String? ?? '') {
        case 'print':
          final cmd = PrintCommand.fromJson(data);
          _queueService.enqueue(cmd).then((jobId) {
            _sendJson({
              'type': 'ack',
              'jobId': jobId,
              'status': 'queued',
            });
          }).catchError((e) {
            _sendJson({'type': 'error', 'message': e.toString()});
          });

        case 'cancel':
          final jobId = data['jobId'] as String?;
          if (jobId != null) {
            _queueService.cancelJob(jobId).then((ok) {
              _sendJson({'type': 'ack', 'jobId': jobId, 'status': ok ? 'cancelled' : 'not_found'});
            });
          }

        case 'clear_queue':
          _queueService.clearQueue().then((_) {
            _sendJson({'type': 'ack', 'status': 'cleared'});
          });

        case 'status':
          _sendStatus();

        case 'ping':
          _sendJson({'type': 'pong', 'timestamp': DateTime.now().millisecondsSinceEpoch});
      }
    } catch (e) {
      AppLogger.error('WS message parse error', e);
      _sendJson({'type': 'error', 'message': 'Invalid JSON: $e'});
    }
  }

  void _sendStatus() {
    final state = _queueService.currentState;
    _sendJson({
      'type': 'status',
      'queueSize': state.jobs.length,
      'pending': state.pending,
      'processing': state.processing,
      'totalPrinted': state.totalPrinted,
      'totalFailed': state.totalFailed,
    });
  }

  void _onError(dynamic error) {
    AppLogger.error('WebSocket error', error);
    _setStatus(WsStatus.error);
    _scheduleReconnect();
  }

  void _onDone() {
    AppLogger.warn('WebSocket connection closed');
    _setStatus(WsStatus.disconnected);
    _pingTimer?.cancel();
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!_shouldReconnect || _url == null) return;
    if (AppConstants.wsMaxReconnectAttempts > 0 &&
        _reconnectAttempts >= AppConstants.wsMaxReconnectAttempts) {
      AppLogger.warn('Max reconnect attempts reached');
      return;
    }

    _reconnectTimer?.cancel();
    final delay = _calculateBackoff(_reconnectAttempts);
    _reconnectAttempts++;

    AppLogger.info('Reconnecting in ${delay}s (attempt $_reconnectAttempts)');
    _reconnectTimer = Timer(Duration(seconds: delay), _connect);
  }

  int _calculateBackoff(int attempt) {
    // Exponential backoff: 3, 6, 12, 24, 30, 30...
    return attempt == 0
        ? AppConstants.wsReconnectDelay
        : (AppConstants.wsReconnectDelay * (1 << attempt.clamp(0, 4))).clamp(3, 30);
  }

  void _startPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _sendJson({'type': 'ping'});
    });
  }

  void _sendJson(Map<String, dynamic> data) {
    try {
      _channel?.sink.add(jsonEncode(data));
    } catch (e) {
      AppLogger.error('WS send error', e);
    }
  }

  /// Push event to connected WS client (e.g., print status update)
  void pushEvent(String event, Map<String, dynamic> data) {
    _sendJson({'type': 'event', 'event': event, ...data});
  }

  void _setStatus(WsStatus status) {
    _status = status;
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  Future<void> disconnect() async {
    _shouldReconnect = false;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    await _subscription?.cancel();
    await _channel?.sink.close();
    _setStatus(WsStatus.disconnected);
  }

  void dispose() {
    disconnect();
    _statusController.close();
  }
}