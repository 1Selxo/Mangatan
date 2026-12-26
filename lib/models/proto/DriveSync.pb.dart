// This is a generated file - do not edit.
//
// Generated from DriveSync.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names

import 'dart:core' as $core;

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

class DriveDeltaPacket extends $pb.GeneratedMessage {
  factory DriveDeltaPacket({
    $core.int? schemaVersion,
    $core.String? deviceId,
    $fixnum.Int64? seq,
    $fixnum.Int64? createdAt,
    $core.bool? isSnapshot,
    $core.Iterable<DriveCategoryOp>? mangaCategories,
    DriveCategoryOrderOp? mangaCategoryOrder,
    $core.Iterable<DriveMangaOp>? mangas,
    $core.Iterable<DriveEntryCategoriesOp>? mangaCategoryLinks,
    $core.Iterable<DriveChapterOp>? chapters,
    $core.Iterable<DriveHistoryOp>? mangaHistory,
    $core.Iterable<DriveTrackOp>? mangaTracks,
    $core.Iterable<DriveExcludedScanlatorsOp>? mangaExcludedScanlators,
    $core.Iterable<DriveMergedEntryOp>? mergedMangas,
    $core.Iterable<DriveCustomMangaInfoOp>? customMangaInfos,
    $core.Iterable<DriveFlatMetadataOp>? flatMetadatas,
    $core.Iterable<DriveCategoryOp>? animeCategories,
    DriveCategoryOrderOp? animeCategoryOrder,
    $core.Iterable<DriveAnimeOp>? animes,
    $core.Iterable<DriveEntryCategoriesOp>? animeCategoryLinks,
    $core.Iterable<DriveEpisodeOp>? episodes,
    $core.Iterable<DriveHistoryOp>? animeHistory,
    $core.Iterable<DriveTrackOp>? animeTracks,
    $core.Iterable<DriveExcludedScanlatorsOp>? animeExcludedScanlators,
    $core.Iterable<DriveMergedEntryOp>? mergedAnimes,
    $core.Iterable<DriveCategoryOp>? novelCategories,
    DriveCategoryOrderOp? novelCategoryOrder,
    $core.Iterable<DriveNovelOp>? novels,
    $core.Iterable<DriveEntryCategoriesOp>? novelCategoryLinks,
    $core.Iterable<DriveNovelChapterOp>? novelChapters,
    $core.Iterable<DriveNovelHighlightOp>? novelHighlights,
    $core.Iterable<DriveNovelStatOp>? novelStats,
    $core.Iterable<DriveHistoryOp>? novelHistory,
    $core.Iterable<DriveMangaStatOp>? mangaStats,
    $core.Iterable<DriveAnkiStatOp>? ankiStats,
    $core.Iterable<DriveAnimeStatOp>? animeStats,
    DriveAnkiProfilesOp? ankiProfiles,
    $core.Iterable<DriveProfileOverrideOp>? profileOverrides,
    $core.Iterable<DrivePreferenceOp>? appPreferences,
    $core.Iterable<DriveSourcePreferencesOp>? sourcePreferences,
    $core.Iterable<DriveExtensionStoreOp>? extensionStores,
    $core.Iterable<DriveExtensionRepoOp>? extensionRepos,
    $core.Iterable<DriveSavedSearchOp>? savedSearches,
    $core.Iterable<DriveFeedOp>? feeds,
    $core.Iterable<DriveSearchHistoryOp>? searchHistory,
    $core.Iterable<DriveCustomButtonOp>? customButtons,
  }) {
    final result = create();
    if (schemaVersion != null) result.schemaVersion = schemaVersion;
    if (deviceId != null) result.deviceId = deviceId;
    if (seq != null) result.seq = seq;
    if (createdAt != null) result.createdAt = createdAt;
    if (isSnapshot != null) result.isSnapshot = isSnapshot;
    if (mangaCategories != null) result.mangaCategories.addAll(mangaCategories);
    if (mangaCategoryOrder != null)
      result.mangaCategoryOrder = mangaCategoryOrder;
    if (mangas != null) result.mangas.addAll(mangas);
    if (mangaCategoryLinks != null)
      result.mangaCategoryLinks.addAll(mangaCategoryLinks);
    if (chapters != null) result.chapters.addAll(chapters);
    if (mangaHistory != null) result.mangaHistory.addAll(mangaHistory);
    if (mangaTracks != null) result.mangaTracks.addAll(mangaTracks);
    if (mangaExcludedScanlators != null)
      result.mangaExcludedScanlators.addAll(mangaExcludedScanlators);
    if (mergedMangas != null) result.mergedMangas.addAll(mergedMangas);
    if (customMangaInfos != null)
      result.customMangaInfos.addAll(customMangaInfos);
    if (flatMetadatas != null) result.flatMetadatas.addAll(flatMetadatas);
    if (animeCategories != null) result.animeCategories.addAll(animeCategories);
    if (animeCategoryOrder != null)
      result.animeCategoryOrder = animeCategoryOrder;
    if (animes != null) result.animes.addAll(animes);
    if (animeCategoryLinks != null)
      result.animeCategoryLinks.addAll(animeCategoryLinks);
    if (episodes != null) result.episodes.addAll(episodes);
    if (animeHistory != null) result.animeHistory.addAll(animeHistory);
    if (animeTracks != null) result.animeTracks.addAll(animeTracks);
    if (animeExcludedScanlators != null)
      result.animeExcludedScanlators.addAll(animeExcludedScanlators);
    if (mergedAnimes != null) result.mergedAnimes.addAll(mergedAnimes);
    if (novelCategories != null) result.novelCategories.addAll(novelCategories);
    if (novelCategoryOrder != null)
      result.novelCategoryOrder = novelCategoryOrder;
    if (novels != null) result.novels.addAll(novels);
    if (novelCategoryLinks != null)
      result.novelCategoryLinks.addAll(novelCategoryLinks);
    if (novelChapters != null) result.novelChapters.addAll(novelChapters);
    if (novelHighlights != null) result.novelHighlights.addAll(novelHighlights);
    if (novelStats != null) result.novelStats.addAll(novelStats);
    if (novelHistory != null) result.novelHistory.addAll(novelHistory);
    if (mangaStats != null) result.mangaStats.addAll(mangaStats);
    if (ankiStats != null) result.ankiStats.addAll(ankiStats);
    if (animeStats != null) result.animeStats.addAll(animeStats);
    if (ankiProfiles != null) result.ankiProfiles = ankiProfiles;
    if (profileOverrides != null)
      result.profileOverrides.addAll(profileOverrides);
    if (appPreferences != null) result.appPreferences.addAll(appPreferences);
    if (sourcePreferences != null)
      result.sourcePreferences.addAll(sourcePreferences);
    if (extensionStores != null) result.extensionStores.addAll(extensionStores);
    if (extensionRepos != null) result.extensionRepos.addAll(extensionRepos);
    if (savedSearches != null) result.savedSearches.addAll(savedSearches);
    if (feeds != null) result.feeds.addAll(feeds);
    if (searchHistory != null) result.searchHistory.addAll(searchHistory);
    if (customButtons != null) result.customButtons.addAll(customButtons);
    return result;
  }

  DriveDeltaPacket._();

