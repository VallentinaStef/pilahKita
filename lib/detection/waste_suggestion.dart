import 'dart:math';
import 'dart:typed_data';

import '../domain/entities/waste_size.dart';
import '../domain/entities/waste_type.dart';
import 'detection.dart';

const List<String> kCanonicalWasteLabels = [
  'biodegradable',
  'cardboard',
  'glass',
  'metal',
  'paper',
  'plastic',
  'trash_bag',
];

const Set<String> _inorganicLabels = {
  'cardboard',
  'glass',
  'metal',
  'paper',
  'plastic',
};

class PhotoDetectionResult {
  final String imagePath;
  final List<Detection> detections;
  final WasteType? suggestedType;
  final WasteSize? suggestedSize;

  const PhotoDetectionResult({
    required this.imagePath,
    this.detections = const [],
    this.suggestedType,
    this.suggestedSize,
  });
}

WasteType? suggestWasteType(
  List<Detection> detections, {
  List<String> labels = kCanonicalWasteLabels,
}) {
  if (detections.isEmpty) return null;

  var hasBiodegradable = false;
  var hasInorganic = false;
  var hasTrashBag = false;

  for (final d in detections) {
    if (d.classId < 0 || d.classId >= labels.length) continue;
    final label = labels[d.classId].trim().toLowerCase();
    if (label == 'trash_bag') {
      hasTrashBag = true;
    } else if (label == 'biodegradable') {
      hasBiodegradable = true;
    } else if (_inorganicLabels.contains(label)) {
      hasInorganic = true;
    }
  }

  if (!hasTrashBag && !hasBiodegradable && !hasInorganic) {
    return null;
  }
  if (hasTrashBag) {
    return WasteType.campuran;
  }
  if (hasBiodegradable && hasInorganic) {
    return WasteType.campuran;
  }
  if (hasBiodegradable) {
    return WasteType.organik;
  }
  return WasteType.anorganik;
}

double computeUnionCoverage(
  List<Detection> detections, {
  int gridSize = 100,
}) {
  if (detections.isEmpty || gridSize <= 0) return 0.0;

  final grid = Uint8List(gridSize * gridSize);
  var coveredCount = 0;

  for (final d in detections) {
    final l = d.box.l.clamp(0.0, 1.0).toDouble();
    final t = d.box.t.clamp(0.0, 1.0).toDouble();
    final r = d.box.r.clamp(0.0, 1.0).toDouble();
    final b = d.box.b.clamp(0.0, 1.0).toDouble();

    if (r <= l || b <= t) continue;

    final x0 = (l * gridSize).floor().clamp(0, gridSize - 1);
    final x1 = (r * gridSize).ceil().clamp(0, gridSize);
    final y0 = (t * gridSize).floor().clamp(0, gridSize - 1);
    final y1 = (b * gridSize).ceil().clamp(0, gridSize);

    for (var y = y0; y < y1; y++) {
      final rowOffset = y * gridSize;
      for (var x = x0; x < x1; x++) {
        final idx = rowOffset + x;
        if (grid[idx] == 0) {
          grid[idx] = 1;
          coveredCount++;
        }
      }
    }
  }

  return coveredCount / (gridSize * gridSize);
}

double _estimateItemWeightKg(String normalizedLabel, double boxArea) {
  final areaRatio = (boxArea.clamp(0.0, 0.25) / 0.25).toDouble();
  switch (normalizedLabel) {
    case 'trash_bag':
      return 1.5 + areaRatio * 1.5; // 1.5–3.0 kg depending on bag size
    case 'biodegradable':
      return 0.35 + areaRatio * 0.45; // 0.35–0.80 kg
    case 'glass':
      return 0.35;
    case 'cardboard':
      return 0.30;
    case 'metal':
      return 0.12;
    case 'plastic':
      return 0.08;
    case 'paper':
      return 0.06;
    default:
      return 0.10;
  }
}

/// Estimates waste weight in kilograms from detected classes and pile density.
///
/// Calibrated for PilahKita thresholds:
/// - Kecil: `< 2 kg`
/// - Sedang: `2–5 kg`
/// - Besar: `> 5 kg`
double estimateWasteWeightKg(
  List<Detection> detections, {
  List<String> labels = kCanonicalWasteLabels,
  int gridSize = 100,
}) {
  if (detections.isEmpty) return 0.0;

  var itemKg = 0.0;
  var trashBagCount = 0;

  for (final d in detections) {
    final l = d.box.l.clamp(0.0, 1.0).toDouble();
    final t = d.box.t.clamp(0.0, 1.0).toDouble();
    final r = d.box.r.clamp(0.0, 1.0).toDouble();
    final b = d.box.b.clamp(0.0, 1.0).toDouble();
    final clampedArea = (r > l && b > t) ? (r - l) * (b - t) : 0.0;

    final normalizedLabel =
        d.classId >= 0 && d.classId < labels.length
            ? labels[d.classId].trim().toLowerCase()
            : '';
    if (normalizedLabel == 'trash_bag') {
      trashBagCount++;
    }
    itemKg += _estimateItemWeightKg(normalizedLabel, clampedArea);
  }

  final coverage = computeUnionCoverage(detections, gridSize: gridSize);
  // Apply hidden-depth correction only for dense multi-item piles or >= 2 bags.
  if ((detections.length >= 6 || trashBagCount >= 2) && coverage >= 0.30) {
    return max(itemKg, coverage * 12.0);
  }
  return itemKg;
}

String wasteSizeWeightRangeLabel(WasteSize size) {
  switch (size) {
    case WasteSize.kecil:
      return '< 2 kg';
    case WasteSize.sedang:
      return '2–5 kg';
    case WasteSize.besar:
      return '> 5 kg';
  }
}

WasteSize? suggestWasteSize(
  List<Detection> detections, {
  List<String> labels = kCanonicalWasteLabels,
  int gridSize = 100,
}) {
  if (detections.isEmpty) return null;

  final kg = estimateWasteWeightKg(
    detections,
    labels: labels,
    gridSize: gridSize,
  );
  if (kg > 5.0) {
    return WasteSize.besar;
  }
  if (kg >= 2.0) {
    return WasteSize.sedang;
  }
  return WasteSize.kecil;
}
