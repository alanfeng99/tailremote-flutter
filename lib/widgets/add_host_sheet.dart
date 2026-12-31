import 'package:material_ui/material_ui.dart';

import '../models/host_profile.dart';

/// Modal bottom sheet for adding a Tailscale (`7443`) or Direct LAN/VPN (`7444`) host.
class AddHostSheet extends StatefulWidget {
  const AddHostSheet({super.key, required this.onSave});

  final ValueChanged<HostProfile> onSave;

  @override
  State<AddHostSheet> createState() => _AddHostSheetState();
}

class _AddHostSheetState extends State<AddHostSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '7443');
  final _macCtrl = TextEditingController();
  ConnectionMode _mode = ConnectionMode.tailscale;
  HostPlatform _platform = HostPlatform.macos;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _portCtrl.dispose();
    _macCtrl.dispose();
    super.dispose();
  }

  void _onModeChanged(ConnectionMode mode) {
    setState(() {
      _mode = mode;
      _portCtrl.text = mode == ConnectionMode.tailscale ? '7443' : '7444';
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final port = int.tryParse(_portCtrl.text.trim()) ??
        (_mode == ConnectionMode.tailscale ? 7443 : 7444);
    final address = _addressCtrl.text.trim();
    final name = _nameCtrl.text.trim().isEmpty
        ? address.split('.').first
        : _nameCtrl.text.trim();

    widget.onSave(
      HostProfile(
        id: 'host-${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        address: address,
        port: port,
        useHttps: _mode == ConnectionMode.tailscale,
        mode: _mode,
        platform: _platform,
        macAddress: _macCtrl.text.trim().isEmpty ? null : _macCtrl.text.trim(),
      ),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 20, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Add TailRemote Host',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<ConnectionMode>(
                segments: const [
                  ButtonSegment(
                    value: ConnectionMode.tailscale,
                    label: Text('Tailscale (7443)'),
                    icon: Icon(Icons.vpn_lock_rounded, size: 18),
                  ),
                  ButtonSegment(
                    value: ConnectionMode.directLan,
                    label: Text('Direct LAN (7444)'),
                    icon: Icon(Icons.lan_rounded, size: 18),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (set) => _onModeChanged(set.first),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Display name',
                  hintText: 'e.g. Mac Studio',
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _addressCtrl,
                      decoration: InputDecoration(
                        labelText: _mode == ConnectionMode.tailscale
                            ? 'Tailscale MagicDNS host'
                            : 'IP address or hostname',
                        hintText: _mode == ConnectionMode.tailscale
                            ? 'mac-studio.tailnet.ts.net'
                            : '192.168.1.42',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Address is required' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _portCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Port'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<HostPlatform>(
                initialValue: _platform,
                decoration: const InputDecoration(labelText: 'Host OS'),
                items: const [
                  DropdownMenuItem(value: HostPlatform.macos, child: Text('macOS')),
                  DropdownMenuItem(value: HostPlatform.windows, child: Text('Windows')),
                  DropdownMenuItem(value: HostPlatform.linux, child: Text('Linux (Wayland)')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _platform = value);
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _macCtrl,
                decoration: const InputDecoration(
                  labelText: 'MAC address (optional, for Wake-on-LAN)',
                  hintText: 'AA:BB:CC:DD:EE:FF',
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _submit,
                child: const Text('Save Host'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
