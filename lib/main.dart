import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:myapp/widgets/device_info_screen.dart';
import 'package:path_provider/path_provider.dart';
import 'firebase_options.dart';
import 'services/update_service.dart';
import 'widgets/update_dialog.dart';

// "main" is where every Dart program starts executing -- same idea as
// main() in C/C++/Java. It's async here because Firebase.initializeApp
// itself returns a Future.
Future<void> main(List<String> args) async {
  // Flutter needs this called before touching any platform channel
  // (Firebase, file system, etc.) if you're doing async work before runApp.
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // If we were relaunched by the updater with this flag, this is a
  // post-update run: prove we're healthy, then write the success flag.
  if (args.contains('--post-update-check')) {
    await _confirmUpdateSuccess();
  }

  runApp(const MyApp());
}

/// Writes the success flag into the app's exe directory — the same folder
/// the C# updater watches. Using Platform.resolvedExecutable ensures both
/// sides agree on the path.
Future<void> _confirmUpdateSuccess() async {
  final exeDir = File(Platform.resolvedExecutable).parent.path;
  final flagFile = File('$exeDir\\update_success.flag');
  await flagFile.writeAsString('ok');
}

/// Generates a stable per-install ID on first launch and persists it
/// to AppData so it survives updates. Used for staged rollout bucketing.
Future<String> _loadOrCreateInstallId() async {
  final supportDir = await getApplicationSupportDirectory();
  final idFile = File('${supportDir.path}\\install_id.txt');

  if (await idFile.exists()) {
    return await idFile.readAsString();
  }

  // Generate a random hex string (32 chars ≈ 128 bits of randomness)
  final random = Random.secure();
  final id = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  await idFile.writeAsString(id);
  return id;
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyApp v1.0.0',
      // title: 'MyApp v2.0.0', //v2
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _updateService = UpdateService();

  @override
  void initState() {
    super.initState();
    // Check for updates once the first frame is drawn, not before --
    // avoids showing a dialog before the UI even exists.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForUpdate());
  }

  Future<void> _checkForUpdate() async {
    try {
      final installId = await _loadOrCreateInstallId();
      final decision = await _updateService.decide(installId);

      if (decision == UpdateDecision.none) return;
      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: decision == UpdateDecision.soft,
        builder: (_) => UpdateDialog(
          isForced: decision == UpdateDecision.force,
          updateService: _updateService,
        ),
      );
    } catch (e) {
      // Update check should never crash the app — silently ignore
      debugPrint('Update check failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    /// v1

    return Scaffold(
      backgroundColor: const Color(0xFF17172A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              'MyApp v1.0.0',
              style: TextStyle(color: Colors.white, fontSize: 24),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const DeviceInfoScreen(),
                  ),
                );
              },
              child: const Text('Check Device Info JSON'),
            ),
          ],
        ),
      ),
    );

    return Scaffold(
      backgroundColor: const Color(0xFF17172A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: Colors.yellow,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check,
                size: 46,
                color: Color(0xFF17172A),
              ),
            ),
            const SizedBox(height: 32),
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  'MyApp v2.0.0',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const DeviceInfoScreen(),
                      ),
                    );
                  },
                  child: const Text('Check Device Info JSON'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_box, color: Color(0xFF00D084), size: 20),
                SizedBox(width: 8),
                Text(
                  'Updated via Side-by-Side!',
                  style: TextStyle(color: Color(0xFF61E6AA), fontSize: 17),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
