import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import '../core/constants.dart';
import '../core/logger.dart';
import '../data/models/print_command.dart';
import 'print_queue_service.dart';

class HttpServerService {
  final PrintQueueService _queueService;

  HttpServer? _server;
  bool _isRunning = false;
  bool get isRunning => _isRunning;

  HttpServerService(this._queueService);

  Future<void> start() async {
    if (_isRunning) return;

    final router = Router()
      ..post('/print', _handlePrint)
      ..post('/cancel', _handleCancel)
      ..post('/clear', _handleClear)
      ..get('/status', _handleStatus)
      ..get('/queue', _handleQueue)
      ..get('/health', _handleHealth);

    final handler = const Pipeline()
        .addMiddleware(_corsMiddleware())
        .addMiddleware(logRequests())
        .addHandler(router.call);

    try {
      _server = await shelf_io.serve(
        handler,
        InternetAddress.anyIPv4,
        AppConstants.httpPort,
      );
      _isRunning = true;
      AppLogger.info('HTTP server started on port ${AppConstants.httpPort}');
    } catch (e) {
      AppLogger.error('Failed to start HTTP server', e);
      rethrow;
    }
  }

  /// POST /print
  /// Body: { "action": "print", "image_url": "...", "contrast": 1.4, ... }
  Future<Response> _handlePrint(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final command = PrintCommand.fromJson(json);

      if (command.imageUrl == null && (command.imageBytes?.isEmpty ?? true)) {
        return _jsonResponse({'error': 'image_url or image_bytes required'}, 400);
      }

      final jobId = await _queueService.enqueue(command);
      return _jsonResponse({
        'success': true,
        'jobId': jobId,
        'message': 'Print job queued',
        'queuePosition': _queueService.currentState.pending,
      });
    } catch (e) {
      AppLogger.error('HTTP /print error', e);
      return _jsonResponse({'error': e.toString()}, 500);
    }
  }

  /// POST /cancel
  Future<Response> _handleCancel(Request req) async {
    try {
      final body = await req.readAsString();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final jobId = json['jobId'] as String?;
      if (jobId == null) return _jsonResponse({'error': 'jobId required'}, 400);

      final cancelled = await _queueService.cancelJob(jobId);
      return _jsonResponse({'success': cancelled, 'jobId': jobId});
    } catch (e) {
      return _jsonResponse({'error': e.toString()}, 500);
    }
  }

  /// POST /clear
  Future<Response> _handleClear(Request req) async {
    await _queueService.clearQueue();
    return _jsonResponse({'success': true, 'message': 'Queue cleared'});
  }

  /// GET /status
  Future<Response> _handleStatus(Request req) async {
    final state = _queueService.currentState;
    return _jsonResponse({
      'service': 'thermal_print_service',
      'version': '1.0.0',
      'queue': {
        'total': state.jobs.length,
        'pending': state.pending,
        'processing': state.processing,
        'totalPrinted': state.totalPrinted,
        'totalFailed': state.totalFailed,
      },
    });
  }

  /// GET /queue
  Future<Response> _handleQueue(Request req) async {
    final jobs = _queueService.currentState.jobs
        .map((j) => j.toJson())
        .toList();
    return _jsonResponse({'jobs': jobs, 'count': jobs.length});
  }

  /// GET /health
  Future<Response> _handleHealth(Request req) async {
    return _jsonResponse({'status': 'ok', 'timestamp': DateTime.now().toIso8601String()});
  }

  Response _jsonResponse(Map<String, dynamic> data, [int statusCode = 200]) {
    return Response(
      statusCode,
      body: jsonEncode(data),
      headers: {
        'Content-Type': 'application/json',
        'Access-Control-Allow-Origin': '*',
      },
    );
  }

  Middleware _corsMiddleware() {
    return (Handler handler) {
      return (Request req) async {
        if (req.method == 'OPTIONS') {
          return Response.ok('', headers: {
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
            'Access-Control-Allow-Headers': 'Content-Type',
          });
        }
        final response = await handler(req);
        return response.change(headers: {
          'Access-Control-Allow-Origin': '*',
          ...response.headers,
        });
      };
    };
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _isRunning = false;
    AppLogger.info('HTTP server stopped');
  }

  void dispose() => stop();
}