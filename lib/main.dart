import 'dart:collection';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:local_auth/local_auth.dart';
import 'package:share_plus/share_plus.dart';

/// Alamat aplikasi web zakiy Money Management.
const String appUrl = 'https://zaaaak99.github.io/pengelolaan_keuangan/';
const Color bgColor = Color(0xFFEAF6FF);

/// Dijalankan sebelum halaman dimuat: Face ID / sidik jari web diarahkan ke sensor HP (local_auth).
const String bridgeStart = r'''
(function () {
  if (window.__zBridge) return; window.__zBridge = true;
  var ready = new Promise(function (res) {
    if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) { res(); return; }
    window.addEventListener('flutterInAppWebViewPlatformReady', function () { res(); }, { once: true });
  });
  function call() {
    var a = arguments;
    return ready.then(function () { return window.flutter_inappwebview.callHandler.apply(window.flutter_inappwebview, a); });
  }
  window.zNative = { isApp: true, call: call };
  var PKC = function () {};
  PKC.isUserVerifyingPlatformAuthenticatorAvailable = function () {
    return call('bioAvailable').then(function (v) { return !!v; }).catch(function () { return false; });
  };
  try { Object.defineProperty(window, 'PublicKeyCredential', { value: PKC, configurable: true, writable: true }); } catch (e) { window.PublicKeyCredential = PKC; }
  function bio() {
    return call('bioAuth').then(function (ok) {
      if (!ok) throw new Error('batal');
      return { rawId: new Uint8Array(16).buffer };
    });
  }
  var creds = { create: bio, get: bio };
  try { Object.defineProperty(navigator, 'credentials', { value: creds, configurable: true }); } catch (e) {}
})();
''';

/// Dijalankan setelah halaman dimuat: unduh file (backup, E-Statement) lewat menu Bagikan Android.
const String bridgeEnd = r'''
(function () {
  function toB64(blob) {
    return new Promise(function (res, rej) {
      var r = new FileReader();
      r.onload = function () { res(String(r.result).split(',')[1] || ''); };
      r.onerror = rej;
      r.readAsDataURL(blob);
    });
  }
  window.downloadBlob = function (blob, filename) {
    toB64(blob).then(function (b) {
      return window.zNative.call('saveFile', filename || 'file', blob.type || 'application/octet-stream', b);
    }).catch(function () {});
  };
  window.print = function () {
    try { if (typeof downloadStatementHTML === 'function') downloadStatementHTML(); } catch (e) {}
  };
})();
''';

/// Tombol kembali Android: tutup menu / kembali ke Dashboard, baru keluar aplikasi.
const String backJs = r'''
(function () {
  try {
    var dlg = document.querySelector('.zdlg-actions .no');
    if (dlg && dlg.offsetParent) { dlg.click(); return 'h'; }
    if (document.body.classList.contains('menu-open')) { if (typeof closeMenu === 'function') closeMenu(); else document.body.classList.remove('menu-open'); return 'h'; }
    var a = document.querySelector('.section.active');
    if (a && a.id !== 'dashboard' && typeof showPage === 'function') { showPage('dashboard'); return 'h'; }
  } catch (e) {}
  return 'x';
})();
''';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: bgColor,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: bgColor,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zakiy Money',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0284C7), useMaterial3: true),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  InAppWebViewController? web;
  final LocalAuthentication auth = LocalAuthentication();
  bool failed = false;
  bool loading = true;

  Future<bool> bioAvailable() async {
    try {
      return await auth.isDeviceSupported() && await auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  Future<bool> bioAuth() async {
    try {
      return await auth.authenticate(
        localizedReason: 'Buka Zakiy Money',
        options: const AuthenticationOptions(biometricOnly: false, stickyAuth: true),
      );
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveFile(String name, String mime, String b64) async {
    try {
      final bytes = base64Decode(b64);
      await Share.shareXFiles([XFile.fromData(bytes, name: name, mimeType: mime)], subject: name);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> onBack() async {
    final c = web;
    if (c == null) {
      SystemNavigator.pop();
      return;
    }
    final r = await c.evaluateJavascript(source: backJs);
    if (r != 'h') SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) onBack();
      },
      child: Scaffold(
        backgroundColor: bgColor,
        body: SafeArea(
          child: Stack(
            children: [
              InAppWebView(
                initialUrlRequest: URLRequest(url: WebUri(appUrl)),
                initialUserScripts: UnmodifiableListView<UserScript>([
                  UserScript(source: bridgeStart, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
                  UserScript(source: bridgeEnd, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END),
                ]),
                initialSettings: InAppWebViewSettings(
                  javaScriptEnabled: true,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  cacheEnabled: true,
                  supportZoom: false,
                  builtInZoomControls: false,
                  displayZoomControls: false,
                  mediaPlaybackRequiresUserGesture: false,
                  allowFileAccess: true,
                  useHybridComposition: true,
                  transparentBackground: true,
                ),
                onWebViewCreated: (controller) {
                  web = controller;
                  controller.addJavaScriptHandler(
                    handlerName: 'bioAvailable',
                    callback: (args) async => await bioAvailable(),
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'bioAuth',
                    callback: (args) async => await bioAuth(),
                  );
                  controller.addJavaScriptHandler(
                    handlerName: 'saveFile',
                    callback: (args) async => await saveFile(
                      args.isNotEmpty ? args[0].toString() : 'file',
                      args.length > 1 ? args[1].toString() : 'application/octet-stream',
                      args.length > 2 ? args[2].toString() : '',
                    ),
                  );
                },
                onLoadStart: (controller, url) => setState(() {
                  loading = true;
                  failed = false;
                }),
                onLoadStop: (controller, url) => setState(() => loading = false),
                onReceivedError: (controller, request, error) {
                  if (request.isForMainFrame ?? false) {
                    setState(() {
                      failed = true;
                      loading = false;
                    });
                  }
                },
              ),
              if (loading && !failed)
                const Center(child: CircularProgressIndicator(color: Color(0xFF0284C7))),
              if (failed)
                Container(
                  color: bgColor,
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off_rounded, size: 56, color: Color(0xFF0284C7)),
                        const SizedBox(height: 16),
                        const Text(
                          'Belum tersambung ke internet',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Color(0xFF0B1F3A)),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Buka aplikasi sekali dengan internet. Setelah itu aplikasi bisa dibuka walau offline.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Color(0xFF5B7290)),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: () {
                            setState(() => failed = false);
                            web?.reload();
                          },
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
