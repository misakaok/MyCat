import 'dart:io';
import 'dart:ui' as ui;

import 'package:fl_clash/common/constant.dart';
import 'package:flutter_test/flutter_test.dart';

String _androidAttribute(String source, String element, String attribute) {
  final elementTag = RegExp('<$element\\b[^>]*>').firstMatch(source)!.group(0)!;
  return RegExp(
    'android:$attribute="([^"]+)"',
  ).firstMatch(elementTag)!.group(1)!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('TV launcher icons meet density-specific minimum sizes', () async {
    const expectedSizes = {
      'mdpi': 80,
      'hdpi': 120,
      'xhdpi': 160,
      'xxhdpi': 240,
      'xxxhdpi': 320,
    };

    for (final MapEntry(key: density, value: size) in expectedSizes.entries) {
      final file = File(
        'android/app/src/main/res/'
        'mipmap-television-$density/ic_launcher.webp',
      );
      expect(file.existsSync(), isTrue, reason: 'missing ${file.path}');

      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      expect(
        (frame.image.width, frame.image.height),
        (size, size),
        reason: file.path,
      );
      frame.image.dispose();
      codec.dispose();
    }
  });

  test('TV adaptive launcher icon stays centered in the safe zone', () async {
    final adaptiveIcon = File(
      'android/app/src/main/res/'
      'mipmap-television-anydpi-v26/ic_launcher.xml',
    ).readAsStringSync();
    final foreground = _androidAttribute(
      adaptiveIcon,
      'foreground',
      'drawable',
    );
    expect(foreground, '@drawable/ic_launcher_foreground');
    expect(
      _androidAttribute(adaptiveIcon, 'background', 'drawable'),
      '@color/ic_launcher_background',
    );

    final file = File(
      'android/app/src/main/res/drawable-xxxhdpi/'
      '${foreground.split('/').last}.png',
    );
    final codec = await ui.instantiateImageCodec(await file.readAsBytes());
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (432, 432));
    final pixels = (await image.toByteData())!;
    const center = 216.0;
    const safeRadius = 132.0;
    var left = image.width;
    var right = 0;
    var top = image.height;
    var bottom = 0;
    var maxDistanceSquared = 0.0;
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        final alpha = pixels.getUint8((y * image.width + x) * 4 + 3);
        if (alpha < 128) continue;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
        final dx = x + 0.5 - center;
        final dy = y + 0.5 - center;
        final distanceSquared = dx * dx + dy * dy;
        if (distanceSquared > maxDistanceSquared) {
          maxDistanceSquared = distanceSquared;
        }
      }
    }
    image.dispose();
    codec.dispose();

    expect(right, greaterThan(left));
    expect(bottom, greaterThan(top));
    expect((left + right + 1) / 2, closeTo(center, 2.0));
    expect((top + bottom + 1) / 2, closeTo(center, 2.0));
    expect(maxDistanceSquared, lessThanOrEqualTo(safeRadius * safeRadius));
  });

  test('the splash screen draws the launcher foreground', () {
    for (final styles in ['values-v27', 'values-night-v27']) {
      expect(
        _resource('$styles/styles'),
        contains('>@drawable/ic_launcher_foreground<'),
        reason: styles,
      );
    }
  });

  test('launcher shortcuts sit on the default primary color', () {
    final color = RegExp(
      r'<color name="shortcut_background">#([0-9A-F]{6})</color>',
    ).firstMatch(_resource('values/colors'))![1]!;
    expect(int.parse('FF$color', radix: 16), defaultPrimaryColor);
    for (final action in ['start', 'stop', 'toggle']) {
      final circle = RegExp(
        r'<path\b[^>]*>',
      ).firstMatch(_resource('drawable/ic_shortcut_$action'))![0]!;
      expect(
        _androidAttribute(circle, 'path', 'fillColor'),
        '@color/shortcut_background',
        reason: action,
      );
    }
  });
}

const _res = 'android/app/src/main/res';

String _resource(String name) => File('$_res/$name.xml').readAsStringSync();
