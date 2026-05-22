import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/constants.dart';
import '../../data/models/print_job.dart';
import '../providers/service_provider.dart';
import '../../services/print_queue_service.dart';
import '../../services/websocket_service.dart';

class MonitorScreen extends ConsumerStatefulWidget {
  const MonitorScreen({super.key});

  @override
  ConsumerState<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends ConsumerState<MonitorScreen> {
  final _logLines = <_LogLine>[];
  late StreamSubscription _queueSub;
  int _totalPrinted = 0;
  int _totalFailed = 0;

  @override
  void initState() {
    super.initState();
    _queueSub = ref.read(queueServiceProvider).queueStream.listen((state) {
      setState(() {
        _totalPrinted = state.totalPrinted;
        _totalFailed = state.totalFailed;

        for (final job in state.jobs) {
          final last = _logLines.lastWhere(
            (l) => l.jobId == job.id,
            orElse: () => _LogLine(jobId: '', message: '', level: _LogLevel.info, time: DateTime.now()),
          );

          final statusMsg = '${job.id.substring(0, 8)}… → ${job.status.name.toUpperCase()}';
          if (last.jobId != job.id || last.message != statusMsg) {
            _logLines.add(_LogLine(
              jobId: job.id,
              message: statusMsg,
              level: switch (job.status) {
                PrintJobStatus.success => _LogLevel.success,
                PrintJobStatus.failed => _LogLevel.error,
                PrintJobStatus.retrying => _LogLevel.warn,
                _ => _LogLevel.info,
              },
              time: DateTime.now(),
            ));
          }
        }

        // Keep last 200 log lines
        if (_logLines.length > 200) {
          _logLines.removeRange(0, _logLines.length - 200);
        }
      });
    });
  }

  @override
  void dispose() {
    _queueSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final printerState = ref.watch(printerStateProvider);
    final queueState = ref.watch(queueStateProvider);
    final wsStatus = ref.watch(wsStatusProvider);
    final serviceState = ref.watch(serviceManagerProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('REALTIME MONITOR'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white60),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep, color: Colors.white38),
            tooltip: 'Clear log',
            onPressed: () => setState(() => _logLines.clear()),
          ),
        ],
      ),
      body: Row(
        children: [
          // Left: metrics panel
          SizedBox(
            width: 260,
            child: _MetricsPanel(
              printerState: printerState.value,
              queueState: queueState.value,
              wsStatus: wsStatus.value,
              httpRunning: serviceState.httpRunning,
              totalPrinted: _totalPrinted,
              totalFailed: _totalFailed,
            ),
          ),
          const VerticalDivider(width: 1, color: Colors.white10),
          // Right: live log
          Expanded(child: _LiveLog(lines: _logLines)),
        ],
      ),
    );
  }
}

// ── Metrics Panel ─────────────────────────────────────────────────────────

class _MetricsPanel extends StatelessWidget {
  final dynamic printerState;
  final dynamic queueState;
  final dynamic wsStatus;
  final bool httpRunning;
  final int totalPrinted;
  final int totalFailed;

  const _MetricsPanel({
    this.printerState,
    this.queueState,
    this.wsStatus,
    required this.httpRunning,
    required this.totalPrinted,
    required this.totalFailed,
  });

