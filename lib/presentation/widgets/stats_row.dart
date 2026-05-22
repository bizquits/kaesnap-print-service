import 'package:flutter/material.dart';
import '../../services/print_queue_service.dart';

class StatsRow extends StatelessWidget {
  final QueueState? state;
  const StatsRow({super.key, this.state});

  @override
  Widget build(BuildContext context) {
    final total = (state?.totalPrinted ?? 0) + (state?.totalFailed ?? 0);
    final printed = state?.totalPrinted ?? 0;
    final failed = state?.totalFailed ?? 0;
    final rate = total > 0 ? (printed / total * 100).round() : null;

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Text('SESSION STATS',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.bold,
                )),
          ),
          const Divider(height: 1, color: Colors.white10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(
              children: [
                _StatCell(
                  value: printed.toString(),
                  label: 'Printed',
                  color: const Color(0xFF00E676),
                  icon: Icons.check_circle_outline,
                ),
                _Divider(),
                _StatCell(
                  value: failed.toString(),
                  label: 'Failed',
                  color: failed > 0 ? Colors.redAccent : Colors.white24,
                  icon: Icons.cancel_outlined,
                ),
                _Divider(),
                _StatCell(
                  value: rate != null ? '$rate%' : '—',
                  label: 'Success',
                  color: rate != null
                      ? (rate >= 90
                          ? const Color(0xFF00E676)
                          : rate >= 70
                              ? Colors.orangeAccent
                              : Colors.redAccent)
                      : Colors.white24,
                  icon: Icons.analytics_outlined,
                ),
              ],
            ),
          ),
          if (total > 0 && rate != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: rate / 100,
                  backgroundColor: Colors.redAccent.withOpacity(0.2),
                  valueColor: AlwaysStoppedAnimation(
                    rate >= 90
                        ? const Color(0xFF00E676)
                        : rate >= 70
                            ? Colors.orangeAccent
                            : Colors.redAccent,
                  ),
                  minHeight: 4,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  final String value, label;
  final Color color;
  final IconData icon;

  const _StatCell({
    required this.value,
    required this.label,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Text(value,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              )),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 10,
                letterSpacing: 0.8,
              )),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1, height: 48,
      color: Colors.white10,
    );
  }
}
