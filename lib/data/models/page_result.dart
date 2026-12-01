/// One page of a paginated list response:
/// `{ "items": [...], "page": 1, "size": 20, "total": 57 }`.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.page,
    required this.size,
    required this.total,
  });

  factory PageResult.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parseItem,
  ) => PageResult(
    items: (json['items'] as List<dynamic>)
        .map((e) => parseItem(e as Map<String, dynamic>))
        .toList(),
    page: (json['page'] as num).toInt(),
    size: (json['size'] as num).toInt(),
    total: (json['total'] as num).toInt(),
  );

  final List<T> items;

  /// 1-based page number.
  final int page;
  final int size;
  final int total;

  bool get hasMore => page * size < total;
}
