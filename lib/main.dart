import 'package:material_ui/material_ui.dart';

import 'screens/hosts_screen.dart';
import 'state/hosts_controller.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const TailRemoteApp());
}

class TailRemoteApp extends StatefulWidget {
  const TailRemoteApp({super.key, this.hostsController});

  final HostsController? hostsController;

  @override
  State<TailRemoteApp> createState() => _TailRemoteAppState();
}

class _TailRemoteAppState extends State<TailRemoteApp> {
  late final HostsController _hostsController;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.hostsController == null;
    _hostsController = widget.hostsController ?? HostsController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _hostsController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _hostsController,
      builder: (context, _) {
        return MaterialApp(
          title: 'TailRemote',
          debugShowCheckedModeBanner: false,
          themeMode: _hostsController.themeMode,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          home: HostsScreen(controller: _hostsController),
        );
      },
    );
  }
}
