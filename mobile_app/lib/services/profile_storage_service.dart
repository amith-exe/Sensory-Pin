import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/app_config.dart';

/// Persists [UserProfileConfig] locally as JSON (`profile_config.json`)
/// without requiring external pub.dev plugins so offline Flutter builds stay intact.
class ProfileStorageService {
  static const String fileName = 'profile_config.json';
  static const String _androidPackageName = 'com.sensorypin.sensory_pin_app';
  static const JsonEncoder _prettyEncoder = JsonEncoder.withIndent('  ');

  final Future<Directory> Function()? directoryProvider;
  final String? filePath;

  UserProfileConfig? _memoryCache;

  ProfileStorageService({
    this.directoryProvider,
    this.filePath,
  });

  /// Load the saved [UserProfileConfig] from `profile_config.json`,
  /// returning default values if the file does not exist or cannot be parsed.
  Future<UserProfileConfig> loadProfile() async {
    try {
      final file = await _resolveProfileFile();
      if (file == null || !await file.exists()) {
        return _memoryCache ?? const UserProfileConfig();
      }

      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return _memoryCache ?? const UserProfileConfig();
      }

      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        debugPrint('[ProfileStorage] Unexpected JSON root in $fileName');
        return _memoryCache ?? const UserProfileConfig();
      }

      final config = UserProfileConfig.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      _memoryCache = config;
      return config;
    } catch (e) {
      debugPrint('[ProfileStorage] Failed to load $fileName: $e');
      return _memoryCache ?? const UserProfileConfig();
    }
  }

  /// Persist [config] locally as `profile_config.json`.
  Future<bool> saveProfile(UserProfileConfig config) async {
    _memoryCache = config;
    try {
      final file = await _resolveProfileFile();
      if (file == null) return false;

      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }

      final encoded = _prettyEncoder.convert(config.toJson());
      await file.writeAsString(encoded, flush: true);
      return true;
    } catch (e) {
      debugPrint('[ProfileStorage] Failed to save $fileName: $e');
      return false;
    }
  }

  /// Load the saved [UserProfileConfig] bound to [caretakerEmail],
  /// returning `null` if no assigned profile matches that Gmail identifier.
  Future<UserProfileConfig?> loadProfileForCaretaker(
    String caretakerEmail,
  ) async {
    final normalized = caretakerEmail.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    final config = await loadProfile();
    if (config.caretakerEmail.trim().toLowerCase() == normalized &&
        config.isProfileAssigned) {
      return config;
    }
    return null;
  }

  /// Remove the persisted `profile_config.json` file and clear memory cache.
  Future<void> clearProfile() async {
    _memoryCache = null;
    try {
      final file = await _resolveProfileFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('[ProfileStorage] Failed to clear $fileName: $e');
    }
  }

  /// Resolve the local file handle for `profile_config.json`.
  Future<File?> _resolveProfileFile() async {
    if (kIsWeb) return null;

    if (filePath != null && filePath!.isNotEmpty) {
      return File(filePath!);
    }

    if (directoryProvider != null) {
      final dir = await directoryProvider!();
      return File('${dir.path}${Platform.pathSeparator}$fileName');
    }

    final dir = await _resolveDefaultDirectory();
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  Future<Directory> _resolveDefaultDirectory() async {
    if (Platform.isAndroid) {
      const candidateBases = [
        '/data/user/0/$_androidPackageName',
        '/data/data/$_androidPackageName',
      ];
      for (final basePath in candidateBases) {
        final baseDir = Directory(basePath);
        if (await baseDir.exists()) {
          return Directory('$basePath/files');
        }
      }
    }

    return Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}sensory_pin',
    );
  }

  /// Resolve directory used for storing auxiliary repository cache files.
  Future<Directory?> resolveStorageDirectory() async {
    if (kIsWeb) return null;
    if (filePath != null && filePath!.isNotEmpty) {
      return File(filePath!).parent;
    }
    if (directoryProvider != null) {
      return await directoryProvider!();
    }
    return await _resolveDefaultDirectory();
  }
}
