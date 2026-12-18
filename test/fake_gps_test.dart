import 'package:flutter_test/flutter_test.dart';
import 'package:oblivion/data/models/fake_gps.dart';

void main() {
  group('coordinate parsing', () {
    test('parses plain decimals', () {
      final coords = parseFakeGpsCoords('50.1109', '8.6821');
      expect(coords, isNotNull);
      expect(coords!.latitude, closeTo(50.1109, 1e-9));
      expect(coords.longitude, closeTo(8.6821, 1e-9));
    });

    test('accepts comma decimals and Persian digits', () {
      final coords = parseFakeGpsCoords('۵۰,۱۱۰۹', '۸٫۶۸۲۱');
      expect(coords, isNotNull);
      expect(coords!.latitude, closeTo(50.1109, 1e-9));
      expect(coords.longitude, closeTo(8.6821, 1e-9));
    });

    test('accepts negative values', () {
      final coords = parseFakeGpsCoords('-33.8688', '-0.1278');
      expect(coords!.latitude, closeTo(-33.8688, 1e-9));
      expect(coords.longitude, closeTo(-0.1278, 1e-9));
    });

    test('rejects out-of-range and junk input', () {
      expect(parseFakeGpsCoords('91', '0'), isNull);
      expect(parseFakeGpsCoords('0', '181'), isNull);
      expect(parseFakeGpsCoords('', '8.6'), isNull);
      expect(parseFakeGpsCoords('abc', '8.6'), isNull);
      expect(parseFakeGpsCoords('50.1', ''), isNull);
    });
  });

  group('exit lookup', () {
    test('colo wins over country', () {
      final coords = fakeGpsCoordsForExit(countryCode: 'US', colo: 'IAD');
      expect(coords!.label, 'Ashburn, US');
    });

    test('city wins over country', () {
      final coords = fakeGpsCoordsForExit(
        countryCode: 'DE',
        city: 'Frankfurt am Main',
      );
      expect(coords!.latitude, closeTo(50.1109, 1e-9));
    });

    test('falls back to country table', () {
      final coords = fakeGpsCoordsForExit(countryCode: 'ir');
      expect(coords!.label, 'Tehran, IR');
    });

    test('required countries are all present and valid', () {
      const required = <String>[
        'DE',
        'NL',
        'FR',
        'GB',
        'US',
        'AE',
        'TR',
        'FI',
        'SE',
        'PL',
        'AT',
        'CH',
        'ES',
        'IT',
        'JP',
        'SG',
        'CA',
        'AU',
        'IR',
      ];
      for (final code in required) {
        final coords = fakeGpsCountryCoords[code];
        expect(coords, isNotNull, reason: code);
        expect(coords!.isValid, isTrue, reason: code);
      }
    });

    test('unknown exit returns null', () {
      expect(fakeGpsCoordsForExit(countryCode: 'XX'), isNull);
      expect(fakeGpsCoordsForExit(), isNull);
      expect(fakeGpsCoordsForExit(colo: 'ZZZ', city: 'Nowhere'), isNull);
    });

    test('every table entry is a valid coordinate', () {
      for (final coords in <FakeGpsCoords>[
        ...fakeGpsCountryCoords.values,
        ...fakeGpsColoCoords.values,
        ...fakeGpsCityCoords.values,
      ]) {
        expect(coords.isValid, isTrue, reason: coords.label);
      }
    });
  });
}
