import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';

class DeviceInfoScreen extends StatefulWidget {
  const DeviceInfoScreen({super.key});

  @override
  State<DeviceInfoScreen> createState() => _DeviceInfoScreenState();
}

class _DeviceInfoScreenState extends State<DeviceInfoScreen> {
  Map<String, dynamic> deviceData = {};
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _gatherDeviceInfo();
  }

  Future<void> _gatherDeviceInfo() async {
    final deviceInfo = DeviceInfoPlugin();
    final packageInfo = await PackageInfo.fromPlatform();
    Map<String, dynamic> data = {};

    if (Platform.isWindows) {
      WindowsDeviceInfo winInfo = await deviceInfo.windowsInfo;

      String architecture =
          Platform.environment['PROCESSOR_ARCHITECTURE'] ?? 'Unknown';

      // Constructing the JSON payload.
      // Note: Some values (like GPU) require custom WMI/PowerShell scripts via Process.run to get natively.
      data = {
        "device": {
          "device_name": winInfo.computerName,
          "username": winInfo.userName,
          "os": {
            "name": "Windows",
            "version": winInfo.productName, // e.g., "Windows 10 Pro"
            "build": winInfo.buildNumber.toString(),
            // "architecture": winInfo.systemArchitecture, // e.g., "X64"
            "architecture": architecture, // e.g., "X64"
          },
          "cpu": {"logical_processors": winInfo.numberOfCores},
          "memory": {
            "total_bytes": winInfo.systemMemoryInMegabytes * 1024 * 1024,
          },
          "application": {
            "version": packageInfo.version,
            "build_number": packageInfo.buildNumber,
          },
          "environment": {
            "timezone": DateTime.now().timeZoneName,
            "locale": Platform.localeName,
          },
        },
      };
    }

    setState(() {
      deviceData = data;
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF17172A),
      appBar: AppBar(
        title: const Text('Device Info JSON'),
        backgroundColor: const Color(0xFF17172A),
        foregroundColor: Colors.white,
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                const JsonEncoder.withIndent('  ').convert(deviceData),
                style: const TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 14,
                  color: Colors.greenAccent,
                ),
              ),
            ),
    );
  }
}
