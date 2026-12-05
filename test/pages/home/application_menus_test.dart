import 'dart:convert';
import 'dart:typed_data';

import 'package:Intranet/api/response/login_response.dart';
import 'package:Intranet/pages/helper/application_menus_store.dart';
import 'package:Intranet/pages/home/v2/dash_v2_menu_catalog.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  RequestOptions? lastOptions;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastOptions = options;
    return handler(options);
  }
}

void main() {
  group('ApplicationMenu parsing', () {
    const sampleMenusString =
        r'[{"menu_id":1,"menu_text":"P2P Dashboard","menu_type":"api-based","url":"https:\/\/kubapi.zeelearn.com\/V1\/p2p\/api\/integration\/v1\/sso\/link","body":{"email":"santosh@zeelearn.com" },"key":{"x-api-key":"p2p_a9asEEtO_Hng4C5abJGJUi3536wFgT-z"}}]';

    test('parses JSON-encoded applicationMenus string from login response', () {
      final data = ResponseData.fromJson({
        'employeeDetails': [],
        'employeeRoles': [],
        'businessApplications': [],
        'applicationMenus': sampleMenusString,
      });

      expect(data.effectiveApplicationMenus.length, 1);
      final menu = data.effectiveApplicationMenus.first;
      expect(menu.menuId, 1);
      expect(menu.menuText, 'P2P Dashboard');
      expect(menu.menuType, 'api-based');
      expect(menu.isApiBased, isTrue);
      expect(menu.hasValidUrl, isTrue);
      expect(
        menu.url,
        'https://kubapi.zeelearn.com/V1/p2p/api/integration/v1/sso/link',
      );
      expect(menu.body, {'email': 'santosh@zeelearn.com'});
      expect(menu.keyHeaders, {'x-api-key': 'p2p_a9asEEtO_Hng4C5abJGJUi3536wFgT-z'});

      final roundTrip = ResponseData.fromJson(data.toJson());
      expect(roundTrip.effectiveApplicationMenus.length, 1);
      expect(roundTrip.effectiveApplicationMenus.first.menuText, 'P2P Dashboard');
    });

    test('falls back to employeeDetails.first.applicationMenus', () {
      final data = ResponseData.fromJson({
        'employeeDetails': [
          {
            'employee_Id': 1.0,
            'applicationMenus': sampleMenusString,
          },
        ],
        'employeeRoles': [],
        'businessApplications': [],
      });

      expect(data.effectiveApplicationMenus.length, 1);
      expect(data.effectiveApplicationMenus.first.menuText, 'P2P Dashboard');
    });

    test('ignores invalid or empty applicationMenus payloads', () {
      expect(parseApplicationMenus(null), isEmpty);
      expect(parseApplicationMenus(''), isEmpty);
      expect(parseApplicationMenus('not-json'), isEmpty);
      expect(
        parseApplicationMenus([
          {'menu_id': 1, 'menu_text': '', 'url': 'https://example.com'},
          {'menu_id': 2, 'menu_text': 'Bad', 'url': 'not-a-url'},
        ]),
        isEmpty,
      );
    });
  });

  group('ApplicationMenuService', () {
    test('extractLaunchUrlFromResponse handles common JSON shapes', () {
      expect(
        ApplicationMenuService.extractLaunchUrlFromResponse(
          {'url': 'https://p2p.zeelearn.com/sso?token=abc'},
        ),
        'https://p2p.zeelearn.com/sso?token=abc',
      );
      expect(
        ApplicationMenuService.extractLaunchUrlFromResponse(
          {
            'status': true,
            'data': {'sso_url': 'https://p2p.zeelearn.com/dashboard'},
          },
        ),
        'https://p2p.zeelearn.com/dashboard',
      );
      expect(
        ApplicationMenuService.extractLaunchUrlFromResponse(
          jsonEncode({'link': 'https://p2p.zeelearn.com/login'}),
        ),
        'https://p2p.zeelearn.com/login',
      );
      expect(
        ApplicationMenuService.extractLaunchUrlFromResponse(
          'https://p2p.zeelearn.com/direct',
        ),
        'https://p2p.zeelearn.com/direct',
      );
      expect(
        ApplicationMenuService.extractLaunchUrlFromResponse({'error': 'failed'}),
        isNull,
      );
    });

    test('resolveLaunchUrl posts body and keyHeaders for api-based menus', () async {
      final adapter = _FakeHttpClientAdapter(
        (options) => ResponseBody.fromString(
          jsonEncode({'url': 'https://p2p.zeelearn.com/sso?code=xyz'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      final service = ApplicationMenuService(dio: dio);

      const menu = ApplicationMenu(
        menuId: 1,
        menuText: 'P2P Dashboard',
        menuType: 'api-based',
        url: 'https://kubapi.zeelearn.com/V1/p2p/api/integration/v1/sso/link',
        body: {'email': 'santosh@zeelearn.com'},
        keyHeaders: {'x-api-key': 'test-key'},
      );

      final resolved = await service.resolveLaunchUrl(menu);
      expect(resolved, 'https://p2p.zeelearn.com/sso?code=xyz');
      expect(adapter.lastOptions?.method, 'POST');
      expect(adapter.lastOptions?.headers['x-api-key'], 'test-key');
      expect(adapter.lastOptions?.data, {'email': 'santosh@zeelearn.com'});
    });
  });

  group('DashV2MenuCatalog applicationMenus', () {
    test('includes dynamic applicationMenus in visibleQuickAccess', () {
      const menu = ApplicationMenu(
        menuId: 1,
        menuText: 'P2P Dashboard',
        menuType: 'api-based',
        url: 'https://kubapi.zeelearn.com/V1/p2p/api/integration/v1/sso/link',
      );

      final items = DashV2MenuCatalog.visibleQuickAccess(
        isBpms: false,
        employeeCode: '99999999',
        applicationMenus: const [menu],
      );

      final expectedKey = DashV2MenuCatalog.applicationMenuKey(menu, 0);
      final match = items.where((e) => e.key == expectedKey).toList();
      expect(match.length, 1);
      expect(match.first.title, 'P2P Dashboard');
      expect(match.first.requiresBusiness, isFalse);
    });
  });
}
