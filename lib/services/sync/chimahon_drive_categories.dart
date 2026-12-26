part of 'chimahon_drive_packets.dart';

/// Chimahon addresses categories by UUID. The legacy backup merger links
/// manga/anime to the category's current numeric order instead.
class _DriveCategories {
  _DriveCategories(this.domain);

  final String domain;
  final _categories = <String, DriveCategoryOp>{};
  final _links = <_Entry, DriveEntryCategoriesOp>{};
  DriveCategoryOrderOp? _order;

  void add(
    Iterable<DriveCategoryOp> categories,
    DriveCategoryOrderOp? order,
    Iterable<DriveEntryCategoriesOp> links,
  ) {
    for (final row in categories) {
      _latest(_categories, row.syncId, row, (v) => v.updatedAt);
    }
    if (order != null &&
        (_order == null || order.updatedAt >= _order!.updatedAt)) {
      _order = order;
    }
    for (final link in links) {
      _latest(_links, (link.source, link.url), link, (v) => v.updatedAt);
    }
  }

  Iterable<DriveCategoryOp> get _ordered sync* {
    final ids = {...?_order?.orderedSyncIds, ..._categories.keys};
    for (final id in ids) {
      final row = _categories[id];
      if (row != null && !row.hasDeletedAt() && row.name.trim().isNotEmpty) {
        yield row;
      }
    }
  }

  Map<String, Int64> project(List<BackupCategory> categories) {
    final ids = <String, Int64>{};
    for (final row in _ordered) {
      final order = Int64(ids.length + 1);
      ids[row.syncId] = order;
      categories.add(
        BackupCategory(
          id: order,
          name: row.name,
          flags: row.flags,
          hidden: row.hidden,
          order: order,
        ),
      );
    }
    return ids;
  }

  Iterable<Int64> memberships(_Entry key, Map<String, Int64> orders) =>
      (_links[key]?.categorySyncIds ?? const <String>[])
          .map((id) => orders[id])
          .nonNulls
          .toSet();

  // UUID.nameUUIDFromBytes, as in deterministicCategorySyncId in
  // DriveSyncSchema.kt. Preserve pre-existing non-deterministic IDs by name.
  String _newId(String name) {
    final value = '$domain:${name.trim().toLowerCase()}';
    final bytes = md5.convert(utf8.encode(value)).bytes.toList();
    bytes[6] = (bytes[6] & 0x0f) | 0x30;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Map<Int64, String> changes(
    List<BackupCategory> rows,
    List<DriveCategoryOp> out,
    void Function(DriveCategoryOrderOp) setOrder,
    Int64 now,
  ) {
    final known = {for (final c in _ordered) c.name: c};
    final orders = <Int64, String>{};
    final seen = <String>{};
    final sorted = rows.toList()..sort((a, b) => a.order.compareTo(b.order));
    for (final c in sorted) {
      if (c.name.trim().isEmpty) continue;
      final old = known[c.name];
      final id = old?.syncId ?? _newId(c.name);
      // A stale projection of a removed category must not resurrect it.
      if (_categories[id]?.hasDeletedAt() == true) continue;
      orders[c.order] = id;
      if (!seen.add(id)) continue;
      if (old == null || old.flags != c.flags || old.hidden != c.hidden) {
        out.add(
          DriveCategoryOp(
            syncId: id,
            name: c.name,
            flags: c.flags,
            hidden: c.hidden,
            updatedAt: now,
          ),
        );
      }
    }
    final existing = _ordered.map((c) => c.syncId).toList();
    // A partial projection cannot reorder categories it didn't receive.
    if (seen.isNotEmpty &&
        seen.containsAll(existing) &&
        !const ListEquality<String>().equals(existing, seen.toList())) {
      setOrder(DriveCategoryOrderOp(orderedSyncIds: seen, updatedAt: now));
    }
    return orders;
  }

  void link(
    _Entry key,
    Iterable<Int64> membership,
    Map<Int64, String> ids,
    List<DriveEntryCategoriesOp> out,
    Int64 now,
  ) {
    final previous = _links[key];
    final before = (previous?.categorySyncIds ?? const <String>[])
        .where((id) => _categories[id]?.hasDeletedAt() != true)
        .toSet();
    final after = membership.map((order) => ids[order]).nonNulls.toSet();
    // Preserve unresolved remote references in a partial log.
    after.addAll(before.where((id) => !_categories.containsKey(id)));
    if (const SetEquality<String>().equals(before, after)) return;
    out.add(
      DriveEntryCategoriesOp(
        source: key.$1,
        url: key.$2,
        categorySyncIds: after,
        updatedAt: now,
      ),
    );
  }
}
