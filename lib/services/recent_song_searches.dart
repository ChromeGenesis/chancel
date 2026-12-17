import 'package:flutter/foundation.dart';

/// Last few song searches typed in this app session, newest first.
///
/// Kept in memory so it clears on app restart. Shared by the desktop Songs
/// workspace and the companion server so both surfaces offer the same chips.
class RecentSongSearches extends ChangeNotifier {
  RecentSongSearches._();

  static final RecentSongSearches instance = RecentSongSearches._();

  static const int maxEntries = 6;

  final List<String> _queries = [];

  List<String> get queries => List.unmodifiable(_queries);

  void remember(String raw) {
    final query = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (query.length < 2) return;
    _queries.removeWhere((q) => q.toLowerCase() == query.toLowerCase());
    _queries.insert(0, query);
    if (_queries.length > maxEntries) {
      _queries.removeRange(maxEntries, _queries.length);
    }
    notifyListeners();
  }

  void clear() {
    if (_queries.isEmpty) return;
    _queries.clear();
    notifyListeners();
  }
}
