import 'dart:async';
import 'dart:collection';
import '../core/constants.dart';
import '../core/logger.dart';
import '../data/models/print_command.dart';
import '../data/models/print_job.dart';
import '../data/models/printer_config.dart';
import '../data/repositories/config_repository.dart';
import '../data/repositories/printer_repository.dart';
import 'image_processing_service.dart';
import 'printer_service.dart';

class QueueState {
  final List<PrintJob> jobs;
  final int totalPrinted;
  final int totalFailed;

  const QueueState({
    this.jobs = const [],
    this.totalPrinted = 0,
    this.totalFailed = 0,
  });

  int get pending => jobs.where((j) => j.isPending).length;
  int get processing => jobs.where((j) => j.isProcessing).length;

  QueueState copyWith({List<PrintJob>? jobs, int? totalPrinted, int? totalFailed}) {
    return QueueState(
      jobs: jobs ?? this.jobs,
      totalPrinted: totalPrinted ?? this.totalPrinted,
      totalFailed: totalFailed ?? this.totalFailed,
    );
  }
}

class PrintQueueService {
  final PrinterService _printerService;
  final ImageProcessingService _imgService;
  final ConfigRepository _configRepo;
  final PrinterRepository _repo = PrinterRepository();

  final _queueController = StreamController<QueueState>.broadcast();
  Stream<QueueState> get queueStream => _queueController.stream;

  QueueState _state = const QueueState();
  QueueState get currentState => _state;

  bool _processing = false;

  PrintQueueService(this._printerService, this._imgService, this._configRepo);

  /// Called by HTTP server or WebSocket with a raw command
  Future<String> enqueue(PrintCommand command) async {
    if (_state.jobs.length >= AppConstants.maxQueueSize) {
      throw Exception('Print queue full (max ${AppConstants.maxQueueSize})');
    }

    final job = PrintJob(command: command);
    _updateState(_state.copyWith(jobs: [..._state.jobs, job]));

    AppLogger.info('Enqueued job ${job.id} (queue: ${_state.jobs.length})');

    // Kick off processing if not already running
    if (!_processing) {
      _processNext();
    }

    return job.id;
  }

  void _processNext() {
    final pending = _state.jobs.where((j) => j.isPending).toList();
    if (pending.isEmpty) {
      _processing = false;
      return;
    }

    _processing = true;
    _processJob(pending.first);
  }

  Future<void> _processJob(PrintJob job) async {
    _updateJob(job.id, status: PrintJobStatus.processing, progress: 0.1);
    AppLogger.info('Processing job ${job.id}');

    final config = _configRepo.load();
    final mergedParams = _mergeParams(job.command, config);

    for (int attempt = 1; attempt <= job.command.retryCount + 1; attempt++) {
      try {
        if (attempt > 1) {
          _updateJob(job.id, status: PrintJobStatus.retrying, attemptCount: attempt);
          await Future.delayed(Duration(seconds: 2 * (attempt - 1)));
        }

        // Download + process image
        _updateJob(job.id, progress: 0.3);

        final result = await _repo.printFromUrl(
          url: job.command.imageUrl!,
          params: mergedParams,
        );

        _updateJob(
          job.id,
          status: PrintJobStatus.success,
          progress: 1.0,
          completedAt: DateTime.now(),
        );

        _updateState(_state.copyWith(
          totalPrinted: _state.totalPrinted + 1,
        ));

        AppLogger.info('Job ${job.id} printed successfully');
        break;
      } catch (e, st) {
        AppLogger.error('Job ${job.id} attempt $attempt failed', e, st);

        if (attempt > job.command.retryCount) {
          _updateJob(
            job.id,
            status: PrintJobStatus.failed,
            errorMessage: e.toString(),
          );
          _updateState(_state.copyWith(
            totalFailed: _state.totalFailed + 1,
          ));
        }
      }
    }

    // Remove old completed jobs (keep last 20)
    final completed = _state.jobs
        .where((j) => j.isCompleted || j.isFailed)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    if (completed.length > 20) {
      final toRemove = completed.skip(20).map((j) => j.id).toSet();
      final pruned = _state.jobs.where((j) => !toRemove.contains(j.id)).toList();
      _updateState(_state.copyWith(jobs: pruned));
    }

    // Continue queue
    _processNext();
  }

  Map<String, dynamic> _mergeParams(PrintCommand cmd, PrinterConfig config) {
    return {
      'paperWidth': cmd.paperWidth != AppConstants.defaultPaperWidth ? cmd.paperWidth : config.paperWidth,
      'contrast': cmd.contrast != AppConstants.defaultContrast ? cmd.contrast : config.contrast,
      'brightness': cmd.brightness != AppConstants.defaultBrightness ? cmd.brightness : config.brightness,
      'threshold': cmd.threshold != AppConstants.defaultThreshold ? cmd.threshold : config.threshold,
      'dithering': cmd.dithering != AppConstants.defaultDithering ? cmd.dithering : config.dithering,
      'copies': cmd.copies != AppConstants.defaultCopies ? cmd.copies : config.copies,
      'autoCut': cmd.autoCut,
      'retryCount': cmd.retryCount,
      'printDensity': config.printDensity,
    };
  }

  void _updateJob(String id, {
    PrintJobStatus? status,
    String? errorMessage,
    int? attemptCount,
    DateTime? completedAt,
    double? progress,
  }) {
    final jobs = _state.jobs.map((j) {
      if (j.id != id) return j;
      return j.copyWith(
        status: status,
        errorMessage: errorMessage,
        attemptCount: attemptCount,
        completedAt: completedAt,
        progress: progress,
      );
    }).toList();
    _updateState(_state.copyWith(jobs: jobs));
  }

  void _updateState(QueueState state) {
    _state = state;
    if (!_queueController.isClosed) {
      _queueController.add(state);
    }
  }

  Future<bool> cancelJob(String jobId) async {
    final job = _state.jobs.firstWhere((j) => j.id == jobId,
        orElse: () => throw Exception('Job not found'));
    if (!job.isPending) return false;

    _updateJob(jobId, status: PrintJobStatus.cancelled);
    await _repo.cancelJob(jobId);
    return true;
  }

  Future<void> clearQueue() async {
    final active = _state.jobs.where((j) => j.isProcessing || j.isPending);
    _updateState(_state.copyWith(
      jobs: _state.jobs.where((j) => !j.isPending).toList(),
    ));
    await _repo.clearQueue();
  }

  void dispose() {
    _queueController.close();
  }
}