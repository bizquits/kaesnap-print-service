import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/repositories/config_repository.dart';
import '../data/repositories/printer_repository.dart';
import '../services/print_queue_service.dart';
import '../services/printer_service.dart';
import '../services/websocket_service.dart';
import '../services/http_server_service.dart';
import '../services/image_processing_service.dart';

final getIt = GetIt.instance;

Future<void> initDependencies() async {
  // External
  final prefs = await SharedPreferences.getInstance();
  getIt.registerSingleton<SharedPreferences>(prefs);

  // Repositories
  getIt.registerSingleton<ConfigRepository>(ConfigRepository(prefs));
  getIt.registerSingleton<PrinterRepository>(PrinterRepository());

  // Services
  getIt.registerSingleton<ImageProcessingService>(ImageProcessingService());
  getIt.registerSingleton<PrinterService>(PrinterService(
    getIt<PrinterRepository>(),
    getIt<ConfigRepository>(),
  ));
  getIt.registerSingleton<PrintQueueService>(PrintQueueService(
    getIt<PrinterService>(),
    getIt<ImageProcessingService>(),
    getIt<ConfigRepository>(),
  ));
  getIt.registerSingleton<WebSocketService>(WebSocketService(
    getIt<PrintQueueService>(),
  ));
  getIt.registerSingleton<HttpServerService>(HttpServerService(
    getIt<PrintQueueService>(),
  ));
}