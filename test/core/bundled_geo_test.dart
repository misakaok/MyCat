import 'dart:io';
import 'dart:typed_data';

import 'package:fl_clash/common/common.dart';
import 'package:fl_clash/core/core.dart';
import 'package:fl_clash/enum/enum.dart';
import 'package:fl_clash/models/models.dart';
import 'package:fl_clash/providers/providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/app_paths.dart';
import '../helpers/core_mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final older = bundledGeoTime.subtract(const Duration(days: 30));
  final newer = bundledGeoTime.add(const Duration(days: 1));
  late Directory home;

  File geoFile(String name) => File('${home.path}/$name');

  void writeGeo(String name, DateTime modified) => geoFile(name)
    ..writeAsStringSync('on disk')
    ..setLastModifiedSync(modified);

  void expectBundled(String name) {
    expect(
      geoFile(name).lengthSync(),
      File('assets/data/$name').lengthSync(),
      reason: name,
    );
    expect(geoFile(name).lastModifiedSync().toUtc(), bundledGeoTime);
  }

  void expectKept(String name, DateTime modified) {
    expect(geoFile(name).readAsStringSync(), 'on disk', reason: name);
    expect(geoFile(name).lastModifiedSync().toUtc(), modified);
  }

  setUp(() async {
    home = Directory.systemTemp.createTempSync('bundled_geo_test');
    await useAppPaths(home);
  });

  tearDown(() => home.deleteSync(recursive: true));

  test('bundledGeoTime is when the bundled MMDB was built', () {
    final bytes = File('assets/data/$MMDB').readAsBytesSync();
    final tail = bytes.length - 4096;
    final field = String.fromCharCodes(bytes, tail).lastIndexOf('build_epoch');
    expect(field, isNonNegative);
    final value = tail + field + 'build_epoch'.length;
    expect(bytes.sublist(value, value + 2), [4, 2], reason: 'a 4-byte uint64');
    final epoch = ByteData.sublistView(bytes, value + 2).getUint32(0);
    expect(
      bundledGeoTime,
      DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true),
    );
  });

  test('installs the files a new home lacks', () async {
    await CoreController.initGeo(const {});

    expectBundled(MMDB);
    expectBundled(GEOSITE);
  });

  test('replaces files older than the bundled ones', () async {
    writeGeo(MMDB, older);
    writeGeo(GEOSITE, older);

    await CoreController.initGeo(const {});

    expectBundled(MMDB);
    expectBundled(GEOSITE);
  });

  test('keeps a file updated after the bundled one was built', () async {
    writeGeo(MMDB, older);
    writeGeo(GEOSITE, newer);

    await CoreController.initGeo(const {});

    expectBundled(MMDB);
    expectKept(GEOSITE, newer);
  });

  test('installs a custom source only when its file is missing', () async {
    writeGeo(GEOSITE, older);

    await CoreController.initGeo(GeoResource.values.toSet());

    expectBundled(MMDB);
    expectKept(GEOSITE, older);
  });

  test('a failed replacement keeps the old file and the start', () async {
    writeGeo(MMDB, newer);
    writeGeo(GEOSITE, older);
    Directory('${home.path}/$GEOSITE.part').createSync();

    await CoreController.initGeo(const {});

    expectKept(GEOSITE, older);
  });

  test('a changed URL marks the resource as custom', () async {
    writeGeo(MMDB, older);
    writeGeo(GEOSITE, older);
    final mocks = coreMocks();
    when(
      () => mocks.api.engineStatus(),
    ).thenAnswer((_) async => const EngineStatus(state: EngineState.created));
    when(
      () => mocks.api.init(
        home: any(named: 'home'),
        sdkInt: any(named: 'sdkInt'),
      ),
    ).thenAnswer((_) async {});
    final container = ProviderContainer(
      overrides: [coreHandlerProvider.overrideWithValue(mocks.controller)],
    );
    addTearDown(container.dispose);
    container
        .read(patchClashConfigProvider.notifier)
        .update(
          (state) => state.copyWith(
            geoXUrl: {
              ...defaultGeoXUrl,
              GeoResource.GEOSITE: 'https://example.com/geosite.dat',
            },
          ),
        );

    await container.read(coreActionProvider.notifier).initCore();

    expectBundled(MMDB);
    expectKept(GEOSITE, older);
  });
}
