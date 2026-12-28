import 'package:flutter_test/flutter_test.dart';
import 'package:pilahkita/detection/detection.dart';
import 'package:pilahkita/detection/waste_suggestion.dart';
import 'package:pilahkita/domain/entities/waste_size.dart';
import 'package:pilahkita/domain/entities/waste_type.dart';

Detection _det(
  int classId, {
  double l = 0.0,
  double t = 0.0,
  double r = 0.1,
  double b = 0.1,
  double score = 0.9,
}) {
  return Detection(BBox(l, t, r, b), classId, score);
}

List<Detection> _disjointSmallBoxes(int count, {int classId = 5}) {
  return List.generate(count, (i) {
    final col = i % 5;
    final row = i ~/ 5;
    final l = col * 0.1;
    final t = row * 0.1;
    return _det(classId, l: l, t: t, r: l + 0.05, b: t + 0.05);
  });
}

void main() {
  group('kCanonicalWasteLabels', () {
    test('matches canonical 7-class taxonomy order (0..6)', () {
      expect(
        kCanonicalWasteLabels,
        const [
          'biodegradable',
          'cardboard',
          'glass',
          'metal',
          'paper',
          'plastic',
          'trash_bag',
        ],
      );
    });
  });

  group('PhotoDetectionResult', () {
    test('uses expected defaults when optional fields are omitted', () {
      const result = PhotoDetectionResult(imagePath: '/tmp/sample.jpg');
      expect(result.imagePath, '/tmp/sample.jpg');
      expect(result.detections, isEmpty);
      expect(result.suggestedType, isNull);
      expect(result.suggestedSize, isNull);
    });

    test('preserves provided detections and suggestions', () {
      final dets = [_det(0), _det(6)];
      final result = PhotoDetectionResult(
        imagePath: '/tmp/waste.jpg',
        detections: dets,
        suggestedType: WasteType.campuran,
        suggestedSize: WasteSize.sedang,
      );

      expect(result.imagePath, '/tmp/waste.jpg');
      expect(result.detections, same(dets));
      expect(result.suggestedType, WasteType.campuran);
      expect(result.suggestedSize, WasteSize.sedang);
    });
  });

  group('suggestWasteType', () {
    test('returns null for empty detections', () {
      expect(suggestWasteType(const []), isNull);
    });

    test('returns WasteType.organik when only biodegradable is present', () {
      expect(suggestWasteType([_det(0)]), WasteType.organik);
      expect(suggestWasteType([_det(0), _det(0)]), WasteType.organik);
    });

    test('returns WasteType.anorganik for each inorganic class individually', () {
      for (final classId in [1, 2, 3, 4, 5]) {
        expect(
          suggestWasteType([_det(classId)]),
          WasteType.anorganik,
          reason: 'classId=$classId (${kCanonicalWasteLabels[classId]})',
        );
      }
    });

    test('returns WasteType.anorganik when multiple inorganic classes are combined', () {
      expect(
        suggestWasteType([_det(1), _det(2), _det(3), _det(4), _det(5)]),
        WasteType.anorganik,
      );
    });

    test('returns WasteType.campuran when biodegradable is mixed with any inorganic class', () {
      for (final inorganicId in [1, 2, 3, 4, 5]) {
        expect(
          suggestWasteType([_det(0), _det(inorganicId)]),
          WasteType.campuran,
          reason: 'biodegradable + ${kCanonicalWasteLabels[inorganicId]}',
        );
      }
    });

    test('returns WasteType.campuran whenever trash_bag is present', () {
      expect(suggestWasteType([_det(6)]), WasteType.campuran);
      expect(suggestWasteType([_det(6), _det(0)]), WasteType.campuran);
      expect(suggestWasteType([_det(6), _det(5)]), WasteType.campuran);
      expect(suggestWasteType([_det(6), _det(1), _det(0)]), WasteType.campuran);
    });

    test('ignores out-of-range and unknown classIds safely', () {
      expect(suggestWasteType([_det(-1), _det(7), _det(99)]), isNull);
      expect(
        suggestWasteType([_det(0)], labels: const ['unknown_item']),
        isNull,
      );
      expect(
        suggestWasteType([_det(-1), _det(0), _det(42)]),
        WasteType.organik,
      );
      expect(
        suggestWasteType([_det(99), _det(3)]),
        WasteType.anorganik,
      );
    });

    test('normalizes uppercase and whitespace in custom labels list', () {
      const customLabels = [
        '  BIODEGRADABLE ',
        ' Cardboard\t',
        '\nPLASTIC ',
        ' Trash_Bag ',
        ' UNKNOWN ',
      ];

      expect(
        suggestWasteType([_det(0)], labels: customLabels),
        WasteType.organik,
      );
      expect(
        suggestWasteType([_det(1), _det(2)], labels: customLabels),
        WasteType.anorganik,
      );
      expect(
        suggestWasteType([_det(0), _det(2)], labels: customLabels),
        WasteType.campuran,
      );
      expect(
        suggestWasteType([_det(3)], labels: customLabels),
        WasteType.campuran,
      );
      expect(
        suggestWasteType([_det(4)], labels: customLabels),
        isNull,
      );
    });
  });

  group('computeUnionCoverage', () {
    test('returns 0.0 for empty detections', () {
      expect(computeUnionCoverage(const []), 0.0);
    });

    test('deduplicates overlapping boxes instead of summing areas', () {
      final overlapping = [
        _det(5, l: 0.0, t: 0.0, r: 0.5, b: 0.5),
        _det(1, l: 0.0, t: 0.0, r: 0.5, b: 0.5),
      ];
      expect(computeUnionCoverage(overlapping), closeTo(0.25, 0.01));
    });

    test('clamps out-of-range coordinates to [0, 1]', () {
      expect(
        computeUnionCoverage([_det(5, l: -0.5, t: -0.5, r: 1.5, b: 1.5)]),
        closeTo(1.0, 0.01),
      );
      expect(
        computeUnionCoverage([_det(5, l: -0.2, t: -0.2, r: 0.2, b: 0.2)]),
        closeTo(0.04, 0.01),
      );
    });

    test('ignores zero-area, inverted, and fully out-of-bounds boxes', () {
      final degenerate = [
        _det(5, l: 0.2, t: 0.2, r: 0.2, b: 0.8),
        _det(5, l: 0.2, t: 0.5, r: 0.8, b: 0.5),
        _det(5, l: 0.8, t: 0.2, r: 0.2, b: 0.8),
        _det(5, l: 0.2, t: 0.8, r: 0.8, b: 0.2),
        _det(5, l: -0.5, t: 0.0, r: -0.1, b: 0.5),
        _det(5, l: 1.1, t: 0.0, r: 1.5, b: 0.5),
      ];
      expect(computeUnionCoverage(degenerate), 0.0);

      final mixed = [
        ...degenerate,
        _det(5, l: 0.0, t: 0.0, r: 0.2, b: 0.2),
      ];
      expect(computeUnionCoverage(mixed), closeTo(0.04, 0.01));
    });
  });

  group('wasteSizeWeightRangeLabel', () {
    test('matches agreed PilahKita kilogram thresholds', () {
      expect(wasteSizeWeightRangeLabel(WasteSize.kecil), '< 2 kg');
      expect(wasteSizeWeightRangeLabel(WasteSize.sedang), '2–5 kg');
      expect(wasteSizeWeightRangeLabel(WasteSize.besar), '> 5 kg');
    });
  });

  group('estimateWasteWeightKg & suggestWasteSize', () {
    test('returns 0.0 and null for empty detections', () {
      expect(estimateWasteWeightKg(const []), 0.0);
      expect(suggestWasteSize(const []), isNull);
    });

    test('keeps a single close-up plastic bottle as WasteSize.kecil (< 2 kg)', () {
      final bottleCloseUp = [_det(5, l: 0.05, t: 0.05, r: 0.95, b: 0.95)];
      expect(estimateWasteWeightKg(bottleCloseUp), closeTo(0.08, 0.001));
      expect(suggestWasteSize(bottleCloseUp), WasteSize.kecil);

      final clampedFull = [_det(5, l: -0.5, t: -0.5, r: 1.5, b: 1.5)];
      expect(estimateWasteWeightKg(clampedFull), closeTo(0.08, 0.001));
      expect(suggestWasteSize(clampedFull), WasteSize.kecil);
    });

    test('keeps a single close-up cardboard box as WasteSize.kecil (< 2 kg)', () {
      final cardboardCloseUp = [_det(1, l: 0.1, t: 0.1, r: 0.9, b: 0.725)];
      expect(estimateWasteWeightKg(cardboardCloseUp), closeTo(0.30, 0.001));
      expect(suggestWasteSize(cardboardCloseUp), WasteSize.kecil);
    });

    test('keeps 8 plastic + 2 paper as WasteSize.kecil (~0.76 kg)', () {
      final lightMix = [
        ..._disjointSmallBoxes(8, classId: 5),
        _det(4, l: 0.6, t: 0.0, r: 0.65, b: 0.05),
        _det(4, l: 0.7, t: 0.0, r: 0.75, b: 0.05),
      ];
      expect(estimateWasteWeightKg(lightMix), closeTo(0.76, 0.001));
      expect(suggestWasteSize(lightMix), WasteSize.kecil);
    });

    test('classifies 1 small trash_bag as WasteSize.kecil (~1.515 kg)', () {
      final smallBag = [_det(6, l: 0.0, t: 0.0, r: 0.05, b: 0.05)];
      expect(estimateWasteWeightKg(smallBag), closeTo(1.515, 0.01));
      expect(suggestWasteSize(smallBag), WasteSize.kecil);
    });

    test('classifies 1 large full trash_bag as WasteSize.sedang (2–5 kg)', () {
      final largeBag = [_det(6, l: 0.1, t: 0.1, r: 0.6, b: 0.5)]; // area = 0.20
      expect(estimateWasteWeightKg(largeBag), closeTo(2.70, 0.01));
      expect(suggestWasteSize(largeBag), WasteSize.sedang);
    });

    test('classifies 2 medium trash_bags as WasteSize.sedang (2–5 kg)', () {
      final twoBags = [
        _det(6, l: 0.0, t: 0.0, r: 0.2, b: 0.2), // area 0.04 -> ~1.74 kg
        _det(6, l: 0.3, t: 0.0, r: 0.5, b: 0.2), // area 0.04 -> ~1.74 kg
      ];
      expect(estimateWasteWeightKg(twoBags), closeTo(3.48, 0.01));
      expect(suggestWasteSize(twoBags), WasteSize.sedang);
    });

    test('classifies 1 small trash_bag + 3 cardboard + 4 glass as WasteSize.sedang', () {
      final mixed = [
        _det(6, l: 0.0, t: 0.0, r: 0.1, b: 0.1), // area 0.01 -> ~1.56 kg
        _det(1, l: 0.2, t: 0.0, r: 0.25, b: 0.05), // 0.30
        _det(1, l: 0.3, t: 0.0, r: 0.35, b: 0.05), // 0.30
        _det(1, l: 0.4, t: 0.0, r: 0.45, b: 0.05), // 0.30
        _det(2, l: 0.5, t: 0.0, r: 0.55, b: 0.05), // 0.35
        _det(2, l: 0.6, t: 0.0, r: 0.65, b: 0.05), // 0.35
        _det(2, l: 0.7, t: 0.0, r: 0.75, b: 0.05), // 0.35
        _det(2, l: 0.8, t: 0.0, r: 0.85, b: 0.05), // 0.35
      ];
      expect(estimateWasteWeightKg(mixed), closeTo(3.86, 0.01));
      expect(suggestWasteSize(mixed), WasteSize.sedang);
    });

    test('classifies 4 small trash_bags as WasteSize.besar (> 5 kg)', () {
      final fourBags = _disjointSmallBoxes(4, classId: 6);
      expect(estimateWasteWeightKg(fourBags), greaterThan(5.0));
      expect(suggestWasteSize(fourBags), WasteSize.besar);
    });

    test('applies hidden-depth pile floor for dense mixed piles', () {
      // 6 boxes covering 0.45 of the frame -> pile floor 0.45 * 12 = 5.4 kg (Besar)
      final denseLargePile = [
        _det(5, l: 0.0, t: 0.0, r: 0.3, b: 0.3),
        _det(5, l: 0.3, t: 0.0, r: 0.6, b: 0.3),
        _det(5, l: 0.6, t: 0.0, r: 0.9, b: 0.3),
        _det(4, l: 0.0, t: 0.3, r: 0.3, b: 0.6),
        _det(4, l: 0.3, t: 0.3, r: 0.6, b: 0.6),
        _det(5, l: 0.0, t: 0.6, r: 0.1, b: 0.7),
      ];
      expect(computeUnionCoverage(denseLargePile), greaterThan(0.45));
      expect(estimateWasteWeightKg(denseLargePile), greaterThan(5.0));
      expect(suggestWasteSize(denseLargePile), WasteSize.besar);

      // 6 boxes covering ~0.33 of the frame -> pile floor ~3.96 kg (Sedang)
      final denseMidPile = [
        _det(5, l: 0.0, t: 0.0, r: 0.25, b: 0.22),
        _det(5, l: 0.25, t: 0.0, r: 0.50, b: 0.22),
        _det(5, l: 0.50, t: 0.0, r: 0.75, b: 0.22),
        _det(5, l: 0.0, t: 0.22, r: 0.25, b: 0.44),
        _det(5, l: 0.25, t: 0.22, r: 0.50, b: 0.44),
        _det(5, l: 0.50, t: 0.22, r: 0.75, b: 0.44),
      ];
      expect(computeUnionCoverage(denseMidPile), closeTo(0.33, 0.02));
      expect(estimateWasteWeightKg(denseMidPile), closeTo(3.96, 0.25));
      expect(suggestWasteSize(denseMidPile), WasteSize.sedang);
    });

    test('respects custom normalized labels in estimateWasteWeightKg & suggestWasteSize', () {
      const customLabels = [' Trash_Bag ', ' GLASS ', ' PLASTIC '];
      final oneLargeBag = [_det(0, l: 0.0, t: 0.0, r: 0.5, b: 0.5)];
      expect(estimateWasteWeightKg(oneLargeBag, labels: customLabels), closeTo(3.0, 0.01));
      expect(suggestWasteSize(oneLargeBag, labels: customLabels), WasteSize.sedang);

      final oneGlass = [_det(1, l: 0.0, t: 0.0, r: 0.5, b: 0.5)];
      expect(estimateWasteWeightKg(oneGlass, labels: customLabels), closeTo(0.35, 0.001));
      expect(suggestWasteSize(oneGlass, labels: customLabels), WasteSize.kecil);
    });
  });
}
