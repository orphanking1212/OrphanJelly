import 'package:material_ui/material_ui.dart';
import '../../core/theme/orphan_config.dart';
import '../../core/update_checker.dart';
import 'settings_widgets.dart';

class UpdateSettingsView extends StatefulWidget {
  const UpdateSettingsView({super.key});

  @override
  State<UpdateSettingsView> createState() => _UpdateSettingsViewState();
}

class _UpdateSettingsViewState extends State<UpdateSettingsView> {
  String _status = 'Installed version $kAppVersion';

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
        children: [
          SettingsSection(
            title: 'Updates',
            children: [
              SettingsDropdownTile<int>(
                title: 'Check for updates',
                value: UpdateChecker.hours,
                items: const [
                  DropdownMenuItem(value: 0, child: Text('Off')),
                  DropdownMenuItem(value: 1, child: Text('Every hour')),
                  DropdownMenuItem(value: 2, child: Text('Every 2 hours')),
                  DropdownMenuItem(value: 6, child: Text('Every 6 hours')),
                  DropdownMenuItem(value: 24, child: Text('Daily')),
                ],
                onChanged: (v) async {
                  await UpdateChecker.setHours(v);
                  if (mounted) setState(() {});
                },
              ),
              SettingsActionTile(
                title: 'Check now',
                subtitle: _status,
                icon: Icons.refresh,
                onTap: () async {
                  setState(() => _status = 'Checking...');
                  final result = await UpdateChecker.check(manual: true);
                  if (mounted) setState(() => _status = result);
                },
              ),
            ],
          ),
        ],
      );
}
