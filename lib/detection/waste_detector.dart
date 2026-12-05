import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'detection.dart';
import 'detector_worker.dart';

class WasteDetector {
  late List<String> labels;
  Isolate? _isolate;
  SendPort? _toWorker;
  final _pending = <int, Completer<List<Detection>>>{};
  int _nextId = 0;
  bool _busy = false;
  int lastInferenceMs = 0;

  Future<void> load({
    String modelAsset = 'lib/assets/models/waste.tflite',
    String labelsAsset = 'lib/assets/models/label.txt',
  }) async {
    final raw = await rootBundle.loadString(labelsAsset);
    labels = raw.split('\n').map((e) => e.trim().toLowerCase()).where((e) => e.isNotEmpty).toList();
    final bytes = (await rootBundle.load(modelAsset)).buffer.asUint8List();

    final fromWorker = ReceivePort();
    final ready = Completer<SendPort>();
    fromWorker.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m is InferenceResponse) {
        if (m.id == -1) {
          // fatal config error from the worker
          if (!ready.isCompleted) ready.completeError(m.error ?? 'worker error');
          return;
        }
        final c = _pending.remove(m.id);
        if (c == null) return;
        _busy = false;
        lastInferenceMs = m.ms;
        if (m.error != null) {
          c.completeError(m.error!);
        } else {
          c.complete(m.dets
              .map((d) => Detection(BBox(d[0], d[1], d[2], d[3]), d[5].toInt(), d[4]))
              .toList());
        }
      }
    });

    _isolate = await Isolate.spawn(
      detectorWorkerMain,
      [fromWorker.sendPort, DetectorConfig(bytes, labels.length)],
    );
    _toWorker = await ready.future;
  }

  /// Photo file bytes (JPEG/PNG).
  Future<List<Detection>> detectPhoto(Uint8List imageBytes) {
    final id = _nextId++;
    final c = Completer<List<Detection>>();
    _pending[id] = c;
    _busy = true;
    _toWorker!.send(InferenceRequest(id, jpeg: imageBytes));
    return c.future;
  }

  /// Live frame (packed RGB, upright). Returns null if the worker is still busy,
  /// which gives you automatic frame dropping.
  Future<List<Detection>>? detectFrame(Uint8List rgb, int w, int h) {
    if (_busy) return null;
    final id = _nextId++;
    final c = Completer<List<Detection>>();
    _pending[id] = c;
    _busy = true;
    _toWorker!.send(InferenceRequest(id, rgb: rgb, width: w, height: h));
    return c.future;
  }

  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
  }
}