import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../data/models/print_job.dart';
import '../../services/print_queue_service.dart';

class QueueStatusWidget extends StatelessWidget {
  final QueueState? state;
  const QueueStatusWidget({super.key, this.state});

  @override
  Widget build(BuildContext context) {
    final processing = state?.jobs
        .where((j) => j.isProcessing)
        .toList() ?? [];
    final pending = state?.pending ?? 0;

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
            child: Row(
              children: [
                const Text('PRINT QUEUE',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    )),
                const Spacer(),
                if (pending > 0)
                  _Badge(label: '$pending pending', color: const Color(0xFF00E5FF)),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white10),

          if (processing.isEmpty && pending == 0)
            _IdleState()
          else ...[
            if (processing.isNotEmpty) _ActiveJobTile(job: processing.first),
            if (pending > 0) _PendingRow(count: pending),
          ],
        ],
      ),
    );
  }
}

class _IdleState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Row(
        children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.check_circle_outline,
                color: Colors.white38, size: 18),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Queue Empty',
                  style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 2),
              Text('Ready to receive jobs',
                  style: TextStyle(color: Colors.white38, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActiveJobTile extends StatelessWidget {
  final PrintJob job;
  const _ActiveJobTile({required this.job});

  @override
  Widget build(BuildContext context) {
    final progress = job.progress;
    final isRetrying = job.status == PrintJobStatus.retrying;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Spinning icon
              SizedBox(
                width: 16, height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(
                    isRetrying ? Colors.orangeAccent : const Color(0xFF00E5FF),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  isRetrying
                      ? 'RETRYING (attempt ${job.attemptCount})'
                      : 'PRINTING',
                  style: TextStyle(
                    color: isRetrying ? Colors.orangeAccent : const Color(0xFF00E5FF),
                    fontSize: 11,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text('×${job.command.copies}',
                  style: const TextStyle(color: Colors.white38, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            job.command.imageUrl ?? 'Local image',
            style: const TextStyle(color: Colors.white54, fontSize: 11),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation(
                isRetrying ? Colors.orangeAccent : const Color(0xFF00E5FF),
              ),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text('${(progress * 100).round()}%',
                style: const TextStyle(color: Colors.white38, fontSize: 10)),
          ),
        ],
      ),
    );
  }
}

class _PendingRow extends StatelessWidget {
  final int count;
  const _PendingRow({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(Icons.queue, size: 14, color: Colors.white38),
          const SizedBox(width: 8),
          Text('$count job${count != 1 ? 's' : ''} waiting in queue',
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Text(label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.8,
          )),
    );
  }
}
