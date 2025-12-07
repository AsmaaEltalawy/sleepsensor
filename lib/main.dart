import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sahha_flutter/sahha_flutter.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Sahha Sleep v2",
      debugShowCheckedModeBanner: false,
      home: const SahhaHomePage(),
    );
  }
}

class SahhaHomePage extends StatefulWidget {
  const SahhaHomePage({super.key});

  @override
  State<SahhaHomePage> createState() => _SahhaHomePageState();
}

class _SahhaHomePageState extends State<SahhaHomePage> {
  String status = "Not initialized";
  List<dynamic> sleepSamples = [];
  bool _isConfigured = false;
  bool _isAuthenticated = false;
  static const MethodChannel _nativeChannel = MethodChannel('com.example.untitled/sahha');
  String? _lastConfigureError;

  // Request the runtime permissions we need and return true if granted.
  Future<bool> _requestPermissions() async {
    if (!Platform.isAndroid) return true; // iOS handled separately if needed

    debugPrint('Checking permission statuses...');

    // activity recognition (required for motion-based sensors)
    var statusActivity = await Permission.activityRecognition.status;
    debugPrint('activityRecognition status before request: $statusActivity');
    if (!statusActivity.isGranted) {
      statusActivity = await Permission.activityRecognition.request();
      debugPrint('activityRecognition status after request: $statusActivity');
      if (!statusActivity.isGranted) return false;
    }

    // body sensors (heart rate / other sensor access) - some devices require this
    var statusSensors = await Permission.sensors.status;
    debugPrint('sensors status before request: $statusSensors');
    if (!statusSensors.isGranted) {
      statusSensors = await Permission.sensors.request();
      debugPrint('sensors status after request: $statusSensors');
      // don't fail hard on sensors if not granted, but Sahha may need it for some data
    }

    // notifications are optional — request so the user can receive plugin notifications
    var notif = await Permission.notification.status;
    debugPrint('notification status before request: $notif');
    await Permission.notification.request();
    notif = await Permission.notification.status;
    debugPrint('notification status after request: $notif');

    return true;
  }

  @override
  void initState() {
    super.initState();
    // listen for native requests to initialize Sahha (from MainActivity)
    _nativeChannel.setMethodCallHandler((call) async {
      if (call.method == 'ensureInit') {
        debugPrint('MethodChannel: ensureInit received from native');
        if (!_isConfigured || !_isAuthenticated) {
          await initSahha();
        } else {
          debugPrint('SDK already configured/authenticated; skipping');
        }
      }
      return null;
    });
  }

