import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants.dart';
import '../../data/models/printer_config.dart';
import '../../data/repositories/printer_repository.dart';
import '../providers/service_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  Widget build(BuildContext context) {
    final config = ref.watch(configProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('PRINTER SETTINGS'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.white60),
          onPressed: () => Navigator.pop(context),
        ),
        bottom: TabBar(
          controller: _tabs,
          labelColor: const Color(0xFF00E5FF),
          unselectedLabelColor: Colors.white38,
          indicatorColor: const Color(0xFF00E5FF),
          tabs: const [
            Tab(text: 'PRINTER'),
            Tab(text: 'IMAGE'),
            Tab(text: 'NETWORK'),
          ],
        ),
        actions: [
          if (_saving)
            const Center(
              child: Padding(
                padding: EdgeInsets.only(right: 16),
                child: SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ),
          TextButton(
            onPressed: _testPrint,
            child: const Text('TEST PRINT', style: TextStyle(color: Color(0xFF00E5FF))),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _PrinterTab(config: config, onUpdate: _update),
          _ImageTab(config: config, onUpdate: _update),
          _NetworkTab(config: config, onUpdate: _update),
        ],
      ),
    );
  }

  Future<void> _update(PrinterConfig config) async {
    setState(() => _saving = true);
    await ref.read(configProvider.notifier).update(config);
    setState(() => _saving = false);
    _showSnack('Settings saved');
  }

  Future<void> _testPrint() async {
    final ok = await ref.read(printerServiceProvider).printTestPage();
    _showSnack(ok ? '✓ Test page sent' : '✗ Print failed — check connection');
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: msg.startsWith('✓') ? Colors.green : Colors.red,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

// ── Printer Tab ──────────────────────────────────────────────────────────

class _PrinterTab extends ConsumerStatefulWidget {
  final PrinterConfig config;
  final Future<void> Function(PrinterConfig) onUpdate;

  const _PrinterTab({required this.config, required this.onUpdate});

  @override
  ConsumerState<_PrinterTab> createState() => _PrinterTabState();
}

class _PrinterTabState extends ConsumerState<_PrinterTab> {
  List<UsbDeviceInfo> _usbDevices = [];
  List<BtDeviceInfo> _btDevices = [];
  bool _loadingDevices = false;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() => _loadingDevices = true);
    final svc = ref.read(printerServiceProvider);
    _usbDevices = await svc.getUsbDevices();
    _btDevices = await svc.getPairedBtDevices();
    setState(() => _loadingDevices = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Section('CONNECTION TYPE', [
            _SegmentedControl(
              options: const ['USB', 'Bluetooth'],
              selected: c.printerType == PrinterType.usb ? 0 : 1,
              onChanged: (i) => widget.onUpdate(c.copyWith(
                  printerType: i == 0 ? PrinterType.usb : PrinterType.bluetooth)),
            ),
          ]),
          const SizedBox(height: 16),

          if (c.printerType == PrinterType.usb) ...[
            _Section('USB DEVICE', [
              if (_loadingDevices)
                const Center(child: CircularProgressIndicator())
              else if (_usbDevices.isEmpty)
                _EmptyHint('No USB printers found. Connect printer and refresh.')
              else
                ..._usbDevices.map((dev) => _DeviceTile(
                      title: dev.name.isEmpty ? 'USB Printer' : dev.name,
                      subtitle: 'VID:${dev.vendorId.toRadixString(16).toUpperCase()} '
                          'PID:${dev.productId.toRadixString(16).toUpperCase()}',
                      selected: c.usbDeviceId == dev.deviceId,
                      onTap: () async {
                        final ok = await ref.read(printerServiceProvider)
                            .connectUsb(dev.deviceId);
                        if (ok) {
                          await widget.onUpdate(c.copyWith(
                              printerType: PrinterType.usb,
                              usbDeviceId: dev.deviceId));
                        }
                      },
                    )),
              TextButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
                onPressed: _loadDevices,
              ),
            ]),
          ],

          if (c.printerType == PrinterType.bluetooth) ...[
            _Section('BLUETOOTH DEVICE', [
              if (_loadingDevices)
                const Center(child: CircularProgressIndicator())
              else if (_btDevices.isEmpty)
                _EmptyHint('No paired Bluetooth printers. Pair in Android Settings first.')
              else
                ..._btDevices.map((dev) => _DeviceTile(
                      title: dev.name,
                      subtitle: dev.address,
                      selected: c.btAddress == dev.address,
                      onTap: () async {
                        final ok = await ref.read(printerServiceProvider)
                            .connectBluetooth(dev.address, dev.name);
                        if (ok) {
                          await widget.onUpdate(c.copyWith(
                              printerType: PrinterType.bluetooth,
                              btAddress: dev.address,
                              btName: dev.name));
                        }
                      },
                    )),
              TextButton.icon(
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
                onPressed: _loadDevices,
              ),
            ]),
          ],

          _Section('PAPER', [
            _DropdownRow(
              label: 'Paper Width',
              value: c.paperWidth.toString(),
              options: const ['384', '576'],
              labels: const ['58mm (384px)', '80mm (576px)'],
              onChanged: (v) => widget.onUpdate(c.copyWith(paperWidth: int.parse(v))),
            ),
            _SliderRow(
              label: 'Print Density',
              value: c.printDensity.toDouble(),
              min: 1, max: 8, divisions: 7,
              format: (v) => v.round().toString(),
              onChanged: (v) => widget.onUpdate(c.copyWith(printDensity: v.round())),
            ),
            _SliderRow(
              label: 'Copies',
              value: c.copies.toDouble(),
              min: 1, max: 10, divisions: 9,
              format: (v) => v.round().toString(),
              onChanged: (v) => widget.onUpdate(c.copyWith(copies: v.round())),
            ),
          ]),

          _Section('BEHAVIOR', [
            _SwitchRow(
              label: 'Auto Cut',
              value: c.autoCut,
              onChanged: (v) => widget.onUpdate(c.copyWith(autoCut: v)),
            ),
            _SwitchRow(
              label: 'Auto Reconnect',
              value: c.autoReconnect,
              onChanged: (v) => widget.onUpdate(c.copyWith(autoReconnect: v)),
            ),
            _SliderRow(
              label: 'Retry Count',
              value: c.retryCount.toDouble(),
              min: 0, max: 5, divisions: 5,
              format: (v) => v.round().toString(),
              onChanged: (v) => widget.onUpdate(c.copyWith(retryCount: v.round())),
            ),
          ]),
        ],
      ),
    );
  }
}

