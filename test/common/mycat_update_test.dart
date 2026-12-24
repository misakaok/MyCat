import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/common/release_asset.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/providers/action.dart';
import 'package:fl_clash/providers/app.dart';
import 'package:fl_clash/providers/config.dart';
import 'package:fl_clash/state.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:prism_ui/common_button.dart';

import '../helpers/app_paths.dart';
import '../helpers/host_scaffold.dart';
import '../helpers/test_app.dart';

class _MapAdapter implements HttpClientAdapter {
  _MapAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('updates point exclusively to the MyCat repository', () {
    expect(repository, 'misakaok/MyCat');
    expect(
      releaseAssetUri('v0.9.7', 'MyCat-0.9.7-arm64-v8a-signed.apk').toString(),
      'https://github.com/misakaok/MyCat/releases/download/v0.9.7/MyCat-0.9.7-arm64-v8a-signed.apk',
    );
  });

  group('MyCat checkForUpdate and release verification', () {
    const latestPath = '/repos/misakaok/MyCat/releases/latest';
    const listPath = '/repos/misakaok/MyCat/releases';

    test('returns a newer custom build release from misakaok/MyCat', () async {
      final seen = <Uri>[];
      final client = Request()
        ..dio.httpClientAdapter = _MapAdapter((options) async {
          seen.add(options.uri);
          if (options.uri.host == 'api.github.com' &&
              options.uri.path == latestPath) {
            return _jsonResponse({'tag_name': 'v0.9.7-custom.12'});
          }
          return ResponseBody.fromString('', 404);
        });

      final release = await client.checkForUpdate(
        UpdateChannel.stable,
        installedVersion: '0.9.7',
      );

      expect(release?['tag_name'], 'v0.9.7-custom.12');
      expect(seen, [Uri.https('api.github.com', latestPath)]);
    });

    test(
      'returns null when the installed version is already current',
      () async {
        final client = Request()
          ..dio.httpClientAdapter = _MapAdapter((options) async {
            if (options.uri.path == latestPath) {
              return _jsonResponse({'tag_name': 'v0.9.7'});
            }
            return ResponseBody.fromString('', 404);
          });

        final release = await client.checkForUpdate(
          UpdateChannel.stable,
          installedVersion: '0.9.7',
        );
        expect(release, isNull);
      },
    );

    test(
      'pre channel accepts a MyCat release carrying SHA256SUMS.txt',
      () async {
        final client = Request()
          ..dio.httpClientAdapter = _MapAdapter((options) async {
            if (options.uri.path == listPath) {
              return _jsonResponse([
                {
                  'tag_name': 'v0.9.7-custom.12',
                  'draft': false,
                  'assets': [
                    {'name': 'SHA256SUMS.txt'},
                    {'name': 'MyCat-0.9.7-arm64-v8a-signed.apk'},
                  ],
                },
                {
                  'tag_name': 'v0.9.7',
                  'draft': false,
                  'assets': [
                    {'name': 'MyCat-0.9.7-SHA256SUMS.txt'},
                    {'name': 'MyCat-0.9.7-arm64-v8a-signed.apk'},
                  ],
                },
              ]);
            }
            return ResponseBody.fromString('', 404);
          });

        final release = await client.newestRelease(UpdateChannel.pre);
        expect(release['tag_name'], 'v0.9.7-custom.12');
      },
    );

    test('verifies a MyCat custom APK against SHA256SUMS.txt', () async {
      final directory = await Directory.systemTemp.createTemp('mycat_release');
      addTearDown(() => directory.delete(recursive: true));
      const customTag = 'v0.9.7-custom.12';
      const customApk = 'MyCat-0.9.7-arm64-v8a-signed.apk';
      const base = '/misakaok/MyCat/releases/download/$customTag';
      final package = utf8.encode('mycat-apk');
      final digest = sha256.convert(package).toString();
      final client = Request()
        ..releaseDio.httpClientAdapter = _MapAdapter((options) async {
          if (options.uri.path == '$base/SHA256SUMS.txt') {
            return ResponseBody.fromString('$digest  $customApk\n', 200);
          }
          if (options.uri.path == '$base/$customApk') {
            return ResponseBody.fromBytes(package, 200);
          }
          return ResponseBody.fromString('', 404);
        });

      final path = await client.downloadVerifiedRelease(
        tag: customTag,
        name: customApk,
        assetCandidates: updateAssetCandidates(customTag, const (
          os: ReleaseOs.android,
          arch: ReleaseArch.arm64,
          form: null,
          extension: 'apk',
        ), appPrefix: appName),
        directory: directory.path,
      );

      expect(File(path).uri.pathSegments.last, customApk);
      expect(await File(path).readAsBytes(), package);
    });
  });

