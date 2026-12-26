import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/browse/extension/extension_package.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/main.dart';
import 'package:mangayomi/models/settings.dart';
part 'extensions_provider.g.dart';

@riverpod
Stream<List<Source>> getExtensionsStream(Ref ref, ItemType itemType) async* {
  yield* isar.sources
      .filter()
      .idIsNotNull()
      .and()
      .group(
        (q) => q.repoIsNull().or().repo(
          (q) => q.hiddenIsNull().or().hiddenEqualTo(false),
        ),
      )
      .itemTypeEqualTo(itemType)
      .watch(fireImmediately: true);
}

// Group each catalogue snapshot once. Typing in the search box rebuilds the
// screen, but doesn't change which sources belong to each Mihon APK.
final extensionPackagesProvider = Provider.autoDispose
    .family<AsyncValue<List<ExtensionPackage>>, ItemType>(
      (ref, itemType) => ref
          .watch(getExtensionsStreamProvider(itemType))
          .whenData(groupExtensionPackages),
    );
