import 'dart:developer' as developer;
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'detection.dart';

class DetectorConfig {
  final Uint8List modelBytes;
  final int numClasses;
  final int inputSize;
  final double confThreshold;
  final double iouThreshold;
  const DetectorConfig(
    this.modelBytes,
    this.numClasses, {
    this.inputSize = 640,
    this.confThreshold = 0.15,
    this.iouThreshold = 0.55,
  });
}

/// Either [jpeg] (a photo file) or [rgb]+[width]+[height] (a live frame, already upright).
class InferenceRequest {
  final int id;
  final Uint8List? jpeg;
  final Uint8List? rgb;
  final int width, height;
  const InferenceRequest(
    this.id, {
    this.jpeg,
    this.rgb,
    this.width = 0,
    this.height = 0,
  });
}

class InferenceResponse {
  final int id;
  final List<List<double>> dets; // each: [l, t, r, b, score, classId]
  final int ms;
  final String? error;
  const InferenceResponse(this.id, this.dets, this.ms, {this.error});
}

void detectorWorkerMain(List<dynamic> init) {
  final SendPort toMain = init[0] as SendPort;
  final DetectorConfig cfg = init[1] as DetectorConfig;

  final interpreter = Interpreter.fromBuffer(
    cfg.modelBytes,
    options: InterpreterOptions()..threads = 4,
  );
  final S = cfg.inputSize;
  final outShape = interpreter.getOutputTensor(0).shape; // expect [1, 4+nc, N]
  final channels = outShape[1];
  final anchors = outShape[2];
  final nc = channels - 4;
  if (nc != cfg.numClasses) {
    // labels.txt and model disagree: fail loudly instead of returning garbage
    toMain.send(
      InferenceResponse(
        -1,
        const [],
        0,
        error: 'Model has $nc classes but labels.txt has ${cfg.numClasses}',
      ),
    );
  }

  // Reuse buffers between calls (allocation per frame is slow)
  final input = Float32List(S * S * 3);
  final inShape = interpreter.getInputTensor(0).shape;
  final channelsFirst = inShape[1] == 3;
  developer.log('MODEL INPUT SHAPE: $inShape');
  final output = List.generate(
    1,
    (_) => List.generate(channels, (_) => List<double>.filled(anchors, 0.0)),
  );

  final port = ReceivePort();
  toMain.send(port.sendPort);

  port.listen((msg) {
    if (msg is! InferenceRequest) return;
    final sw = Stopwatch()..start();
    try {
      // 1) Get an upright RGB image
      img.Image src;
      if (msg.jpeg != null) {
        final decoded = img.decodeImage(msg.jpeg!)!;
        src = img.bakeOrientation(decoded); // respect EXIF rotation
      } else {
        src = img.Image.fromBytes(
          width: msg.width,
          height: msg.height,
          bytes: msg.rgb!.buffer,
          numChannels: 3,
        );
      }

      // 2) Letterbox: keep aspect ratio, pad with gray (114) like YOLO training
      final scale = min(S / src.width, S / src.height);
      final nw = (src.width * scale).round();
      final nh = (src.height * scale).round();
      final padX = (S - nw) ~/ 2;
      final padY = (S - nh) ~/ 2;
      final resized = img.copyResize(
        src,
        width: nw,
        height: nh,
        interpolation: img.Interpolation.linear,
      );

      input.fillRange(0, input.length, 114 / 255.0);
      final plane = S * S;
      for (var y = 0; y < nh; y++) {
        for (var x = 0; x < nw; x++) {
          final p = resized.getPixel(x, y);
          final pos = (y + padY) * S + (x + padX);
          if (channelsFirst) {
            input[pos] = p.r / 255.0;
            input[plane + pos] = p.g / 255.0;
            input[2 * plane + pos] = p.b / 255.0;
          } else {
            input[pos * 3] = p.r / 255.0;
            input[pos * 3 + 1] = p.g / 255.0;
            input[pos * 3 + 2] = p.b / 255.0;
          }
        }
      }

      // 3) Inference
      interpreter.run(
        input.reshape(channelsFirst ? [1, 3, S, S] : [1, S, S, 3]),
        output,
      );

      // 4) Decode: output[0][channel][anchor]
      final out = output[0];
      // Some exports give pixels (0..S), some give 0..1. Detect it.
      var maxCoord = 0.0;
      for (var i = 0; i < anchors; i += 50) {
        maxCoord = max(maxCoord, out[2][i]);
      }
      final k = maxCoord > 2.0 ? 1.0 : S.toDouble(); // multiply to get pixels

      final cand = <List<double>>[];
      for (var a = 0; a < anchors; a++) {
        var best = 0.0;
        var bestId = 0;
        for (var c = 0; c < nc; c++) {
          final s = out[4 + c][a];
          if (s > best) {
            best = s;
            bestId = c;
          }
        }
        if (best < cfg.confThreshold) continue;

        final cx = out[0][a] * k, cy = out[1][a] * k;
        final w = out[2][a] * k, h = out[3][a] * k;

        // Undo letterbox -> normalized to the original image
        double nx(double px) => ((px - padX) / nw).clamp(0.0, 1.0);
        double ny(double py) => ((py - padY) / nh).clamp(0.0, 1.0);
        cand.add([
          nx(cx - w / 2),
          ny(cy - h / 2),
          nx(cx + w / 2),
          ny(cy + h / 2),
          best,
          bestId.toDouble(),
        ]);
      }

      final kept = _nms(cand, cfg.iouThreshold);
      toMain.send(InferenceResponse(msg.id, kept, sw.elapsedMilliseconds));
    } catch (e) {
      toMain.send(
        InferenceResponse(
          msg.id,
          const [],
          sw.elapsedMilliseconds,
          error: e.toString(),
        ),
      );
    }
  });
}

/// Class-aware non-maximum suppression.
List<List<double>> _nms(List<List<double>> dets, double iouThr) {
  dets.sort((a, b) => b[4].compareTo(a[4]));
  final keep = <List<double>>[];
  for (final d in dets) {
    var ok = true;
    for (final k in keep) {
      if (k[5] == d[5] && _iou(k, d) > iouThr) {
        ok = false;
        break;
      }
    }
    if (ok) keep.add(d);
    if (keep.length >= 100) break;
  }
  return keep;
}

double _iou(List<double> a, List<double> b) {
  final l = max(a[0], b[0]), t = max(a[1], b[1]);
  final r = min(a[2], b[2]), bt = min(a[3], b[3]);
  final inter = max(0.0, r - l) * max(0.0, bt - t);
  final areaA = (a[2] - a[0]) * (a[3] - a[1]);
  final areaB = (b[2] - b[0]) * (b[3] - b[1]);
  final union = areaA + areaB - inter;
  return union <= 0 ? 0.0 : inter / union;
}
