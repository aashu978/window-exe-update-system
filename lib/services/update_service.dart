import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import '../models/update_manifest.dart';

enum UpdateDecision { none, soft, force }

class UpdateService {
  final Dio _dio = Dio();

  // Reads the current running app's version, e.g. "1.2.0".
  // This comes from pubspec.yaml's "version:" field at build time.
  Future<String> getCurrentVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  // Fetches the manifest document from Firestore.
  // Collection/document names here are just an example -- match your own.
  Future<UpdateManifest> fetchManifest() async {
    final doc = await FirebaseFirestore.instance
        .collection('app_config')
        .doc('windows_update')
        .get();

    if (!doc.exists) {
      throw Exception('Update manifest document not found in Firestore');
    }
    return UpdateManifest.fromFirestore(doc.data()!);
  }

  // Very small, dependency-free version comparer for "x.y.z" strings.
  // Returns negative if a < b, 0 if equal, positive if a > b.
  int _compareVersions(String a, String b) {
    try {
      // Strip any pre-release suffix like "-beta"
      final cleanA = a.split('-').first;
      final cleanB = b.split('-').first;
      final pa = cleanA.split('.').map(int.parse).toList();
      final pb = cleanB.split('.').map(int.parse).toList();
      // Pad to 3 segments if someone writes "1.0" instead of "1.0.0"
      while (pa.length < 3) pa.add(0);
      while (pb.length < 3) pb.add(0);
      for (var i = 0; i < 3; i++) {
        final diff = pa[i] - pb[i];
        if (diff != 0) return diff;
      }
      return 0;
    } catch (_) {
      // If parsing fails, treat as "no update available" rather than crashing
      return 0;
    }
  }

  // The staged rollout check: SHA-256-hashes a stable per-install ID
  // and buckets it into 0-99, then compares against rollout_percentage.
  // Using SHA-256 gives uniform distribution across buckets.
  bool _inRollout(String installId, int rolloutPercentage) {
    final digest = sha256.convert(installId.codeUnits);
    final bucket = (digest.bytes[0] << 8 | digest.bytes[1]) % 100;
    return bucket < rolloutPercentage;
  }

  Future<UpdateDecision> decide(String installId) async {
    final current = await getCurrentVersion();
    final manifest = await fetchManifest();

    final belowMinimum =
        _compareVersions(current, manifest.minSupportedVersion) < 0;
    final newerAvailable =
        _compareVersions(manifest.latestVersion, current) > 0;

    // Force updates always take priority — even if user rolled back
    if (belowMinimum) return UpdateDecision.force;
    if (manifest.forceUpdate && newerAvailable) return UpdateDecision.force;

    // Only skip soft updates for rolled-back versions
    if (newerAvailable && await isVersionSkipped(manifest.latestVersion)) {
      return UpdateDecision.none;
    }

    if (newerAvailable && _inRollout(installId, manifest.rolloutPercentage)) {
      return UpdateDecision.soft;
    }
    return UpdateDecision.none;
  }

  // Downloads the update zip to a staging folder, reporting progress.
  Future<File> downloadUpdate(
    UpdateManifest manifest, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    final supportDir = await getApplicationSupportDirectory();
    final stagingDir = Directory('${supportDir.path}\\Update\\staging');
    await stagingDir.create(recursive: true);
    final targetFile = File('${stagingDir.path}\\update.zip');

    await _dio.download(
      manifest.downloadUrl,
      targetFile.path,
      deleteOnError: true, // Clean up partial file if download fails
      onReceiveProgress: (received, total) {
        if (total > 0) onProgress(received, total);
      },
    );
    return targetFile;
  }

  // Verifies the downloaded file's SHA-256 hash matches what Firestore says.
  Future<bool> verifyChecksum(File file, String expectedSha256) async {
    final bytes = await file.readAsBytes();
    final digest = sha256.convert(bytes);
    return digest.toString() == expectedSha256.toLowerCase();
  }

  // Triggers the installation and instantly exits the app.
  // The updater will extract the zip, update current.json, and launch the new version.
  Future<void> triggerInstallAndRestart(File updateZip, String targetVersion) async {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final updaterSource = File('$exeDir\\Updater\\updater_helper.exe');

    final tempDir = Directory.systemTemp.path;
    final updaterDest = '$tempDir\\updater_helper.exe';
    await updaterSource.copy(updaterDest);

    final appRoot = File(Platform.resolvedExecutable).parent.parent.path;
    final targetVersionDir = '$appRoot\\app-$targetVersion';
    final configPath = '$appRoot\\current.json';
    final oldVersionDir = File(Platform.resolvedExecutable).parent.path.split('\\').last;
    final launcherPath = '$appRoot\\launcher.exe';

    // Run the updater detached, then exit immediately
    await Process.start(
      updaterDest,
      [updateZip.path, targetVersionDir, configPath, oldVersionDir, launcherPath],
      mode: ProcessStartMode.detached,
      workingDirectory: tempDir,
    );

    exit(0);
  }

  // Check if a version was skipped/rolled back
  Future<bool> isVersionSkipped(String version) async {
    final supportDir = await getApplicationSupportDirectory();
    final file = File('${supportDir.path}\\skipped_$version.txt');
    return await file.exists();
  }

  // Mark a version as skipped (user rolls back manually, next launch we see it's skipped)
  Future<void> skipVersion(String version) async {
    final supportDir = await getApplicationSupportDirectory();
    final file = File('${supportDir.path}\\skipped_$version.txt');
    await file.writeAsString('skipped');
  }
}