// ── Image Tab ─────────────────────────────────────────────────────────────

class _ImageTab extends StatelessWidget {
  final PrinterConfig config;
  final Future<void> Function(PrinterConfig) onUpdate;

  const _ImageTab({required this.config, required this.onUpdate});

  @override
  Widget build(BuildContext context) {
    final c = config;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _Section('IMAGE PROCESSING', [
            _SliderRow(
              label: 'Brightness',
              value: c.brightness.toDouble(),
              min: -100, max: 100, divisions: 200,
              format: (v) => v.round() > 0 ? '+${v.round()}' : v.round().toString(),
              onChanged: (v) => onUpdate(c.copyWith(brightness: v.round())),
            ),
            _SliderRow(
              label: 'Contrast',
              value: c.contrast,
              min: 0.1, max: 3.0, divisions: 29,
              format: (v) => v.toStringAsFixed(1),
              onChanged: (v) => onUpdate(c.copyWith(contrast: v)),
            ),
            _SliderRow(
              label: 'Threshold',
              value: c.threshold.toDouble(),
              min: 0, max: 255, divisions: 255,
              format: (v) => v.round().toString(),
              onChanged: (v) => onUpdate(c.copyWith(threshold: v.round())),
            ),
          ]),
          _Section('DITHERING MODE', [
            ...DitheringMode.values.map((mode) => RadioListTile<String>(
                  title: Text(mode.label,
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  value: mode.value,
                  groupValue: c.dithering,
                  activeColor: const Color(0xFF00E5FF),
                  onChanged: (v) => onUpdate(c.copyWith(dithering: v!)),
                )),
          ]),
        ],
      ),
    );
  }
}

// ── Network Tab ───────────────────────────────────────────────────────────

class _NetworkTab extends ConsumerStatefulWidget {
  final PrinterConfig config;
  final Future<void> Function(PrinterConfig) onUpdate;

  const _NetworkTab({required this.config, required this.onUpdate});

  @override
  ConsumerState<_NetworkTab> createState() => _NetworkTabState();
}

class _NetworkTabState extends ConsumerState<_NetworkTab> {
  late final TextEditingController _wsCtrl;

