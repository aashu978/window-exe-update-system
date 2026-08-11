// A plain Dart class describing the shape of one Firestore document.
// This has nothing "Flutter-specific" about it -- it's pure Dart.
class UpdateManifest {
  final String latestVersion;
  final String minSupportedVersion;
  final bool forceUpdate;
  final String downloadUrl;
  final String checksumSha256;
  final int rolloutPercentage;
  final int fileSizeBytes; // Size of the update zip in bytes

  UpdateManifest({
    required this.latestVersion,
    required this.minSupportedVersion,
    required this.forceUpdate,
    required this.downloadUrl,
    required this.checksumSha256,
    required this.rolloutPercentage,
    required this.fileSizeBytes,
  });

  // A "factory constructor": an alternate way to build this object,
  // here specifically from the raw Map<String, dynamic> that Firestore
  // gives us. This is the standard Dart pattern for JSON-like parsing.
  factory UpdateManifest.fromFirestore(Map<String, dynamic> data) {
    return UpdateManifest(
      latestVersion: data['latest_version'] as String,
      minSupportedVersion: data['min_supported_version'] as String,
      forceUpdate: data['force_update'] as bool? ?? false,
      downloadUrl: data['download_url'] as String,
      checksumSha256: data['checksum_sha256'] as String,
      rolloutPercentage: (data['rollout_percentage'] as num?)?.toInt() ?? 100,
      fileSizeBytes: (data['file_size_bytes'] as num?)?.toInt() ?? 0,
    );
  }
}
