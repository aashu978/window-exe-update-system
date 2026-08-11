import 'dart:io';
import 'package:flutter/material.dart';
import '../models/update_manifest.dart';
import '../services/update_service.dart';

enum UpdateState { idle, downloading, readyToRestart, error }

class UpdateDialog extends StatefulWidget {
  final bool isForced;
  final UpdateService updateService;

  const UpdateDialog({
    super.key,
    required this.isForced,
    required this.updateService,
  });

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  UpdateState _state = UpdateState.idle;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _error;
  File? _downloadedZip;
  String? _targetVersion;
  UpdateManifest? _manifest;

  @override
  void initState() {
    super.initState();
    _fetchManifestInfo();
  }

  /// Fetches manifest on dialog open to show update size before downloading
  Future<void> _fetchManifestInfo() async {
    try {
      final manifest = await widget.updateService.fetchManifest();
      if (mounted) {
        setState(() => _manifest = manifest);
      }
    } catch (_) {
      // If we can't fetch, we'll still allow the download button
    }
  }

  Future<void> _startUpdate() async {
    setState(() {
      _state = UpdateState.downloading;
      _error = null;
    });

    try {
      final manifest = _manifest ?? await widget.updateService.fetchManifest();

      final file = await widget.updateService.downloadUpdate(
        manifest,
        onProgress: (received, total) {
          setState(() {
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );

      final ok = await widget.updateService.verifyChecksum(
        file,
        manifest.checksumSha256,
      );
      if (!ok) throw Exception('Checksum mismatch, download corrupted');

      // Ready to install and restart!
      _downloadedZip = file;
      _targetVersion = manifest.latestVersion;
      setState(() => _state = UpdateState.readyToRestart);
    } catch (e) {
      setState(() {
        _state = UpdateState.error;
        _error = 'Update failed: $e';
      });
    }
  }

  void _restart() {
    if (_downloadedZip != null && _targetVersion != null) {
      widget.updateService.triggerInstallAndRestart(_downloadedZip!, _targetVersion!);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.isForced ? 'Update required' : 'Update available'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Idle state: show version and size info
          if (_state == UpdateState.idle && _manifest != null) ...[
            Text('Version ${_manifest!.latestVersion} is available'),
            if (_manifest!.fileSizeBytes > 0) ...[
              const SizedBox(height: 6),
              Text(
                'Download size: ${_formatBytes(_manifest!.fileSizeBytes)}',
                style: TextStyle(color: Colors.grey[600], fontSize: 13),
              ),
            ],
          ],

          // Downloading state: show progress bar with MB
          if (_state == UpdateState.downloading) ...[
            LinearProgressIndicator(
              value: _totalBytes > 0 ? _receivedBytes / _totalBytes : null,
            ),
            const SizedBox(height: 10),
            Text(
              _totalBytes > 0
                  ? '${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}'
                  : 'Downloading...',
            ),
          ],

          // Ready state
          if (_state == UpdateState.readyToRestart) ...[
            const Icon(Icons.check_circle, color: Colors.green, size: 48),
            const SizedBox(height: 10),
            const Text('Download complete! Ready to restart.'),
          ],

          // Error state
          if (_state == UpdateState.error) ...[
            Text(_error ?? 'Unknown error', style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        if (!widget.isForced && _state != UpdateState.readyToRestart)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
        if (_state == UpdateState.idle || _state == UpdateState.error)
          ElevatedButton(
            onPressed: _startUpdate,
            child: const Text('Download now'),
          ),
        if (_state == UpdateState.readyToRestart)
          ElevatedButton(
            onPressed: _restart,
            child: const Text('Restart & Install'),
          ),
      ],
    );
  }
}
