import 'dart:math';

class BBox {
  final double l, t, r, b;
  const BBox(this.l, this.t, this.r, this.b);
  double get area => max(0.0, r - l) * max(0.0, b - t);
}

class Detection {
  final BBox box;
  final int classId;
  final double score;
  const Detection(this.box, this.classId, this.score);
}