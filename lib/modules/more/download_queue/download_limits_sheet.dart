import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/services/download_manager/download_limits.dart';

class DownloadLimitsSheet extends StatefulWidget {
  const DownloadLimitsSheet({super.key});
  @override
  State<DownloadLimitsSheet> createState() => _DownloadLimitsSheetState();
}

class _DownloadLimitsSheetState extends State<DownloadLimitsSheet> {
  final _usage = DownloadLimits.usage();
  bool _scheduled = DownloadLimits.scheduled;
  int _gib = DownloadLimits.limit;
  TimeOfDay _time(int minutes) =>
      TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  late TimeOfDay _from = _time(DownloadLimits.prefs.get('from', 0));
  late TimeOfDay _until = _time(DownloadLimits.prefs.get('until', 360));
  Future<void> _pick(bool start) async {
    final value = await showTimePicker(
      context: context,
      initialTime: start ? _from : _until,
    );
    if (!mounted || value == null) return;
    setState(() {
      if (start) {
        _from = value;
      } else {
        _until = value;
      }
    });
  }

  Future<void> _save() async {
    await Future.wait([
      DownloadLimits.prefs.set('gib', _gib),
      DownloadLimits.prefs.set('from', _from.hour * 60 + _from.minute),
      DownloadLimits.prefs.set('until', _until.hour * 60 + _until.minute),
      DownloadLimits.prefs.set('schedule', _scheduled),
    ]);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Download limits',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          FutureBuilder<int>(
            future: _usage,
            builder: (_, result) => Text(
              result.hasError
                  ? 'Storage unavailable'
                  : result.hasData
                  ? '${(result.data! / 1073741824).toStringAsFixed(2)} GiB in downloads'
                  : 'Measuring downloads…',
            ),
          ),
          ListTile(
            title: const Text('Stop starting new downloads at'),
            trailing: DropdownButton<int>(
              value: _gib,
              items: [
                for (final n in [0, 1, 2, 5, 10, 20, 50, 100, 200, 500])
                  DropdownMenuItem(
                    value: n,
                    child: Text(n == 0 ? 'Unlimited' : '$n GiB'),
                  ),
              ],
              onChanged: (n) => setState(() => _gib = n!),
            ),
          ),
          SwitchListTile(
            title: const Text('Daily start window'),
            value: _scheduled,
            onChanged: (v) => setState(() => _scheduled = v),
          ),
          if (_scheduled)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                TextButton(
                  onPressed: () => _pick(true),
                  child: Text('From ${_from.format(context)}'),
                ),
                TextButton(
                  onPressed: () => _pick(false),
                  child: Text('Until ${_until.format(context)}'),
                ),
              ],
            ),
          const Text(
            'Queued items start while Mangatan is running. Equal times allow the whole day. Active transfers can finish past either limit. Files are never deleted.',
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(onPressed: _save, child: const Text('Save')),
          ),
        ],
      ),
    ),
  );
}
