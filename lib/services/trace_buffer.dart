import 'package:flutter/foundation.dart';

/// Ring buffer of the latest readings for the live trace chart.
class TraceBuffer extends ChangeNotifier {
  static const maxLen = 150;
  final List<double> data = [];
  void add(double v) {
    data.add(v);
    if (data.length > maxLen) data.removeAt(0);
    notifyListeners();
  }

  void clear() {
    data.clear();
    notifyListeners();
  }
}
