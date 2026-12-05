import 'dart:convert';

import 'package:Intranet/api/response/login_response.dart';
import 'package:Intranet/pages/helper/LocalConstant.dart';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Persists and loads login `applicationMenus` for dashboard quick-access.
class ApplicationMenusStore {
  ApplicationMenusStore._();

  static Future<void> save(
    Box box,
    List<ApplicationMenu> menus, {
    String? appVersion,
  }) async {
    await box.put(
      LocalConstant.KEY_APPLICATION_MENUS,
      jsonEncode(menus.map((e) => e.toJson()).toList()),
    );
    final trimmedVersion = appVersion?.trim() ?? '';
    if (trimmedVersion.isNotEmpty) {
      await box.put(
        LocalConstant.KEY_APPLICATION_MENUS_SYNC_VERSION,
        trimmedVersion,
      );
    }
  }

  static Future<void> saveWithCurrentVersion(
    Box box,
    List<ApplicationMenu> menus,
  ) async {
    final version = await resolveCurrentAppVersion();
    await save(box, menus, appVersion: version);
  }

  static String syncedAppVersion(Box box) {
    return box
            .get(LocalConstant.KEY_APPLICATION_MENUS_SYNC_VERSION)
            ?.toString()
            .trim() ??
        '';
  }

  static Future<String> resolveCurrentAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final version = info.version.trim();
      final build = info.buildNumber.trim();
      if (version.isEmpty) return '';
      return build.isEmpty ? version : '$version+$build';
    } catch (_) {
      return '';
    }
  }

  static List<ApplicationMenu> load(Box box) {
    try {
      final raw =
          box.get(LocalConstant.KEY_APPLICATION_MENUS)?.toString() ?? '';
      if (raw.isEmpty) return const [];
      return parseApplicationMenus(raw);
    } catch (_) {
      return const [];
    }
  }

  /// Prefer dedicated Hive key; fall back to login response payload.
  static List<ApplicationMenu> loadWithFallback(Box box) {
    final fromKey = load(box);
    if (fromKey.isNotEmpty) return fromKey;

    try {
      final loginRaw =
          box.get(LocalConstant.KEY_LOGIN_RESPONSE)?.toString() ?? '';
      if (loginRaw.isEmpty) return const [];
      final decoded = jsonDecode(loginRaw);
      if (decoded is! Map) return const [];
      final map = Map<String, dynamic>.from(decoded);

      final responseData = map['responseData'] is Map
          ? Map<String, dynamic>.from(map['responseData'] as Map)
          : map;
      final topLevel = parseApplicationMenus(responseData['applicationMenus']);
      if (topLevel.isNotEmpty) return topLevel;

      final empRaw = responseData['employeeDetails'];
      if (empRaw is List && empRaw.isNotEmpty && empRaw.first is Map) {
        final firstEmp = Map<String, dynamic>.from(empRaw.first as Map);
        return parseApplicationMenus(firstEmp['applicationMenus']);
      }
      return const [];
    } catch (_) {
      return const [];
    }
  }
}

/// Calls API-based [ApplicationMenu] endpoints and extracts the target URL.
class ApplicationMenuService {
  ApplicationMenuService({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static const _urlKeys = <String>[
    'url',
    'link',
    'ssourl',
    'sso_url',
    'redirecturl',
    'redirect_url',
    'launchurl',
    'launch_url',
    'weburl',
    'web_url',
  ];

  static const _containerKeys = <String>[
    'data',
    'responsedata',
    'result',
    'payload',
  ];

  /// Resolves the launch URL for [menu].
  ///
  /// For `api-based` menus, calls [menu.url] with [menu.keyHeaders] and
  /// [menu.body], then extracts the returned URL. For non-API menus, returns
  /// [menu.url] directly.
  Future<String?> resolveLaunchUrl(ApplicationMenu menu) async {
    if (!menu.hasValidUrl) return null;
    if (!menu.isApiBased) return menu.url.trim();

    final headers = <String, dynamic>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      ...menu.keyHeaders,
    };

    final response = await _dio.post<dynamic>(
      menu.url.trim(),
      data: menu.body,
      options: Options(
        headers: headers,
        sendTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 20),
      ),
    );

    return extractLaunchUrlFromResponse(response.data);
  }

  /// Extracts an http(s) URL from common API response shapes.
  static String? extractLaunchUrlFromResponse(dynamic data) {
    if (data == null) return null;

    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      if (_isHttpUrl(trimmed)) return trimmed;
      try {
        final decoded = jsonDecode(trimmed);
        return extractLaunchUrlFromResponse(decoded);
      } catch (_) {
        return null;
      }
    }

    if (data is Map) {
      final normalized = <String, dynamic>{};
      data.forEach((key, value) {
        normalized[key.toString().trim().toLowerCase()] = value;
      });

      for (final key in _urlKeys) {
        final candidate = normalized[key];
        if (candidate is String && _isHttpUrl(candidate.trim())) {
          return candidate.trim();
        }
      }

      for (final container in _containerKeys) {
        if (normalized.containsKey(container)) {
          final nested = extractLaunchUrlFromResponse(normalized[container]);
          if (nested != null) return nested;
        }
      }

      for (final value in data.values) {
        if (value is String && _isHttpUrl(value.trim())) {
          return value.trim();
        }
        if (value is Map || value is List) {
          final nested = extractLaunchUrlFromResponse(value);
          if (nested != null) return nested;
        }
      }
    }

    if (data is List) {
      for (final item in data) {
        final nested = extractLaunchUrlFromResponse(item);
        if (nested != null) return nested;
      }
    }

    return null;
  }

  static bool _isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null) return false;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }
}