  group('in-app MyCat APK download', () {
    late Directory home;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('mycat_self_update');
      await useAppPaths(home);
    });

    tearDown(() => home.delete(recursive: true));

    testWidgets('downloads a listed MyCat APK directly', (tester) async {
      const runningVersion = '0.9.7';
      const customTag = 'v0.9.7-custom.2';
      const customApk = 'MyCat-0.9.7-arm64-v8a-signed.apk';
      final package = utf8.encode('signed-mycat-apk');
      final digest = sha256.convert(package).toString();
      final requestedPaths = <String>[];

      globalState.packageInfo = PackageInfo(
        appName: appName,
        packageName: 'com.ethan.mycat',
        version: runningVersion,
        buildNumber: '1',
      );
      final previousResolve = resolveSelfUpdateAsset;
      resolveSelfUpdateAsset = () => const (
        os: ReleaseOs.android,
        arch: ReleaseArch.arm64,
        form: null,
        extension: 'apk',
      );
      addTearDown(() => resolveSelfUpdateAsset = previousResolve);

      final feedPaths = <String>[];
      final previousFeed = request.dio.httpClientAdapter;
      request.dio.httpClientAdapter = _MapAdapter((options) async {
        feedPaths.add('${options.uri}');
        if (options.uri.path == '/repos/misakaok/MyCat/releases/latest') {
          return _jsonResponse({
            'tag_name': customTag,
            'body': '- Custom MyCat update',
            'assets': [
              {'name': customApk},
              {'name': 'SHA256SUMS.txt'},
            ],
          });
        }
        return ResponseBody.fromString('', 404);
      });
      addTearDown(() => request.dio.httpClientAdapter = previousFeed);

      final previousRelease = request.releaseDio.httpClientAdapter;
      request.releaseDio.httpClientAdapter = _MapAdapter((options) async {
        requestedPaths.add(options.uri.path);
        if (options.uri.path ==
            '/misakaok/MyCat/releases/download/$customTag/SHA256SUMS.txt') {
          return ResponseBody.fromString('$digest  $customApk\n', 200);
        }
        if (options.uri.path ==
            '/misakaok/MyCat/releases/download/$customTag/$customApk') {
          return ResponseBody.fromBytes(package, 200);
        }
        return ResponseBody.fromString('', 404);
      });
      addTearDown(() => request.releaseDio.httpClientAdapter = previousRelease);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      globalState.container = container;
      container.listen(appSettingProvider, (_, _) {}, fireImmediately: true);
      container
          .read(viewSizeProvider.notifier)
          .update((_) => const Size(1200, 800));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const TestApp(child: HostScaffold(body: SizedBox.shrink())),
        ),
      );
      await tester.pump();

      final shown = container
          .read(updateActionProvider.notifier)
          .checkUpdate(user: true);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Update'));
      await tester.pump();
      await shown;

      for (
        var i = 0;
        i < 50 && container.read(appUpdateStateProvider) is! UpdateReady;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      final ready = container.read(appUpdateStateProvider) as UpdateReady;
      expect(ready.tag, customTag);
      expect(File(ready.path).uri.pathSegments.last, customApk);
      expect(File(ready.path).readAsBytesSync(), package);
      expect(feedPaths, [
        'https://api.github.com/repos/misakaok/MyCat/releases/latest',
      ]);
      expect(requestedPaths, [
        '/misakaok/MyCat/releases/download/$customTag/SHA256SUMS.txt',
        '/misakaok/MyCat/releases/download/$customTag/$customApk',
      ]);
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
