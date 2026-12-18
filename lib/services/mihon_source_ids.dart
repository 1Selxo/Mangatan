import 'package:isar_community/isar.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';

/// Mihon and Aniyomi can assign the same native id to different sources.
/// Keep existing library references and allocate a separate local id only
/// for the second media type. Never send this local id to the bridge.
class MihonSourceIds {
  MihonSourceIds(this.itemType, this._otherIds, this._ownIds);

  final ItemType itemType;
  final Set<int> _otherIds;
  final Set<int> _ownIds;

  static Future<MihonSourceIds> load(Isar database, ItemType type) async {
    // Project only ids. Each installed source also stores its entire APK.
    final others = await database.sources
        .filter()
        .not()
        .itemTypeEqualTo(type)
        .idProperty()
        .findAll();
    final scoped = await database.sources
        .where()
        .idGreaterThan(0xffffffff)
        .idProperty()
        .findAll();
    return MihonSourceIds(type, others.toSet(), scoped.toSet());
  }

  int resolve(Object nativeId) {
    final legacy = mihonLocalSourceId(nativeId);
    final scoped = legacy | (itemType == ItemType.anime ? 1 << 32 : 2 << 32);
    // Keep using the scoped id even after the other catalog is removed.
    return _otherIds.contains(legacy) || _ownIds.contains(scoped)
        ? scoped
        : legacy;
  }
}
