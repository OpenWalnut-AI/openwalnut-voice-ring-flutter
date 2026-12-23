import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/widgets.dart';
import 'package:openwalnut_voice_ring/openwalnut_voice_ring.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:share_plus/share_plus.dart';

import "desktop.dart";

void main() => Platform.isMacOS || Platform.isWindows
    ? runDesktop()
    : runApp(
        const Directionality(textDirection: TextDirection.ltr, child: Lab()),
      );

class Lab extends StatefulWidget {
  const Lab({super.key});
  @override
  State<Lab> createState() => _LabState();
}

class _LabState extends State<Lab> {
  late final WebViewController browser;
  OpenWalnutVoiceRing? ring;
  StreamSubscription? events;
  String? failure;
  bool ready = false;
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
      browser = WebViewController();
      await browser.setJavaScriptMode(JavaScriptMode.unrestricted);
      await browser.addJavaScriptChannel(
        'OpenWalnutVoiceRing',
        onMessageReceived: (m) => handle(m.message),
      );
      await browser.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (r) =>
              r.url.startsWith('about:') || r.url.startsWith('data:')
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
        ),
      );
      events = client.events.listen(
        send,
        onError: (Object e) {
          if (mounted)
            setState(() => failure = 'Session closed. Restart the app.');
        },
      );
      await browser.loadHtmlString(
        await DefaultAssetBundle.of(context).loadString('assets/lab.html'),
      );
      if (mounted) setState(() => ready = true);
    } catch (e) {
      if (mounted)
        setState(
          () => failure = 'Could not start the demo (${e.runtimeType}).',
        );
    }
  }

  void send(Object m) {
    if (mounted)
      unawaited(
        browser.runJavaScript(
          'window.receive && window.receive(${jsonEncode(m)})',
        ),
      );
  }

  Future<void> handle(String raw) async {
    final m = jsonDecode(raw);
    try {
      if (m['op'] == 'demoLanguage') {
        final folder = await getApplicationSupportDirectory();
        final file = File('${folder.path}/demo-language');
        final language = m['args']['language'];
        if (language == 'en' || language == 'zh') {
          await file.writeAsString(language as String);
        }
        final saved = await file.exists() ? await file.readAsString() : 'en';
        send({'id': m['id'], 'value': saved});
      } else if (m['op'] == 'export') {
        final file = File(
          '${Directory.systemTemp.path}/OpenWalnutVoiceRing-Flutter-${DateTime.now().millisecondsSinceEpoch}.json',
        );
        await file.writeAsString(m['args']['report']);
        if (!mounted) return;
        final size = MediaQuery.sizeOf(context);
        await Share.shareXFiles([
          XFile(file.path, mimeType: 'application/json'),
        ], sharePositionOrigin: Offset.zero & size);
        send({'id': m['id'], 'value': true});
      } else {
        final result = await ring!.call(
          m['op'],
          Map<String, Object?>.from(m['args']),
        );
        send({'id': m['id'], 'value': result});
      }
    } catch (e) {
      send({'id': m['id'], 'error': true});
    }
  }

  @override
  void dispose() {
    events?.cancel();
    ring?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: failure != null
        ? Center(child: Text(failure!))
        : ready
        ? WebViewWidget(controller: browser)
        : const SizedBox(),
  );
}