  @override
  void initState() {
    super.initState();
    _wsCtrl = TextEditingController(text: widget.config.wsUrl ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.config;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _Section('HTTP SERVER', [
            _SwitchRow(
              label: 'Enable HTTP Server (port 8080)',
              value: c.httpEnabled,
              onChanged: (v) {
                widget.onUpdate(c.copyWith(httpEnabled: v));
                if (v) {
                  ref.read(serviceManagerProvider.notifier).restartHttp();
                }
              },
            ),
            const _InfoRow('POST http://device-ip:8080/print'),
            const _InfoRow('GET  http://device-ip:8080/status'),
          ]),
          const SizedBox(height: 8),
          _Section('WEBSOCKET CLIENT', [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _wsCtrl,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                decoration: InputDecoration(
                  labelText: 'WebSocket URL',
                  labelStyle: const TextStyle(color: Colors.white38),
                  hintText: 'ws://192.168.1.100:3000/print',
                  hintStyle: const TextStyle(color: Colors.white24),
                  enabledBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white24)),
                  focusedBorder: const OutlineInputBorder(
                      borderSide: BorderSide(color: Color(0xFF00E5FF))),
                ),
                onChanged: (v) => widget.onUpdate(c.copyWith(wsUrl: v)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.link, size: 16),
                      label: const Text('Connect'),
                      style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black),
                      onPressed: () {
                        if (_wsCtrl.text.isNotEmpty) {
                          ref.read(serviceManagerProvider.notifier)
                              .connectWs(_wsCtrl.text);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link_off, size: 16),
                    label: const Text('Disconnect'),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white54),
                    onPressed: () =>
                        ref.read(serviceManagerProvider.notifier).disconnectWs(),
                  ),
                ],
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

// ── Reusable Setting Widgets ──────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section(this.title, this.children);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
                    color: Colors.white38, fontSize: 10, letterSpacing: 1.5,
                    fontWeight: FontWeight.bold)),
          ),
          const Divider(height: 1, color: Colors.white10),
          ...children,
        ],
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  final String label;
  final double value, min, max;
  final int divisions;
  final String Function(double) format;
  final ValueChanged<double> onChanged;

  const _SliderRow({
    required this.label, required this.value, required this.min,
    required this.max, required this.divisions, required this.format,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min, max: max, divisions: divisions,
              activeColor: const Color(0xFF00E5FF),
              inactiveColor: Colors.white12,
              onChanged: onChanged,
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(format(value),
                style: const TextStyle(color: Color(0xFF00E5FF), fontSize: 12),
                textAlign: TextAlign.right),
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchRow({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 13)),
      value: value,
      activeColor: const Color(0xFF00E5FF),
      onChanged: onChanged,
      dense: true,
    );
  }
}

class _DropdownRow extends StatelessWidget {
  final String label, value;
  final List<String> options, labels;
  final ValueChanged<String> onChanged;
  const _DropdownRow({required this.label, required this.value,
      required this.options, required this.labels, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          SizedBox(width: 110,
              child: Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 13))),
          DropdownButton<String>(
            value: value,
            dropdownColor: const Color(0xFF1A1A2E),
            style: const TextStyle(color: Colors.white),
            items: List.generate(options.length, (i) =>
                DropdownMenuItem(value: options[i], child: Text(labels[i]))),
            onChanged: (v) { if (v != null) onChanged(v); },
          ),
        ],
      ),
    );
  }
}

class _SegmentedControl extends StatelessWidget {
  final List<String> options;
  final int selected;
  final ValueChanged<int> onChanged;
  const _SegmentedControl({required this.options, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: SegmentedButton<int>(
        segments: List.generate(options.length, (i) =>
            ButtonSegment(value: i, label: Text(options[i]))),
        selected: {selected},
        onSelectionChanged: (s) => onChanged(s.first),
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected)
                  ? const Color(0xFF00E5FF).withOpacity(0.2)
                  : Colors.transparent),
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  final String title, subtitle;
  final bool selected;
  final VoidCallback onTap;
  const _DeviceTile({required this.title, required this.subtitle,
      required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(title, style: TextStyle(
          color: selected ? const Color(0xFF00E5FF) : Colors.white70, fontSize: 13)),
      subtitle: Text(subtitle, style: const TextStyle(color: Colors.white38, fontSize: 11)),
      leading: Icon(Icons.print,
          color: selected ? const Color(0xFF00E5FF) : Colors.white38),
      trailing: selected ? const Icon(Icons.check_circle, color: Color(0xFF00E5FF)) : null,
      dense: true,
      onTap: onTap,
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String text;
  const _EmptyHint(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Text(text, style: const TextStyle(color: Colors.white38, fontSize: 12)),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String text;
  const _InfoRow(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Text(text,
          style: const TextStyle(color: Colors.white38, fontSize: 11,
              fontFamily: 'monospace')),
    );
  }
}