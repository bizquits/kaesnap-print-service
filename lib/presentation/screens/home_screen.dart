import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants.dart';
import '../providers/service_provider.dart';
import '../widgets/printer_status_card.dart';
import '../widgets/queue_status_widget.dart';
import '../widgets/network_status_widget.dart';
import '../widgets/stats_row.dart';
import '../../services/print_queue_service.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final serviceState = ref.watch(serviceManagerProvider);
    final printerState = ref.watch(printerStateProvider);
    final queueState = ref.watch(queueStateProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context, ref),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Status cards row
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Column(
                            children: [
                              PrinterStatusCard(
                                state: printerState.value,
                                onConnect: () => Navigator.pushNamed(context, '/settings'),
                              ),
                              const SizedBox(height: 12),
                              NetworkStatusWidget(serviceState: serviceState),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 3,
                          child: Column(
                            children: [
                              QueueStatusWidget(state: queueState.value),
                              const SizedBox(height: 12),
                              StatsRow(state: queueState.value),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Recent jobs
                    _buildRecentJobs(queueState.value),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D1A),
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          // Logo
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF00E5FF).withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.print, color: Color(0xFF00E5FF), size: 20),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('THERMAL PRINT SERVICE',
                  style: TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                  )),
              Text('v1.0.0 — Photobooth Production',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
            ],
          ),
          const Spacer(),
          // Nav buttons
          _navBtn(context, Icons.monitor_heart, 'Monitor', '/monitor'),
          const SizedBox(width: 8),
          _navBtn(context, Icons.settings, 'Settings', '/settings'),
        ],
      ),
    );
  }

  Widget _navBtn(BuildContext context, IconData icon, String label, String route) {
    return TextButton.icon(
      icon: Icon(icon, size: 16, color: Colors.white60),
      label: Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      onPressed: () => Navigator.pushNamed(context, route),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }

  Widget _buildRecentJobs(QueueState? state) {
    final jobs = state?.jobs.reversed.take(10).toList() ?? [];
    if (jobs.isEmpty) {
      return _emptyJobs();
    }

    return _GlassCard(
      title: 'RECENT JOBS',
      child: Column(
        children: jobs.map((job) => _JobRow(job: job)).toList(),
      ),
    );
  }

  Widget _emptyJobs() {
    return _GlassCard(
      title: 'RECENT JOBS',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            children: [
              Icon(Icons.inbox_outlined, color: Colors.white24, size: 40),
              const SizedBox(height: 8),
              Text('No print jobs yet',
                  style: TextStyle(color: Colors.white38, fontSize: 13)),
              Text('Send a POST to :8080/print to start',
                  style: TextStyle(color: Colors.white24, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _GlassCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text(title,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.bold,
                )),
          ),
          const Divider(height: 1, color: Colors.white10),
          child,
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  final dynamic job;
  const _JobRow({required this.job});

  @override
  Widget build(BuildContext context) {
    final status = job.status.name as String;
    final color = switch (status) {
      'success' => const Color(0xFF00E676),
      'failed' => Colors.redAccent,
      'processing' => const Color(0xFF00E5FF),
      'retrying' => Colors.orangeAccent,
      'cancelled' => Colors.white38,
      _ => Colors.white54,
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.white10)),
      ),
      child: Row(
        children: [
          Container(
            width: 8, height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              job.command.imageUrl ?? 'Local image',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Text('×${job.command.copies}',
              style: const TextStyle(color: Colors.white38, fontSize: 11)),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: color.withOpacity(0.4)),
            ),
            child: Text(status.toUpperCase(),
                style: TextStyle(color: color, fontSize: 10, letterSpacing: 1)),
          ),
        ],
      ),
    );
  }
}