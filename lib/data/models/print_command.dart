import '../../core/constants.dart';

/// Represents a print command received via HTTP or WebSocket
class PrintCommand {
  final String action;
  final String? imageUrl;
  final List<int>? imageBytes;
  final double contrast;
  final int brightness;
  final int threshold;
  final String dithering;
  final int copies;
  final int paperWidth;
  final bool autoCut;
  final int printDensity;
  final int retryCount;
  final String? jobId;
  final Map<String, dynamic>? extra;

  const PrintCommand({
    this.action = 'print',
    this.imageUrl,
    this.imageBytes,
    this.contrast = AppConstants.defaultContrast,
    this.brightness = AppConstants.defaultBrightness,
    this.threshold = AppConstants.defaultThreshold,
    this.dithering = AppConstants.defaultDithering,
    this.copies = AppConstants.defaultCopies,
    this.paperWidth = AppConstants.defaultPaperWidth,
    this.autoCut = AppConstants.defaultAutoCut,
    this.printDensity = AppConstants.defaultPrintDensity,
    this.retryCount = AppConstants.defaultRetryCount,
    this.jobId,
    this.extra,
  });

  factory PrintCommand.fromJson(Map<String, dynamic> json) {
    return PrintCommand(
      action: json['action'] as String? ?? 'print',
      imageUrl: json['image_url'] as String?,
      contrast: (json['contrast'] as num?)?.toDouble() ?? AppConstants.defaultContrast,
      brightness: (json['brightness'] as num?)?.toInt() ?? AppConstants.defaultBrightness,
      threshold: (json['threshold'] as num?)?.toInt() ?? AppConstants.defaultThreshold,
      dithering: json['dithering'] as String? ?? AppConstants.defaultDithering,
      copies: (json['copies'] as num?)?.toInt() ?? AppConstants.defaultCopies,
      paperWidth: (json['paper_width'] as num?)?.toInt() ?? AppConstants.defaultPaperWidth,
      autoCut: json['auto_cut'] as bool? ?? AppConstants.defaultAutoCut,
      printDensity: (json['print_density'] as num?)?.toInt() ?? AppConstants.defaultPrintDensity,
      retryCount: (json['retry_count'] as num?)?.toInt() ?? AppConstants.defaultRetryCount,
      jobId: json['job_id'] as String?,
      extra: json,
    );
  }

  Map<String, dynamic> toJson() => {
    'action': action,
    if (imageUrl != null) 'image_url': imageUrl,
    'contrast': contrast,
    'brightness': brightness,
    'threshold': threshold,
    'dithering': dithering,
    'copies': copies,
    'paper_width': paperWidth,
    'auto_cut': autoCut,
    'print_density': printDensity,
    'retry_count': retryCount,
    if (jobId != null) 'job_id': jobId,
  };
}