  factory DriveDeltaPacket.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveDeltaPacket.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveDeltaPacket',
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'schemaVersion',
        protoName: 'schemaVersion', defaultOrMaker: 2)
    ..aOS(2, _omitFieldNames ? '' : 'deviceId', protoName: 'deviceId')
    ..aInt64(3, _omitFieldNames ? '' : 'seq')
    ..aInt64(4, _omitFieldNames ? '' : 'createdAt', protoName: 'createdAt')
    ..aOB(5, _omitFieldNames ? '' : 'isSnapshot', protoName: 'isSnapshot')
    ..pPM<DriveCategoryOp>(10, _omitFieldNames ? '' : 'mangaCategories',
        protoName: 'mangaCategories', subBuilder: DriveCategoryOp.create)
    ..aOM<DriveCategoryOrderOp>(11, _omitFieldNames ? '' : 'mangaCategoryOrder',
        protoName: 'mangaCategoryOrder',
        subBuilder: DriveCategoryOrderOp.create)
    ..pPM<DriveMangaOp>(12, _omitFieldNames ? '' : 'mangas',
        subBuilder: DriveMangaOp.create)
    ..pPM<DriveEntryCategoriesOp>(
        13, _omitFieldNames ? '' : 'mangaCategoryLinks',
        protoName: 'mangaCategoryLinks',
        subBuilder: DriveEntryCategoriesOp.create)
    ..pPM<DriveChapterOp>(14, _omitFieldNames ? '' : 'chapters',
        subBuilder: DriveChapterOp.create)
    ..pPM<DriveHistoryOp>(15, _omitFieldNames ? '' : 'mangaHistory',
        protoName: 'mangaHistory', subBuilder: DriveHistoryOp.create)
    ..pPM<DriveTrackOp>(16, _omitFieldNames ? '' : 'mangaTracks',
        protoName: 'mangaTracks', subBuilder: DriveTrackOp.create)
    ..pPM<DriveExcludedScanlatorsOp>(
        17, _omitFieldNames ? '' : 'mangaExcludedScanlators',
        protoName: 'mangaExcludedScanlators',
        subBuilder: DriveExcludedScanlatorsOp.create)
    ..pPM<DriveMergedEntryOp>(18, _omitFieldNames ? '' : 'mergedMangas',
        protoName: 'mergedMangas', subBuilder: DriveMergedEntryOp.create)
    ..pPM<DriveCustomMangaInfoOp>(19, _omitFieldNames ? '' : 'customMangaInfos',
        protoName: 'customMangaInfos',
        subBuilder: DriveCustomMangaInfoOp.create)
    ..pPM<DriveFlatMetadataOp>(20, _omitFieldNames ? '' : 'flatMetadatas',
        protoName: 'flatMetadatas', subBuilder: DriveFlatMetadataOp.create)
    ..pPM<DriveCategoryOp>(30, _omitFieldNames ? '' : 'animeCategories',
        protoName: 'animeCategories', subBuilder: DriveCategoryOp.create)
    ..aOM<DriveCategoryOrderOp>(31, _omitFieldNames ? '' : 'animeCategoryOrder',
        protoName: 'animeCategoryOrder',
        subBuilder: DriveCategoryOrderOp.create)
    ..pPM<DriveAnimeOp>(32, _omitFieldNames ? '' : 'animes',
        subBuilder: DriveAnimeOp.create)
    ..pPM<DriveEntryCategoriesOp>(
        33, _omitFieldNames ? '' : 'animeCategoryLinks',
        protoName: 'animeCategoryLinks',
        subBuilder: DriveEntryCategoriesOp.create)
    ..pPM<DriveEpisodeOp>(34, _omitFieldNames ? '' : 'episodes',
        subBuilder: DriveEpisodeOp.create)
    ..pPM<DriveHistoryOp>(35, _omitFieldNames ? '' : 'animeHistory',
        protoName: 'animeHistory', subBuilder: DriveHistoryOp.create)
    ..pPM<DriveTrackOp>(36, _omitFieldNames ? '' : 'animeTracks',
        protoName: 'animeTracks', subBuilder: DriveTrackOp.create)
    ..pPM<DriveExcludedScanlatorsOp>(
        37, _omitFieldNames ? '' : 'animeExcludedScanlators',
        protoName: 'animeExcludedScanlators',
        subBuilder: DriveExcludedScanlatorsOp.create)
    ..pPM<DriveMergedEntryOp>(38, _omitFieldNames ? '' : 'mergedAnimes',
        protoName: 'mergedAnimes', subBuilder: DriveMergedEntryOp.create)
    ..pPM<DriveCategoryOp>(50, _omitFieldNames ? '' : 'novelCategories',
        protoName: 'novelCategories', subBuilder: DriveCategoryOp.create)
    ..aOM<DriveCategoryOrderOp>(51, _omitFieldNames ? '' : 'novelCategoryOrder',
        protoName: 'novelCategoryOrder',
        subBuilder: DriveCategoryOrderOp.create)
    ..pPM<DriveNovelOp>(52, _omitFieldNames ? '' : 'novels',
        subBuilder: DriveNovelOp.create)
    ..pPM<DriveEntryCategoriesOp>(
        53, _omitFieldNames ? '' : 'novelCategoryLinks',
        protoName: 'novelCategoryLinks',
        subBuilder: DriveEntryCategoriesOp.create)
    ..pPM<DriveNovelChapterOp>(54, _omitFieldNames ? '' : 'novelChapters',
        protoName: 'novelChapters', subBuilder: DriveNovelChapterOp.create)
    ..pPM<DriveNovelHighlightOp>(55, _omitFieldNames ? '' : 'novelHighlights',
        protoName: 'novelHighlights', subBuilder: DriveNovelHighlightOp.create)
    ..pPM<DriveNovelStatOp>(56, _omitFieldNames ? '' : 'novelStats',
        protoName: 'novelStats', subBuilder: DriveNovelStatOp.create)
    ..pPM<DriveHistoryOp>(57, _omitFieldNames ? '' : 'novelHistory',
        protoName: 'novelHistory', subBuilder: DriveHistoryOp.create)
    ..pPM<DriveMangaStatOp>(70, _omitFieldNames ? '' : 'mangaStats',
        protoName: 'mangaStats', subBuilder: DriveMangaStatOp.create)
    ..pPM<DriveAnkiStatOp>(71, _omitFieldNames ? '' : 'ankiStats',
        protoName: 'ankiStats', subBuilder: DriveAnkiStatOp.create)
    ..pPM<DriveAnimeStatOp>(72, _omitFieldNames ? '' : 'animeStats',
        protoName: 'animeStats', subBuilder: DriveAnimeStatOp.create)
    ..aOM<DriveAnkiProfilesOp>(80, _omitFieldNames ? '' : 'ankiProfiles',
        protoName: 'ankiProfiles', subBuilder: DriveAnkiProfilesOp.create)
    ..pPM<DriveProfileOverrideOp>(81, _omitFieldNames ? '' : 'profileOverrides',
        protoName: 'profileOverrides',
        subBuilder: DriveProfileOverrideOp.create)
    ..pPM<DrivePreferenceOp>(82, _omitFieldNames ? '' : 'appPreferences',
        protoName: 'appPreferences', subBuilder: DrivePreferenceOp.create)
    ..pPM<DriveSourcePreferencesOp>(
        83, _omitFieldNames ? '' : 'sourcePreferences',
        protoName: 'sourcePreferences',
        subBuilder: DriveSourcePreferencesOp.create)
    ..pPM<DriveExtensionStoreOp>(90, _omitFieldNames ? '' : 'extensionStores',
        protoName: 'extensionStores', subBuilder: DriveExtensionStoreOp.create)
    ..pPM<DriveExtensionRepoOp>(91, _omitFieldNames ? '' : 'extensionRepos',
        protoName: 'extensionRepos', subBuilder: DriveExtensionRepoOp.create)
    ..pPM<DriveSavedSearchOp>(92, _omitFieldNames ? '' : 'savedSearches',
        protoName: 'savedSearches', subBuilder: DriveSavedSearchOp.create)
    ..pPM<DriveFeedOp>(93, _omitFieldNames ? '' : 'feeds',
        subBuilder: DriveFeedOp.create)
    ..pPM<DriveSearchHistoryOp>(94, _omitFieldNames ? '' : 'searchHistory',
        protoName: 'searchHistory', subBuilder: DriveSearchHistoryOp.create)
    ..pPM<DriveCustomButtonOp>(95, _omitFieldNames ? '' : 'customButtons',
        protoName: 'customButtons', subBuilder: DriveCustomButtonOp.create);

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveDeltaPacket clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveDeltaPacket copyWith(void Function(DriveDeltaPacket) updates) =>
      super.copyWith((message) => updates(message as DriveDeltaPacket))
          as DriveDeltaPacket;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveDeltaPacket create() => DriveDeltaPacket._();
  @$core.override
  DriveDeltaPacket createEmptyInstance() => create();
  static $pb.PbList<DriveDeltaPacket> createRepeated() =>
      $pb.PbList<DriveDeltaPacket>();
  @$core.pragma('dart2js:noInline')
  static DriveDeltaPacket getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveDeltaPacket>(create);
  static DriveDeltaPacket? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get schemaVersion => $_getI(0, 2);
  @$pb.TagNumber(1)
  set schemaVersion($core.int value) => $_setSignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSchemaVersion() => $_has(0);
  @$pb.TagNumber(1)
  void clearSchemaVersion() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get deviceId => $_getSZ(1);
  @$pb.TagNumber(2)
  set deviceId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDeviceId() => $_has(1);
  @$pb.TagNumber(2)
  void clearDeviceId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get seq => $_getI64(2);
  @$pb.TagNumber(3)
  set seq($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSeq() => $_has(2);
  @$pb.TagNumber(3)
  void clearSeq() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get createdAt => $_getI64(3);
  @$pb.TagNumber(4)
  set createdAt($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCreatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearCreatedAt() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get isSnapshot => $_getBF(4);
  @$pb.TagNumber(5)
  set isSnapshot($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIsSnapshot() => $_has(4);
  @$pb.TagNumber(5)
  void clearIsSnapshot() => $_clearField(5);

  @$pb.TagNumber(10)
  $pb.PbList<DriveCategoryOp> get mangaCategories => $_getList(5);

  @$pb.TagNumber(11)
  DriveCategoryOrderOp get mangaCategoryOrder => $_getN(6);
  @$pb.TagNumber(11)
  set mangaCategoryOrder(DriveCategoryOrderOp value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasMangaCategoryOrder() => $_has(6);
  @$pb.TagNumber(11)
  void clearMangaCategoryOrder() => $_clearField(11);
  @$pb.TagNumber(11)
  DriveCategoryOrderOp ensureMangaCategoryOrder() => $_ensure(6);

  @$pb.TagNumber(12)
  $pb.PbList<DriveMangaOp> get mangas => $_getList(7);

  @$pb.TagNumber(13)
  $pb.PbList<DriveEntryCategoriesOp> get mangaCategoryLinks => $_getList(8);

  @$pb.TagNumber(14)
  $pb.PbList<DriveChapterOp> get chapters => $_getList(9);

  @$pb.TagNumber(15)
  $pb.PbList<DriveHistoryOp> get mangaHistory => $_getList(10);

  @$pb.TagNumber(16)
  $pb.PbList<DriveTrackOp> get mangaTracks => $_getList(11);

  @$pb.TagNumber(17)
  $pb.PbList<DriveExcludedScanlatorsOp> get mangaExcludedScanlators =>
      $_getList(12);

  @$pb.TagNumber(18)
  $pb.PbList<DriveMergedEntryOp> get mergedMangas => $_getList(13);

  @$pb.TagNumber(19)
  $pb.PbList<DriveCustomMangaInfoOp> get customMangaInfos => $_getList(14);

  @$pb.TagNumber(20)
  $pb.PbList<DriveFlatMetadataOp> get flatMetadatas => $_getList(15);

  @$pb.TagNumber(30)
  $pb.PbList<DriveCategoryOp> get animeCategories => $_getList(16);

  @$pb.TagNumber(31)
  DriveCategoryOrderOp get animeCategoryOrder => $_getN(17);
  @$pb.TagNumber(31)
  set animeCategoryOrder(DriveCategoryOrderOp value) => $_setField(31, value);
  @$pb.TagNumber(31)
  $core.bool hasAnimeCategoryOrder() => $_has(17);
  @$pb.TagNumber(31)
  void clearAnimeCategoryOrder() => $_clearField(31);
  @$pb.TagNumber(31)
  DriveCategoryOrderOp ensureAnimeCategoryOrder() => $_ensure(17);

  @$pb.TagNumber(32)
  $pb.PbList<DriveAnimeOp> get animes => $_getList(18);

  @$pb.TagNumber(33)
  $pb.PbList<DriveEntryCategoriesOp> get animeCategoryLinks => $_getList(19);

  @$pb.TagNumber(34)
  $pb.PbList<DriveEpisodeOp> get episodes => $_getList(20);

  @$pb.TagNumber(35)
  $pb.PbList<DriveHistoryOp> get animeHistory => $_getList(21);

  @$pb.TagNumber(36)
  $pb.PbList<DriveTrackOp> get animeTracks => $_getList(22);

  @$pb.TagNumber(37)
  $pb.PbList<DriveExcludedScanlatorsOp> get animeExcludedScanlators =>
      $_getList(23);

  @$pb.TagNumber(38)
  $pb.PbList<DriveMergedEntryOp> get mergedAnimes => $_getList(24);

  @$pb.TagNumber(50)
  $pb.PbList<DriveCategoryOp> get novelCategories => $_getList(25);

  @$pb.TagNumber(51)
  DriveCategoryOrderOp get novelCategoryOrder => $_getN(26);
  @$pb.TagNumber(51)
  set novelCategoryOrder(DriveCategoryOrderOp value) => $_setField(51, value);
  @$pb.TagNumber(51)
  $core.bool hasNovelCategoryOrder() => $_has(26);
  @$pb.TagNumber(51)
  void clearNovelCategoryOrder() => $_clearField(51);
  @$pb.TagNumber(51)
  DriveCategoryOrderOp ensureNovelCategoryOrder() => $_ensure(26);

  @$pb.TagNumber(52)
  $pb.PbList<DriveNovelOp> get novels => $_getList(27);

  @$pb.TagNumber(53)
  $pb.PbList<DriveEntryCategoriesOp> get novelCategoryLinks => $_getList(28);

  @$pb.TagNumber(54)
  $pb.PbList<DriveNovelChapterOp> get novelChapters => $_getList(29);

  @$pb.TagNumber(55)
  $pb.PbList<DriveNovelHighlightOp> get novelHighlights => $_getList(30);

  @$pb.TagNumber(56)
  $pb.PbList<DriveNovelStatOp> get novelStats => $_getList(31);

  @$pb.TagNumber(57)
  $pb.PbList<DriveHistoryOp> get novelHistory => $_getList(32);

  @$pb.TagNumber(70)
  $pb.PbList<DriveMangaStatOp> get mangaStats => $_getList(33);

  @$pb.TagNumber(71)
  $pb.PbList<DriveAnkiStatOp> get ankiStats => $_getList(34);

  @$pb.TagNumber(72)
  $pb.PbList<DriveAnimeStatOp> get animeStats => $_getList(35);

  @$pb.TagNumber(80)
  DriveAnkiProfilesOp get ankiProfiles => $_getN(36);
  @$pb.TagNumber(80)
  set ankiProfiles(DriveAnkiProfilesOp value) => $_setField(80, value);
  @$pb.TagNumber(80)
  $core.bool hasAnkiProfiles() => $_has(36);
  @$pb.TagNumber(80)
  void clearAnkiProfiles() => $_clearField(80);
  @$pb.TagNumber(80)
  DriveAnkiProfilesOp ensureAnkiProfiles() => $_ensure(36);

  @$pb.TagNumber(81)
  $pb.PbList<DriveProfileOverrideOp> get profileOverrides => $_getList(37);

  @$pb.TagNumber(82)
  $pb.PbList<DrivePreferenceOp> get appPreferences => $_getList(38);

  @$pb.TagNumber(83)
  $pb.PbList<DriveSourcePreferencesOp> get sourcePreferences => $_getList(39);

  @$pb.TagNumber(90)
  $pb.PbList<DriveExtensionStoreOp> get extensionStores => $_getList(40);

  @$pb.TagNumber(91)
  $pb.PbList<DriveExtensionRepoOp> get extensionRepos => $_getList(41);

  @$pb.TagNumber(92)
  $pb.PbList<DriveSavedSearchOp> get savedSearches => $_getList(42);

  @$pb.TagNumber(93)
  $pb.PbList<DriveFeedOp> get feeds => $_getList(43);

  @$pb.TagNumber(94)
  $pb.PbList<DriveSearchHistoryOp> get searchHistory => $_getList(44);

  @$pb.TagNumber(95)
  $pb.PbList<DriveCustomButtonOp> get customButtons => $_getList(45);
}

class DriveCategoryOp extends $pb.GeneratedMessage {
  factory DriveCategoryOp({
    $core.String? syncId,
    $core.String? name,
    $fixnum.Int64? flags,
    $core.bool? hidden,
    $fixnum.Int64? updatedAt,
    $fixnum.Int64? deletedAt,
  }) {
    final result = create();
    if (syncId != null) result.syncId = syncId;
    if (name != null) result.name = name;
    if (flags != null) result.flags = flags;
    if (hidden != null) result.hidden = hidden;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deletedAt != null) result.deletedAt = deletedAt;
    return result;
  }

  DriveCategoryOp._();

  factory DriveCategoryOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveCategoryOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveCategoryOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'syncId', protoName: 'syncId')
    ..aQS(2, _omitFieldNames ? '' : 'name')
    ..aInt64(3, _omitFieldNames ? '' : 'flags')
    ..aOB(4, _omitFieldNames ? '' : 'hidden')
    ..aInt64(5, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aInt64(6, _omitFieldNames ? '' : 'deletedAt', protoName: 'deletedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCategoryOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCategoryOp copyWith(void Function(DriveCategoryOp) updates) =>
      super.copyWith((message) => updates(message as DriveCategoryOp))
          as DriveCategoryOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveCategoryOp create() => DriveCategoryOp._();
  @$core.override
  DriveCategoryOp createEmptyInstance() => create();
  static $pb.PbList<DriveCategoryOp> createRepeated() =>
      $pb.PbList<DriveCategoryOp>();
  @$core.pragma('dart2js:noInline')
  static DriveCategoryOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveCategoryOp>(create);
  static DriveCategoryOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get syncId => $_getSZ(0);
  @$pb.TagNumber(1)
  set syncId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSyncId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSyncId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get flags => $_getI64(2);
  @$pb.TagNumber(3)
  set flags($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasFlags() => $_has(2);
  @$pb.TagNumber(3)
  void clearFlags() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get hidden => $_getBF(3);
  @$pb.TagNumber(4)
  set hidden($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasHidden() => $_has(3);
  @$pb.TagNumber(4)
  void clearHidden() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get updatedAt => $_getI64(4);
  @$pb.TagNumber(5)
  set updatedAt($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUpdatedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearUpdatedAt() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get deletedAt => $_getI64(5);
  @$pb.TagNumber(6)
  set deletedAt($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDeletedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearDeletedAt() => $_clearField(6);
}

class DriveCategoryOrderOp extends $pb.GeneratedMessage {
  factory DriveCategoryOrderOp({
    $core.Iterable<$core.String>? orderedSyncIds,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (orderedSyncIds != null) result.orderedSyncIds.addAll(orderedSyncIds);
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveCategoryOrderOp._();

  factory DriveCategoryOrderOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveCategoryOrderOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveCategoryOrderOp',
      createEmptyInstance: create)
    ..pPS(1, _omitFieldNames ? '' : 'orderedSyncIds',
        protoName: 'orderedSyncIds')
    ..aInt64(2, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCategoryOrderOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCategoryOrderOp copyWith(void Function(DriveCategoryOrderOp) updates) =>
      super.copyWith((message) => updates(message as DriveCategoryOrderOp))
          as DriveCategoryOrderOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveCategoryOrderOp create() => DriveCategoryOrderOp._();
  @$core.override
  DriveCategoryOrderOp createEmptyInstance() => create();
  static $pb.PbList<DriveCategoryOrderOp> createRepeated() =>
      $pb.PbList<DriveCategoryOrderOp>();
  @$core.pragma('dart2js:noInline')
  static DriveCategoryOrderOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveCategoryOrderOp>(create);
  static DriveCategoryOrderOp? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.String> get orderedSyncIds => $_getList(0);

  @$pb.TagNumber(2)
  $fixnum.Int64 get updatedAt => $_getI64(1);
  @$pb.TagNumber(2)
  set updatedAt($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUpdatedAt() => $_has(1);
  @$pb.TagNumber(2)
  void clearUpdatedAt() => $_clearField(2);
}

class DriveEntryCategoriesOp extends $pb.GeneratedMessage {
  factory DriveEntryCategoriesOp({
    $fixnum.Int64? source,
    $core.String? url,
    $core.Iterable<$core.String>? categorySyncIds,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (categorySyncIds != null) result.categorySyncIds.addAll(categorySyncIds);
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveEntryCategoriesOp._();

  factory DriveEntryCategoriesOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveEntryCategoriesOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveEntryCategoriesOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..pPS(3, _omitFieldNames ? '' : 'categorySyncIds',
        protoName: 'categorySyncIds')
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveEntryCategoriesOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveEntryCategoriesOp copyWith(
          void Function(DriveEntryCategoriesOp) updates) =>
      super.copyWith((message) => updates(message as DriveEntryCategoriesOp))
          as DriveEntryCategoriesOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveEntryCategoriesOp create() => DriveEntryCategoriesOp._();
  @$core.override
  DriveEntryCategoriesOp createEmptyInstance() => create();
  static $pb.PbList<DriveEntryCategoriesOp> createRepeated() =>
      $pb.PbList<DriveEntryCategoriesOp>();
  @$core.pragma('dart2js:noInline')
  static DriveEntryCategoriesOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveEntryCategoriesOp>(create);
  static DriveEntryCategoriesOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get categorySyncIds => $_getList(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAt => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAt($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAt() => $_clearField(4);
}

class DriveMangaOp extends $pb.GeneratedMessage {
  factory DriveMangaOp({
    $fixnum.Int64? source,
    $core.String? url,
    $core.String? title,
    $core.String? artist,
    $core.String? author,
    $core.String? description,
    $core.String? genre,
    $fixnum.Int64? status,
    $core.String? thumbnailUrl,
    $core.bool? favorite,
    $fixnum.Int64? favoriteUpdatedAt,
    $fixnum.Int64? dateAdded,
    $fixnum.Int64? viewerFlags,
    $fixnum.Int64? chapterFlags,
    $core.String? notes,
    $core.String? memo,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (title != null) result.title = title;
    if (artist != null) result.artist = artist;
    if (author != null) result.author = author;
    if (description != null) result.description = description;
    if (genre != null) result.genre = genre;
    if (status != null) result.status = status;
    if (thumbnailUrl != null) result.thumbnailUrl = thumbnailUrl;
    if (favorite != null) result.favorite = favorite;
    if (favoriteUpdatedAt != null) result.favoriteUpdatedAt = favoriteUpdatedAt;
    if (dateAdded != null) result.dateAdded = dateAdded;
    if (viewerFlags != null) result.viewerFlags = viewerFlags;
    if (chapterFlags != null) result.chapterFlags = chapterFlags;
    if (notes != null) result.notes = notes;
    if (memo != null) result.memo = memo;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveMangaOp._();

  factory DriveMangaOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveMangaOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveMangaOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aOS(4, _omitFieldNames ? '' : 'artist')
    ..aOS(5, _omitFieldNames ? '' : 'author')
    ..aOS(6, _omitFieldNames ? '' : 'description')
    ..aOS(7, _omitFieldNames ? '' : 'genre')
    ..aInt64(8, _omitFieldNames ? '' : 'status')
    ..aOS(9, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
    ..aOB(10, _omitFieldNames ? '' : 'favorite')
    ..aInt64(11, _omitFieldNames ? '' : 'favoriteUpdatedAt',
        protoName: 'favoriteUpdatedAt')
    ..aInt64(12, _omitFieldNames ? '' : 'dateAdded', protoName: 'dateAdded')
    ..aInt64(13, _omitFieldNames ? '' : 'viewerFlags', protoName: 'viewerFlags')
    ..aInt64(14, _omitFieldNames ? '' : 'chapterFlags',
        protoName: 'chapterFlags')
    ..aOS(15, _omitFieldNames ? '' : 'notes')
    ..aOS(16, _omitFieldNames ? '' : 'memo')
    ..aInt64(17, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMangaOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMangaOp copyWith(void Function(DriveMangaOp) updates) =>
      super.copyWith((message) => updates(message as DriveMangaOp))
          as DriveMangaOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveMangaOp create() => DriveMangaOp._();
  @$core.override
  DriveMangaOp createEmptyInstance() => create();
  static $pb.PbList<DriveMangaOp> createRepeated() =>
      $pb.PbList<DriveMangaOp>();
  @$core.pragma('dart2js:noInline')
  static DriveMangaOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveMangaOp>(create);
  static DriveMangaOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get artist => $_getSZ(3);
  @$pb.TagNumber(4)
  set artist($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasArtist() => $_has(3);
  @$pb.TagNumber(4)
  void clearArtist() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get author => $_getSZ(4);
  @$pb.TagNumber(5)
  set author($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAuthor() => $_has(4);
  @$pb.TagNumber(5)
  void clearAuthor() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get description => $_getSZ(5);
  @$pb.TagNumber(6)
  set description($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDescription() => $_has(5);
  @$pb.TagNumber(6)
  void clearDescription() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get genre => $_getSZ(6);
  @$pb.TagNumber(7)
  set genre($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasGenre() => $_has(6);
  @$pb.TagNumber(7)
  void clearGenre() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get status => $_getI64(7);
  @$pb.TagNumber(8)
  set status($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasStatus() => $_has(7);
  @$pb.TagNumber(8)
  void clearStatus() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get thumbnailUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set thumbnailUrl($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasThumbnailUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearThumbnailUrl() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.bool get favorite => $_getBF(9);
  @$pb.TagNumber(10)
  set favorite($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasFavorite() => $_has(9);
  @$pb.TagNumber(10)
  void clearFavorite() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get favoriteUpdatedAt => $_getI64(10);
  @$pb.TagNumber(11)
  set favoriteUpdatedAt($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasFavoriteUpdatedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearFavoriteUpdatedAt() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get dateAdded => $_getI64(11);
  @$pb.TagNumber(12)
  set dateAdded($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasDateAdded() => $_has(11);
  @$pb.TagNumber(12)
  void clearDateAdded() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get viewerFlags => $_getI64(12);
  @$pb.TagNumber(13)
  set viewerFlags($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasViewerFlags() => $_has(12);
  @$pb.TagNumber(13)
  void clearViewerFlags() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get chapterFlags => $_getI64(13);
  @$pb.TagNumber(14)
  set chapterFlags($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasChapterFlags() => $_has(13);
  @$pb.TagNumber(14)
  void clearChapterFlags() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.String get notes => $_getSZ(14);
  @$pb.TagNumber(15)
  set notes($core.String value) => $_setString(14, value);
  @$pb.TagNumber(15)
  $core.bool hasNotes() => $_has(14);
  @$pb.TagNumber(15)
  void clearNotes() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.String get memo => $_getSZ(15);
  @$pb.TagNumber(16)
  set memo($core.String value) => $_setString(15, value);
  @$pb.TagNumber(16)
  $core.bool hasMemo() => $_has(15);
  @$pb.TagNumber(16)
  void clearMemo() => $_clearField(16);

  @$pb.TagNumber(17)
  $fixnum.Int64 get updatedAt => $_getI64(16);
  @$pb.TagNumber(17)
  set updatedAt($fixnum.Int64 value) => $_setInt64(16, value);
  @$pb.TagNumber(17)
  $core.bool hasUpdatedAt() => $_has(16);
  @$pb.TagNumber(17)
  void clearUpdatedAt() => $_clearField(17);
}

class DriveChapterOp extends $pb.GeneratedMessage {
  factory DriveChapterOp({
    $fixnum.Int64? mangaSource,
    $core.String? mangaUrl,
    $core.String? url,
    $core.String? name,
    $core.String? scanlator,
    $core.bool? read,
    $core.bool? bookmark,
    $fixnum.Int64? lastPageRead,
    $core.double? chapterNumber,
    $fixnum.Int64? sourceOrder,
    $fixnum.Int64? dateFetch,
    $fixnum.Int64? dateUpload,
    $core.String? memo,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (mangaSource != null) result.mangaSource = mangaSource;
    if (mangaUrl != null) result.mangaUrl = mangaUrl;
    if (url != null) result.url = url;
    if (name != null) result.name = name;
    if (scanlator != null) result.scanlator = scanlator;
    if (read != null) result.read = read;
    if (bookmark != null) result.bookmark = bookmark;
    if (lastPageRead != null) result.lastPageRead = lastPageRead;
    if (chapterNumber != null) result.chapterNumber = chapterNumber;
    if (sourceOrder != null) result.sourceOrder = sourceOrder;
    if (dateFetch != null) result.dateFetch = dateFetch;
    if (dateUpload != null) result.dateUpload = dateUpload;
    if (memo != null) result.memo = memo;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveChapterOp._();

  factory DriveChapterOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveChapterOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveChapterOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mangaSource', $pb.PbFieldType.Q6,
        protoName: 'mangaSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'mangaUrl', protoName: 'mangaUrl')
    ..aQS(3, _omitFieldNames ? '' : 'url')
    ..aOS(4, _omitFieldNames ? '' : 'name')
    ..aOS(5, _omitFieldNames ? '' : 'scanlator')
    ..aOB(6, _omitFieldNames ? '' : 'read')
    ..aOB(7, _omitFieldNames ? '' : 'bookmark')
    ..aInt64(8, _omitFieldNames ? '' : 'lastPageRead',
        protoName: 'lastPageRead')
    ..aD(9, _omitFieldNames ? '' : 'chapterNumber',
        protoName: 'chapterNumber',
        fieldType: $pb.PbFieldType.OF,
        defaultOrMaker: -1.0)
    ..aInt64(10, _omitFieldNames ? '' : 'sourceOrder', protoName: 'sourceOrder')
    ..aInt64(11, _omitFieldNames ? '' : 'dateFetch', protoName: 'dateFetch')
    ..aInt64(12, _omitFieldNames ? '' : 'dateUpload', protoName: 'dateUpload')
    ..aOS(13, _omitFieldNames ? '' : 'memo')
    ..aInt64(14, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveChapterOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveChapterOp copyWith(void Function(DriveChapterOp) updates) =>
      super.copyWith((message) => updates(message as DriveChapterOp))
          as DriveChapterOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveChapterOp create() => DriveChapterOp._();
  @$core.override
  DriveChapterOp createEmptyInstance() => create();
  static $pb.PbList<DriveChapterOp> createRepeated() =>
      $pb.PbList<DriveChapterOp>();
  @$core.pragma('dart2js:noInline')
  static DriveChapterOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveChapterOp>(create);
  static DriveChapterOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get mangaSource => $_getI64(0);
  @$pb.TagNumber(1)
  set mangaSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMangaSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearMangaSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get mangaUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set mangaUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMangaUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearMangaUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get url => $_getSZ(2);
  @$pb.TagNumber(3)
  set url($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get name => $_getSZ(3);
  @$pb.TagNumber(4)
  set name($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasName() => $_has(3);
  @$pb.TagNumber(4)
  void clearName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get scanlator => $_getSZ(4);
  @$pb.TagNumber(5)
  set scanlator($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasScanlator() => $_has(4);
  @$pb.TagNumber(5)
  void clearScanlator() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get read => $_getBF(5);
  @$pb.TagNumber(6)
  set read($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasRead() => $_has(5);
  @$pb.TagNumber(6)
  void clearRead() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get bookmark => $_getBF(6);
  @$pb.TagNumber(7)
  set bookmark($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasBookmark() => $_has(6);
  @$pb.TagNumber(7)
  void clearBookmark() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get lastPageRead => $_getI64(7);
  @$pb.TagNumber(8)
  set lastPageRead($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasLastPageRead() => $_has(7);
  @$pb.TagNumber(8)
  void clearLastPageRead() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.double get chapterNumber => $_getN(8);
  @$pb.TagNumber(9)
  set chapterNumber($core.double value) => $_setFloat(8, value);
  @$pb.TagNumber(9)
  $core.bool hasChapterNumber() => $_has(8);
  @$pb.TagNumber(9)
  void clearChapterNumber() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get sourceOrder => $_getI64(9);
  @$pb.TagNumber(10)
  set sourceOrder($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasSourceOrder() => $_has(9);
  @$pb.TagNumber(10)
  void clearSourceOrder() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get dateFetch => $_getI64(10);
  @$pb.TagNumber(11)
  set dateFetch($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasDateFetch() => $_has(10);
  @$pb.TagNumber(11)
  void clearDateFetch() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get dateUpload => $_getI64(11);
  @$pb.TagNumber(12)
  set dateUpload($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasDateUpload() => $_has(11);
  @$pb.TagNumber(12)
  void clearDateUpload() => $_clearField(12);

  @$pb.TagNumber(13)
  $core.String get memo => $_getSZ(12);
  @$pb.TagNumber(13)
  set memo($core.String value) => $_setString(12, value);
  @$pb.TagNumber(13)
  $core.bool hasMemo() => $_has(12);
  @$pb.TagNumber(13)
  void clearMemo() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get updatedAt => $_getI64(13);
  @$pb.TagNumber(14)
  set updatedAt($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasUpdatedAt() => $_has(13);
  @$pb.TagNumber(14)
  void clearUpdatedAt() => $_clearField(14);
}

class DriveHistoryOp extends $pb.GeneratedMessage {
  factory DriveHistoryOp({
    $fixnum.Int64? parentSource,
    $core.String? parentUrl,
    $core.String? itemUrl,
    $fixnum.Int64? lastRead,
    $fixnum.Int64? timeRead,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (parentSource != null) result.parentSource = parentSource;
    if (parentUrl != null) result.parentUrl = parentUrl;
    if (itemUrl != null) result.itemUrl = itemUrl;
    if (lastRead != null) result.lastRead = lastRead;
    if (timeRead != null) result.timeRead = timeRead;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveHistoryOp._();

  factory DriveHistoryOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveHistoryOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveHistoryOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'parentSource', $pb.PbFieldType.Q6,
        protoName: 'parentSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'parentUrl', protoName: 'parentUrl')
    ..aQS(3, _omitFieldNames ? '' : 'itemUrl', protoName: 'itemUrl')
    ..aInt64(4, _omitFieldNames ? '' : 'lastRead', protoName: 'lastRead')
    ..aInt64(5, _omitFieldNames ? '' : 'timeRead', protoName: 'timeRead')
    ..aInt64(6, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveHistoryOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveHistoryOp copyWith(void Function(DriveHistoryOp) updates) =>
      super.copyWith((message) => updates(message as DriveHistoryOp))
          as DriveHistoryOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveHistoryOp create() => DriveHistoryOp._();
  @$core.override
  DriveHistoryOp createEmptyInstance() => create();
  static $pb.PbList<DriveHistoryOp> createRepeated() =>
      $pb.PbList<DriveHistoryOp>();
  @$core.pragma('dart2js:noInline')
  static DriveHistoryOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveHistoryOp>(create);
  static DriveHistoryOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get parentSource => $_getI64(0);
  @$pb.TagNumber(1)
  set parentSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasParentSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearParentSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get parentUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set parentUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasParentUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearParentUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get itemUrl => $_getSZ(2);
  @$pb.TagNumber(3)
  set itemUrl($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasItemUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearItemUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get lastRead => $_getI64(3);
  @$pb.TagNumber(4)
  set lastRead($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLastRead() => $_has(3);
  @$pb.TagNumber(4)
  void clearLastRead() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get timeRead => $_getI64(4);
  @$pb.TagNumber(5)
  set timeRead($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTimeRead() => $_has(4);
  @$pb.TagNumber(5)
  void clearTimeRead() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get updatedAt => $_getI64(5);
  @$pb.TagNumber(6)
  set updatedAt($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasUpdatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearUpdatedAt() => $_clearField(6);
}

class DriveTrackOp extends $pb.GeneratedMessage {
  factory DriveTrackOp({
    $fixnum.Int64? parentSource,
    $core.String? parentUrl,
    $fixnum.Int64? syncId,
    $fixnum.Int64? remoteId,
    $fixnum.Int64? libraryId,
    $core.String? title,
    $core.double? lastProgress,
    $fixnum.Int64? totalItems,
    $fixnum.Int64? status,
    $core.double? score,
    $core.String? remoteUrl,
    $fixnum.Int64? startDate,
    $fixnum.Int64? finishDate,
    $core.bool? privateTrack,
    $fixnum.Int64? updatedAt,
    $core.bool? deleted,
  }) {
    final result = create();
    if (parentSource != null) result.parentSource = parentSource;
    if (parentUrl != null) result.parentUrl = parentUrl;
    if (syncId != null) result.syncId = syncId;
    if (remoteId != null) result.remoteId = remoteId;
    if (libraryId != null) result.libraryId = libraryId;
    if (title != null) result.title = title;
    if (lastProgress != null) result.lastProgress = lastProgress;
    if (totalItems != null) result.totalItems = totalItems;
    if (status != null) result.status = status;
    if (score != null) result.score = score;
    if (remoteUrl != null) result.remoteUrl = remoteUrl;
    if (startDate != null) result.startDate = startDate;
    if (finishDate != null) result.finishDate = finishDate;
    if (privateTrack != null) result.privateTrack = privateTrack;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  DriveTrackOp._();

  factory DriveTrackOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveTrackOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveTrackOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'parentSource', $pb.PbFieldType.Q6,
        protoName: 'parentSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'parentUrl', protoName: 'parentUrl')
    ..a<$fixnum.Int64>(3, _omitFieldNames ? '' : 'syncId', $pb.PbFieldType.Q6,
        protoName: 'syncId', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aInt64(4, _omitFieldNames ? '' : 'remoteId', protoName: 'remoteId')
    ..aInt64(5, _omitFieldNames ? '' : 'libraryId', protoName: 'libraryId')
    ..aOS(6, _omitFieldNames ? '' : 'title')
    ..aD(7, _omitFieldNames ? '' : 'lastProgress', protoName: 'lastProgress')
    ..aInt64(8, _omitFieldNames ? '' : 'totalItems', protoName: 'totalItems')
    ..aInt64(9, _omitFieldNames ? '' : 'status')
    ..aD(10, _omitFieldNames ? '' : 'score')
    ..aOS(11, _omitFieldNames ? '' : 'remoteUrl', protoName: 'remoteUrl')
    ..aInt64(12, _omitFieldNames ? '' : 'startDate', protoName: 'startDate')
    ..aInt64(13, _omitFieldNames ? '' : 'finishDate', protoName: 'finishDate')
    ..aOB(14, _omitFieldNames ? '' : 'privateTrack', protoName: 'privateTrack')
    ..aInt64(15, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOB(16, _omitFieldNames ? '' : 'deleted');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveTrackOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveTrackOp copyWith(void Function(DriveTrackOp) updates) =>
      super.copyWith((message) => updates(message as DriveTrackOp))
          as DriveTrackOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveTrackOp create() => DriveTrackOp._();
  @$core.override
  DriveTrackOp createEmptyInstance() => create();
  static $pb.PbList<DriveTrackOp> createRepeated() =>
      $pb.PbList<DriveTrackOp>();
  @$core.pragma('dart2js:noInline')
  static DriveTrackOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveTrackOp>(create);
  static DriveTrackOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get parentSource => $_getI64(0);
  @$pb.TagNumber(1)
  set parentSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasParentSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearParentSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get parentUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set parentUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasParentUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearParentUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get syncId => $_getI64(2);
  @$pb.TagNumber(3)
  set syncId($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSyncId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSyncId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get remoteId => $_getI64(3);
  @$pb.TagNumber(4)
  set remoteId($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasRemoteId() => $_has(3);
  @$pb.TagNumber(4)
  void clearRemoteId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get libraryId => $_getI64(4);
  @$pb.TagNumber(5)
  set libraryId($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLibraryId() => $_has(4);
  @$pb.TagNumber(5)
  void clearLibraryId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get title => $_getSZ(5);
  @$pb.TagNumber(6)
  set title($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTitle() => $_has(5);
  @$pb.TagNumber(6)
  void clearTitle() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.double get lastProgress => $_getN(6);
  @$pb.TagNumber(7)
  set lastProgress($core.double value) => $_setDouble(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLastProgress() => $_has(6);
  @$pb.TagNumber(7)
  void clearLastProgress() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get totalItems => $_getI64(7);
  @$pb.TagNumber(8)
  set totalItems($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTotalItems() => $_has(7);
  @$pb.TagNumber(8)
  void clearTotalItems() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get status => $_getI64(8);
  @$pb.TagNumber(9)
  set status($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasStatus() => $_has(8);
  @$pb.TagNumber(9)
  void clearStatus() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.double get score => $_getN(9);
  @$pb.TagNumber(10)
  set score($core.double value) => $_setDouble(9, value);
  @$pb.TagNumber(10)
  $core.bool hasScore() => $_has(9);
  @$pb.TagNumber(10)
  void clearScore() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.String get remoteUrl => $_getSZ(10);
  @$pb.TagNumber(11)
  set remoteUrl($core.String value) => $_setString(10, value);
  @$pb.TagNumber(11)
  $core.bool hasRemoteUrl() => $_has(10);
  @$pb.TagNumber(11)
  void clearRemoteUrl() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get startDate => $_getI64(11);
  @$pb.TagNumber(12)
  set startDate($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasStartDate() => $_has(11);
  @$pb.TagNumber(12)
  void clearStartDate() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get finishDate => $_getI64(12);
  @$pb.TagNumber(13)
  set finishDate($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasFinishDate() => $_has(12);
  @$pb.TagNumber(13)
  void clearFinishDate() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.bool get privateTrack => $_getBF(13);
  @$pb.TagNumber(14)
  set privateTrack($core.bool value) => $_setBool(13, value);
  @$pb.TagNumber(14)
  $core.bool hasPrivateTrack() => $_has(13);
  @$pb.TagNumber(14)
  void clearPrivateTrack() => $_clearField(14);

  @$pb.TagNumber(15)
  $fixnum.Int64 get updatedAt => $_getI64(14);
  @$pb.TagNumber(15)
  set updatedAt($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasUpdatedAt() => $_has(14);
  @$pb.TagNumber(15)
  void clearUpdatedAt() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.bool get deleted => $_getBF(15);
  @$pb.TagNumber(16)
  set deleted($core.bool value) => $_setBool(15, value);
  @$pb.TagNumber(16)
  $core.bool hasDeleted() => $_has(15);
  @$pb.TagNumber(16)
  void clearDeleted() => $_clearField(16);
}

class DriveExcludedScanlatorsOp extends $pb.GeneratedMessage {
  factory DriveExcludedScanlatorsOp({
    $fixnum.Int64? source,
    $core.String? url,
    $core.Iterable<$core.String>? scanlators,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (scanlators != null) result.scanlators.addAll(scanlators);
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveExcludedScanlatorsOp._();

  factory DriveExcludedScanlatorsOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveExcludedScanlatorsOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveExcludedScanlatorsOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..pPS(3, _omitFieldNames ? '' : 'scanlators')
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExcludedScanlatorsOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExcludedScanlatorsOp copyWith(
          void Function(DriveExcludedScanlatorsOp) updates) =>
      super.copyWith((message) => updates(message as DriveExcludedScanlatorsOp))
          as DriveExcludedScanlatorsOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveExcludedScanlatorsOp create() => DriveExcludedScanlatorsOp._();
  @$core.override
  DriveExcludedScanlatorsOp createEmptyInstance() => create();
  static $pb.PbList<DriveExcludedScanlatorsOp> createRepeated() =>
      $pb.PbList<DriveExcludedScanlatorsOp>();
  @$core.pragma('dart2js:noInline')
  static DriveExcludedScanlatorsOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveExcludedScanlatorsOp>(create);
  static DriveExcludedScanlatorsOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get scanlators => $_getList(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAt => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAt($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAt() => $_clearField(4);
}

class DriveAnimeOp extends $pb.GeneratedMessage {
  factory DriveAnimeOp({
    $fixnum.Int64? source,
    $core.String? url,
    $core.String? title,
    $core.String? artist,
    $core.String? author,
    $core.String? description,
    $core.String? genre,
    $fixnum.Int64? status,
    $core.String? thumbnailUrl,
    $core.bool? favorite,
    $fixnum.Int64? favoriteUpdatedAt,
    $fixnum.Int64? dateAdded,
    $fixnum.Int64? viewerFlags,
    $fixnum.Int64? episodeFlags,
    $fixnum.Int64? fetchType,
    $fixnum.Int64? parentSource,
    $core.String? parentUrl,
    $fixnum.Int64? seasonFlags,
    $core.double? seasonNumber,
    $fixnum.Int64? seasonSourceOrder,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (title != null) result.title = title;
    if (artist != null) result.artist = artist;
    if (author != null) result.author = author;
    if (description != null) result.description = description;
    if (genre != null) result.genre = genre;
    if (status != null) result.status = status;
    if (thumbnailUrl != null) result.thumbnailUrl = thumbnailUrl;
    if (favorite != null) result.favorite = favorite;
    if (favoriteUpdatedAt != null) result.favoriteUpdatedAt = favoriteUpdatedAt;
    if (dateAdded != null) result.dateAdded = dateAdded;
    if (viewerFlags != null) result.viewerFlags = viewerFlags;
    if (episodeFlags != null) result.episodeFlags = episodeFlags;
    if (fetchType != null) result.fetchType = fetchType;
    if (parentSource != null) result.parentSource = parentSource;
    if (parentUrl != null) result.parentUrl = parentUrl;
    if (seasonFlags != null) result.seasonFlags = seasonFlags;
    if (seasonNumber != null) result.seasonNumber = seasonNumber;
    if (seasonSourceOrder != null) result.seasonSourceOrder = seasonSourceOrder;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveAnimeOp._();

  factory DriveAnimeOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveAnimeOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveAnimeOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aOS(4, _omitFieldNames ? '' : 'artist')
    ..aOS(5, _omitFieldNames ? '' : 'author')
    ..aOS(6, _omitFieldNames ? '' : 'description')
    ..aOS(7, _omitFieldNames ? '' : 'genre')
    ..aInt64(8, _omitFieldNames ? '' : 'status')
    ..aOS(9, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
    ..aOB(10, _omitFieldNames ? '' : 'favorite')
    ..aInt64(11, _omitFieldNames ? '' : 'favoriteUpdatedAt',
        protoName: 'favoriteUpdatedAt')
    ..aInt64(12, _omitFieldNames ? '' : 'dateAdded', protoName: 'dateAdded')
    ..aInt64(13, _omitFieldNames ? '' : 'viewerFlags', protoName: 'viewerFlags')
    ..aInt64(14, _omitFieldNames ? '' : 'episodeFlags',
        protoName: 'episodeFlags')
    ..aInt64(15, _omitFieldNames ? '' : 'fetchType', protoName: 'fetchType')
    ..aInt64(16, _omitFieldNames ? '' : 'parentSource',
        protoName: 'parentSource')
    ..aOS(17, _omitFieldNames ? '' : 'parentUrl', protoName: 'parentUrl')
    ..aInt64(18, _omitFieldNames ? '' : 'seasonFlags', protoName: 'seasonFlags')
    ..aD(19, _omitFieldNames ? '' : 'seasonNumber',
        protoName: 'seasonNumber', defaultOrMaker: -1.0)
    ..aInt64(20, _omitFieldNames ? '' : 'seasonSourceOrder',
        protoName: 'seasonSourceOrder')
    ..aInt64(21, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnimeOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnimeOp copyWith(void Function(DriveAnimeOp) updates) =>
      super.copyWith((message) => updates(message as DriveAnimeOp))
          as DriveAnimeOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveAnimeOp create() => DriveAnimeOp._();
  @$core.override
  DriveAnimeOp createEmptyInstance() => create();
  static $pb.PbList<DriveAnimeOp> createRepeated() =>
      $pb.PbList<DriveAnimeOp>();
  @$core.pragma('dart2js:noInline')
  static DriveAnimeOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveAnimeOp>(create);
  static DriveAnimeOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get artist => $_getSZ(3);
  @$pb.TagNumber(4)
  set artist($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasArtist() => $_has(3);
  @$pb.TagNumber(4)
  void clearArtist() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get author => $_getSZ(4);
  @$pb.TagNumber(5)
  set author($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAuthor() => $_has(4);
  @$pb.TagNumber(5)
  void clearAuthor() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get description => $_getSZ(5);
  @$pb.TagNumber(6)
  set description($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDescription() => $_has(5);
  @$pb.TagNumber(6)
  void clearDescription() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get genre => $_getSZ(6);
  @$pb.TagNumber(7)
  set genre($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasGenre() => $_has(6);
  @$pb.TagNumber(7)
  void clearGenre() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get status => $_getI64(7);
  @$pb.TagNumber(8)
  set status($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasStatus() => $_has(7);
  @$pb.TagNumber(8)
  void clearStatus() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get thumbnailUrl => $_getSZ(8);
  @$pb.TagNumber(9)
  set thumbnailUrl($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasThumbnailUrl() => $_has(8);
  @$pb.TagNumber(9)
  void clearThumbnailUrl() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.bool get favorite => $_getBF(9);
  @$pb.TagNumber(10)
  set favorite($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasFavorite() => $_has(9);
  @$pb.TagNumber(10)
  void clearFavorite() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get favoriteUpdatedAt => $_getI64(10);
  @$pb.TagNumber(11)
  set favoriteUpdatedAt($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasFavoriteUpdatedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearFavoriteUpdatedAt() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get dateAdded => $_getI64(11);
  @$pb.TagNumber(12)
  set dateAdded($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasDateAdded() => $_has(11);
  @$pb.TagNumber(12)
  void clearDateAdded() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get viewerFlags => $_getI64(12);
  @$pb.TagNumber(13)
  set viewerFlags($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasViewerFlags() => $_has(12);
  @$pb.TagNumber(13)
  void clearViewerFlags() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get episodeFlags => $_getI64(13);
  @$pb.TagNumber(14)
  set episodeFlags($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasEpisodeFlags() => $_has(13);
  @$pb.TagNumber(14)
  void clearEpisodeFlags() => $_clearField(14);

  @$pb.TagNumber(15)
  $fixnum.Int64 get fetchType => $_getI64(14);
  @$pb.TagNumber(15)
  set fetchType($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasFetchType() => $_has(14);
  @$pb.TagNumber(15)
  void clearFetchType() => $_clearField(15);

  @$pb.TagNumber(16)
  $fixnum.Int64 get parentSource => $_getI64(15);
  @$pb.TagNumber(16)
  set parentSource($fixnum.Int64 value) => $_setInt64(15, value);
  @$pb.TagNumber(16)
  $core.bool hasParentSource() => $_has(15);
  @$pb.TagNumber(16)
  void clearParentSource() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.String get parentUrl => $_getSZ(16);
  @$pb.TagNumber(17)
  set parentUrl($core.String value) => $_setString(16, value);
  @$pb.TagNumber(17)
  $core.bool hasParentUrl() => $_has(16);
  @$pb.TagNumber(17)
  void clearParentUrl() => $_clearField(17);

  @$pb.TagNumber(18)
  $fixnum.Int64 get seasonFlags => $_getI64(17);
  @$pb.TagNumber(18)
  set seasonFlags($fixnum.Int64 value) => $_setInt64(17, value);
  @$pb.TagNumber(18)
  $core.bool hasSeasonFlags() => $_has(17);
  @$pb.TagNumber(18)
  void clearSeasonFlags() => $_clearField(18);

  @$pb.TagNumber(19)
  $core.double get seasonNumber => $_getN(18);
  @$pb.TagNumber(19)
  set seasonNumber($core.double value) => $_setDouble(18, value);
  @$pb.TagNumber(19)
  $core.bool hasSeasonNumber() => $_has(18);
  @$pb.TagNumber(19)
  void clearSeasonNumber() => $_clearField(19);

  @$pb.TagNumber(20)
  $fixnum.Int64 get seasonSourceOrder => $_getI64(19);
  @$pb.TagNumber(20)
  set seasonSourceOrder($fixnum.Int64 value) => $_setInt64(19, value);
  @$pb.TagNumber(20)
  $core.bool hasSeasonSourceOrder() => $_has(19);
  @$pb.TagNumber(20)
  void clearSeasonSourceOrder() => $_clearField(20);

  @$pb.TagNumber(21)
  $fixnum.Int64 get updatedAt => $_getI64(20);
  @$pb.TagNumber(21)
  set updatedAt($fixnum.Int64 value) => $_setInt64(20, value);
  @$pb.TagNumber(21)
  $core.bool hasUpdatedAt() => $_has(20);
  @$pb.TagNumber(21)
  void clearUpdatedAt() => $_clearField(21);
}

class DriveEpisodeOp extends $pb.GeneratedMessage {
  factory DriveEpisodeOp({
    $fixnum.Int64? animeSource,
    $core.String? animeUrl,
    $core.String? url,
    $core.String? name,
    $core.String? scanlator,
    $core.bool? seen,
    $core.bool? bookmark,
    $core.bool? fillermark,
    $fixnum.Int64? lastSecondSeen,
    $fixnum.Int64? totalSeconds,
    $core.double? episodeNumber,
    $fixnum.Int64? sourceOrder,
    $fixnum.Int64? dateFetch,
    $fixnum.Int64? dateUpload,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (animeSource != null) result.animeSource = animeSource;
    if (animeUrl != null) result.animeUrl = animeUrl;
    if (url != null) result.url = url;
    if (name != null) result.name = name;
    if (scanlator != null) result.scanlator = scanlator;
    if (seen != null) result.seen = seen;
    if (bookmark != null) result.bookmark = bookmark;
    if (fillermark != null) result.fillermark = fillermark;
    if (lastSecondSeen != null) result.lastSecondSeen = lastSecondSeen;
    if (totalSeconds != null) result.totalSeconds = totalSeconds;
    if (episodeNumber != null) result.episodeNumber = episodeNumber;
    if (sourceOrder != null) result.sourceOrder = sourceOrder;
    if (dateFetch != null) result.dateFetch = dateFetch;
    if (dateUpload != null) result.dateUpload = dateUpload;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveEpisodeOp._();

  factory DriveEpisodeOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveEpisodeOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveEpisodeOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'animeSource', $pb.PbFieldType.Q6,
        protoName: 'animeSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'animeUrl', protoName: 'animeUrl')
    ..aQS(3, _omitFieldNames ? '' : 'url')
    ..aOS(4, _omitFieldNames ? '' : 'name')
    ..aOS(5, _omitFieldNames ? '' : 'scanlator')
    ..aOB(6, _omitFieldNames ? '' : 'seen')
    ..aOB(7, _omitFieldNames ? '' : 'bookmark')
    ..aOB(8, _omitFieldNames ? '' : 'fillermark')
    ..aInt64(9, _omitFieldNames ? '' : 'lastSecondSeen',
        protoName: 'lastSecondSeen')
    ..aInt64(10, _omitFieldNames ? '' : 'totalSeconds',
        protoName: 'totalSeconds')
    ..aD(11, _omitFieldNames ? '' : 'episodeNumber',
        protoName: 'episodeNumber',
        fieldType: $pb.PbFieldType.OF,
        defaultOrMaker: -1.0)
    ..aInt64(12, _omitFieldNames ? '' : 'sourceOrder', protoName: 'sourceOrder')
    ..aInt64(13, _omitFieldNames ? '' : 'dateFetch', protoName: 'dateFetch')
    ..aInt64(14, _omitFieldNames ? '' : 'dateUpload', protoName: 'dateUpload')
    ..aInt64(15, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveEpisodeOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveEpisodeOp copyWith(void Function(DriveEpisodeOp) updates) =>
      super.copyWith((message) => updates(message as DriveEpisodeOp))
          as DriveEpisodeOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveEpisodeOp create() => DriveEpisodeOp._();
  @$core.override
  DriveEpisodeOp createEmptyInstance() => create();
  static $pb.PbList<DriveEpisodeOp> createRepeated() =>
      $pb.PbList<DriveEpisodeOp>();
  @$core.pragma('dart2js:noInline')
  static DriveEpisodeOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveEpisodeOp>(create);
  static DriveEpisodeOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get animeSource => $_getI64(0);
  @$pb.TagNumber(1)
  set animeSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasAnimeSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearAnimeSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get animeUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set animeUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAnimeUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearAnimeUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get url => $_getSZ(2);
  @$pb.TagNumber(3)
  set url($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get name => $_getSZ(3);
  @$pb.TagNumber(4)
  set name($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasName() => $_has(3);
  @$pb.TagNumber(4)
  void clearName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get scanlator => $_getSZ(4);
  @$pb.TagNumber(5)
  set scanlator($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasScanlator() => $_has(4);
  @$pb.TagNumber(5)
  void clearScanlator() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get seen => $_getBF(5);
  @$pb.TagNumber(6)
  set seen($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSeen() => $_has(5);
  @$pb.TagNumber(6)
  void clearSeen() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get bookmark => $_getBF(6);
  @$pb.TagNumber(7)
  set bookmark($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasBookmark() => $_has(6);
  @$pb.TagNumber(7)
  void clearBookmark() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.bool get fillermark => $_getBF(7);
  @$pb.TagNumber(8)
  set fillermark($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasFillermark() => $_has(7);
  @$pb.TagNumber(8)
  void clearFillermark() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get lastSecondSeen => $_getI64(8);
  @$pb.TagNumber(9)
  set lastSecondSeen($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasLastSecondSeen() => $_has(8);
  @$pb.TagNumber(9)
  void clearLastSecondSeen() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get totalSeconds => $_getI64(9);
  @$pb.TagNumber(10)
  set totalSeconds($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasTotalSeconds() => $_has(9);
  @$pb.TagNumber(10)
  void clearTotalSeconds() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.double get episodeNumber => $_getN(10);
  @$pb.TagNumber(11)
  set episodeNumber($core.double value) => $_setFloat(10, value);
  @$pb.TagNumber(11)
  $core.bool hasEpisodeNumber() => $_has(10);
  @$pb.TagNumber(11)
  void clearEpisodeNumber() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get sourceOrder => $_getI64(11);
  @$pb.TagNumber(12)
  set sourceOrder($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSourceOrder() => $_has(11);
  @$pb.TagNumber(12)
  void clearSourceOrder() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get dateFetch => $_getI64(12);
  @$pb.TagNumber(13)
  set dateFetch($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasDateFetch() => $_has(12);
  @$pb.TagNumber(13)
  void clearDateFetch() => $_clearField(13);

  @$pb.TagNumber(14)
  $fixnum.Int64 get dateUpload => $_getI64(13);
  @$pb.TagNumber(14)
  set dateUpload($fixnum.Int64 value) => $_setInt64(13, value);
  @$pb.TagNumber(14)
  $core.bool hasDateUpload() => $_has(13);
  @$pb.TagNumber(14)
  void clearDateUpload() => $_clearField(14);

  @$pb.TagNumber(15)
  $fixnum.Int64 get updatedAt => $_getI64(14);
  @$pb.TagNumber(15)
  set updatedAt($fixnum.Int64 value) => $_setInt64(14, value);
  @$pb.TagNumber(15)
  $core.bool hasUpdatedAt() => $_has(14);
  @$pb.TagNumber(15)
  void clearUpdatedAt() => $_clearField(15);
}

class DriveNovelOp extends $pb.GeneratedMessage {
  factory DriveNovelOp({
    $fixnum.Int64? source,
    $core.String? url,
    $core.String? title,
    $core.String? author,
    $core.String? description,
    $core.String? thumbnailUrl,
    $core.bool? favorite,
    $fixnum.Int64? favoriteUpdatedAt,
    $core.String? notes,
    $fixnum.Int64? chapterSortMode,
    $core.bool? chapterSortDescending,
    $core.bool? isLocal,
    $fixnum.Int64? updatedAt,
    $core.String? localFolder,
    $core.String? lang,
    $core.String? artist,
    $core.String? genre,
    $fixnum.Int64? status,
    $fixnum.Int64? dateAdded,
    $fixnum.Int64? totalChapters,
  }) {
    final result = create();
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (title != null) result.title = title;
    if (author != null) result.author = author;
    if (description != null) result.description = description;
    if (thumbnailUrl != null) result.thumbnailUrl = thumbnailUrl;
    if (favorite != null) result.favorite = favorite;
    if (favoriteUpdatedAt != null) result.favoriteUpdatedAt = favoriteUpdatedAt;
    if (notes != null) result.notes = notes;
    if (chapterSortMode != null) result.chapterSortMode = chapterSortMode;
    if (chapterSortDescending != null)
      result.chapterSortDescending = chapterSortDescending;
    if (isLocal != null) result.isLocal = isLocal;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (localFolder != null) result.localFolder = localFolder;
    if (lang != null) result.lang = lang;
    if (artist != null) result.artist = artist;
    if (genre != null) result.genre = genre;
    if (status != null) result.status = status;
    if (dateAdded != null) result.dateAdded = dateAdded;
    if (totalChapters != null) result.totalChapters = totalChapters;
    return result;
  }

  DriveNovelOp._();

  factory DriveNovelOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveNovelOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveNovelOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'url')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aOS(4, _omitFieldNames ? '' : 'author')
    ..aOS(5, _omitFieldNames ? '' : 'description')
    ..aOS(6, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
    ..aOB(7, _omitFieldNames ? '' : 'favorite')
    ..aInt64(8, _omitFieldNames ? '' : 'favoriteUpdatedAt',
        protoName: 'favoriteUpdatedAt')
    ..aOS(9, _omitFieldNames ? '' : 'notes')
    ..aInt64(10, _omitFieldNames ? '' : 'chapterSortMode',
        protoName: 'chapterSortMode')
    ..aOB(11, _omitFieldNames ? '' : 'chapterSortDescending',
        protoName: 'chapterSortDescending')
    ..aOB(12, _omitFieldNames ? '' : 'isLocal', protoName: 'isLocal')
    ..aInt64(13, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOS(14, _omitFieldNames ? '' : 'localFolder', protoName: 'localFolder')
    ..aOS(15, _omitFieldNames ? '' : 'lang')
    ..aOS(16, _omitFieldNames ? '' : 'artist')
    ..aOS(17, _omitFieldNames ? '' : 'genre')
    ..aInt64(18, _omitFieldNames ? '' : 'status')
    ..aInt64(19, _omitFieldNames ? '' : 'dateAdded', protoName: 'dateAdded')
    ..aInt64(20, _omitFieldNames ? '' : 'totalChapters',
        protoName: 'totalChapters');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelOp copyWith(void Function(DriveNovelOp) updates) =>
      super.copyWith((message) => updates(message as DriveNovelOp))
          as DriveNovelOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveNovelOp create() => DriveNovelOp._();
  @$core.override
  DriveNovelOp createEmptyInstance() => create();
  static $pb.PbList<DriveNovelOp> createRepeated() =>
      $pb.PbList<DriveNovelOp>();
  @$core.pragma('dart2js:noInline')
  static DriveNovelOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveNovelOp>(create);
  static DriveNovelOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get source => $_getI64(0);
  @$pb.TagNumber(1)
  set source($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get url => $_getSZ(1);
  @$pb.TagNumber(2)
  set url($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get author => $_getSZ(3);
  @$pb.TagNumber(4)
  set author($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAuthor() => $_has(3);
  @$pb.TagNumber(4)
  void clearAuthor() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get description => $_getSZ(4);
  @$pb.TagNumber(5)
  set description($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDescription() => $_has(4);
  @$pb.TagNumber(5)
  void clearDescription() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get thumbnailUrl => $_getSZ(5);
  @$pb.TagNumber(6)
  set thumbnailUrl($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasThumbnailUrl() => $_has(5);
  @$pb.TagNumber(6)
  void clearThumbnailUrl() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get favorite => $_getBF(6);
  @$pb.TagNumber(7)
  set favorite($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasFavorite() => $_has(6);
  @$pb.TagNumber(7)
  void clearFavorite() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get favoriteUpdatedAt => $_getI64(7);
  @$pb.TagNumber(8)
  set favoriteUpdatedAt($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasFavoriteUpdatedAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearFavoriteUpdatedAt() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get notes => $_getSZ(8);
  @$pb.TagNumber(9)
  set notes($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasNotes() => $_has(8);
  @$pb.TagNumber(9)
  void clearNotes() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get chapterSortMode => $_getI64(9);
  @$pb.TagNumber(10)
  set chapterSortMode($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasChapterSortMode() => $_has(9);
  @$pb.TagNumber(10)
  void clearChapterSortMode() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.bool get chapterSortDescending => $_getBF(10);
  @$pb.TagNumber(11)
  set chapterSortDescending($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasChapterSortDescending() => $_has(10);
  @$pb.TagNumber(11)
  void clearChapterSortDescending() => $_clearField(11);

  @$pb.TagNumber(12)
  $core.bool get isLocal => $_getBF(11);
  @$pb.TagNumber(12)
  set isLocal($core.bool value) => $_setBool(11, value);
  @$pb.TagNumber(12)
  $core.bool hasIsLocal() => $_has(11);
  @$pb.TagNumber(12)
  void clearIsLocal() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get updatedAt => $_getI64(12);
  @$pb.TagNumber(13)
  set updatedAt($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasUpdatedAt() => $_has(12);
  @$pb.TagNumber(13)
  void clearUpdatedAt() => $_clearField(13);

  @$pb.TagNumber(14)
  $core.String get localFolder => $_getSZ(13);
  @$pb.TagNumber(14)
  set localFolder($core.String value) => $_setString(13, value);
  @$pb.TagNumber(14)
  $core.bool hasLocalFolder() => $_has(13);
  @$pb.TagNumber(14)
  void clearLocalFolder() => $_clearField(14);

  @$pb.TagNumber(15)
  $core.String get lang => $_getSZ(14);
  @$pb.TagNumber(15)
  set lang($core.String value) => $_setString(14, value);
  @$pb.TagNumber(15)
  $core.bool hasLang() => $_has(14);
  @$pb.TagNumber(15)
  void clearLang() => $_clearField(15);

  @$pb.TagNumber(16)
  $core.String get artist => $_getSZ(15);
  @$pb.TagNumber(16)
  set artist($core.String value) => $_setString(15, value);
  @$pb.TagNumber(16)
  $core.bool hasArtist() => $_has(15);
  @$pb.TagNumber(16)
  void clearArtist() => $_clearField(16);

  @$pb.TagNumber(17)
  $core.String get genre => $_getSZ(16);
  @$pb.TagNumber(17)
  set genre($core.String value) => $_setString(16, value);
  @$pb.TagNumber(17)
  $core.bool hasGenre() => $_has(16);
  @$pb.TagNumber(17)
  void clearGenre() => $_clearField(17);

  @$pb.TagNumber(18)
  $fixnum.Int64 get status => $_getI64(17);
  @$pb.TagNumber(18)
  set status($fixnum.Int64 value) => $_setInt64(17, value);
  @$pb.TagNumber(18)
  $core.bool hasStatus() => $_has(17);
  @$pb.TagNumber(18)
  void clearStatus() => $_clearField(18);

  @$pb.TagNumber(19)
  $fixnum.Int64 get dateAdded => $_getI64(18);
  @$pb.TagNumber(19)
  set dateAdded($fixnum.Int64 value) => $_setInt64(18, value);
  @$pb.TagNumber(19)
  $core.bool hasDateAdded() => $_has(18);
  @$pb.TagNumber(19)
  void clearDateAdded() => $_clearField(19);

  @$pb.TagNumber(20)
  $fixnum.Int64 get totalChapters => $_getI64(19);
  @$pb.TagNumber(20)
  set totalChapters($fixnum.Int64 value) => $_setInt64(19, value);
  @$pb.TagNumber(20)
  $core.bool hasTotalChapters() => $_has(19);
  @$pb.TagNumber(20)
  void clearTotalChapters() => $_clearField(20);
}

class DriveNovelChapterOp extends $pb.GeneratedMessage {
  factory DriveNovelChapterOp({
    $fixnum.Int64? novelSource,
    $core.String? novelUrl,
    $core.String? url,
    $core.String? name,
    $core.bool? read,
    $core.bool? bookmark,
    $fixnum.Int64? lastPageRead,
    $core.double? progress,
    $core.double? chapterNumber,
    $fixnum.Int64? sourceOrder,
    $fixnum.Int64? updatedAt,
    $fixnum.Int64? spineIndex,
    $fixnum.Int64? totalCharacters,
  }) {
    final result = create();
    if (novelSource != null) result.novelSource = novelSource;
    if (novelUrl != null) result.novelUrl = novelUrl;
    if (url != null) result.url = url;
    if (name != null) result.name = name;
    if (read != null) result.read = read;
    if (bookmark != null) result.bookmark = bookmark;
    if (lastPageRead != null) result.lastPageRead = lastPageRead;
    if (progress != null) result.progress = progress;
    if (chapterNumber != null) result.chapterNumber = chapterNumber;
    if (sourceOrder != null) result.sourceOrder = sourceOrder;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (spineIndex != null) result.spineIndex = spineIndex;
    if (totalCharacters != null) result.totalCharacters = totalCharacters;
    return result;
  }

  DriveNovelChapterOp._();

  factory DriveNovelChapterOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveNovelChapterOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveNovelChapterOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'novelSource', $pb.PbFieldType.Q6,
        protoName: 'novelSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'novelUrl', protoName: 'novelUrl')
    ..aQS(3, _omitFieldNames ? '' : 'url')
    ..aOS(4, _omitFieldNames ? '' : 'name')
    ..aOB(5, _omitFieldNames ? '' : 'read')
    ..aOB(6, _omitFieldNames ? '' : 'bookmark')
    ..aInt64(7, _omitFieldNames ? '' : 'lastPageRead',
        protoName: 'lastPageRead')
    ..aD(8, _omitFieldNames ? '' : 'progress')
    ..aD(9, _omitFieldNames ? '' : 'chapterNumber',
        protoName: 'chapterNumber',
        fieldType: $pb.PbFieldType.OF,
        defaultOrMaker: -1.0)
    ..aInt64(10, _omitFieldNames ? '' : 'sourceOrder', protoName: 'sourceOrder')
    ..aInt64(11, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aInt64(12, _omitFieldNames ? '' : 'spineIndex', protoName: 'spineIndex')
    ..aInt64(13, _omitFieldNames ? '' : 'totalCharacters',
        protoName: 'totalCharacters');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelChapterOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelChapterOp copyWith(void Function(DriveNovelChapterOp) updates) =>
      super.copyWith((message) => updates(message as DriveNovelChapterOp))
          as DriveNovelChapterOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveNovelChapterOp create() => DriveNovelChapterOp._();
  @$core.override
  DriveNovelChapterOp createEmptyInstance() => create();
  static $pb.PbList<DriveNovelChapterOp> createRepeated() =>
      $pb.PbList<DriveNovelChapterOp>();
  @$core.pragma('dart2js:noInline')
  static DriveNovelChapterOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveNovelChapterOp>(create);
  static DriveNovelChapterOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get novelSource => $_getI64(0);
  @$pb.TagNumber(1)
  set novelSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNovelSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearNovelSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get novelUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set novelUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNovelUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearNovelUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get url => $_getSZ(2);
  @$pb.TagNumber(3)
  set url($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get name => $_getSZ(3);
  @$pb.TagNumber(4)
  set name($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasName() => $_has(3);
  @$pb.TagNumber(4)
  void clearName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get read => $_getBF(4);
  @$pb.TagNumber(5)
  set read($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasRead() => $_has(4);
  @$pb.TagNumber(5)
  void clearRead() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get bookmark => $_getBF(5);
  @$pb.TagNumber(6)
  set bookmark($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasBookmark() => $_has(5);
  @$pb.TagNumber(6)
  void clearBookmark() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get lastPageRead => $_getI64(6);
  @$pb.TagNumber(7)
  set lastPageRead($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasLastPageRead() => $_has(6);
  @$pb.TagNumber(7)
  void clearLastPageRead() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.double get progress => $_getN(7);
  @$pb.TagNumber(8)
  set progress($core.double value) => $_setDouble(7, value);
  @$pb.TagNumber(8)
  $core.bool hasProgress() => $_has(7);
  @$pb.TagNumber(8)
  void clearProgress() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.double get chapterNumber => $_getN(8);
  @$pb.TagNumber(9)
  set chapterNumber($core.double value) => $_setFloat(8, value);
  @$pb.TagNumber(9)
  $core.bool hasChapterNumber() => $_has(8);
  @$pb.TagNumber(9)
  void clearChapterNumber() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get sourceOrder => $_getI64(9);
  @$pb.TagNumber(10)
  set sourceOrder($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasSourceOrder() => $_has(9);
  @$pb.TagNumber(10)
  void clearSourceOrder() => $_clearField(10);

  @$pb.TagNumber(11)
  $fixnum.Int64 get updatedAt => $_getI64(10);
  @$pb.TagNumber(11)
  set updatedAt($fixnum.Int64 value) => $_setInt64(10, value);
  @$pb.TagNumber(11)
  $core.bool hasUpdatedAt() => $_has(10);
  @$pb.TagNumber(11)
  void clearUpdatedAt() => $_clearField(11);

  @$pb.TagNumber(12)
  $fixnum.Int64 get spineIndex => $_getI64(11);
  @$pb.TagNumber(12)
  set spineIndex($fixnum.Int64 value) => $_setInt64(11, value);
  @$pb.TagNumber(12)
  $core.bool hasSpineIndex() => $_has(11);
  @$pb.TagNumber(12)
  void clearSpineIndex() => $_clearField(12);

  @$pb.TagNumber(13)
  $fixnum.Int64 get totalCharacters => $_getI64(12);
  @$pb.TagNumber(13)
  set totalCharacters($fixnum.Int64 value) => $_setInt64(12, value);
  @$pb.TagNumber(13)
  $core.bool hasTotalCharacters() => $_has(12);
  @$pb.TagNumber(13)
  void clearTotalCharacters() => $_clearField(13);
}

class DriveNovelHighlightOp extends $pb.GeneratedMessage {
  factory DriveNovelHighlightOp({
    $fixnum.Int64? novelSource,
    $core.String? novelUrl,
    $core.String? chapterUrl,
    $fixnum.Int64? spine,
    $fixnum.Int64? begin,
    $fixnum.Int64? end,
    $core.String? text,
    $fixnum.Int64? color,
    $fixnum.Int64? createdAt,
    $fixnum.Int64? updatedAt,
    $core.bool? deleted,
  }) {
    final result = create();
    if (novelSource != null) result.novelSource = novelSource;
    if (novelUrl != null) result.novelUrl = novelUrl;
    if (chapterUrl != null) result.chapterUrl = chapterUrl;
    if (spine != null) result.spine = spine;
    if (begin != null) result.begin = begin;
    if (end != null) result.end = end;
    if (text != null) result.text = text;
    if (color != null) result.color = color;
    if (createdAt != null) result.createdAt = createdAt;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  DriveNovelHighlightOp._();

  factory DriveNovelHighlightOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveNovelHighlightOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveNovelHighlightOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'novelSource', $pb.PbFieldType.Q6,
        protoName: 'novelSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'novelUrl', protoName: 'novelUrl')
    ..aQS(3, _omitFieldNames ? '' : 'chapterUrl', protoName: 'chapterUrl')
    ..aInt64(4, _omitFieldNames ? '' : 'spine')
    ..aInt64(5, _omitFieldNames ? '' : 'begin')
    ..aInt64(6, _omitFieldNames ? '' : 'end')
    ..aOS(7, _omitFieldNames ? '' : 'text')
    ..a<$fixnum.Int64>(8, _omitFieldNames ? '' : 'color', $pb.PbFieldType.O6,
        defaultOrMaker: $pb.parseLongInt('-16733441'))
    ..aInt64(9, _omitFieldNames ? '' : 'createdAt', protoName: 'createdAt')
    ..aInt64(10, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOB(11, _omitFieldNames ? '' : 'deleted');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelHighlightOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelHighlightOp copyWith(
          void Function(DriveNovelHighlightOp) updates) =>
      super.copyWith((message) => updates(message as DriveNovelHighlightOp))
          as DriveNovelHighlightOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveNovelHighlightOp create() => DriveNovelHighlightOp._();
  @$core.override
  DriveNovelHighlightOp createEmptyInstance() => create();
  static $pb.PbList<DriveNovelHighlightOp> createRepeated() =>
      $pb.PbList<DriveNovelHighlightOp>();
  @$core.pragma('dart2js:noInline')
  static DriveNovelHighlightOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveNovelHighlightOp>(create);
  static DriveNovelHighlightOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get novelSource => $_getI64(0);
  @$pb.TagNumber(1)
  set novelSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNovelSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearNovelSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get novelUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set novelUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNovelUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearNovelUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get chapterUrl => $_getSZ(2);
  @$pb.TagNumber(3)
  set chapterUrl($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasChapterUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearChapterUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get spine => $_getI64(3);
  @$pb.TagNumber(4)
  set spine($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSpine() => $_has(3);
  @$pb.TagNumber(4)
  void clearSpine() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get begin => $_getI64(4);
  @$pb.TagNumber(5)
  set begin($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasBegin() => $_has(4);
  @$pb.TagNumber(5)
  void clearBegin() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get end => $_getI64(5);
  @$pb.TagNumber(6)
  set end($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEnd() => $_has(5);
  @$pb.TagNumber(6)
  void clearEnd() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get text => $_getSZ(6);
  @$pb.TagNumber(7)
  set text($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasText() => $_has(6);
  @$pb.TagNumber(7)
  void clearText() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get color => $_getI64(7);
  @$pb.TagNumber(8)
  set color($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasColor() => $_has(7);
  @$pb.TagNumber(8)
  void clearColor() => $_clearField(8);

  @$pb.TagNumber(9)
  $fixnum.Int64 get createdAt => $_getI64(8);
  @$pb.TagNumber(9)
  set createdAt($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasCreatedAt() => $_has(8);
  @$pb.TagNumber(9)
  void clearCreatedAt() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get updatedAt => $_getI64(9);
  @$pb.TagNumber(10)
  set updatedAt($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUpdatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearUpdatedAt() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.bool get deleted => $_getBF(10);
  @$pb.TagNumber(11)
  set deleted($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasDeleted() => $_has(10);
  @$pb.TagNumber(11)
  void clearDeleted() => $_clearField(11);
}

class DriveNovelStatOp extends $pb.GeneratedMessage {
  factory DriveNovelStatOp({
    $fixnum.Int64? novelSource,
    $core.String? novelUrl,
    $core.String? dateKey,
    $fixnum.Int64? charactersRead,
    $fixnum.Int64? readingTime,
    $core.bool? completedBook,
  }) {
    final result = create();
    if (novelSource != null) result.novelSource = novelSource;
    if (novelUrl != null) result.novelUrl = novelUrl;
    if (dateKey != null) result.dateKey = dateKey;
    if (charactersRead != null) result.charactersRead = charactersRead;
    if (readingTime != null) result.readingTime = readingTime;
    if (completedBook != null) result.completedBook = completedBook;
    return result;
  }

  DriveNovelStatOp._();

  factory DriveNovelStatOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveNovelStatOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveNovelStatOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'novelSource', $pb.PbFieldType.Q6,
        protoName: 'novelSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'novelUrl', protoName: 'novelUrl')
    ..aQS(3, _omitFieldNames ? '' : 'dateKey', protoName: 'dateKey')
    ..aInt64(4, _omitFieldNames ? '' : 'charactersRead',
        protoName: 'charactersRead')
    ..aInt64(5, _omitFieldNames ? '' : 'readingTime', protoName: 'readingTime')
    ..aOB(6, _omitFieldNames ? '' : 'completedBook',
        protoName: 'completedBook');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelStatOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveNovelStatOp copyWith(void Function(DriveNovelStatOp) updates) =>
      super.copyWith((message) => updates(message as DriveNovelStatOp))
          as DriveNovelStatOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveNovelStatOp create() => DriveNovelStatOp._();
  @$core.override
  DriveNovelStatOp createEmptyInstance() => create();
  static $pb.PbList<DriveNovelStatOp> createRepeated() =>
      $pb.PbList<DriveNovelStatOp>();
  @$core.pragma('dart2js:noInline')
  static DriveNovelStatOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveNovelStatOp>(create);
  static DriveNovelStatOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get novelSource => $_getI64(0);
  @$pb.TagNumber(1)
  set novelSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNovelSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearNovelSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get novelUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set novelUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNovelUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearNovelUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get dateKey => $_getSZ(2);
  @$pb.TagNumber(3)
  set dateKey($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDateKey() => $_has(2);
  @$pb.TagNumber(3)
  void clearDateKey() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get charactersRead => $_getI64(3);
  @$pb.TagNumber(4)
  set charactersRead($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasCharactersRead() => $_has(3);
  @$pb.TagNumber(4)
  void clearCharactersRead() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get readingTime => $_getI64(4);
  @$pb.TagNumber(5)
  set readingTime($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasReadingTime() => $_has(4);
  @$pb.TagNumber(5)
  void clearReadingTime() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get completedBook => $_getBF(5);
  @$pb.TagNumber(6)
  set completedBook($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasCompletedBook() => $_has(5);
  @$pb.TagNumber(6)
  void clearCompletedBook() => $_clearField(6);
}

class DriveMangaStatOp extends $pb.GeneratedMessage {
  factory DriveMangaStatOp({
    $core.String? dateKey,
    $core.int? charactersRead,
    $fixnum.Int64? readingTime,
    $fixnum.Int64? mangaId,
    $fixnum.Int64? mangaSource,
    $core.String? mangaUrl,
  }) {
    final result = create();
    if (dateKey != null) result.dateKey = dateKey;
    if (charactersRead != null) result.charactersRead = charactersRead;
    if (readingTime != null) result.readingTime = readingTime;
    if (mangaId != null) result.mangaId = mangaId;
    if (mangaSource != null) result.mangaSource = mangaSource;
    if (mangaUrl != null) result.mangaUrl = mangaUrl;
    return result;
  }

  DriveMangaStatOp._();

  factory DriveMangaStatOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveMangaStatOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveMangaStatOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'dateKey', protoName: 'dateKey')
    ..aI(2, _omitFieldNames ? '' : 'charactersRead',
        protoName: 'charactersRead')
    ..aInt64(3, _omitFieldNames ? '' : 'readingTime', protoName: 'readingTime')
    ..aInt64(4, _omitFieldNames ? '' : 'mangaId', protoName: 'mangaId')
    ..aInt64(5, _omitFieldNames ? '' : 'mangaSource', protoName: 'mangaSource')
    ..aOS(6, _omitFieldNames ? '' : 'mangaUrl', protoName: 'mangaUrl');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMangaStatOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMangaStatOp copyWith(void Function(DriveMangaStatOp) updates) =>
      super.copyWith((message) => updates(message as DriveMangaStatOp))
          as DriveMangaStatOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveMangaStatOp create() => DriveMangaStatOp._();
  @$core.override
  DriveMangaStatOp createEmptyInstance() => create();
  static $pb.PbList<DriveMangaStatOp> createRepeated() =>
      $pb.PbList<DriveMangaStatOp>();
  @$core.pragma('dart2js:noInline')
  static DriveMangaStatOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveMangaStatOp>(create);
  static DriveMangaStatOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get dateKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set dateKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDateKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearDateKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get charactersRead => $_getIZ(1);
  @$pb.TagNumber(2)
  set charactersRead($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasCharactersRead() => $_has(1);
  @$pb.TagNumber(2)
  void clearCharactersRead() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get readingTime => $_getI64(2);
  @$pb.TagNumber(3)
  set readingTime($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasReadingTime() => $_has(2);
  @$pb.TagNumber(3)
  void clearReadingTime() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get mangaId => $_getI64(3);
  @$pb.TagNumber(4)
  set mangaId($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasMangaId() => $_has(3);
  @$pb.TagNumber(4)
  void clearMangaId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get mangaSource => $_getI64(4);
  @$pb.TagNumber(5)
  set mangaSource($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasMangaSource() => $_has(4);
  @$pb.TagNumber(5)
  void clearMangaSource() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get mangaUrl => $_getSZ(5);
  @$pb.TagNumber(6)
  set mangaUrl($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasMangaUrl() => $_has(5);
  @$pb.TagNumber(6)
  void clearMangaUrl() => $_clearField(6);
}

class DriveAnkiStatOp extends $pb.GeneratedMessage {
  factory DriveAnkiStatOp({
    $core.String? dateKey,
    $core.int? mangaCards,
    $core.int? novelCards,
    $core.int? animeCards,
    $core.String? profileId,
    $core.String? titleId,
    $fixnum.Int64? titleSource,
    $core.String? titleUrl,
    $core.String? titleDomain,
  }) {
    final result = create();
    if (dateKey != null) result.dateKey = dateKey;
    if (mangaCards != null) result.mangaCards = mangaCards;
    if (novelCards != null) result.novelCards = novelCards;
    if (animeCards != null) result.animeCards = animeCards;
    if (profileId != null) result.profileId = profileId;
    if (titleId != null) result.titleId = titleId;
    if (titleSource != null) result.titleSource = titleSource;
    if (titleUrl != null) result.titleUrl = titleUrl;
    if (titleDomain != null) result.titleDomain = titleDomain;
    return result;
  }

  DriveAnkiStatOp._();

  factory DriveAnkiStatOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveAnkiStatOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveAnkiStatOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'dateKey', protoName: 'dateKey')
    ..aI(2, _omitFieldNames ? '' : 'mangaCards', protoName: 'mangaCards')
    ..aI(3, _omitFieldNames ? '' : 'novelCards', protoName: 'novelCards')
    ..aI(4, _omitFieldNames ? '' : 'animeCards', protoName: 'animeCards')
    ..aOS(5, _omitFieldNames ? '' : 'profileId', protoName: 'profileId')
    ..aOS(6, _omitFieldNames ? '' : 'titleId', protoName: 'titleId')
    ..aInt64(7, _omitFieldNames ? '' : 'titleSource', protoName: 'titleSource')
    ..aOS(8, _omitFieldNames ? '' : 'titleUrl', protoName: 'titleUrl')
    ..aOS(9, _omitFieldNames ? '' : 'titleDomain', protoName: 'titleDomain');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnkiStatOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnkiStatOp copyWith(void Function(DriveAnkiStatOp) updates) =>
      super.copyWith((message) => updates(message as DriveAnkiStatOp))
          as DriveAnkiStatOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveAnkiStatOp create() => DriveAnkiStatOp._();
  @$core.override
  DriveAnkiStatOp createEmptyInstance() => create();
  static $pb.PbList<DriveAnkiStatOp> createRepeated() =>
      $pb.PbList<DriveAnkiStatOp>();
  @$core.pragma('dart2js:noInline')
  static DriveAnkiStatOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveAnkiStatOp>(create);
  static DriveAnkiStatOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get dateKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set dateKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDateKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearDateKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get mangaCards => $_getIZ(1);
  @$pb.TagNumber(2)
  set mangaCards($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMangaCards() => $_has(1);
  @$pb.TagNumber(2)
  void clearMangaCards() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get novelCards => $_getIZ(2);
  @$pb.TagNumber(3)
  set novelCards($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNovelCards() => $_has(2);
  @$pb.TagNumber(3)
  void clearNovelCards() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get animeCards => $_getIZ(3);
  @$pb.TagNumber(4)
  set animeCards($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAnimeCards() => $_has(3);
  @$pb.TagNumber(4)
  void clearAnimeCards() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get profileId => $_getSZ(4);
  @$pb.TagNumber(5)
  set profileId($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasProfileId() => $_has(4);
  @$pb.TagNumber(5)
  void clearProfileId() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get titleId => $_getSZ(5);
  @$pb.TagNumber(6)
  set titleId($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasTitleId() => $_has(5);
  @$pb.TagNumber(6)
  void clearTitleId() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get titleSource => $_getI64(6);
  @$pb.TagNumber(7)
  set titleSource($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasTitleSource() => $_has(6);
  @$pb.TagNumber(7)
  void clearTitleSource() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get titleUrl => $_getSZ(7);
  @$pb.TagNumber(8)
  set titleUrl($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasTitleUrl() => $_has(7);
  @$pb.TagNumber(8)
  void clearTitleUrl() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.String get titleDomain => $_getSZ(8);
  @$pb.TagNumber(9)
  set titleDomain($core.String value) => $_setString(8, value);
  @$pb.TagNumber(9)
  $core.bool hasTitleDomain() => $_has(8);
  @$pb.TagNumber(9)
  void clearTitleDomain() => $_clearField(9);
}

class DriveAnimeStatOp extends $pb.GeneratedMessage {
  factory DriveAnimeStatOp({
    $core.String? dateKey,
    $fixnum.Int64? watchTime,
    $fixnum.Int64? animeId,
    $fixnum.Int64? animeSource,
    $core.String? animeUrl,
  }) {
    final result = create();
    if (dateKey != null) result.dateKey = dateKey;
    if (watchTime != null) result.watchTime = watchTime;
    if (animeId != null) result.animeId = animeId;
    if (animeSource != null) result.animeSource = animeSource;
    if (animeUrl != null) result.animeUrl = animeUrl;
    return result;
  }

  DriveAnimeStatOp._();

  factory DriveAnimeStatOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveAnimeStatOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveAnimeStatOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'dateKey', protoName: 'dateKey')
    ..aInt64(2, _omitFieldNames ? '' : 'watchTime', protoName: 'watchTime')
    ..aInt64(3, _omitFieldNames ? '' : 'animeId', protoName: 'animeId')
    ..aInt64(4, _omitFieldNames ? '' : 'animeSource', protoName: 'animeSource')
    ..aOS(5, _omitFieldNames ? '' : 'animeUrl', protoName: 'animeUrl');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnimeStatOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnimeStatOp copyWith(void Function(DriveAnimeStatOp) updates) =>
      super.copyWith((message) => updates(message as DriveAnimeStatOp))
          as DriveAnimeStatOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveAnimeStatOp create() => DriveAnimeStatOp._();
  @$core.override
  DriveAnimeStatOp createEmptyInstance() => create();
  static $pb.PbList<DriveAnimeStatOp> createRepeated() =>
      $pb.PbList<DriveAnimeStatOp>();
  @$core.pragma('dart2js:noInline')
  static DriveAnimeStatOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveAnimeStatOp>(create);
  static DriveAnimeStatOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get dateKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set dateKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDateKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearDateKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get watchTime => $_getI64(1);
  @$pb.TagNumber(2)
  set watchTime($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasWatchTime() => $_has(1);
  @$pb.TagNumber(2)
  void clearWatchTime() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get animeId => $_getI64(2);
  @$pb.TagNumber(3)
  set animeId($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasAnimeId() => $_has(2);
  @$pb.TagNumber(3)
  void clearAnimeId() => $_clearField(3);

  @$pb.TagNumber(4)
  $fixnum.Int64 get animeSource => $_getI64(3);
  @$pb.TagNumber(4)
  set animeSource($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAnimeSource() => $_has(3);
  @$pb.TagNumber(4)
  void clearAnimeSource() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get animeUrl => $_getSZ(4);
  @$pb.TagNumber(5)
  set animeUrl($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasAnimeUrl() => $_has(4);
  @$pb.TagNumber(5)
  void clearAnimeUrl() => $_clearField(5);
}

class DriveAnkiProfilesOp extends $pb.GeneratedMessage {
  factory DriveAnkiProfilesOp({
    $core.String? profilesJson,
    $core.String? activeProfileId,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (profilesJson != null) result.profilesJson = profilesJson;
    if (activeProfileId != null) result.activeProfileId = activeProfileId;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveAnkiProfilesOp._();

  factory DriveAnkiProfilesOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveAnkiProfilesOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveAnkiProfilesOp',
      createEmptyInstance: create)
    ..a<$core.String>(
        1, _omitFieldNames ? '' : 'profilesJson', $pb.PbFieldType.OS,
        protoName: 'profilesJson', defaultOrMaker: '[]')
    ..aOS(2, _omitFieldNames ? '' : 'activeProfileId',
        protoName: 'activeProfileId')
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnkiProfilesOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveAnkiProfilesOp copyWith(void Function(DriveAnkiProfilesOp) updates) =>
      super.copyWith((message) => updates(message as DriveAnkiProfilesOp))
          as DriveAnkiProfilesOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveAnkiProfilesOp create() => DriveAnkiProfilesOp._();
  @$core.override
  DriveAnkiProfilesOp createEmptyInstance() => create();
  static $pb.PbList<DriveAnkiProfilesOp> createRepeated() =>
      $pb.PbList<DriveAnkiProfilesOp>();
  @$core.pragma('dart2js:noInline')
  static DriveAnkiProfilesOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveAnkiProfilesOp>(create);
  static DriveAnkiProfilesOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get profilesJson => $_getS(0, '[]');
  @$pb.TagNumber(1)
  set profilesJson($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProfilesJson() => $_has(0);
  @$pb.TagNumber(1)
  void clearProfilesJson() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get activeProfileId => $_getSZ(1);
  @$pb.TagNumber(2)
  set activeProfileId($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasActiveProfileId() => $_has(1);
  @$pb.TagNumber(2)
  void clearActiveProfileId() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAt => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAt($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAt() => $_clearField(3);
}

class DriveProfileOverrideOp extends $pb.GeneratedMessage {
  factory DriveProfileOverrideOp({
    $core.String? kind,
    $fixnum.Int64? source,
    $core.String? url,
    $core.String? profileId,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (source != null) result.source = source;
    if (url != null) result.url = url;
    if (profileId != null) result.profileId = profileId;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveProfileOverrideOp._();

  factory DriveProfileOverrideOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveProfileOverrideOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveProfileOverrideOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'kind')
    ..aInt64(2, _omitFieldNames ? '' : 'source')
    ..aOS(3, _omitFieldNames ? '' : 'url')
    ..aOS(4, _omitFieldNames ? '' : 'profileId', protoName: 'profileId')
    ..aInt64(5, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveProfileOverrideOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveProfileOverrideOp copyWith(
          void Function(DriveProfileOverrideOp) updates) =>
      super.copyWith((message) => updates(message as DriveProfileOverrideOp))
          as DriveProfileOverrideOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveProfileOverrideOp create() => DriveProfileOverrideOp._();
  @$core.override
  DriveProfileOverrideOp createEmptyInstance() => create();
  static $pb.PbList<DriveProfileOverrideOp> createRepeated() =>
      $pb.PbList<DriveProfileOverrideOp>();
  @$core.pragma('dart2js:noInline')
  static DriveProfileOverrideOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveProfileOverrideOp>(create);
  static DriveProfileOverrideOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get kind => $_getSZ(0);
  @$pb.TagNumber(1)
  set kind($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get source => $_getI64(1);
  @$pb.TagNumber(2)
  set source($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSource() => $_has(1);
  @$pb.TagNumber(2)
  void clearSource() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get url => $_getSZ(2);
  @$pb.TagNumber(3)
  set url($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUrl() => $_has(2);
  @$pb.TagNumber(3)
  void clearUrl() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get profileId => $_getSZ(3);
  @$pb.TagNumber(4)
  set profileId($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasProfileId() => $_has(3);
  @$pb.TagNumber(4)
  void clearProfileId() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get updatedAt => $_getI64(4);
  @$pb.TagNumber(5)
  set updatedAt($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasUpdatedAt() => $_has(4);
  @$pb.TagNumber(5)
  void clearUpdatedAt() => $_clearField(5);
}

class DrivePreferenceOp extends $pb.GeneratedMessage {
  factory DrivePreferenceOp({
    $core.String? key,
    $core.String? type,
    $core.String? value,
    $core.Iterable<$core.String>? stringSet,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (type != null) result.type = type;
    if (value != null) result.value = value;
    if (stringSet != null) result.stringSet.addAll(stringSet);
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DrivePreferenceOp._();

  factory DrivePreferenceOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DrivePreferenceOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DrivePreferenceOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'key')
    ..aOS(2, _omitFieldNames ? '' : 'type')
    ..aOS(3, _omitFieldNames ? '' : 'value')
    ..pPS(4, _omitFieldNames ? '' : 'stringSet', protoName: 'stringSet')
    ..aOB(5, _omitFieldNames ? '' : 'deleted')
    ..aInt64(6, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DrivePreferenceOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DrivePreferenceOp copyWith(void Function(DrivePreferenceOp) updates) =>
      super.copyWith((message) => updates(message as DrivePreferenceOp))
          as DrivePreferenceOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DrivePreferenceOp create() => DrivePreferenceOp._();
  @$core.override
  DrivePreferenceOp createEmptyInstance() => create();
  static $pb.PbList<DrivePreferenceOp> createRepeated() =>
      $pb.PbList<DrivePreferenceOp>();
  @$core.pragma('dart2js:noInline')
  static DrivePreferenceOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DrivePreferenceOp>(create);
  static DrivePreferenceOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get key => $_getSZ(0);
  @$pb.TagNumber(1)
  set key($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get type => $_getSZ(1);
  @$pb.TagNumber(2)
  set type($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasType() => $_has(1);
  @$pb.TagNumber(2)
  void clearType() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get value => $_getSZ(2);
  @$pb.TagNumber(3)
  set value($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasValue() => $_has(2);
  @$pb.TagNumber(3)
  void clearValue() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<$core.String> get stringSet => $_getList(3);

  @$pb.TagNumber(5)
  $core.bool get deleted => $_getBF(4);
  @$pb.TagNumber(5)
  set deleted($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDeleted() => $_has(4);
  @$pb.TagNumber(5)
  void clearDeleted() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get updatedAt => $_getI64(5);
  @$pb.TagNumber(6)
  set updatedAt($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasUpdatedAt() => $_has(5);
  @$pb.TagNumber(6)
  void clearUpdatedAt() => $_clearField(6);
}

class DriveSourcePreferencesOp extends $pb.GeneratedMessage {
  factory DriveSourcePreferencesOp({
    $core.String? sourceKey,
    $core.Iterable<DrivePreferenceOp>? prefs,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (sourceKey != null) result.sourceKey = sourceKey;
    if (prefs != null) result.prefs.addAll(prefs);
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveSourcePreferencesOp._();

  factory DriveSourcePreferencesOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveSourcePreferencesOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveSourcePreferencesOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'sourceKey', protoName: 'sourceKey')
    ..pPM<DrivePreferenceOp>(2, _omitFieldNames ? '' : 'prefs',
        subBuilder: DrivePreferenceOp.create)
    ..aInt64(3, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSourcePreferencesOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSourcePreferencesOp copyWith(
          void Function(DriveSourcePreferencesOp) updates) =>
      super.copyWith((message) => updates(message as DriveSourcePreferencesOp))
          as DriveSourcePreferencesOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveSourcePreferencesOp create() => DriveSourcePreferencesOp._();
  @$core.override
  DriveSourcePreferencesOp createEmptyInstance() => create();
  static $pb.PbList<DriveSourcePreferencesOp> createRepeated() =>
      $pb.PbList<DriveSourcePreferencesOp>();
  @$core.pragma('dart2js:noInline')
  static DriveSourcePreferencesOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveSourcePreferencesOp>(create);
  static DriveSourcePreferencesOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get sourceKey => $_getSZ(0);
  @$pb.TagNumber(1)
  set sourceKey($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSourceKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearSourceKey() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<DrivePreferenceOp> get prefs => $_getList(1);

  @$pb.TagNumber(3)
  $fixnum.Int64 get updatedAt => $_getI64(2);
  @$pb.TagNumber(3)
  set updatedAt($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUpdatedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearUpdatedAt() => $_clearField(3);
}

class DriveExtensionStoreOp extends $pb.GeneratedMessage {
  factory DriveExtensionStoreOp({
    $core.String? indexUrl,
    $core.String? name,
    $core.String? badgeLabel,
    $core.String? signingKey,
    $core.String? contactWebsite,
    $core.String? contactDiscord,
    $core.bool? isLegacy,
    $core.String? extensionListUrl,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (indexUrl != null) result.indexUrl = indexUrl;
    if (name != null) result.name = name;
    if (badgeLabel != null) result.badgeLabel = badgeLabel;
    if (signingKey != null) result.signingKey = signingKey;
    if (contactWebsite != null) result.contactWebsite = contactWebsite;
    if (contactDiscord != null) result.contactDiscord = contactDiscord;
    if (isLegacy != null) result.isLegacy = isLegacy;
    if (extensionListUrl != null) result.extensionListUrl = extensionListUrl;
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveExtensionStoreOp._();

  factory DriveExtensionStoreOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveExtensionStoreOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveExtensionStoreOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'indexUrl', protoName: 'indexUrl')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'badgeLabel', protoName: 'badgeLabel')
    ..aOS(4, _omitFieldNames ? '' : 'signingKey', protoName: 'signingKey')
    ..aOS(5, _omitFieldNames ? '' : 'contactWebsite',
        protoName: 'contactWebsite')
    ..aOS(6, _omitFieldNames ? '' : 'contactDiscord',
        protoName: 'contactDiscord')
    ..aOB(7, _omitFieldNames ? '' : 'isLegacy', protoName: 'isLegacy')
    ..aOS(8, _omitFieldNames ? '' : 'extensionListUrl',
        protoName: 'extensionListUrl')
    ..aOB(9, _omitFieldNames ? '' : 'deleted')
    ..aInt64(10, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExtensionStoreOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExtensionStoreOp copyWith(
          void Function(DriveExtensionStoreOp) updates) =>
      super.copyWith((message) => updates(message as DriveExtensionStoreOp))
          as DriveExtensionStoreOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveExtensionStoreOp create() => DriveExtensionStoreOp._();
  @$core.override
  DriveExtensionStoreOp createEmptyInstance() => create();
  static $pb.PbList<DriveExtensionStoreOp> createRepeated() =>
      $pb.PbList<DriveExtensionStoreOp>();
  @$core.pragma('dart2js:noInline')
  static DriveExtensionStoreOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveExtensionStoreOp>(create);
  static DriveExtensionStoreOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get indexUrl => $_getSZ(0);
  @$pb.TagNumber(1)
  set indexUrl($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIndexUrl() => $_has(0);
  @$pb.TagNumber(1)
  void clearIndexUrl() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get badgeLabel => $_getSZ(2);
  @$pb.TagNumber(3)
  set badgeLabel($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBadgeLabel() => $_has(2);
  @$pb.TagNumber(3)
  void clearBadgeLabel() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get signingKey => $_getSZ(3);
  @$pb.TagNumber(4)
  set signingKey($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasSigningKey() => $_has(3);
  @$pb.TagNumber(4)
  void clearSigningKey() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get contactWebsite => $_getSZ(4);
  @$pb.TagNumber(5)
  set contactWebsite($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasContactWebsite() => $_has(4);
  @$pb.TagNumber(5)
  void clearContactWebsite() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get contactDiscord => $_getSZ(5);
  @$pb.TagNumber(6)
  set contactDiscord($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasContactDiscord() => $_has(5);
  @$pb.TagNumber(6)
  void clearContactDiscord() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get isLegacy => $_getBF(6);
  @$pb.TagNumber(7)
  set isLegacy($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasIsLegacy() => $_has(6);
  @$pb.TagNumber(7)
  void clearIsLegacy() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get extensionListUrl => $_getSZ(7);
  @$pb.TagNumber(8)
  set extensionListUrl($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasExtensionListUrl() => $_has(7);
  @$pb.TagNumber(8)
  void clearExtensionListUrl() => $_clearField(8);

  @$pb.TagNumber(9)
  $core.bool get deleted => $_getBF(8);
  @$pb.TagNumber(9)
  set deleted($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasDeleted() => $_has(8);
  @$pb.TagNumber(9)
  void clearDeleted() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get updatedAt => $_getI64(9);
  @$pb.TagNumber(10)
  set updatedAt($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUpdatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearUpdatedAt() => $_clearField(10);
}

class DriveExtensionRepoOp extends $pb.GeneratedMessage {
  factory DriveExtensionRepoOp({
    $core.String? domain,
    $core.String? baseUrl,
    $core.String? name,
    $core.String? shortName,
    $core.String? website,
    $core.String? signingKeyFingerprint,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (domain != null) result.domain = domain;
    if (baseUrl != null) result.baseUrl = baseUrl;
    if (name != null) result.name = name;
    if (shortName != null) result.shortName = shortName;
    if (website != null) result.website = website;
    if (signingKeyFingerprint != null)
      result.signingKeyFingerprint = signingKeyFingerprint;
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveExtensionRepoOp._();

  factory DriveExtensionRepoOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveExtensionRepoOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveExtensionRepoOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'domain')
    ..aQS(2, _omitFieldNames ? '' : 'baseUrl', protoName: 'baseUrl')
    ..aOS(3, _omitFieldNames ? '' : 'name')
    ..aOS(4, _omitFieldNames ? '' : 'shortName', protoName: 'shortName')
    ..aOS(5, _omitFieldNames ? '' : 'website')
    ..aOS(6, _omitFieldNames ? '' : 'signingKeyFingerprint',
        protoName: 'signingKeyFingerprint')
    ..aOB(7, _omitFieldNames ? '' : 'deleted')
    ..aInt64(8, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExtensionRepoOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveExtensionRepoOp copyWith(void Function(DriveExtensionRepoOp) updates) =>
      super.copyWith((message) => updates(message as DriveExtensionRepoOp))
          as DriveExtensionRepoOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveExtensionRepoOp create() => DriveExtensionRepoOp._();
  @$core.override
  DriveExtensionRepoOp createEmptyInstance() => create();
  static $pb.PbList<DriveExtensionRepoOp> createRepeated() =>
      $pb.PbList<DriveExtensionRepoOp>();
  @$core.pragma('dart2js:noInline')
  static DriveExtensionRepoOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveExtensionRepoOp>(create);
  static DriveExtensionRepoOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get domain => $_getSZ(0);
  @$pb.TagNumber(1)
  set domain($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDomain() => $_has(0);
  @$pb.TagNumber(1)
  void clearDomain() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get baseUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set baseUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasBaseUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearBaseUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get name => $_getSZ(2);
  @$pb.TagNumber(3)
  set name($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get shortName => $_getSZ(3);
  @$pb.TagNumber(4)
  set shortName($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasShortName() => $_has(3);
  @$pb.TagNumber(4)
  void clearShortName() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get website => $_getSZ(4);
  @$pb.TagNumber(5)
  set website($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasWebsite() => $_has(4);
  @$pb.TagNumber(5)
  void clearWebsite() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get signingKeyFingerprint => $_getSZ(5);
  @$pb.TagNumber(6)
  set signingKeyFingerprint($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSigningKeyFingerprint() => $_has(5);
  @$pb.TagNumber(6)
  void clearSigningKeyFingerprint() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get deleted => $_getBF(6);
  @$pb.TagNumber(7)
  set deleted($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDeleted() => $_has(6);
  @$pb.TagNumber(7)
  void clearDeleted() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get updatedAt => $_getI64(7);
  @$pb.TagNumber(8)
  set updatedAt($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUpdatedAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearUpdatedAt() => $_clearField(8);
}

class DriveSavedSearchOp extends $pb.GeneratedMessage {
  factory DriveSavedSearchOp({
    $core.String? domain,
    $fixnum.Int64? source,
    $core.String? name,
    $core.String? query,
    $core.String? filtersJson,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (domain != null) result.domain = domain;
    if (source != null) result.source = source;
    if (name != null) result.name = name;
    if (query != null) result.query = query;
    if (filtersJson != null) result.filtersJson = filtersJson;
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveSavedSearchOp._();

  factory DriveSavedSearchOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveSavedSearchOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveSavedSearchOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'domain')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(3, _omitFieldNames ? '' : 'name')
    ..aOS(4, _omitFieldNames ? '' : 'query')
    ..aOS(5, _omitFieldNames ? '' : 'filtersJson', protoName: 'filtersJson')
    ..aOB(6, _omitFieldNames ? '' : 'deleted')
    ..aInt64(7, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSavedSearchOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSavedSearchOp copyWith(void Function(DriveSavedSearchOp) updates) =>
      super.copyWith((message) => updates(message as DriveSavedSearchOp))
          as DriveSavedSearchOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveSavedSearchOp create() => DriveSavedSearchOp._();
  @$core.override
  DriveSavedSearchOp createEmptyInstance() => create();
  static $pb.PbList<DriveSavedSearchOp> createRepeated() =>
      $pb.PbList<DriveSavedSearchOp>();
  @$core.pragma('dart2js:noInline')
  static DriveSavedSearchOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveSavedSearchOp>(create);
  static DriveSavedSearchOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get domain => $_getSZ(0);
  @$pb.TagNumber(1)
  set domain($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDomain() => $_has(0);
  @$pb.TagNumber(1)
  void clearDomain() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get source => $_getI64(1);
  @$pb.TagNumber(2)
  set source($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSource() => $_has(1);
  @$pb.TagNumber(2)
  void clearSource() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get name => $_getSZ(2);
  @$pb.TagNumber(3)
  set name($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasName() => $_has(2);
  @$pb.TagNumber(3)
  void clearName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get query => $_getSZ(3);
  @$pb.TagNumber(4)
  set query($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasQuery() => $_has(3);
  @$pb.TagNumber(4)
  void clearQuery() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get filtersJson => $_getSZ(4);
  @$pb.TagNumber(5)
  set filtersJson($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFiltersJson() => $_has(4);
  @$pb.TagNumber(5)
  void clearFiltersJson() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get deleted => $_getBF(5);
  @$pb.TagNumber(6)
  set deleted($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDeleted() => $_has(5);
  @$pb.TagNumber(6)
  void clearDeleted() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get updatedAt => $_getI64(6);
  @$pb.TagNumber(7)
  set updatedAt($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasUpdatedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearUpdatedAt() => $_clearField(7);
}

class DriveFeedOp extends $pb.GeneratedMessage {
  factory DriveFeedOp({
    $core.String? domain,
    $fixnum.Int64? source,
    $core.String? savedSearchName,
    $core.bool? global,
    $fixnum.Int64? feedOrder,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (domain != null) result.domain = domain;
    if (source != null) result.source = source;
    if (savedSearchName != null) result.savedSearchName = savedSearchName;
    if (global != null) result.global = global;
    if (feedOrder != null) result.feedOrder = feedOrder;
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveFeedOp._();

  factory DriveFeedOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveFeedOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveFeedOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'domain')
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'source', $pb.PbFieldType.Q6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOS(3, _omitFieldNames ? '' : 'savedSearchName',
        protoName: 'savedSearchName')
    ..a<$core.bool>(4, _omitFieldNames ? '' : 'global', $pb.PbFieldType.OB,
        defaultOrMaker: true)
    ..aInt64(5, _omitFieldNames ? '' : 'feedOrder', protoName: 'feedOrder')
    ..aOB(6, _omitFieldNames ? '' : 'deleted')
    ..aInt64(7, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveFeedOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveFeedOp copyWith(void Function(DriveFeedOp) updates) =>
      super.copyWith((message) => updates(message as DriveFeedOp))
          as DriveFeedOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveFeedOp create() => DriveFeedOp._();
  @$core.override
  DriveFeedOp createEmptyInstance() => create();
  static $pb.PbList<DriveFeedOp> createRepeated() => $pb.PbList<DriveFeedOp>();
  @$core.pragma('dart2js:noInline')
  static DriveFeedOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveFeedOp>(create);
  static DriveFeedOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get domain => $_getSZ(0);
  @$pb.TagNumber(1)
  set domain($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDomain() => $_has(0);
  @$pb.TagNumber(1)
  void clearDomain() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get source => $_getI64(1);
  @$pb.TagNumber(2)
  set source($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSource() => $_has(1);
  @$pb.TagNumber(2)
  void clearSource() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get savedSearchName => $_getSZ(2);
  @$pb.TagNumber(3)
  set savedSearchName($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSavedSearchName() => $_has(2);
  @$pb.TagNumber(3)
  void clearSavedSearchName() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.bool get global => $_getB(3, true);
  @$pb.TagNumber(4)
  set global($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasGlobal() => $_has(3);
  @$pb.TagNumber(4)
  void clearGlobal() => $_clearField(4);

  @$pb.TagNumber(5)
  $fixnum.Int64 get feedOrder => $_getI64(4);
  @$pb.TagNumber(5)
  set feedOrder($fixnum.Int64 value) => $_setInt64(4, value);
  @$pb.TagNumber(5)
  $core.bool hasFeedOrder() => $_has(4);
  @$pb.TagNumber(5)
  void clearFeedOrder() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get deleted => $_getBF(5);
  @$pb.TagNumber(6)
  set deleted($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDeleted() => $_has(5);
  @$pb.TagNumber(6)
  void clearDeleted() => $_clearField(6);

  @$pb.TagNumber(7)
  $fixnum.Int64 get updatedAt => $_getI64(6);
  @$pb.TagNumber(7)
  set updatedAt($fixnum.Int64 value) => $_setInt64(6, value);
  @$pb.TagNumber(7)
  $core.bool hasUpdatedAt() => $_has(6);
  @$pb.TagNumber(7)
  void clearUpdatedAt() => $_clearField(7);
}

class DriveSearchHistoryOp extends $pb.GeneratedMessage {
  factory DriveSearchHistoryOp({
    $core.String? scope,
    $core.String? query,
    $fixnum.Int64? lastSearchedAt,
  }) {
    final result = create();
    if (scope != null) result.scope = scope;
    if (query != null) result.query = query;
    if (lastSearchedAt != null) result.lastSearchedAt = lastSearchedAt;
    return result;
  }

  DriveSearchHistoryOp._();

  factory DriveSearchHistoryOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveSearchHistoryOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveSearchHistoryOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'scope')
    ..aQS(2, _omitFieldNames ? '' : 'query')
    ..aInt64(3, _omitFieldNames ? '' : 'lastSearchedAt',
        protoName: 'lastSearchedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchHistoryOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchHistoryOp copyWith(void Function(DriveSearchHistoryOp) updates) =>
      super.copyWith((message) => updates(message as DriveSearchHistoryOp))
          as DriveSearchHistoryOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveSearchHistoryOp create() => DriveSearchHistoryOp._();
  @$core.override
  DriveSearchHistoryOp createEmptyInstance() => create();
  static $pb.PbList<DriveSearchHistoryOp> createRepeated() =>
      $pb.PbList<DriveSearchHistoryOp>();
  @$core.pragma('dart2js:noInline')
  static DriveSearchHistoryOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveSearchHistoryOp>(create);
  static DriveSearchHistoryOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get scope => $_getSZ(0);
  @$pb.TagNumber(1)
  set scope($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasScope() => $_has(0);
  @$pb.TagNumber(1)
  void clearScope() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get query => $_getSZ(1);
  @$pb.TagNumber(2)
  set query($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasQuery() => $_has(1);
  @$pb.TagNumber(2)
  void clearQuery() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get lastSearchedAt => $_getI64(2);
  @$pb.TagNumber(3)
  set lastSearchedAt($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLastSearchedAt() => $_has(2);
  @$pb.TagNumber(3)
  void clearLastSearchedAt() => $_clearField(3);
}

class DriveCustomButtonOp extends $pb.GeneratedMessage {
  factory DriveCustomButtonOp({
    $core.String? name,
    $core.bool? isFavorite,
    $fixnum.Int64? sortIndex,
    $core.String? content,
    $core.String? longPressContent,
    $core.String? onStartup,
    $core.bool? deleted,
    $fixnum.Int64? updatedAt,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (isFavorite != null) result.isFavorite = isFavorite;
    if (sortIndex != null) result.sortIndex = sortIndex;
    if (content != null) result.content = content;
    if (longPressContent != null) result.longPressContent = longPressContent;
    if (onStartup != null) result.onStartup = onStartup;
    if (deleted != null) result.deleted = deleted;
    if (updatedAt != null) result.updatedAt = updatedAt;
    return result;
  }

  DriveCustomButtonOp._();

  factory DriveCustomButtonOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveCustomButtonOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveCustomButtonOp',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'name')
    ..aOB(2, _omitFieldNames ? '' : 'isFavorite', protoName: 'isFavorite')
    ..aInt64(3, _omitFieldNames ? '' : 'sortIndex', protoName: 'sortIndex')
    ..aOS(4, _omitFieldNames ? '' : 'content')
    ..aOS(5, _omitFieldNames ? '' : 'longPressContent',
        protoName: 'longPressContent')
    ..aOS(6, _omitFieldNames ? '' : 'onStartup', protoName: 'onStartup')
    ..aOB(7, _omitFieldNames ? '' : 'deleted')
    ..aInt64(8, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCustomButtonOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCustomButtonOp copyWith(void Function(DriveCustomButtonOp) updates) =>
      super.copyWith((message) => updates(message as DriveCustomButtonOp))
          as DriveCustomButtonOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveCustomButtonOp create() => DriveCustomButtonOp._();
  @$core.override
  DriveCustomButtonOp createEmptyInstance() => create();
  static $pb.PbList<DriveCustomButtonOp> createRepeated() =>
      $pb.PbList<DriveCustomButtonOp>();
  @$core.pragma('dart2js:noInline')
  static DriveCustomButtonOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveCustomButtonOp>(create);
  static DriveCustomButtonOp? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get isFavorite => $_getBF(1);
  @$pb.TagNumber(2)
  set isFavorite($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIsFavorite() => $_has(1);
  @$pb.TagNumber(2)
  void clearIsFavorite() => $_clearField(2);

  @$pb.TagNumber(3)
  $fixnum.Int64 get sortIndex => $_getI64(2);
  @$pb.TagNumber(3)
  set sortIndex($fixnum.Int64 value) => $_setInt64(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSortIndex() => $_has(2);
  @$pb.TagNumber(3)
  void clearSortIndex() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get content => $_getSZ(3);
  @$pb.TagNumber(4)
  set content($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasContent() => $_has(3);
  @$pb.TagNumber(4)
  void clearContent() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get longPressContent => $_getSZ(4);
  @$pb.TagNumber(5)
  set longPressContent($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasLongPressContent() => $_has(4);
  @$pb.TagNumber(5)
  void clearLongPressContent() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get onStartup => $_getSZ(5);
  @$pb.TagNumber(6)
  set onStartup($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasOnStartup() => $_has(5);
  @$pb.TagNumber(6)
  void clearOnStartup() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get deleted => $_getBF(6);
  @$pb.TagNumber(7)
  set deleted($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDeleted() => $_has(6);
  @$pb.TagNumber(7)
  void clearDeleted() => $_clearField(7);

  @$pb.TagNumber(8)
  $fixnum.Int64 get updatedAt => $_getI64(7);
  @$pb.TagNumber(8)
  set updatedAt($fixnum.Int64 value) => $_setInt64(7, value);
  @$pb.TagNumber(8)
  $core.bool hasUpdatedAt() => $_has(7);
  @$pb.TagNumber(8)
  void clearUpdatedAt() => $_clearField(8);
}

class DriveMergedReference extends $pb.GeneratedMessage {
  factory DriveMergedReference({
    $core.bool? isInfo,
    $core.bool? getUpdates,
    $core.int? sortMode,
    $core.int? priority,
    $core.bool? download,
    $fixnum.Int64? entrySource,
    $core.String? entryUrl,
  }) {
    final result = create();
    if (isInfo != null) result.isInfo = isInfo;
    if (getUpdates != null) result.getUpdates = getUpdates;
    if (sortMode != null) result.sortMode = sortMode;
    if (priority != null) result.priority = priority;
    if (download != null) result.download = download;
    if (entrySource != null) result.entrySource = entrySource;
    if (entryUrl != null) result.entryUrl = entryUrl;
    return result;
  }

  DriveMergedReference._();

  factory DriveMergedReference.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveMergedReference.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveMergedReference',
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'isInfo', protoName: 'isInfo')
    ..a<$core.bool>(2, _omitFieldNames ? '' : 'getUpdates', $pb.PbFieldType.OB,
        protoName: 'getUpdates', defaultOrMaker: true)
    ..aI(3, _omitFieldNames ? '' : 'sortMode', protoName: 'sortMode')
    ..aI(4, _omitFieldNames ? '' : 'priority')
    ..a<$core.bool>(5, _omitFieldNames ? '' : 'download', $pb.PbFieldType.OB,
        defaultOrMaker: true)
    ..aInt64(6, _omitFieldNames ? '' : 'entrySource', protoName: 'entrySource')
    ..aOS(7, _omitFieldNames ? '' : 'entryUrl', protoName: 'entryUrl')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMergedReference clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMergedReference copyWith(void Function(DriveMergedReference) updates) =>
      super.copyWith((message) => updates(message as DriveMergedReference))
          as DriveMergedReference;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveMergedReference create() => DriveMergedReference._();
  @$core.override
  DriveMergedReference createEmptyInstance() => create();
  static $pb.PbList<DriveMergedReference> createRepeated() =>
      $pb.PbList<DriveMergedReference>();
  @$core.pragma('dart2js:noInline')
  static DriveMergedReference getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveMergedReference>(create);
  static DriveMergedReference? _defaultInstance;

  @$pb.TagNumber(1)
  $core.bool get isInfo => $_getBF(0);
  @$pb.TagNumber(1)
  set isInfo($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasIsInfo() => $_has(0);
  @$pb.TagNumber(1)
  void clearIsInfo() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get getUpdates => $_getB(1, true);
  @$pb.TagNumber(2)
  set getUpdates($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasGetUpdates() => $_has(1);
  @$pb.TagNumber(2)
  void clearGetUpdates() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get sortMode => $_getIZ(2);
  @$pb.TagNumber(3)
  set sortMode($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSortMode() => $_has(2);
  @$pb.TagNumber(3)
  void clearSortMode() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.int get priority => $_getIZ(3);
  @$pb.TagNumber(4)
  set priority($core.int value) => $_setSignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPriority() => $_has(3);
  @$pb.TagNumber(4)
  void clearPriority() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get download => $_getB(4, true);
  @$pb.TagNumber(5)
  set download($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDownload() => $_has(4);
  @$pb.TagNumber(5)
  void clearDownload() => $_clearField(5);

  @$pb.TagNumber(6)
  $fixnum.Int64 get entrySource => $_getI64(5);
  @$pb.TagNumber(6)
  set entrySource($fixnum.Int64 value) => $_setInt64(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEntrySource() => $_has(5);
  @$pb.TagNumber(6)
  void clearEntrySource() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get entryUrl => $_getSZ(6);
  @$pb.TagNumber(7)
  set entryUrl($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasEntryUrl() => $_has(6);
  @$pb.TagNumber(7)
  void clearEntryUrl() => $_clearField(7);
}

class DriveMergedEntryOp extends $pb.GeneratedMessage {
  factory DriveMergedEntryOp({
    $fixnum.Int64? mergeSource,
    $core.String? mergeUrl,
    $core.Iterable<DriveMergedReference>? references,
    $fixnum.Int64? updatedAt,
    $core.bool? deleted,
  }) {
    final result = create();
    if (mergeSource != null) result.mergeSource = mergeSource;
    if (mergeUrl != null) result.mergeUrl = mergeUrl;
    if (references != null) result.references.addAll(references);
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  DriveMergedEntryOp._();

  factory DriveMergedEntryOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveMergedEntryOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveMergedEntryOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mergeSource', $pb.PbFieldType.Q6,
        protoName: 'mergeSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'mergeUrl', protoName: 'mergeUrl')
    ..pPM<DriveMergedReference>(3, _omitFieldNames ? '' : 'references',
        subBuilder: DriveMergedReference.create)
    ..aInt64(4, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOB(5, _omitFieldNames ? '' : 'deleted');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMergedEntryOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveMergedEntryOp copyWith(void Function(DriveMergedEntryOp) updates) =>
      super.copyWith((message) => updates(message as DriveMergedEntryOp))
          as DriveMergedEntryOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveMergedEntryOp create() => DriveMergedEntryOp._();
  @$core.override
  DriveMergedEntryOp createEmptyInstance() => create();
  static $pb.PbList<DriveMergedEntryOp> createRepeated() =>
      $pb.PbList<DriveMergedEntryOp>();
  @$core.pragma('dart2js:noInline')
  static DriveMergedEntryOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveMergedEntryOp>(create);
  static DriveMergedEntryOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get mergeSource => $_getI64(0);
  @$pb.TagNumber(1)
  set mergeSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMergeSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearMergeSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get mergeUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set mergeUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMergeUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearMergeUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<DriveMergedReference> get references => $_getList(2);

  @$pb.TagNumber(4)
  $fixnum.Int64 get updatedAt => $_getI64(3);
  @$pb.TagNumber(4)
  set updatedAt($fixnum.Int64 value) => $_setInt64(3, value);
  @$pb.TagNumber(4)
  $core.bool hasUpdatedAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearUpdatedAt() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.bool get deleted => $_getBF(4);
  @$pb.TagNumber(5)
  set deleted($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasDeleted() => $_has(4);
  @$pb.TagNumber(5)
  void clearDeleted() => $_clearField(5);
}

class DriveCustomMangaInfoOp extends $pb.GeneratedMessage {
  factory DriveCustomMangaInfoOp({
    $fixnum.Int64? mangaSource,
    $core.String? mangaUrl,
    $core.String? title,
    $core.String? author,
    $core.String? artist,
    $core.String? thumbnailUrl,
    $core.String? description,
    $core.Iterable<$core.String>? genre,
    $fixnum.Int64? status,
    $fixnum.Int64? updatedAt,
    $core.bool? deleted,
  }) {
    final result = create();
    if (mangaSource != null) result.mangaSource = mangaSource;
    if (mangaUrl != null) result.mangaUrl = mangaUrl;
    if (title != null) result.title = title;
    if (author != null) result.author = author;
    if (artist != null) result.artist = artist;
    if (thumbnailUrl != null) result.thumbnailUrl = thumbnailUrl;
    if (description != null) result.description = description;
    if (genre != null) result.genre.addAll(genre);
    if (status != null) result.status = status;
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  DriveCustomMangaInfoOp._();

  factory DriveCustomMangaInfoOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveCustomMangaInfoOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveCustomMangaInfoOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mangaSource', $pb.PbFieldType.Q6,
        protoName: 'mangaSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'mangaUrl', protoName: 'mangaUrl')
    ..aOS(3, _omitFieldNames ? '' : 'title')
    ..aOS(4, _omitFieldNames ? '' : 'author')
    ..aOS(5, _omitFieldNames ? '' : 'artist')
    ..aOS(6, _omitFieldNames ? '' : 'thumbnailUrl', protoName: 'thumbnailUrl')
    ..aOS(7, _omitFieldNames ? '' : 'description')
    ..pPS(8, _omitFieldNames ? '' : 'genre')
    ..aInt64(9, _omitFieldNames ? '' : 'status')
    ..aInt64(10, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOB(11, _omitFieldNames ? '' : 'deleted');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCustomMangaInfoOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveCustomMangaInfoOp copyWith(
          void Function(DriveCustomMangaInfoOp) updates) =>
      super.copyWith((message) => updates(message as DriveCustomMangaInfoOp))
          as DriveCustomMangaInfoOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveCustomMangaInfoOp create() => DriveCustomMangaInfoOp._();
  @$core.override
  DriveCustomMangaInfoOp createEmptyInstance() => create();
  static $pb.PbList<DriveCustomMangaInfoOp> createRepeated() =>
      $pb.PbList<DriveCustomMangaInfoOp>();
  @$core.pragma('dart2js:noInline')
  static DriveCustomMangaInfoOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveCustomMangaInfoOp>(create);
  static DriveCustomMangaInfoOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get mangaSource => $_getI64(0);
  @$pb.TagNumber(1)
  set mangaSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMangaSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearMangaSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get mangaUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set mangaUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMangaUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearMangaUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get title => $_getSZ(2);
  @$pb.TagNumber(3)
  set title($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasTitle() => $_has(2);
  @$pb.TagNumber(3)
  void clearTitle() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get author => $_getSZ(3);
  @$pb.TagNumber(4)
  set author($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAuthor() => $_has(3);
  @$pb.TagNumber(4)
  void clearAuthor() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get artist => $_getSZ(4);
  @$pb.TagNumber(5)
  set artist($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasArtist() => $_has(4);
  @$pb.TagNumber(5)
  void clearArtist() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get thumbnailUrl => $_getSZ(5);
  @$pb.TagNumber(6)
  set thumbnailUrl($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasThumbnailUrl() => $_has(5);
  @$pb.TagNumber(6)
  void clearThumbnailUrl() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get description => $_getSZ(6);
  @$pb.TagNumber(7)
  set description($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasDescription() => $_has(6);
  @$pb.TagNumber(7)
  void clearDescription() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<$core.String> get genre => $_getList(7);

  @$pb.TagNumber(9)
  $fixnum.Int64 get status => $_getI64(8);
  @$pb.TagNumber(9)
  set status($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasStatus() => $_has(8);
  @$pb.TagNumber(9)
  void clearStatus() => $_clearField(9);

  @$pb.TagNumber(10)
  $fixnum.Int64 get updatedAt => $_getI64(9);
  @$pb.TagNumber(10)
  set updatedAt($fixnum.Int64 value) => $_setInt64(9, value);
  @$pb.TagNumber(10)
  $core.bool hasUpdatedAt() => $_has(9);
  @$pb.TagNumber(10)
  void clearUpdatedAt() => $_clearField(10);

  @$pb.TagNumber(11)
  $core.bool get deleted => $_getBF(10);
  @$pb.TagNumber(11)
  set deleted($core.bool value) => $_setBool(10, value);
  @$pb.TagNumber(11)
  $core.bool hasDeleted() => $_has(10);
  @$pb.TagNumber(11)
  void clearDeleted() => $_clearField(11);
}

class DriveSearchTag extends $pb.GeneratedMessage {
  factory DriveSearchTag({
    $core.String? namespace,
    $core.String? name,
    $core.int? type,
  }) {
    final result = create();
    if (namespace != null) result.namespace = namespace;
    if (name != null) result.name = name;
    if (type != null) result.type = type;
    return result;
  }

  DriveSearchTag._();

  factory DriveSearchTag.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveSearchTag.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveSearchTag',
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'namespace')
    ..aQS(2, _omitFieldNames ? '' : 'name')
    ..aI(3, _omitFieldNames ? '' : 'type');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchTag clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchTag copyWith(void Function(DriveSearchTag) updates) =>
      super.copyWith((message) => updates(message as DriveSearchTag))
          as DriveSearchTag;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveSearchTag create() => DriveSearchTag._();
  @$core.override
  DriveSearchTag createEmptyInstance() => create();
  static $pb.PbList<DriveSearchTag> createRepeated() =>
      $pb.PbList<DriveSearchTag>();
  @$core.pragma('dart2js:noInline')
  static DriveSearchTag getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveSearchTag>(create);
  static DriveSearchTag? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get namespace => $_getSZ(0);
  @$pb.TagNumber(1)
  set namespace($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasNamespace() => $_has(0);
  @$pb.TagNumber(1)
  void clearNamespace() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.int get type => $_getIZ(2);
  @$pb.TagNumber(3)
  set type($core.int value) => $_setSignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasType() => $_has(2);
  @$pb.TagNumber(3)
  void clearType() => $_clearField(3);
}

class DriveSearchTitle extends $pb.GeneratedMessage {
  factory DriveSearchTitle({
    $core.String? title,
    $core.int? type,
  }) {
    final result = create();
    if (title != null) result.title = title;
    if (type != null) result.type = type;
    return result;
  }

  DriveSearchTitle._();

  factory DriveSearchTitle.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveSearchTitle.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveSearchTitle',
      createEmptyInstance: create)
    ..aQS(1, _omitFieldNames ? '' : 'title')
    ..aI(2, _omitFieldNames ? '' : 'type');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchTitle clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveSearchTitle copyWith(void Function(DriveSearchTitle) updates) =>
      super.copyWith((message) => updates(message as DriveSearchTitle))
          as DriveSearchTitle;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveSearchTitle create() => DriveSearchTitle._();
  @$core.override
  DriveSearchTitle createEmptyInstance() => create();
  static $pb.PbList<DriveSearchTitle> createRepeated() =>
      $pb.PbList<DriveSearchTitle>();
  @$core.pragma('dart2js:noInline')
  static DriveSearchTitle getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveSearchTitle>(create);
  static DriveSearchTitle? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get title => $_getSZ(0);
  @$pb.TagNumber(1)
  set title($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTitle() => $_has(0);
  @$pb.TagNumber(1)
  void clearTitle() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get type => $_getIZ(1);
  @$pb.TagNumber(2)
  set type($core.int value) => $_setSignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasType() => $_has(1);
  @$pb.TagNumber(2)
  void clearType() => $_clearField(2);
}

class DriveFlatMetadataOp extends $pb.GeneratedMessage {
  factory DriveFlatMetadataOp({
    $fixnum.Int64? mangaSource,
    $core.String? mangaUrl,
    $core.String? uploader,
    $core.String? extra,
    $core.String? indexedExtra,
    $core.int? extraVersion,
    $core.Iterable<DriveSearchTag>? tags,
    $core.Iterable<DriveSearchTitle>? titles,
    $fixnum.Int64? updatedAt,
    $core.bool? deleted,
  }) {
    final result = create();
    if (mangaSource != null) result.mangaSource = mangaSource;
    if (mangaUrl != null) result.mangaUrl = mangaUrl;
    if (uploader != null) result.uploader = uploader;
    if (extra != null) result.extra = extra;
    if (indexedExtra != null) result.indexedExtra = indexedExtra;
    if (extraVersion != null) result.extraVersion = extraVersion;
    if (tags != null) result.tags.addAll(tags);
    if (titles != null) result.titles.addAll(titles);
    if (updatedAt != null) result.updatedAt = updatedAt;
    if (deleted != null) result.deleted = deleted;
    return result;
  }

  DriveFlatMetadataOp._();

  factory DriveFlatMetadataOp.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DriveFlatMetadataOp.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DriveFlatMetadataOp',
      createEmptyInstance: create)
    ..a<$fixnum.Int64>(
        1, _omitFieldNames ? '' : 'mangaSource', $pb.PbFieldType.Q6,
        protoName: 'mangaSource', defaultOrMaker: $fixnum.Int64.ZERO)
    ..aQS(2, _omitFieldNames ? '' : 'mangaUrl', protoName: 'mangaUrl')
    ..aOS(3, _omitFieldNames ? '' : 'uploader')
    ..aOS(4, _omitFieldNames ? '' : 'extra')
    ..aOS(5, _omitFieldNames ? '' : 'indexedExtra', protoName: 'indexedExtra')
    ..aI(6, _omitFieldNames ? '' : 'extraVersion', protoName: 'extraVersion')
    ..pPM<DriveSearchTag>(7, _omitFieldNames ? '' : 'tags',
        subBuilder: DriveSearchTag.create)
    ..pPM<DriveSearchTitle>(8, _omitFieldNames ? '' : 'titles',
        subBuilder: DriveSearchTitle.create)
    ..aInt64(9, _omitFieldNames ? '' : 'updatedAt', protoName: 'updatedAt')
    ..aOB(10, _omitFieldNames ? '' : 'deleted');

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveFlatMetadataOp clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DriveFlatMetadataOp copyWith(void Function(DriveFlatMetadataOp) updates) =>
      super.copyWith((message) => updates(message as DriveFlatMetadataOp))
          as DriveFlatMetadataOp;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DriveFlatMetadataOp create() => DriveFlatMetadataOp._();
  @$core.override
  DriveFlatMetadataOp createEmptyInstance() => create();
  static $pb.PbList<DriveFlatMetadataOp> createRepeated() =>
      $pb.PbList<DriveFlatMetadataOp>();
  @$core.pragma('dart2js:noInline')
  static DriveFlatMetadataOp getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DriveFlatMetadataOp>(create);
  static DriveFlatMetadataOp? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get mangaSource => $_getI64(0);
  @$pb.TagNumber(1)
  set mangaSource($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasMangaSource() => $_has(0);
  @$pb.TagNumber(1)
  void clearMangaSource() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get mangaUrl => $_getSZ(1);
  @$pb.TagNumber(2)
  set mangaUrl($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMangaUrl() => $_has(1);
  @$pb.TagNumber(2)
  void clearMangaUrl() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get uploader => $_getSZ(2);
  @$pb.TagNumber(3)
  set uploader($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasUploader() => $_has(2);
  @$pb.TagNumber(3)
  void clearUploader() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get extra => $_getSZ(3);
  @$pb.TagNumber(4)
  set extra($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasExtra() => $_has(3);
  @$pb.TagNumber(4)
  void clearExtra() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get indexedExtra => $_getSZ(4);
  @$pb.TagNumber(5)
  set indexedExtra($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasIndexedExtra() => $_has(4);
  @$pb.TagNumber(5)
  void clearIndexedExtra() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.int get extraVersion => $_getIZ(5);
  @$pb.TagNumber(6)
  set extraVersion($core.int value) => $_setSignedInt32(5, value);
  @$pb.TagNumber(6)
  $core.bool hasExtraVersion() => $_has(5);
  @$pb.TagNumber(6)
  void clearExtraVersion() => $_clearField(6);

  @$pb.TagNumber(7)
  $pb.PbList<DriveSearchTag> get tags => $_getList(6);

  @$pb.TagNumber(8)
  $pb.PbList<DriveSearchTitle> get titles => $_getList(7);

  @$pb.TagNumber(9)
  $fixnum.Int64 get updatedAt => $_getI64(8);
  @$pb.TagNumber(9)
  set updatedAt($fixnum.Int64 value) => $_setInt64(8, value);
  @$pb.TagNumber(9)
  $core.bool hasUpdatedAt() => $_has(8);
  @$pb.TagNumber(9)
  void clearUpdatedAt() => $_clearField(9);

  @$pb.TagNumber(10)
  $core.bool get deleted => $_getBF(9);
  @$pb.TagNumber(10)
  set deleted($core.bool value) => $_setBool(9, value);
  @$pb.TagNumber(10)
  $core.bool hasDeleted() => $_has(9);
  @$pb.TagNumber(10)
  void clearDeleted() => $_clearField(10);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