  @override
  Widget build(BuildContext context) {
    final printerConnected = printerState?.isConnected ?? false;
    final printerType = printerState?.type?.name ?? 'none';
    final queuePending = queueState?.pending ?? 0;
    final queueProcessing = queueState?.processing ?? 0;
    final wsConnected = wsStatus == WsStatus.connected;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionTitle('SYSTEM'),
          _MetricCard(
            icon: Icons.memory,
            label: 'Service',
            value: 'Running',
            valueColor: const Color(0xFF00E676),
            dot: true,
          ),

          _sectionTitle('PRINTER'),
          _MetricCard(
            icon: Icons.print,
            label: 'Connection',
            value: printerConnected
                ? '${printerType.toUpperCase()} Connected'
                : 'Disconnected',
            valueColor: printerConnected ? const Color(0xFF00E676) : Colors.redAccent,
            dot: true,
          ),
          _MetricCard(
            icon: Icons.inventory_2_outlined,
            label: 'Paper',
            value: printerState?.paperEmpty == true ? '⚠ EMPTY' : 'OK',
            valueColor: printerState?.paperEmpty == true ? Colors.orange : Colors.white54,
          ),
          _MetricCard(
            icon: Icons.thermostat,
            label: 'Temperature',
            value: printerState?.overheating == true ? '⚠ HOT' : 'Normal',
            valueColor: printerState?.overheating == true ? Colors.orange : Colors.white54,
          ),

          _sectionTitle('QUEUE'),
          _MetricCard(
            icon: Icons.pending_actions,
            label: 'Pending',
            value: queuePending.toString(),
            valueColor: queuePending > 0 ? const Color(0xFF00E5FF) : Colors.white54,
          ),
          _MetricCard(
            icon: Icons.sync,
            label: 'Processing',
            value: queueProcessing.toString(),
            valueColor: queueProcessing > 0 ? Colors.orangeAccent : Colors.white54,
          ),

          _sectionTitle('STATISTICS'),
          _MetricCard(
            icon: Icons.check_circle_outline,
            label: 'Total Printed',
            value: totalPrinted.toString(),
            valueColor: const Color(0xFF00E676),
          ),
          _MetricCard(
            icon: Icons.error_outline,
            label: 'Total Failed',
            value: totalFailed.toString(),
            valueColor: totalFailed > 0 ? Colors.redAccent : Colors.white54,
          ),
          if (totalPrinted + totalFailed > 0)
            _MetricCard(
              icon: Icons.percent,
              label: 'Success Rate',
              value: '${(totalPrinted / (totalPrinted + totalFailed) * 100).round()}%',
              valueColor: const Color(0xFF00E5FF),
            ),

          _sectionTitle('NETWORK'),
          _MetricCard(
            icon: Icons.http,
            label: 'HTTP :8080',
            value: httpRunning ? 'Running' : 'Stopped',
            valueColor: httpRunning ? const Color(0xFF00E676) : Colors.white38,
            dot: true,
          ),
          _MetricCard(
            icon: Icons.wifi,
            label: 'WebSocket',
            value: wsConnected ? 'Connected' : (wsStatus?.name ?? 'Disconnected'),
            valueColor: wsConnected ? const Color(0xFF00E676) : Colors.white38,
            dot: true,
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
        child: Text(t,
            style: const TextStyle(
              color: Colors.white24,
              fontSize: 9,
              letterSpacing: 2,
              fontWeight: FontWeight.bold,
            )),
      );
}

class _MetricCard extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color valueColor;
  final bool dot;

  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueColor,
    this.dot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.white38),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label,
                style: const TextStyle(color: Colors.white54, fontSize: 12)),
          ),
          if (dot)
            Container(
              width: 6, height: 6,
              margin: const EdgeInsets.only(right: 6),
              decoration: BoxDecoration(
                color: valueColor,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: valueColor.withOpacity(0.5), blurRadius: 4)],
              ),
            ),
          Text(value,
              style: TextStyle(
                color: valueColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              )),
        ],
      ),
    );
  }
}

// ── Live Log ──────────────────────────────────────────────────────────────

enum _LogLevel { info, success, warn, error }

class _LogLine {
  final String jobId;
  final String message;
  final _LogLevel level;
  final DateTime time;

  _LogLine({
    required this.jobId,
    required this.message,
    required this.level,
    required this.time,
  });
}

class _LiveLog extends StatefulWidget {
  final List<_LogLine> lines;
  const _LiveLog({required this.lines});

  @override
  State<_LiveLog> createState() => _LiveLogState();
}

class _LiveLogState extends State<_LiveLog> {
  final _scrollCtrl = ScrollController();

  @override
  void didUpdateWidget(_LiveLog old) {
    super.didUpdateWidget(old);
    if (widget.lines.length != old.lines.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(
            _scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('HH:mm:ss.SSS');

    return Container(
      color: const Color(0xFF070711),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: const Color(0xFF0D0D1A),
            child: Row(
              children: [
                const Text('SYSTEM LOG',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                    )),
                const Spacer(),
                Text('${widget.lines.length} lines',
                    style: const TextStyle(color: Colors.white24, fontSize: 10)),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white10),
          Expanded(
            child: widget.lines.isEmpty
                ? const Center(
                    child: Text(
                      'Waiting for events...',
                      style: TextStyle(color: Colors.white24, fontSize: 12),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(12),
                    itemCount: widget.lines.length,
                    itemBuilder: (ctx, i) {
                      final line = widget.lines[i];
                      final color = switch (line.level) {
                        _LogLevel.success => const Color(0xFF00E676),
                        _LogLevel.error   => Colors.redAccent,
                        _LogLevel.warn    => Colors.orangeAccent,
                        _LogLevel.info    => Colors.white60,
                      };
                      final prefix = switch (line.level) {
                        _LogLevel.success => '✓',
                        _LogLevel.error   => '✗',
                        _LogLevel.warn    => '⚠',
                        _LogLevel.info    => '›',
                      };

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(fmt.format(line.time),
                                style: const TextStyle(
                                  color: Colors.white24,
                                  fontSize: 10,
                                  fontFamily: 'monospace',
                                )),
                            const SizedBox(width: 8),
                            Text(prefix,
                                style: TextStyle(color: color, fontSize: 11)),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                line.message,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 11,
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