  Future<void> initSahha() async {
    setState(() => status = "Requesting permissions…");

    try {
      final granted = await _requestPermissions();
      debugPrint('Permissions granted: $granted');
      if (!granted) {
        setState(() => status = "Permissions denied");
        return;
      }

      setState(() => status = "Configuring…");

      bool configured = false;
      // Retry configure several times if plugin complains the Flutter activity is null.
      const int configureAttempts = 8; // increase attempts
      for (int i = 0; i < configureAttempts; i++) {
        setState(() => status = 'Configuring (attempt ${i + 1}/$configureAttempts)…');
        debugPrint('configure attempt ${i + 1}/$configureAttempts');
        try {
          configured = await SahhaFlutter.configure(
            environment: SahhaEnvironment.sandbox,
          );
          debugPrint('SahhaFlutter.configure returned: $configured (attempt ${i + 1})');
          if (configured) {
            debugPrint('configure succeeded on attempt ${i + 1}');
            break;
          }
        // If configure returned false without throwing, record that
        if (!configured) {
          _lastConfigureError = 'configure() returned false (no exception) on attempt ${i + 1}';
          debugPrint(_lastConfigureError);
        }
        } catch (e) {
          final msg = (e is PlatformException) ? e.message ?? e.toString() : e.toString();
          _lastConfigureError = msg;
          debugPrint('configure() exception (attempt ${i + 1}): $msg');
          if (msg.toLowerCase().contains('flutter activity') || msg.toLowerCase().contains('activity was null')) {
            // likely a race between engine and activity attachment; wait and retry
            setState(() => status = 'Configure: waiting for activity (attempt ${i + 1})');
            await Future.delayed(const Duration(seconds: 1));
            continue;
          }
          // other error -> rethrow
          rethrow;
        }
        await Future.delayed(const Duration(seconds: 1));
      }

      if (!configured) {
        setState(() {
          status = "Configuration FAILED after $configureAttempts attempts" + (_lastConfigureError != null ? ': $_lastConfigureError' : '');
           _isConfigured = false;
         });
         return;
       }

      // small pause to allow native SDK to finish its internal initialization
      await Future.delayed(const Duration(milliseconds: 500));

      setState(() {
        status = "SDK Configured ✔";
        _isConfigured = true;
      });

      // Authenticate
      try {
        await SahhaFlutter.authenticate(
          appId: 'YYnpzge17S3XNcwsa56K7KEaWen2D8GR',
          appSecret: 'SXQXDLEeSCo1HIp3L8k1PWgQe7Geo0YHq3fMlhYtthvZOQPvD0I9FdBvxV5XWFba',
          externalId: "asmaa_user_01",
        );
      } catch (e, st) {
        debugPrint('Exception during authenticate(): $e\n$st');
        rethrow;
      }

      // Wait for native SDK readiness (poll a few times).
      setState(() => status = "Waiting for SDK readiness…");
      final ready = await _ensureSdkReady();
      debugPrint('ensureSdkReady returned: $ready');
      if (!ready) {
        setState(() {
          status = "Authenticated but native SDK not ready after retries";
          _isAuthenticated = false;
        });
        return;
      }

      setState(() {
        status = "Authenticated ✔";
        _isAuthenticated = true;
      });
    } catch (e) {
      // Better error reporting for PlatformException from plugin
      if (e is PlatformException) {
        final code = e.code;
        final msg = e.message;
        final details = e.details;
        debugPrint('PlatformException caught: $code - $msg - $details');
        setState(() => status = "Error: $code — $msg — $details");
      } else {
        debugPrint('Error in initSahha: $e');
        setState(() => status = "Error: $e");
      }
      _isConfigured = false;
      _isAuthenticated = false;
    }
  }

  // After configure/authenticate, some native SDKs take a short time to be fully ready.
  // Poll getSamples a few times and treat the SDK as ready when the "must be configured"
  // error stops appearing.
  Future<bool> _ensureSdkReady() async {
    DateTime now = DateTime.now();
    const int maxChecks = 6;
    for (int i = 0; i < maxChecks; i++) {
      try {
        // small window call - if it succeeds or fails with something other than
        // "must be configured" we consider the native side ready.
        await SahhaFlutter.getSamples(
          sensor: SahhaSensor.sleep,
          startDateTime: now.subtract(const Duration(minutes: 5)),
          endDateTime: now,
        );
        return true;
      } catch (e) {
        if (e is PlatformException && (e.message?.toLowerCase().contains('must be configured') ?? false)) {
          // not ready yet, wait and retry
          await Future.delayed(const Duration(milliseconds: 500));
          continue;
        }
        // any other error means the plugin responded — assume ready
        return true;
      }
    }
    return false;
  }

