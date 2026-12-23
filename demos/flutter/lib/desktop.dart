import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:openwalnut_voice_ring/openwalnut_voice_ring.dart';
import 'package:path_provider/path_provider.dart';

void runDesktop() => runApp(
  MaterialApp(
    title: 'OpenWalnut Voice Ring',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: Colors.teal),
    home: const DesktopLab(),
  ),
);

class DesktopLab extends StatefulWidget {
  const DesktopLab({super.key});
  @override
  State<DesktopLab> createState() => _DesktopLabState();
}

class _DesktopLabState extends State<DesktopLab> {
  OpenWalnutVoiceRing? ring;
  StreamSubscription? events;
  final devices = <String, String>{};
  final results = <String, String>{};
  String output = '', activity = '';
  bool busy = false, zh = false, consent = false;
  String t(String en, String cn) => zh ? cn : en;
  @override
  void initState() {
    super.initState();
    start();
  }

  Future<void> start() async {
    try {
      final client = await OpenWalnutVoiceRing.open('lab');
      if (!mounted) {
        await client.close();
        return;
      }
      ring = client;
      events = client.events.listen(
        (e) {
          final v = e['value'];
          if (!mounted) return;
          setState(() {
            if (e['type'] == 'found') {
              devices[v['id']] = '${v['name']}  ·  ${v['rssi']} dBm';
            } else {
              activity = jsonEncode(e);
            }
          });
        },
        onError: (Object error) {
          if (mounted) setState(() => output = error.toString());
        },
      );
      await run('state');
    } catch (e) {
      if (mounted) setState(() => output = e.toString());
    }
  }

  Set<String>? beforeRecording;

  Future<void> run(String op, [Map<String, Object?> args = const {}]) async {
    if (busy || ring == null) return;
    setState(() {
      busy = true;
      output = op;
    });
    try {
      final client = ring!;
      if (op == 'export') {
        final folder = await getApplicationSupportDirectory();
        final report = File('${folder.path}/voice-ring-checks.json');
        await report.writeAsString(jsonEncode(results), flush: true);
        output = report.path;
        return;
      }
      final checks = op == 'check'
          ? ['state', 'refresh', 'details', 'history', 'clips']
          : [op];
      for (final name in checks) {
        try {
          if (name == 'scan' || name == 'reconnect') {
            devices.clear();
            await client.call('prepare', {'request': true});
          }
          if (name == 'startVoiceRecording') {
            consent = false;
            beforeRecording = {
              for (final item in await client.call('clips') as List)
                item['id'] as String,
            };
          }
          final value = await client.call(name, args);
          if (name == 'stopVoiceRecording') {
            final previous = beforeRecording;
            beforeRecording = null;
            final clips = await client.call('clips') as List;
            if (previous != null) {
              final fresh = clips
                  .where((c) => !previous.contains(c['id']))
                  .firstOrNull;
              if (fresh == null)
                throw StateError(t('No new recording received', '未收到新录音'));
              await client.call('togglePlayback', {'id': fresh['id']});
            }
          }
          results[name] = 'passed';
          output = const JsonEncoder.withIndent('  ').convert(value);
        } catch (e) {
          results[name] = 'failed';
          output = e.toString();
        }
      }
      if (op == 'check') output = jsonEncode(results);
    } catch (e) {
      output = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    events?.cancel();
    ring?.close();
    super.dispose();
  }

  Widget button(
    String op,
    String en,
    String cn, [
    Map<String, Object?> args = const {},
  ]) => FilledButton.tonal(
    onPressed: busy || ring == null || (op == 'startVoiceRecording' && !consent)
        ? null
        : () => run(op, args),
    child: Text(t(en, cn)),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('OpenWalnut Voice Ring'),
      actions: [
        TextButton(
          onPressed: () => setState(() => zh = !zh),
          child: Text(zh ? 'English' : '中文'),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            button('scan', 'Scan', '扫描'),
            button('stopScan', 'Stop scan', '停止扫描'),
            button('reconnect', 'Reconnect', '重连'),
            button('disconnect', 'Disconnect', '断开'),
            button('check', 'Run checks', '一键测试'),
            button('export', 'Export results', '导出结果'),
          ],
        ),
        for (final d in devices.entries)
          ListTile(
            title: Text(d.value),
            subtitle: Text(d.key),
            onTap: busy ? null : () => run('connect', {'id': d.key}),
          ),
        const Divider(),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            button('refresh', 'Refresh', '刷新'),
            button('syncHistory', 'Sync history', '同步历史'),
            button('history', 'History', '历史'),
            button('measure', 'Heart rate', '心率', {'kind': 'heartRate'}),
            button('measure', 'Oxygen', '血氧', {'kind': 'spo2'}),
            button('measure', 'Temperature', '温度', {'kind': 'temperature'}),
            button('stopMeasurement', 'Stop measurement', '停止测量'),
            button('startTouch', 'Monitor touch', '监听触摸'),
            button('stopTouch', 'Stop touch', '结束监听'),
          ],
        ),
        CheckboxListTile(
          value: consent,
          title: Text(t('Allow recording from the ring', '允许使用戒指录音')),
          onChanged: (v) => setState(() => consent = v ?? false),
        ),
        Wrap(
          spacing: 8,
          children: [
            button('startVoiceRecording', 'Record', '开始录音', {
              'consent': consent,
            }),
            button('stopVoiceRecording', 'Save and play', '保存并播放'),
            button('clips', 'Recordings', '录音列表'),
          ],
        ),
        const Divider(),
        SelectableText(activity, maxLines: 4),
        SelectableText(output),
      ],
    ),
  );
}
