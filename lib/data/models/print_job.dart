import 'package:uuid/uuid.dart';
import '../../core/constants.dart';
import 'print_command.dart';

class PrintJob {
  final String id;
  final PrintCommand command;
  PrintJobStatus status;
  String? errorMessage;
  int attemptCount;
  DateTime createdAt;
  DateTime? completedAt;
  double progress;

  PrintJob({
    String? id,
    required this.command,
    this.status = PrintJobStatus.pending,
    this.errorMessage,
    this.attemptCount = 0,
    DateTime? createdAt,
    this.completedAt,
    this.progress = 0,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now();

  PrintJob copyWith({
    PrintJobStatus? status,
    String? errorMessage,
    int? attemptCount,
    DateTime? completedAt,
    double? progress,
  }) {
    return PrintJob(
      id: id,
      command: command,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      attemptCount: attemptCount ?? this.attemptCount,
      createdAt: createdAt,
      completedAt: completedAt ?? this.completedAt,
      progress: progress ?? this.progress,
    );
  }

  bool get isPending => status == PrintJobStatus.pending;
  bool get isProcessing => status == PrintJobStatus.processing;
  bool get isCompleted => status == PrintJobStatus.success;
  bool get isFailed => status == PrintJobStatus.failed;
  bool get canRetry => attemptCount < command.retryCount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'status': status.name,
    'imageUrl': command.imageUrl ?? '',
    'copies': command.copies,
    'attemptCount': attemptCount,
    'createdAt': createdAt.toIso8601String(),
    if (completedAt != null) 'completedAt': completedAt!.toIso8601String(),
    if (errorMessage != null) 'error': errorMessage,
    'progress': progress,
  };
}