  Future<void> getSleepSamples() async {
    // Guard: ensure SDK is configured & authenticated before calling SDK methods
    if (!_isConfigured || !_isAuthenticated) {
      setState(() => status = "SDK not ready — initializing…");
      await initSahha();
      if (!_isConfigured || !_isAuthenticated) {
        setState(() => status = "Cannot fetch: SDK not configured/authenticated");
        return;
      }
    }

    DateTime now = DateTime.now();
    DateTime yesterday = now.subtract(const Duration(days: 1));

    // Some Sahha plugin versions need a short time after configure/authenticate
    // until native SDK is fully ready. Implement a small retry loop if the
    // plugin throws "The SDK must be configured before calling this method.".
    const int maxAttempts = 4;
    int attempt = 0;
    String? lastError;
    while (attempt < maxAttempts) {
      attempt++;
      try {
        final jsonString = await SahhaFlutter.getSamples(
          sensor: SahhaSensor.sleep,
          startDateTime: yesterday,
          endDateTime: now,
        );

        List<dynamic> samples = [];

        try {
          samples = jsonDecode(jsonString);
        } catch (e) {
          samples = [];
        }

        setState(() {
          sleepSamples = samples;
          status = "Fetched ${samples.length} samples ✔";
        });
        return; // success
      } catch (e) {
        // If the plugin says the SDK isn't configured yet, try to re-init once
        lastError = (e is PlatformException) ? e.message : e.toString();
        if (e is PlatformException && (e.message?.toLowerCase().contains('must be configured') ?? false)) {
          // try to re-configure/authenticate and retry after short delay
          setState(() => status = "SDK not ready (attempt $attempt) — reinitializing…");
          await Future.delayed(const Duration(milliseconds: 800));
          await initSahha();
          // continue loop to retry
          await Future.delayed(const Duration(milliseconds: 600));
          continue;
        }

        // If Health Connect permission is missing, suggest opening Health Connect app
        // Normalize message to a non-null lowercase string for safe contains() checks
        final String msgLower = (e is PlatformException && e.message != null) ? e.message!.toLowerCase() : e.toString().toLowerCase();
        if (msgLower.contains('healthconnect') || msgLower.contains('permission for this sensor was not granted')) {
          setState(() => status = 'Fetch Error: HealthConnect permission not granted');
          return;
        }

        // other errors: break and report
        if (e is PlatformException) {
          setState(() => status = "Fetch Error: ${e.message}");
        } else {
          setState(() => status = "Fetch Error: $e");
        }
        return;
      }
    }

    // exhausted retries
    setState(() => status = "Fetch Error: $lastError");
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Sahha Sleep v2 App")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_lastConfigureError != null) ...[
              Text('Last configure error:\n$_lastConfigureError', style: const TextStyle(color: Colors.red)),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                ElevatedButton(
                  onPressed: () async {
                    debugPrint('Manual: request permissions pressed');
                    final ok = await _requestPermissions();
                    setState(() => status = ok ? 'Permissions OK' : 'Permissions denied');
                  },
                  child: const Text('Request Permissions'),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () async {
                    debugPrint('Manual: init sahha pressed');
                    await initSahha();
                  },
                  child: const Text('Init Sahha'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text("Status: $status", style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 8),
            // show small hint about readiness
            Text(_isAuthenticated ? "Ready to fetch samples" : "SDK not ready", style: const TextStyle(fontSize: 14, color: Colors.grey)),
            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: _isAuthenticated ? getSleepSamples : null,
              child: const Text("Get Sleep Data (24h)"),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () async {
                try {
                  final res = await _nativeChannel.invokeMethod('openHealthConnect');
                  debugPrint('openHealthConnect result: $res');
                  setState(() => status = res == true ? 'Opened Health Connect' : 'Could not open Health Connect');
                } catch (e) {
                  debugPrint('openHealthConnect error: $e');
                  setState(() => status = 'Could not open Health Connect: $e');
                }
              },
              child: const Text('Open Health Connect'),
            ),

            const SizedBox(height: 20),

            Expanded(
              child: sleepSamples.isEmpty
                  ? const Center(child: Text("No sleep samples yet"))
                  : ListView.builder(
                itemCount: sleepSamples.length,
                itemBuilder: (context, i) {
                  final s = sleepSamples[i];
                  return Card(
                    child: ListTile(
                      title: Text("Type: ${s["type"] ?? ""}"),
                      subtitle: Text(
                        "Start: ${s["startDateTime"]}\n"
                            "End: ${s["endDateTime"]}\n"
                            "Value: ${s["value"]}",
                      ),
                    ),
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}
