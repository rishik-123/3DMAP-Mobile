import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

void main() => runApp(const SaifeeParkApp());

class SaifeeParkApp extends StatelessWidget {
  const SaifeeParkApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Saifee Park 3D',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xff020617),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xff0284c7),
        surface: Color(0xff0f172a),
      ),
    ),
    home: const SaifeeParkWebApp(),
  );
}

class SaifeeParkWebApp extends StatefulWidget {
  const SaifeeParkWebApp({super.key});

  @override
  State<SaifeeParkWebApp> createState() => _SaifeeParkWebAppState();
}

class _SaifeeParkWebAppState extends State<SaifeeParkWebApp> {
  static final Uri _siteUri = Uri.parse('https://3-d-map-silk.vercel.app/');

  late final WebViewController _controller;
  int _progress = 0;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _controller =
        WebViewController(onPermissionRequest: _handleWebPermissionRequest)
          ..setJavaScriptMode(JavaScriptMode.unrestricted)
          ..setBackgroundColor(const Color(0xff020617))
          ..setNavigationDelegate(
            NavigationDelegate(
              onProgress: (progress) {
                if (!mounted) return;
                setState(() => _progress = progress);
              },
              onPageStarted: (_) {
                if (!mounted) return;
                setState(() {
                  _loadError = null;
                  _progress = 0;
                });
              },
              onPageFinished: (_) {
                if (!mounted) return;
                setState(() => _progress = 100);
                unawaited(_applyMobileWebFixes());
              },
              onWebResourceError: (error) {
                if (error.isForMainFrame == false || !mounted) return;
                setState(() => _loadError = error.description);
              },
              onNavigationRequest: (request) {
                final uri = Uri.tryParse(request.url);
                return uri != null &&
                        uri.scheme == 'https' &&
                        uri.host.toLowerCase() == _siteUri.host
                    ? NavigationDecision.navigate
                    : NavigationDecision.prevent;
              },
            ),
          );

    unawaited(_initializeWebView());
  }

  Future<void> _initializeWebView() async {
    try {
      await _configureAndroidPermissions();
    } catch (_) {
      // Site browsing still works if this device has no Android WebView
      // permission hooks; camera and location will then be denied by default.
    }
    await _loadSite();
  }

  Future<void> _configureAndroidPermissions() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final platformController = _controller.platform;
    if (platformController is! AndroidWebViewController) return;

    await platformController.setMediaPlaybackRequiresUserGesture(false);
    await platformController.setGeolocationEnabled(true);
    await platformController.setGeolocationPermissionsPromptCallbacks(
      onShowPrompt: (request) async {
        final origin = Uri.tryParse(request.origin);
        if (origin == null || origin.host.toLowerCase() != _siteUri.host) {
          return const GeolocationPermissionsResponse(
            allow: false,
            retain: false,
          );
        }

        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        final granted =
            permission == LocationPermission.whileInUse ||
            permission == LocationPermission.always;
        return GeolocationPermissionsResponse(allow: granted, retain: granted);
      },
    );
  }

  Future<void> _handleWebPermissionRequest(
    WebViewPermissionRequest request,
  ) async {
    // The page is locked to our HTTPS site. Ask Android for camera permission
    // only when the user starts the site's AR flow; audio is never required.
    if (request.types.contains(WebViewPermissionResourceType.camera)) {
      final result = await permissions.Permission.camera.request();
      if (result.isGranted) {
        await request.grant();
      } else {
        await request.deny();
      }
      return;
    }
    await request.deny();
  }

  Future<void> _loadSite() async {
    try {
      await _controller.loadRequest(_siteUri);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.toString());
    }
  }

  Future<void> _applyMobileWebFixes() async {
    // 1. Hide the separate Interiors entry/section so only Aerial 3D, Street Walk,
    //    and AR Nav are shown.
    // 2. Keep HUD controls (.z-30) and AR Navigation modal/camera overlays above
    //    3D DomLabels (which use dynamic z-index ~500-1500).
    // 3. Phones with <=4 GB reported deviceMemory default to 'low' (dpr=1,
    //    antialias=false), making buildings look blurry. Switch to 'high' once
    //    mounted so buildings render crisply with antialiasing.
    const script = '''
      (() => {
        const id = 'saifee-mobile-fixes';
        if (!document.getElementById(id)) {
          const style = document.createElement('style');
          style.id = id;
          style.textContent = [
            '[data-testid="interiors-button"], [data-testid="interior-section"] { display: none !important; }',
            '.z-30 { z-index: 2000 !important; }',
            '[role="dialog"], [aria-label="Set up AR navigation"], div.fixed.inset-0:not(.pointer-events-none) { z-index: 9999 !important; }'
          ].join('\\n');
          document.head.appendChild(style);
        }

        if (!window.__saifeeMobilePerfApplied) {
          let attempts = 0;
          const applyHighQuality = () => {
            attempts += 1;
            const layersBtn = document.querySelector('button[aria-label="Map Layers"]');
            if (!layersBtn) {
              if (attempts < 15) setTimeout(applyHighQuality, 300);
              return;
            }
            window.__saifeeMobilePerfApplied = true;
            layersBtn.click();
            requestAnimationFrame(() => {
              const buttons = Array.from(document.querySelectorAll('button'));
              const highBtn = buttons.find((b) => b.textContent && b.textContent.trim().toLowerCase() === 'high');
              if (highBtn) highBtn.click();
              layersBtn.click();
            });
          };
          applyHighQuality();
        }
      })();
    ''';
    try {
      await _controller.runJavaScript(script);
    } catch (_) {
      // The website may still be navigating; the next page-finished event
      // applies the same mobile-only presentation rule.
    }
  }

  Future<void> _handleBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_handleBack());
    },
    child: Scaffold(
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Color(0xff020617),
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: Color(0xff020617),
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: SafeArea(
          child: Stack(
            children: [
              WebViewWidget(controller: _controller),
              if (_progress < 100 && _loadError == null)
                Align(
                  alignment: Alignment.topCenter,
                  child: LinearProgressIndicator(
                    value: _progress == 0 ? null : _progress / 100,
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                    color: const Color(0xff0284c7),
                  ),
                ),
              if (_loadError case final error?)
                _SiteLoadError(message: error, onRetry: _loadSite),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SiteLoadError extends StatelessWidget {
  const _SiteLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xff020617),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.public_off, size: 42, color: Color(0xff38bdf8)),
            const SizedBox(height: 16),
            const Text(
              'Saifee Park 3D could not load',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Check your internet connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xffcbd5e1)),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Color(0xff94a3b8)),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    ),
  );
}
