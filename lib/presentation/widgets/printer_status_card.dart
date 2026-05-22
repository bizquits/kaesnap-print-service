import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../services/printer_service.dart';

class PrinterStatusCard extends StatelessWidget {
  final PrinterConnectionState? state;
  final VoidCallback? onConnect;

  const PrinterStatusCard({super.key, this.state, this.onConnect});

  @override
  Widget build(BuildContext context) {
    final connected = state?.isConnected ?? false;
    final status = state?.status ?? ConnectionStatus.disconnected;
    final type = state?.type ?? PrinterType.none;

    final statusColor = switch (status) {
      ConnectionStatus.connected   => const Color(0xFF00E676),
      ConnectionStatus.connecting  => Colors.orangeAccent,
      ConnectionStatus.error       => Colors.redAccent,
      ConnectionStatus.disconnected => Colors.white24,
    };

    final statusLabel = switch (status) {
      ConnectionStatus.connected    => 'CONNECTED',
      ConnectionStatus.connecting   => 'CONNECTING',
      ConnectionStatus.error        => 'ERROR',
      ConnectionStatus.disconnected => 'DISCONNECTED',
    };

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: connected ? statusColor.withOpacity(0.4) : Colors.white10,
          width: connected ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(
              children: [
                const Text('PRINTER',
                    style: TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    )),
                const Spacer(),
                _PulsingDot(color: statusColor, active: connected),
              ],
            ),
          ),
          const Divider(height: 1, color: Colors.white10),

          // Icon + Status
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48, height: 48,
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    shape: BoxShape.circle,
                    border: Border.all(color: statusColor.withOpacity(0.3)),
                  ),
                  child: Icon(
                    type == PrinterType.bluetooth
                        ? Icons.bluetooth
                        : Icons.usb,
                    color: statusColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state?.deviceName ?? _typeLabel(type),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: statusColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 10,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Error message
          if (state?.errorMessage != null) ...[
            const Divider(height: 1, color: Colors.white10),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, size: 12, color: Colors.redAccent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(state!.errorMessage!,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
                  ),
                ],
              ),
            ),
          ],

          // Paper/Heat alerts
          if (connected && (state?.paperEmpty == true || state?.overheating == true))
            _AlertBanner(
              paperEmpty: state?.paperEmpty ?? false,
              overheating: state?.overheating ?? false,
            ),

          // Connect button
          if (!connected) ...[
            const Divider(height: 1, color: Colors.white10),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.settings_input_hdmi, size: 14),
                  label: const Text('Select Printer'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF00E5FF),
                    side: const BorderSide(color: Color(0xFF00E5FF), width: 1),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: onConnect,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _typeLabel(PrinterType type) => switch (type) {
    PrinterType.usb       => 'USB Thermal Printer',
    PrinterType.bluetooth => 'Bluetooth Printer',
    PrinterType.none      => 'No Printer Selected',
  };
}

class _PulsingDot extends StatefulWidget {
  final Color color;
  final bool active;
  const _PulsingDot({required this.color, required this.active});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _anim = Tween(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return Container(
        width: 8, height: 8,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      );
    }

    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        width: 8, height: 8,
        decoration: BoxDecoration(
          color: widget.color.withOpacity(_anim.value),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: widget.color.withOpacity(_anim.value * 0.6),
              blurRadius: 6,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertBanner extends StatelessWidget {
  final bool paperEmpty, overheating;
  const _AlertBanner({required this.paperEmpty, required this.overheating});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.orange.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber, color: Colors.orange, size: 14),
          const SizedBox(width: 6),
          Text(
            [
              if (paperEmpty) 'Paper Empty',
              if (overheating) 'Overheating',
            ].join(' • '),
            style: const TextStyle(color: Colors.orange, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
