import 'package:logger/logger.dart';

class AppLogger {
  static late Logger _logger;

  static void init() {
    _logger = Logger(
      printer: PrettyPrinter(
        methodCount: 0,
        errorMethodCount: 5,
        lineLength: 80,
        colors: true,
        printEmojis: true,
      ),
    );
  }

  static void debug(String msg, [dynamic e, StackTrace? s]) =>
      _logger.d(msg, error: e, stackTrace: s);
  static void info(String msg) => _logger.i(msg);
  static void warn(String msg, [dynamic e]) => _logger.w(msg, error: e);
  static void error(String msg, [dynamic e, StackTrace? s]) =>
      _logger.e(msg, error: e, stackTrace: s);
}