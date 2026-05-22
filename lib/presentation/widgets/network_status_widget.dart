import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/websocket_service.dart';
import '../providers/service_provider.dart';

class NetworkStatusWidget extends ConsumerWidget {
  final ServiceManagerState serviceState;
  const NetworkStatusWidget({super.key, required this.serviceState});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wsStatus = ref.watch(wsStatusProvider).value ?? WsStatus.disconnected;
    final httpOk = serviceState.httpRunning;
    final wsOk = wsStatus == WsStatus.connected;
    final wsConnecting = wsStatus == WsStatus.connecting;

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
            child: Text('NETWORK',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 10,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.bold,
                )),
          ),
          const Divider(height: 1, color: Colors.white10),

          // HTTP row
          _NetRow(
            icon: Icons.http,
            label: 'HTTP Server',
            sublabel: ':8080',
            statusOk: httpOk,
            statusLabel: httpOk ? 'Running' : 'Stopped',
            onCopy: () => _copyToClipboard(context, 'http://device-ip:8080'),
          ),
          const Divider(height: 1, color: Colors.white10),

          // WebSocket row
          _NetRow(
            icon: Icons.swap_horiz,
            label: 'WebSocket',
            sublabel: wsConnecting ? 'connecting…' : (wsOk ? 'client' : 'off'),
            statusOk: wsOk,
            statusLabel: wsStatus.name.toUpperCase(),
            spinning: wsConnecting,
          ),

          // Endpoints hint
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            child: Column(
              children: [
                _EndpointRow('POST', '/print', '  → queue print job'),
                _EndpointRow('GET ', '/status', ' → service status'),
                _EndpointRow('GET ', '/queue', '  → queue list'),
                _EndpointRow('GET ', '/health', '  → health check'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _copyToClipboard(BuildContext ctx, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(ctx).showSnackBar(
      const SnackBar(content: Text('Copied to clipboard'), duration: Duration(seconds: 1)),
    );
  }
}

class _NetRow extends StatelessWidget {
  final IconData icon;
  final String label, sublabel, statusLabel;
  final bool statusOk, spinning;
  final VoidCallback? onCopy;

  const _NetRow({
    required this.icon,
    required this.label,
    required this.sublabel,
    required this.statusOk,
    required this.statusLabel,
    this.spinning = false,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final color = statusOk ? const Color(0xFF00E676) : Colors.white24;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.white38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
                Text(sublabel,
                    style: const TextStyle(
                        color: Colors.white24, fontSize: 10, fontFamily: 'monospace')),
              ],
            ),
          ),
          if (spinning)
            const SizedBox(
              width: 10, height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5,
                  valueColor: AlwaysStoppedAnimation(Colors.orangeAccent)),
            )
          else
            Container(
              width: 8, height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: statusOk
                    ? [BoxShadow(color: color.withOpacity(0.5), blurRadius: 4)]
                    : null,
              ),
            ),
          const SizedBox(width: 8),
          Text(statusLabel,
              style: TextStyle(
                color: color,
                fontSize: 10,
                letterSpacing: 0.8,
                fontWeight: FontWeight.bold,
              )),
          if (onCopy != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onCopy,
              child: const Icon(Icons.copy, size: 12, color: Colors.white24),
            ),
          ],
        ],
      ),
    );
  }
}

class _EndpointRow extends StatelessWidget {
  final String method, path, desc;
  const _EndpointRow(this.method, this.path, this.desc);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Text(method,
              style: const TextStyle(
                  color: Color(0xFF00E5FF),
                  fontSize: 9,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold)),
          const SizedBox(width: 4),
          Text(path,
              style: const TextStyle(
                  color: Colors.white38, fontSize: 9, fontFamily: 'monospace')),
          Text(desc,
              style: const TextStyle(
                  color: Colors.white24, fontSize: 9, fontFamily: 'monospace')),
        ],
      ),
    );
  }
}
