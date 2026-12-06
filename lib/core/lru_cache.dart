/// A small size-capped cache: when full it drops the oldest entries first (never everything at once, which would make
/// a long list recompute all of its rows in a single frame).
class LruCache<V> {
  final int max;
  final Map<String, V> _m = <String, V>{};
  LruCache(this.max);

  V getOrPut(String key, V Function() make) {
    final hit = _m.remove(key);
    if (hit != null) {
      _m[key] = hit; // most recently used goes last
      return hit;
    }
    final v = make();
    _m[key] = v;
    while (_m.length > max) {
      _m.remove(_m.keys.first);
    }
    return v;
  }

  V? peek(String key) => _m[key];

  void clear() => _m.clear();
}
