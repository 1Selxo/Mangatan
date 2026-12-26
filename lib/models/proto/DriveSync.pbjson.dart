// This is a generated file - do not edit.
//
// Generated from DriveSync.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use driveDeltaPacketDescriptor instead')
const DriveDeltaPacket$json = {
  '1': 'DriveDeltaPacket',
  '2': [
    {
      '1': 'schemaVersion',
      '3': 1,
      '4': 1,
      '5': 5,
      '7': '2',
      '10': 'schemaVersion'
    },
    {'1': 'deviceId', '3': 2, '4': 1, '5': 9, '10': 'deviceId'},
    {'1': 'seq', '3': 3, '4': 1, '5': 3, '10': 'seq'},
    {'1': 'createdAt', '3': 4, '4': 1, '5': 3, '10': 'createdAt'},
    {'1': 'isSnapshot', '3': 5, '4': 1, '5': 8, '10': 'isSnapshot'},
    {
      '1': 'mangaCategories',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.DriveCategoryOp',
      '10': 'mangaCategories'
    },
    {
      '1': 'mangaCategoryOrder',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.DriveCategoryOrderOp',
      '10': 'mangaCategoryOrder'
    },
    {
      '1': 'mangas',
      '3': 12,
      '4': 3,
      '5': 11,
      '6': '.DriveMangaOp',
      '10': 'mangas'
    },
    {
      '1': 'mangaCategoryLinks',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.DriveEntryCategoriesOp',
      '10': 'mangaCategoryLinks'
    },
    {
      '1': 'chapters',
      '3': 14,
      '4': 3,
      '5': 11,
      '6': '.DriveChapterOp',
      '10': 'chapters'
    },
    {
      '1': 'mangaHistory',
      '3': 15,
      '4': 3,
      '5': 11,
      '6': '.DriveHistoryOp',
      '10': 'mangaHistory'
    },
    {
      '1': 'mangaTracks',
      '3': 16,
      '4': 3,
      '5': 11,
      '6': '.DriveTrackOp',
      '10': 'mangaTracks'
    },
    {
      '1': 'mangaExcludedScanlators',
      '3': 17,
      '4': 3,
      '5': 11,
      '6': '.DriveExcludedScanlatorsOp',
      '10': 'mangaExcludedScanlators'
    },
    {
      '1': 'mergedMangas',
      '3': 18,
      '4': 3,
      '5': 11,
      '6': '.DriveMergedEntryOp',
      '10': 'mergedMangas'
    },
    {
      '1': 'customMangaInfos',
      '3': 19,
      '4': 3,
      '5': 11,
      '6': '.DriveCustomMangaInfoOp',
      '10': 'customMangaInfos'
    },
    {
      '1': 'flatMetadatas',
      '3': 20,
      '4': 3,
      '5': 11,
      '6': '.DriveFlatMetadataOp',
      '10': 'flatMetadatas'
    },
    {
      '1': 'animeCategories',
      '3': 30,
      '4': 3,
      '5': 11,
      '6': '.DriveCategoryOp',
      '10': 'animeCategories'
    },
    {
      '1': 'animeCategoryOrder',
      '3': 31,
      '4': 1,
      '5': 11,
      '6': '.DriveCategoryOrderOp',
      '10': 'animeCategoryOrder'
    },
    {
      '1': 'animes',
      '3': 32,
      '4': 3,
      '5': 11,
      '6': '.DriveAnimeOp',
      '10': 'animes'
    },
    {
      '1': 'animeCategoryLinks',
      '3': 33,
      '4': 3,
      '5': 11,
      '6': '.DriveEntryCategoriesOp',
      '10': 'animeCategoryLinks'
    },
    {
      '1': 'episodes',
      '3': 34,
      '4': 3,
      '5': 11,
      '6': '.DriveEpisodeOp',
      '10': 'episodes'
    },
    {
      '1': 'animeHistory',
      '3': 35,
      '4': 3,
      '5': 11,
      '6': '.DriveHistoryOp',
      '10': 'animeHistory'
    },
    {
      '1': 'animeTracks',
      '3': 36,
      '4': 3,
      '5': 11,
      '6': '.DriveTrackOp',
      '10': 'animeTracks'
    },
    {
      '1': 'animeExcludedScanlators',
      '3': 37,
      '4': 3,
      '5': 11,
      '6': '.DriveExcludedScanlatorsOp',
      '10': 'animeExcludedScanlators'
    },
    {
      '1': 'mergedAnimes',
      '3': 38,
      '4': 3,
      '5': 11,
      '6': '.DriveMergedEntryOp',
      '10': 'mergedAnimes'
    },
    {
      '1': 'novelCategories',
      '3': 50,
      '4': 3,
      '5': 11,
      '6': '.DriveCategoryOp',
      '10': 'novelCategories'
    },
    {
      '1': 'novelCategoryOrder',
      '3': 51,
      '4': 1,
      '5': 11,
      '6': '.DriveCategoryOrderOp',
      '10': 'novelCategoryOrder'
    },
    {
      '1': 'novels',
      '3': 52,
      '4': 3,
      '5': 11,
      '6': '.DriveNovelOp',
      '10': 'novels'
    },
    {
      '1': 'novelCategoryLinks',
      '3': 53,
      '4': 3,
      '5': 11,
      '6': '.DriveEntryCategoriesOp',
      '10': 'novelCategoryLinks'
    },
    {
      '1': 'novelChapters',
      '3': 54,
      '4': 3,
      '5': 11,
      '6': '.DriveNovelChapterOp',
      '10': 'novelChapters'
    },
    {
      '1': 'novelHighlights',
      '3': 55,
      '4': 3,
      '5': 11,
      '6': '.DriveNovelHighlightOp',
      '10': 'novelHighlights'
    },
    {
      '1': 'novelStats',
      '3': 56,
      '4': 3,
      '5': 11,
      '6': '.DriveNovelStatOp',
      '10': 'novelStats'
    },
    {
      '1': 'novelHistory',
      '3': 57,
      '4': 3,
      '5': 11,
      '6': '.DriveHistoryOp',
      '10': 'novelHistory'
    },
    {
      '1': 'mangaStats',
      '3': 70,
      '4': 3,
      '5': 11,
      '6': '.DriveMangaStatOp',
      '10': 'mangaStats'
    },
    {
      '1': 'ankiStats',
      '3': 71,
      '4': 3,
      '5': 11,
      '6': '.DriveAnkiStatOp',
      '10': 'ankiStats'
    },
    {
      '1': 'animeStats',
      '3': 72,
      '4': 3,
      '5': 11,
      '6': '.DriveAnimeStatOp',
      '10': 'animeStats'
    },
    {
      '1': 'ankiProfiles',
      '3': 80,
      '4': 1,
      '5': 11,
      '6': '.DriveAnkiProfilesOp',
      '10': 'ankiProfiles'
    },
    {
      '1': 'profileOverrides',
      '3': 81,
      '4': 3,
      '5': 11,
      '6': '.DriveProfileOverrideOp',
      '10': 'profileOverrides'
    },
    {
      '1': 'appPreferences',
      '3': 82,
      '4': 3,
      '5': 11,
      '6': '.DrivePreferenceOp',
      '10': 'appPreferences'
    },
    {
      '1': 'sourcePreferences',
      '3': 83,
      '4': 3,
      '5': 11,
      '6': '.DriveSourcePreferencesOp',
      '10': 'sourcePreferences'
    },
    {
      '1': 'extensionStores',
      '3': 90,
      '4': 3,
      '5': 11,
      '6': '.DriveExtensionStoreOp',
      '10': 'extensionStores'
    },
    {
      '1': 'extensionRepos',
      '3': 91,
      '4': 3,
      '5': 11,
      '6': '.DriveExtensionRepoOp',
      '10': 'extensionRepos'
    },
    {
      '1': 'savedSearches',
      '3': 92,
      '4': 3,
      '5': 11,
      '6': '.DriveSavedSearchOp',
      '10': 'savedSearches'
    },
    {
      '1': 'feeds',
      '3': 93,
      '4': 3,
      '5': 11,
      '6': '.DriveFeedOp',
      '10': 'feeds'
    },
    {
      '1': 'searchHistory',
      '3': 94,
      '4': 3,
      '5': 11,
      '6': '.DriveSearchHistoryOp',
      '10': 'searchHistory'
    },
    {
      '1': 'customButtons',
      '3': 95,
      '4': 3,
      '5': 11,
      '6': '.DriveCustomButtonOp',
      '10': 'customButtons'
    },
  ],
};

/// Descriptor for `DriveDeltaPacket`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveDeltaPacketDescriptor = $convert.base64Decode(
    'ChBEcml2ZURlbHRhUGFja2V0EicKDXNjaGVtYVZlcnNpb24YASABKAU6ATJSDXNjaGVtYVZlcn'
    'Npb24SGgoIZGV2aWNlSWQYAiABKAlSCGRldmljZUlkEhAKA3NlcRgDIAEoA1IDc2VxEhwKCWNy'
    'ZWF0ZWRBdBgEIAEoA1IJY3JlYXRlZEF0Eh4KCmlzU25hcHNob3QYBSABKAhSCmlzU25hcHNob3'
    'QSOgoPbWFuZ2FDYXRlZ29yaWVzGAogAygLMhAuRHJpdmVDYXRlZ29yeU9wUg9tYW5nYUNhdGVn'
    'b3JpZXMSRQoSbWFuZ2FDYXRlZ29yeU9yZGVyGAsgASgLMhUuRHJpdmVDYXRlZ29yeU9yZGVyT3'
    'BSEm1hbmdhQ2F0ZWdvcnlPcmRlchIlCgZtYW5nYXMYDCADKAsyDS5Ecml2ZU1hbmdhT3BSBm1h'
    'bmdhcxJHChJtYW5nYUNhdGVnb3J5TGlua3MYDSADKAsyFy5Ecml2ZUVudHJ5Q2F0ZWdvcmllc0'
    '9wUhJtYW5nYUNhdGVnb3J5TGlua3MSKwoIY2hhcHRlcnMYDiADKAsyDy5Ecml2ZUNoYXB0ZXJP'
    'cFIIY2hhcHRlcnMSMwoMbWFuZ2FIaXN0b3J5GA8gAygLMg8uRHJpdmVIaXN0b3J5T3BSDG1hbm'
    'dhSGlzdG9yeRIvCgttYW5nYVRyYWNrcxgQIAMoCzINLkRyaXZlVHJhY2tPcFILbWFuZ2FUcmFj'
    'a3MSVAoXbWFuZ2FFeGNsdWRlZFNjYW5sYXRvcnMYESADKAsyGi5Ecml2ZUV4Y2x1ZGVkU2Nhbm'
    'xhdG9yc09wUhdtYW5nYUV4Y2x1ZGVkU2NhbmxhdG9ycxI3CgxtZXJnZWRNYW5nYXMYEiADKAsy'
    'Ey5Ecml2ZU1lcmdlZEVudHJ5T3BSDG1lcmdlZE1hbmdhcxJDChBjdXN0b21NYW5nYUluZm9zGB'
    'MgAygLMhcuRHJpdmVDdXN0b21NYW5nYUluZm9PcFIQY3VzdG9tTWFuZ2FJbmZvcxI6Cg1mbGF0'
    'TWV0YWRhdGFzGBQgAygLMhQuRHJpdmVGbGF0TWV0YWRhdGFPcFINZmxhdE1ldGFkYXRhcxI6Cg'
    '9hbmltZUNhdGVnb3JpZXMYHiADKAsyEC5Ecml2ZUNhdGVnb3J5T3BSD2FuaW1lQ2F0ZWdvcmll'
    'cxJFChJhbmltZUNhdGVnb3J5T3JkZXIYHyABKAsyFS5Ecml2ZUNhdGVnb3J5T3JkZXJPcFISYW'
    '5pbWVDYXRlZ29yeU9yZGVyEiUKBmFuaW1lcxggIAMoCzINLkRyaXZlQW5pbWVPcFIGYW5pbWVz'
    'EkcKEmFuaW1lQ2F0ZWdvcnlMaW5rcxghIAMoCzIXLkRyaXZlRW50cnlDYXRlZ29yaWVzT3BSEm'
    'FuaW1lQ2F0ZWdvcnlMaW5rcxIrCghlcGlzb2RlcxgiIAMoCzIPLkRyaXZlRXBpc29kZU9wUghl'
    'cGlzb2RlcxIzCgxhbmltZUhpc3RvcnkYIyADKAsyDy5Ecml2ZUhpc3RvcnlPcFIMYW5pbWVIaX'
    'N0b3J5Ei8KC2FuaW1lVHJhY2tzGCQgAygLMg0uRHJpdmVUcmFja09wUgthbmltZVRyYWNrcxJU'
    'ChdhbmltZUV4Y2x1ZGVkU2NhbmxhdG9ycxglIAMoCzIaLkRyaXZlRXhjbHVkZWRTY2FubGF0b3'
    'JzT3BSF2FuaW1lRXhjbHVkZWRTY2FubGF0b3JzEjcKDG1lcmdlZEFuaW1lcxgmIAMoCzITLkRy'
    'aXZlTWVyZ2VkRW50cnlPcFIMbWVyZ2VkQW5pbWVzEjoKD25vdmVsQ2F0ZWdvcmllcxgyIAMoCz'
    'IQLkRyaXZlQ2F0ZWdvcnlPcFIPbm92ZWxDYXRlZ29yaWVzEkUKEm5vdmVsQ2F0ZWdvcnlPcmRl'
    'chgzIAEoCzIVLkRyaXZlQ2F0ZWdvcnlPcmRlck9wUhJub3ZlbENhdGVnb3J5T3JkZXISJQoGbm'
    '92ZWxzGDQgAygLMg0uRHJpdmVOb3ZlbE9wUgZub3ZlbHMSRwoSbm92ZWxDYXRlZ29yeUxpbmtz'
    'GDUgAygLMhcuRHJpdmVFbnRyeUNhdGVnb3JpZXNPcFISbm92ZWxDYXRlZ29yeUxpbmtzEjoKDW'
    '5vdmVsQ2hhcHRlcnMYNiADKAsyFC5Ecml2ZU5vdmVsQ2hhcHRlck9wUg1ub3ZlbENoYXB0ZXJz'
    'EkAKD25vdmVsSGlnaGxpZ2h0cxg3IAMoCzIWLkRyaXZlTm92ZWxIaWdobGlnaHRPcFIPbm92ZW'
    'xIaWdobGlnaHRzEjEKCm5vdmVsU3RhdHMYOCADKAsyES5Ecml2ZU5vdmVsU3RhdE9wUgpub3Zl'
    'bFN0YXRzEjMKDG5vdmVsSGlzdG9yeRg5IAMoCzIPLkRyaXZlSGlzdG9yeU9wUgxub3ZlbEhpc3'
    'RvcnkSMQoKbWFuZ2FTdGF0cxhGIAMoCzIRLkRyaXZlTWFuZ2FTdGF0T3BSCm1hbmdhU3RhdHMS'
    'LgoJYW5raVN0YXRzGEcgAygLMhAuRHJpdmVBbmtpU3RhdE9wUglhbmtpU3RhdHMSMQoKYW5pbW'
    'VTdGF0cxhIIAMoCzIRLkRyaXZlQW5pbWVTdGF0T3BSCmFuaW1lU3RhdHMSOAoMYW5raVByb2Zp'
    'bGVzGFAgASgLMhQuRHJpdmVBbmtpUHJvZmlsZXNPcFIMYW5raVByb2ZpbGVzEkMKEHByb2ZpbG'
    'VPdmVycmlkZXMYUSADKAsyFy5Ecml2ZVByb2ZpbGVPdmVycmlkZU9wUhBwcm9maWxlT3ZlcnJp'
    'ZGVzEjoKDmFwcFByZWZlcmVuY2VzGFIgAygLMhIuRHJpdmVQcmVmZXJlbmNlT3BSDmFwcFByZW'
    'ZlcmVuY2VzEkcKEXNvdXJjZVByZWZlcmVuY2VzGFMgAygLMhkuRHJpdmVTb3VyY2VQcmVmZXJl'
    'bmNlc09wUhFzb3VyY2VQcmVmZXJlbmNlcxJACg9leHRlbnNpb25TdG9yZXMYWiADKAsyFi5Ecm'
    'l2ZUV4dGVuc2lvblN0b3JlT3BSD2V4dGVuc2lvblN0b3JlcxI9Cg5leHRlbnNpb25SZXBvcxhb'
    'IAMoCzIVLkRyaXZlRXh0ZW5zaW9uUmVwb09wUg5leHRlbnNpb25SZXBvcxI5Cg1zYXZlZFNlYX'
    'JjaGVzGFwgAygLMhMuRHJpdmVTYXZlZFNlYXJjaE9wUg1zYXZlZFNlYXJjaGVzEiIKBWZlZWRz'
    'GF0gAygLMgwuRHJpdmVGZWVkT3BSBWZlZWRzEjsKDXNlYXJjaEhpc3RvcnkYXiADKAsyFS5Ecm'
    'l2ZVNlYXJjaEhpc3RvcnlPcFINc2VhcmNoSGlzdG9yeRI6Cg1jdXN0b21CdXR0b25zGF8gAygL'
    'MhQuRHJpdmVDdXN0b21CdXR0b25PcFINY3VzdG9tQnV0dG9ucw==');

@$core.Deprecated('Use driveCategoryOpDescriptor instead')
const DriveCategoryOp$json = {
  '1': 'DriveCategoryOp',
  '2': [
    {'1': 'syncId', '3': 1, '4': 2, '5': 9, '10': 'syncId'},
    {'1': 'name', '3': 2, '4': 2, '5': 9, '10': 'name'},
    {'1': 'flags', '3': 3, '4': 1, '5': 3, '10': 'flags'},
    {'1': 'hidden', '3': 4, '4': 1, '5': 8, '10': 'hidden'},
    {'1': 'updatedAt', '3': 5, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deletedAt', '3': 6, '4': 1, '5': 3, '10': 'deletedAt'},
  ],
};

/// Descriptor for `DriveCategoryOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveCategoryOpDescriptor = $convert.base64Decode(
    'Cg9Ecml2ZUNhdGVnb3J5T3ASFgoGc3luY0lkGAEgAigJUgZzeW5jSWQSEgoEbmFtZRgCIAIoCV'
    'IEbmFtZRIUCgVmbGFncxgDIAEoA1IFZmxhZ3MSFgoGaGlkZGVuGAQgASgIUgZoaWRkZW4SHAoJ'
    'dXBkYXRlZEF0GAUgASgDUgl1cGRhdGVkQXQSHAoJZGVsZXRlZEF0GAYgASgDUglkZWxldGVkQX'
    'Q=');

@$core.Deprecated('Use driveCategoryOrderOpDescriptor instead')
const DriveCategoryOrderOp$json = {
  '1': 'DriveCategoryOrderOp',
  '2': [
    {'1': 'orderedSyncIds', '3': 1, '4': 3, '5': 9, '10': 'orderedSyncIds'},
    {'1': 'updatedAt', '3': 2, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveCategoryOrderOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveCategoryOrderOpDescriptor = $convert.base64Decode(
    'ChREcml2ZUNhdGVnb3J5T3JkZXJPcBImCg5vcmRlcmVkU3luY0lkcxgBIAMoCVIOb3JkZXJlZF'
    'N5bmNJZHMSHAoJdXBkYXRlZEF0GAIgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveEntryCategoriesOpDescriptor instead')
const DriveEntryCategoriesOp$json = {
  '1': 'DriveEntryCategoriesOp',
  '2': [
    {'1': 'source', '3': 1, '4': 2, '5': 3, '10': 'source'},
    {'1': 'url', '3': 2, '4': 2, '5': 9, '10': 'url'},
    {'1': 'categorySyncIds', '3': 3, '4': 3, '5': 9, '10': 'categorySyncIds'},
    {'1': 'updatedAt', '3': 4, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveEntryCategoriesOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveEntryCategoriesOpDescriptor = $convert.base64Decode(
    'ChZEcml2ZUVudHJ5Q2F0ZWdvcmllc09wEhYKBnNvdXJjZRgBIAIoA1IGc291cmNlEhAKA3VybB'
    'gCIAIoCVIDdXJsEigKD2NhdGVnb3J5U3luY0lkcxgDIAMoCVIPY2F0ZWdvcnlTeW5jSWRzEhwK'
    'CXVwZGF0ZWRBdBgEIAEoA1IJdXBkYXRlZEF0');

@$core.Deprecated('Use driveMangaOpDescriptor instead')
const DriveMangaOp$json = {
  '1': 'DriveMangaOp',
  '2': [
    {'1': 'source', '3': 1, '4': 2, '5': 3, '10': 'source'},
    {'1': 'url', '3': 2, '4': 2, '5': 9, '10': 'url'},
    {'1': 'title', '3': 3, '4': 1, '5': 9, '10': 'title'},
    {'1': 'artist', '3': 4, '4': 1, '5': 9, '10': 'artist'},
    {'1': 'author', '3': 5, '4': 1, '5': 9, '10': 'author'},
    {'1': 'description', '3': 6, '4': 1, '5': 9, '10': 'description'},
    {'1': 'genre', '3': 7, '4': 1, '5': 9, '10': 'genre'},
    {'1': 'status', '3': 8, '4': 1, '5': 3, '10': 'status'},
    {'1': 'thumbnailUrl', '3': 9, '4': 1, '5': 9, '10': 'thumbnailUrl'},
    {'1': 'favorite', '3': 10, '4': 1, '5': 8, '10': 'favorite'},
    {
      '1': 'favoriteUpdatedAt',
      '3': 11,
      '4': 1,
      '5': 3,
      '10': 'favoriteUpdatedAt'
    },
    {'1': 'dateAdded', '3': 12, '4': 1, '5': 3, '10': 'dateAdded'},
    {'1': 'viewerFlags', '3': 13, '4': 1, '5': 3, '10': 'viewerFlags'},
    {'1': 'chapterFlags', '3': 14, '4': 1, '5': 3, '10': 'chapterFlags'},
    {'1': 'notes', '3': 15, '4': 1, '5': 9, '10': 'notes'},
    {'1': 'memo', '3': 16, '4': 1, '5': 9, '10': 'memo'},
    {'1': 'updatedAt', '3': 17, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveMangaOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveMangaOpDescriptor = $convert.base64Decode(
    'CgxEcml2ZU1hbmdhT3ASFgoGc291cmNlGAEgAigDUgZzb3VyY2USEAoDdXJsGAIgAigJUgN1cm'
    'wSFAoFdGl0bGUYAyABKAlSBXRpdGxlEhYKBmFydGlzdBgEIAEoCVIGYXJ0aXN0EhYKBmF1dGhv'
    'chgFIAEoCVIGYXV0aG9yEiAKC2Rlc2NyaXB0aW9uGAYgASgJUgtkZXNjcmlwdGlvbhIUCgVnZW'
    '5yZRgHIAEoCVIFZ2VucmUSFgoGc3RhdHVzGAggASgDUgZzdGF0dXMSIgoMdGh1bWJuYWlsVXJs'
    'GAkgASgJUgx0aHVtYm5haWxVcmwSGgoIZmF2b3JpdGUYCiABKAhSCGZhdm9yaXRlEiwKEWZhdm'
    '9yaXRlVXBkYXRlZEF0GAsgASgDUhFmYXZvcml0ZVVwZGF0ZWRBdBIcCglkYXRlQWRkZWQYDCAB'
    'KANSCWRhdGVBZGRlZBIgCgt2aWV3ZXJGbGFncxgNIAEoA1ILdmlld2VyRmxhZ3MSIgoMY2hhcH'
    'RlckZsYWdzGA4gASgDUgxjaGFwdGVyRmxhZ3MSFAoFbm90ZXMYDyABKAlSBW5vdGVzEhIKBG1l'
    'bW8YECABKAlSBG1lbW8SHAoJdXBkYXRlZEF0GBEgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveChapterOpDescriptor instead')
const DriveChapterOp$json = {
  '1': 'DriveChapterOp',
  '2': [
    {'1': 'mangaSource', '3': 1, '4': 2, '5': 3, '10': 'mangaSource'},
    {'1': 'mangaUrl', '3': 2, '4': 2, '5': 9, '10': 'mangaUrl'},
    {'1': 'url', '3': 3, '4': 2, '5': 9, '10': 'url'},
    {'1': 'name', '3': 4, '4': 1, '5': 9, '10': 'name'},
    {'1': 'scanlator', '3': 5, '4': 1, '5': 9, '10': 'scanlator'},
    {'1': 'read', '3': 6, '4': 1, '5': 8, '10': 'read'},
    {'1': 'bookmark', '3': 7, '4': 1, '5': 8, '10': 'bookmark'},
    {'1': 'lastPageRead', '3': 8, '4': 1, '5': 3, '10': 'lastPageRead'},
    {
      '1': 'chapterNumber',
      '3': 9,
      '4': 1,
      '5': 2,
      '7': '-1',
      '10': 'chapterNumber'
    },
    {'1': 'sourceOrder', '3': 10, '4': 1, '5': 3, '10': 'sourceOrder'},
    {'1': 'dateFetch', '3': 11, '4': 1, '5': 3, '10': 'dateFetch'},
    {'1': 'dateUpload', '3': 12, '4': 1, '5': 3, '10': 'dateUpload'},
    {'1': 'memo', '3': 13, '4': 1, '5': 9, '10': 'memo'},
    {'1': 'updatedAt', '3': 14, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveChapterOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveChapterOpDescriptor = $convert.base64Decode(
    'Cg5Ecml2ZUNoYXB0ZXJPcBIgCgttYW5nYVNvdXJjZRgBIAIoA1ILbWFuZ2FTb3VyY2USGgoIbW'
    'FuZ2FVcmwYAiACKAlSCG1hbmdhVXJsEhAKA3VybBgDIAIoCVIDdXJsEhIKBG5hbWUYBCABKAlS'
    'BG5hbWUSHAoJc2NhbmxhdG9yGAUgASgJUglzY2FubGF0b3ISEgoEcmVhZBgGIAEoCFIEcmVhZB'
    'IaCghib29rbWFyaxgHIAEoCFIIYm9va21hcmsSIgoMbGFzdFBhZ2VSZWFkGAggASgDUgxsYXN0'
    'UGFnZVJlYWQSKAoNY2hhcHRlck51bWJlchgJIAEoAjoCLTFSDWNoYXB0ZXJOdW1iZXISIAoLc2'
    '91cmNlT3JkZXIYCiABKANSC3NvdXJjZU9yZGVyEhwKCWRhdGVGZXRjaBgLIAEoA1IJZGF0ZUZl'
    'dGNoEh4KCmRhdGVVcGxvYWQYDCABKANSCmRhdGVVcGxvYWQSEgoEbWVtbxgNIAEoCVIEbWVtbx'
    'IcCgl1cGRhdGVkQXQYDiABKANSCXVwZGF0ZWRBdA==');

@$core.Deprecated('Use driveHistoryOpDescriptor instead')
const DriveHistoryOp$json = {
  '1': 'DriveHistoryOp',
  '2': [
    {'1': 'parentSource', '3': 1, '4': 2, '5': 3, '10': 'parentSource'},
    {'1': 'parentUrl', '3': 2, '4': 2, '5': 9, '10': 'parentUrl'},
    {'1': 'itemUrl', '3': 3, '4': 2, '5': 9, '10': 'itemUrl'},
    {'1': 'lastRead', '3': 4, '4': 1, '5': 3, '10': 'lastRead'},
    {'1': 'timeRead', '3': 5, '4': 1, '5': 3, '10': 'timeRead'},
    {'1': 'updatedAt', '3': 6, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveHistoryOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveHistoryOpDescriptor = $convert.base64Decode(
    'Cg5Ecml2ZUhpc3RvcnlPcBIiCgxwYXJlbnRTb3VyY2UYASACKANSDHBhcmVudFNvdXJjZRIcCg'
    'lwYXJlbnRVcmwYAiACKAlSCXBhcmVudFVybBIYCgdpdGVtVXJsGAMgAigJUgdpdGVtVXJsEhoK'
    'CGxhc3RSZWFkGAQgASgDUghsYXN0UmVhZBIaCgh0aW1lUmVhZBgFIAEoA1IIdGltZVJlYWQSHA'
    'oJdXBkYXRlZEF0GAYgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveTrackOpDescriptor instead')
const DriveTrackOp$json = {
  '1': 'DriveTrackOp',
  '2': [
    {'1': 'parentSource', '3': 1, '4': 2, '5': 3, '10': 'parentSource'},
    {'1': 'parentUrl', '3': 2, '4': 2, '5': 9, '10': 'parentUrl'},
    {'1': 'syncId', '3': 3, '4': 2, '5': 3, '10': 'syncId'},
    {'1': 'remoteId', '3': 4, '4': 1, '5': 3, '10': 'remoteId'},
    {'1': 'libraryId', '3': 5, '4': 1, '5': 3, '10': 'libraryId'},
    {'1': 'title', '3': 6, '4': 1, '5': 9, '10': 'title'},
    {'1': 'lastProgress', '3': 7, '4': 1, '5': 1, '10': 'lastProgress'},
    {'1': 'totalItems', '3': 8, '4': 1, '5': 3, '10': 'totalItems'},
    {'1': 'status', '3': 9, '4': 1, '5': 3, '10': 'status'},
    {'1': 'score', '3': 10, '4': 1, '5': 1, '10': 'score'},
    {'1': 'remoteUrl', '3': 11, '4': 1, '5': 9, '10': 'remoteUrl'},
    {'1': 'startDate', '3': 12, '4': 1, '5': 3, '10': 'startDate'},
    {'1': 'finishDate', '3': 13, '4': 1, '5': 3, '10': 'finishDate'},
    {'1': 'privateTrack', '3': 14, '4': 1, '5': 8, '10': 'privateTrack'},
    {'1': 'updatedAt', '3': 15, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deleted', '3': 16, '4': 1, '5': 8, '10': 'deleted'},
  ],
};

/// Descriptor for `DriveTrackOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveTrackOpDescriptor = $convert.base64Decode(
    'CgxEcml2ZVRyYWNrT3ASIgoMcGFyZW50U291cmNlGAEgAigDUgxwYXJlbnRTb3VyY2USHAoJcG'
    'FyZW50VXJsGAIgAigJUglwYXJlbnRVcmwSFgoGc3luY0lkGAMgAigDUgZzeW5jSWQSGgoIcmVt'
    'b3RlSWQYBCABKANSCHJlbW90ZUlkEhwKCWxpYnJhcnlJZBgFIAEoA1IJbGlicmFyeUlkEhQKBX'
    'RpdGxlGAYgASgJUgV0aXRsZRIiCgxsYXN0UHJvZ3Jlc3MYByABKAFSDGxhc3RQcm9ncmVzcxIe'
    'Cgp0b3RhbEl0ZW1zGAggASgDUgp0b3RhbEl0ZW1zEhYKBnN0YXR1cxgJIAEoA1IGc3RhdHVzEh'
    'QKBXNjb3JlGAogASgBUgVzY29yZRIcCglyZW1vdGVVcmwYCyABKAlSCXJlbW90ZVVybBIcCglz'
    'dGFydERhdGUYDCABKANSCXN0YXJ0RGF0ZRIeCgpmaW5pc2hEYXRlGA0gASgDUgpmaW5pc2hEYX'
    'RlEiIKDHByaXZhdGVUcmFjaxgOIAEoCFIMcHJpdmF0ZVRyYWNrEhwKCXVwZGF0ZWRBdBgPIAEo'
    'A1IJdXBkYXRlZEF0EhgKB2RlbGV0ZWQYECABKAhSB2RlbGV0ZWQ=');

@$core.Deprecated('Use driveExcludedScanlatorsOpDescriptor instead')
const DriveExcludedScanlatorsOp$json = {
  '1': 'DriveExcludedScanlatorsOp',
  '2': [
    {'1': 'source', '3': 1, '4': 2, '5': 3, '10': 'source'},
    {'1': 'url', '3': 2, '4': 2, '5': 9, '10': 'url'},
    {'1': 'scanlators', '3': 3, '4': 3, '5': 9, '10': 'scanlators'},
    {'1': 'updatedAt', '3': 4, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveExcludedScanlatorsOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveExcludedScanlatorsOpDescriptor = $convert.base64Decode(
    'ChlEcml2ZUV4Y2x1ZGVkU2NhbmxhdG9yc09wEhYKBnNvdXJjZRgBIAIoA1IGc291cmNlEhAKA3'
    'VybBgCIAIoCVIDdXJsEh4KCnNjYW5sYXRvcnMYAyADKAlSCnNjYW5sYXRvcnMSHAoJdXBkYXRl'
    'ZEF0GAQgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveAnimeOpDescriptor instead')
const DriveAnimeOp$json = {
  '1': 'DriveAnimeOp',
  '2': [
    {'1': 'source', '3': 1, '4': 2, '5': 3, '10': 'source'},
    {'1': 'url', '3': 2, '4': 2, '5': 9, '10': 'url'},
    {'1': 'title', '3': 3, '4': 1, '5': 9, '10': 'title'},
    {'1': 'artist', '3': 4, '4': 1, '5': 9, '10': 'artist'},
    {'1': 'author', '3': 5, '4': 1, '5': 9, '10': 'author'},
    {'1': 'description', '3': 6, '4': 1, '5': 9, '10': 'description'},
    {'1': 'genre', '3': 7, '4': 1, '5': 9, '10': 'genre'},
    {'1': 'status', '3': 8, '4': 1, '5': 3, '10': 'status'},
    {'1': 'thumbnailUrl', '3': 9, '4': 1, '5': 9, '10': 'thumbnailUrl'},
    {'1': 'favorite', '3': 10, '4': 1, '5': 8, '10': 'favorite'},
    {
      '1': 'favoriteUpdatedAt',
      '3': 11,
      '4': 1,
      '5': 3,
      '10': 'favoriteUpdatedAt'
    },
    {'1': 'dateAdded', '3': 12, '4': 1, '5': 3, '10': 'dateAdded'},
    {'1': 'viewerFlags', '3': 13, '4': 1, '5': 3, '10': 'viewerFlags'},
    {'1': 'episodeFlags', '3': 14, '4': 1, '5': 3, '10': 'episodeFlags'},
    {'1': 'fetchType', '3': 15, '4': 1, '5': 3, '10': 'fetchType'},
    {'1': 'parentSource', '3': 16, '4': 1, '5': 3, '10': 'parentSource'},
    {'1': 'parentUrl', '3': 17, '4': 1, '5': 9, '10': 'parentUrl'},
    {'1': 'seasonFlags', '3': 18, '4': 1, '5': 3, '10': 'seasonFlags'},
    {
      '1': 'seasonNumber',
      '3': 19,
      '4': 1,
      '5': 1,
      '7': '-1',
      '10': 'seasonNumber'
    },
    {
      '1': 'seasonSourceOrder',
      '3': 20,
      '4': 1,
      '5': 3,
      '10': 'seasonSourceOrder'
    },
    {'1': 'updatedAt', '3': 21, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveAnimeOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveAnimeOpDescriptor = $convert.base64Decode(
    'CgxEcml2ZUFuaW1lT3ASFgoGc291cmNlGAEgAigDUgZzb3VyY2USEAoDdXJsGAIgAigJUgN1cm'
    'wSFAoFdGl0bGUYAyABKAlSBXRpdGxlEhYKBmFydGlzdBgEIAEoCVIGYXJ0aXN0EhYKBmF1dGhv'
    'chgFIAEoCVIGYXV0aG9yEiAKC2Rlc2NyaXB0aW9uGAYgASgJUgtkZXNjcmlwdGlvbhIUCgVnZW'
    '5yZRgHIAEoCVIFZ2VucmUSFgoGc3RhdHVzGAggASgDUgZzdGF0dXMSIgoMdGh1bWJuYWlsVXJs'
    'GAkgASgJUgx0aHVtYm5haWxVcmwSGgoIZmF2b3JpdGUYCiABKAhSCGZhdm9yaXRlEiwKEWZhdm'
    '9yaXRlVXBkYXRlZEF0GAsgASgDUhFmYXZvcml0ZVVwZGF0ZWRBdBIcCglkYXRlQWRkZWQYDCAB'
    'KANSCWRhdGVBZGRlZBIgCgt2aWV3ZXJGbGFncxgNIAEoA1ILdmlld2VyRmxhZ3MSIgoMZXBpc2'
    '9kZUZsYWdzGA4gASgDUgxlcGlzb2RlRmxhZ3MSHAoJZmV0Y2hUeXBlGA8gASgDUglmZXRjaFR5'
    'cGUSIgoMcGFyZW50U291cmNlGBAgASgDUgxwYXJlbnRTb3VyY2USHAoJcGFyZW50VXJsGBEgAS'
    'gJUglwYXJlbnRVcmwSIAoLc2Vhc29uRmxhZ3MYEiABKANSC3NlYXNvbkZsYWdzEiYKDHNlYXNv'
    'bk51bWJlchgTIAEoAToCLTFSDHNlYXNvbk51bWJlchIsChFzZWFzb25Tb3VyY2VPcmRlchgUIA'
    'EoA1IRc2Vhc29uU291cmNlT3JkZXISHAoJdXBkYXRlZEF0GBUgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveEpisodeOpDescriptor instead')
const DriveEpisodeOp$json = {
  '1': 'DriveEpisodeOp',
  '2': [
    {'1': 'animeSource', '3': 1, '4': 2, '5': 3, '10': 'animeSource'},
    {'1': 'animeUrl', '3': 2, '4': 2, '5': 9, '10': 'animeUrl'},
    {'1': 'url', '3': 3, '4': 2, '5': 9, '10': 'url'},
    {'1': 'name', '3': 4, '4': 1, '5': 9, '10': 'name'},
    {'1': 'scanlator', '3': 5, '4': 1, '5': 9, '10': 'scanlator'},
    {'1': 'seen', '3': 6, '4': 1, '5': 8, '10': 'seen'},
    {'1': 'bookmark', '3': 7, '4': 1, '5': 8, '10': 'bookmark'},
    {'1': 'fillermark', '3': 8, '4': 1, '5': 8, '10': 'fillermark'},
    {'1': 'lastSecondSeen', '3': 9, '4': 1, '5': 3, '10': 'lastSecondSeen'},
    {'1': 'totalSeconds', '3': 10, '4': 1, '5': 3, '10': 'totalSeconds'},
    {
      '1': 'episodeNumber',
      '3': 11,
      '4': 1,
      '5': 2,
      '7': '-1',
      '10': 'episodeNumber'
    },
    {'1': 'sourceOrder', '3': 12, '4': 1, '5': 3, '10': 'sourceOrder'},
    {'1': 'dateFetch', '3': 13, '4': 1, '5': 3, '10': 'dateFetch'},
    {'1': 'dateUpload', '3': 14, '4': 1, '5': 3, '10': 'dateUpload'},
    {'1': 'updatedAt', '3': 15, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveEpisodeOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveEpisodeOpDescriptor = $convert.base64Decode(
    'Cg5Ecml2ZUVwaXNvZGVPcBIgCgthbmltZVNvdXJjZRgBIAIoA1ILYW5pbWVTb3VyY2USGgoIYW'
    '5pbWVVcmwYAiACKAlSCGFuaW1lVXJsEhAKA3VybBgDIAIoCVIDdXJsEhIKBG5hbWUYBCABKAlS'
    'BG5hbWUSHAoJc2NhbmxhdG9yGAUgASgJUglzY2FubGF0b3ISEgoEc2VlbhgGIAEoCFIEc2Vlbh'
    'IaCghib29rbWFyaxgHIAEoCFIIYm9va21hcmsSHgoKZmlsbGVybWFyaxgIIAEoCFIKZmlsbGVy'
    'bWFyaxImCg5sYXN0U2Vjb25kU2VlbhgJIAEoA1IObGFzdFNlY29uZFNlZW4SIgoMdG90YWxTZW'
    'NvbmRzGAogASgDUgx0b3RhbFNlY29uZHMSKAoNZXBpc29kZU51bWJlchgLIAEoAjoCLTFSDWVw'
    'aXNvZGVOdW1iZXISIAoLc291cmNlT3JkZXIYDCABKANSC3NvdXJjZU9yZGVyEhwKCWRhdGVGZX'
    'RjaBgNIAEoA1IJZGF0ZUZldGNoEh4KCmRhdGVVcGxvYWQYDiABKANSCmRhdGVVcGxvYWQSHAoJ'
    'dXBkYXRlZEF0GA8gASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveNovelOpDescriptor instead')
const DriveNovelOp$json = {
  '1': 'DriveNovelOp',
  '2': [
    {'1': 'source', '3': 1, '4': 2, '5': 3, '10': 'source'},
    {'1': 'url', '3': 2, '4': 2, '5': 9, '10': 'url'},
    {'1': 'title', '3': 3, '4': 1, '5': 9, '10': 'title'},
    {'1': 'author', '3': 4, '4': 1, '5': 9, '10': 'author'},
    {'1': 'description', '3': 5, '4': 1, '5': 9, '10': 'description'},
    {'1': 'thumbnailUrl', '3': 6, '4': 1, '5': 9, '10': 'thumbnailUrl'},
    {'1': 'favorite', '3': 7, '4': 1, '5': 8, '10': 'favorite'},
    {
      '1': 'favoriteUpdatedAt',
      '3': 8,
      '4': 1,
      '5': 3,
      '10': 'favoriteUpdatedAt'
    },
    {'1': 'notes', '3': 9, '4': 1, '5': 9, '10': 'notes'},
    {'1': 'chapterSortMode', '3': 10, '4': 1, '5': 3, '10': 'chapterSortMode'},
    {
      '1': 'chapterSortDescending',
      '3': 11,
      '4': 1,
      '5': 8,
      '10': 'chapterSortDescending'
    },
    {'1': 'isLocal', '3': 12, '4': 1, '5': 8, '10': 'isLocal'},
    {'1': 'updatedAt', '3': 13, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'localFolder', '3': 14, '4': 1, '5': 9, '10': 'localFolder'},
    {'1': 'lang', '3': 15, '4': 1, '5': 9, '10': 'lang'},
    {'1': 'artist', '3': 16, '4': 1, '5': 9, '10': 'artist'},
    {'1': 'genre', '3': 17, '4': 1, '5': 9, '10': 'genre'},
    {'1': 'status', '3': 18, '4': 1, '5': 3, '10': 'status'},
    {'1': 'dateAdded', '3': 19, '4': 1, '5': 3, '10': 'dateAdded'},
    {'1': 'totalChapters', '3': 20, '4': 1, '5': 3, '10': 'totalChapters'},
  ],
};

/// Descriptor for `DriveNovelOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveNovelOpDescriptor = $convert.base64Decode(
    'CgxEcml2ZU5vdmVsT3ASFgoGc291cmNlGAEgAigDUgZzb3VyY2USEAoDdXJsGAIgAigJUgN1cm'
    'wSFAoFdGl0bGUYAyABKAlSBXRpdGxlEhYKBmF1dGhvchgEIAEoCVIGYXV0aG9yEiAKC2Rlc2Ny'
    'aXB0aW9uGAUgASgJUgtkZXNjcmlwdGlvbhIiCgx0aHVtYm5haWxVcmwYBiABKAlSDHRodW1ibm'
    'FpbFVybBIaCghmYXZvcml0ZRgHIAEoCFIIZmF2b3JpdGUSLAoRZmF2b3JpdGVVcGRhdGVkQXQY'
    'CCABKANSEWZhdm9yaXRlVXBkYXRlZEF0EhQKBW5vdGVzGAkgASgJUgVub3RlcxIoCg9jaGFwdG'
    'VyU29ydE1vZGUYCiABKANSD2NoYXB0ZXJTb3J0TW9kZRI0ChVjaGFwdGVyU29ydERlc2NlbmRp'
    'bmcYCyABKAhSFWNoYXB0ZXJTb3J0RGVzY2VuZGluZxIYCgdpc0xvY2FsGAwgASgIUgdpc0xvY2'
    'FsEhwKCXVwZGF0ZWRBdBgNIAEoA1IJdXBkYXRlZEF0EiAKC2xvY2FsRm9sZGVyGA4gASgJUgts'
    'b2NhbEZvbGRlchISCgRsYW5nGA8gASgJUgRsYW5nEhYKBmFydGlzdBgQIAEoCVIGYXJ0aXN0Eh'
    'QKBWdlbnJlGBEgASgJUgVnZW5yZRIWCgZzdGF0dXMYEiABKANSBnN0YXR1cxIcCglkYXRlQWRk'
    'ZWQYEyABKANSCWRhdGVBZGRlZBIkCg10b3RhbENoYXB0ZXJzGBQgASgDUg10b3RhbENoYXB0ZX'
    'Jz');

@$core.Deprecated('Use driveNovelChapterOpDescriptor instead')
const DriveNovelChapterOp$json = {
  '1': 'DriveNovelChapterOp',
  '2': [
    {'1': 'novelSource', '3': 1, '4': 2, '5': 3, '10': 'novelSource'},
    {'1': 'novelUrl', '3': 2, '4': 2, '5': 9, '10': 'novelUrl'},
    {'1': 'url', '3': 3, '4': 2, '5': 9, '10': 'url'},
    {'1': 'name', '3': 4, '4': 1, '5': 9, '10': 'name'},
    {'1': 'read', '3': 5, '4': 1, '5': 8, '10': 'read'},
    {'1': 'bookmark', '3': 6, '4': 1, '5': 8, '10': 'bookmark'},
    {'1': 'lastPageRead', '3': 7, '4': 1, '5': 3, '10': 'lastPageRead'},
    {'1': 'progress', '3': 8, '4': 1, '5': 1, '10': 'progress'},
    {
      '1': 'chapterNumber',
      '3': 9,
      '4': 1,
      '5': 2,
      '7': '-1',
      '10': 'chapterNumber'
    },
    {'1': 'sourceOrder', '3': 10, '4': 1, '5': 3, '10': 'sourceOrder'},
    {'1': 'updatedAt', '3': 11, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'spineIndex', '3': 12, '4': 1, '5': 3, '10': 'spineIndex'},
    {'1': 'totalCharacters', '3': 13, '4': 1, '5': 3, '10': 'totalCharacters'},
  ],
};

/// Descriptor for `DriveNovelChapterOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveNovelChapterOpDescriptor = $convert.base64Decode(
    'ChNEcml2ZU5vdmVsQ2hhcHRlck9wEiAKC25vdmVsU291cmNlGAEgAigDUgtub3ZlbFNvdXJjZR'
    'IaCghub3ZlbFVybBgCIAIoCVIIbm92ZWxVcmwSEAoDdXJsGAMgAigJUgN1cmwSEgoEbmFtZRgE'
    'IAEoCVIEbmFtZRISCgRyZWFkGAUgASgIUgRyZWFkEhoKCGJvb2ttYXJrGAYgASgIUghib29rbW'
    'FyaxIiCgxsYXN0UGFnZVJlYWQYByABKANSDGxhc3RQYWdlUmVhZBIaCghwcm9ncmVzcxgIIAEo'
    'AVIIcHJvZ3Jlc3MSKAoNY2hhcHRlck51bWJlchgJIAEoAjoCLTFSDWNoYXB0ZXJOdW1iZXISIA'
    'oLc291cmNlT3JkZXIYCiABKANSC3NvdXJjZU9yZGVyEhwKCXVwZGF0ZWRBdBgLIAEoA1IJdXBk'
    'YXRlZEF0Eh4KCnNwaW5lSW5kZXgYDCABKANSCnNwaW5lSW5kZXgSKAoPdG90YWxDaGFyYWN0ZX'
    'JzGA0gASgDUg90b3RhbENoYXJhY3RlcnM=');

@$core.Deprecated('Use driveNovelHighlightOpDescriptor instead')
const DriveNovelHighlightOp$json = {
  '1': 'DriveNovelHighlightOp',
  '2': [
    {'1': 'novelSource', '3': 1, '4': 2, '5': 3, '10': 'novelSource'},
    {'1': 'novelUrl', '3': 2, '4': 2, '5': 9, '10': 'novelUrl'},
    {'1': 'chapterUrl', '3': 3, '4': 2, '5': 9, '10': 'chapterUrl'},
    {'1': 'spine', '3': 4, '4': 1, '5': 3, '10': 'spine'},
    {'1': 'begin', '3': 5, '4': 1, '5': 3, '10': 'begin'},
    {'1': 'end', '3': 6, '4': 1, '5': 3, '10': 'end'},
    {'1': 'text', '3': 7, '4': 1, '5': 9, '10': 'text'},
    {'1': 'color', '3': 8, '4': 1, '5': 3, '7': '-16733441', '10': 'color'},
    {'1': 'createdAt', '3': 9, '4': 1, '5': 3, '10': 'createdAt'},
    {'1': 'updatedAt', '3': 10, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deleted', '3': 11, '4': 1, '5': 8, '10': 'deleted'},
  ],
};

/// Descriptor for `DriveNovelHighlightOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveNovelHighlightOpDescriptor = $convert.base64Decode(
    'ChVEcml2ZU5vdmVsSGlnaGxpZ2h0T3ASIAoLbm92ZWxTb3VyY2UYASACKANSC25vdmVsU291cm'
    'NlEhoKCG5vdmVsVXJsGAIgAigJUghub3ZlbFVybBIeCgpjaGFwdGVyVXJsGAMgAigJUgpjaGFw'
    'dGVyVXJsEhQKBXNwaW5lGAQgASgDUgVzcGluZRIUCgViZWdpbhgFIAEoA1IFYmVnaW4SEAoDZW'
    '5kGAYgASgDUgNlbmQSEgoEdGV4dBgHIAEoCVIEdGV4dBIfCgVjb2xvchgIIAEoAzoJLTE2NzMz'
    'NDQxUgVjb2xvchIcCgljcmVhdGVkQXQYCSABKANSCWNyZWF0ZWRBdBIcCgl1cGRhdGVkQXQYCi'
    'ABKANSCXVwZGF0ZWRBdBIYCgdkZWxldGVkGAsgASgIUgdkZWxldGVk');

@$core.Deprecated('Use driveNovelStatOpDescriptor instead')
const DriveNovelStatOp$json = {
  '1': 'DriveNovelStatOp',
  '2': [
    {'1': 'novelSource', '3': 1, '4': 2, '5': 3, '10': 'novelSource'},
    {'1': 'novelUrl', '3': 2, '4': 2, '5': 9, '10': 'novelUrl'},
    {'1': 'dateKey', '3': 3, '4': 2, '5': 9, '10': 'dateKey'},
    {'1': 'charactersRead', '3': 4, '4': 1, '5': 3, '10': 'charactersRead'},
    {'1': 'readingTime', '3': 5, '4': 1, '5': 3, '10': 'readingTime'},
    {'1': 'completedBook', '3': 6, '4': 1, '5': 8, '10': 'completedBook'},
  ],
};

/// Descriptor for `DriveNovelStatOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveNovelStatOpDescriptor = $convert.base64Decode(
    'ChBEcml2ZU5vdmVsU3RhdE9wEiAKC25vdmVsU291cmNlGAEgAigDUgtub3ZlbFNvdXJjZRIaCg'
    'hub3ZlbFVybBgCIAIoCVIIbm92ZWxVcmwSGAoHZGF0ZUtleRgDIAIoCVIHZGF0ZUtleRImCg5j'
    'aGFyYWN0ZXJzUmVhZBgEIAEoA1IOY2hhcmFjdGVyc1JlYWQSIAoLcmVhZGluZ1RpbWUYBSABKA'
    'NSC3JlYWRpbmdUaW1lEiQKDWNvbXBsZXRlZEJvb2sYBiABKAhSDWNvbXBsZXRlZEJvb2s=');

@$core.Deprecated('Use driveMangaStatOpDescriptor instead')
const DriveMangaStatOp$json = {
  '1': 'DriveMangaStatOp',
  '2': [
    {'1': 'dateKey', '3': 1, '4': 2, '5': 9, '10': 'dateKey'},
    {'1': 'charactersRead', '3': 2, '4': 1, '5': 5, '10': 'charactersRead'},
    {'1': 'readingTime', '3': 3, '4': 1, '5': 3, '10': 'readingTime'},
    {'1': 'mangaId', '3': 4, '4': 1, '5': 3, '10': 'mangaId'},
    {'1': 'mangaSource', '3': 5, '4': 1, '5': 3, '10': 'mangaSource'},
    {'1': 'mangaUrl', '3': 6, '4': 1, '5': 9, '10': 'mangaUrl'},
  ],
};

/// Descriptor for `DriveMangaStatOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveMangaStatOpDescriptor = $convert.base64Decode(
    'ChBEcml2ZU1hbmdhU3RhdE9wEhgKB2RhdGVLZXkYASACKAlSB2RhdGVLZXkSJgoOY2hhcmFjdG'
    'Vyc1JlYWQYAiABKAVSDmNoYXJhY3RlcnNSZWFkEiAKC3JlYWRpbmdUaW1lGAMgASgDUgtyZWFk'
    'aW5nVGltZRIYCgdtYW5nYUlkGAQgASgDUgdtYW5nYUlkEiAKC21hbmdhU291cmNlGAUgASgDUg'
    'ttYW5nYVNvdXJjZRIaCghtYW5nYVVybBgGIAEoCVIIbWFuZ2FVcmw=');

@$core.Deprecated('Use driveAnkiStatOpDescriptor instead')
const DriveAnkiStatOp$json = {
  '1': 'DriveAnkiStatOp',
  '2': [
    {'1': 'dateKey', '3': 1, '4': 2, '5': 9, '10': 'dateKey'},
    {'1': 'mangaCards', '3': 2, '4': 1, '5': 5, '10': 'mangaCards'},
    {'1': 'novelCards', '3': 3, '4': 1, '5': 5, '10': 'novelCards'},
    {'1': 'animeCards', '3': 4, '4': 1, '5': 5, '10': 'animeCards'},
    {'1': 'profileId', '3': 5, '4': 1, '5': 9, '10': 'profileId'},
    {'1': 'titleId', '3': 6, '4': 1, '5': 9, '10': 'titleId'},
    {'1': 'titleSource', '3': 7, '4': 1, '5': 3, '10': 'titleSource'},
    {'1': 'titleUrl', '3': 8, '4': 1, '5': 9, '10': 'titleUrl'},
    {'1': 'titleDomain', '3': 9, '4': 1, '5': 9, '10': 'titleDomain'},
  ],
};

/// Descriptor for `DriveAnkiStatOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveAnkiStatOpDescriptor = $convert.base64Decode(
    'Cg9Ecml2ZUFua2lTdGF0T3ASGAoHZGF0ZUtleRgBIAIoCVIHZGF0ZUtleRIeCgptYW5nYUNhcm'
    'RzGAIgASgFUgptYW5nYUNhcmRzEh4KCm5vdmVsQ2FyZHMYAyABKAVSCm5vdmVsQ2FyZHMSHgoK'
    'YW5pbWVDYXJkcxgEIAEoBVIKYW5pbWVDYXJkcxIcCglwcm9maWxlSWQYBSABKAlSCXByb2ZpbG'
    'VJZBIYCgd0aXRsZUlkGAYgASgJUgd0aXRsZUlkEiAKC3RpdGxlU291cmNlGAcgASgDUgt0aXRs'
    'ZVNvdXJjZRIaCgh0aXRsZVVybBgIIAEoCVIIdGl0bGVVcmwSIAoLdGl0bGVEb21haW4YCSABKA'
    'lSC3RpdGxlRG9tYWlu');

@$core.Deprecated('Use driveAnimeStatOpDescriptor instead')
const DriveAnimeStatOp$json = {
  '1': 'DriveAnimeStatOp',
  '2': [
    {'1': 'dateKey', '3': 1, '4': 2, '5': 9, '10': 'dateKey'},
    {'1': 'watchTime', '3': 2, '4': 1, '5': 3, '10': 'watchTime'},
    {'1': 'animeId', '3': 3, '4': 1, '5': 3, '10': 'animeId'},
    {'1': 'animeSource', '3': 4, '4': 1, '5': 3, '10': 'animeSource'},
    {'1': 'animeUrl', '3': 5, '4': 1, '5': 9, '10': 'animeUrl'},
  ],
};

/// Descriptor for `DriveAnimeStatOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveAnimeStatOpDescriptor = $convert.base64Decode(
    'ChBEcml2ZUFuaW1lU3RhdE9wEhgKB2RhdGVLZXkYASACKAlSB2RhdGVLZXkSHAoJd2F0Y2hUaW'
    '1lGAIgASgDUgl3YXRjaFRpbWUSGAoHYW5pbWVJZBgDIAEoA1IHYW5pbWVJZBIgCgthbmltZVNv'
    'dXJjZRgEIAEoA1ILYW5pbWVTb3VyY2USGgoIYW5pbWVVcmwYBSABKAlSCGFuaW1lVXJs');

@$core.Deprecated('Use driveAnkiProfilesOpDescriptor instead')
const DriveAnkiProfilesOp$json = {
  '1': 'DriveAnkiProfilesOp',
  '2': [
    {
      '1': 'profilesJson',
      '3': 1,
      '4': 1,
      '5': 9,
      '7': '[]',
      '10': 'profilesJson'
    },
    {'1': 'activeProfileId', '3': 2, '4': 1, '5': 9, '10': 'activeProfileId'},
    {'1': 'updatedAt', '3': 3, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveAnkiProfilesOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveAnkiProfilesOpDescriptor = $convert.base64Decode(
    'ChNEcml2ZUFua2lQcm9maWxlc09wEiYKDHByb2ZpbGVzSnNvbhgBIAEoCToCW11SDHByb2ZpbG'
    'VzSnNvbhIoCg9hY3RpdmVQcm9maWxlSWQYAiABKAlSD2FjdGl2ZVByb2ZpbGVJZBIcCgl1cGRh'
    'dGVkQXQYAyABKANSCXVwZGF0ZWRBdA==');

@$core.Deprecated('Use driveProfileOverrideOpDescriptor instead')
const DriveProfileOverrideOp$json = {
  '1': 'DriveProfileOverrideOp',
  '2': [
    {'1': 'kind', '3': 1, '4': 2, '5': 9, '10': 'kind'},
    {'1': 'source', '3': 2, '4': 1, '5': 3, '10': 'source'},
    {'1': 'url', '3': 3, '4': 1, '5': 9, '10': 'url'},
    {'1': 'profileId', '3': 4, '4': 1, '5': 9, '10': 'profileId'},
    {'1': 'updatedAt', '3': 5, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveProfileOverrideOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveProfileOverrideOpDescriptor = $convert.base64Decode(
    'ChZEcml2ZVByb2ZpbGVPdmVycmlkZU9wEhIKBGtpbmQYASACKAlSBGtpbmQSFgoGc291cmNlGA'
    'IgASgDUgZzb3VyY2USEAoDdXJsGAMgASgJUgN1cmwSHAoJcHJvZmlsZUlkGAQgASgJUglwcm9m'
    'aWxlSWQSHAoJdXBkYXRlZEF0GAUgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use drivePreferenceOpDescriptor instead')
const DrivePreferenceOp$json = {
  '1': 'DrivePreferenceOp',
  '2': [
    {'1': 'key', '3': 1, '4': 2, '5': 9, '10': 'key'},
    {'1': 'type', '3': 2, '4': 1, '5': 9, '10': 'type'},
    {'1': 'value', '3': 3, '4': 1, '5': 9, '10': 'value'},
    {'1': 'stringSet', '3': 4, '4': 3, '5': 9, '10': 'stringSet'},
    {'1': 'deleted', '3': 5, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 6, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DrivePreferenceOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List drivePreferenceOpDescriptor = $convert.base64Decode(
    'ChFEcml2ZVByZWZlcmVuY2VPcBIQCgNrZXkYASACKAlSA2tleRISCgR0eXBlGAIgASgJUgR0eX'
    'BlEhQKBXZhbHVlGAMgASgJUgV2YWx1ZRIcCglzdHJpbmdTZXQYBCADKAlSCXN0cmluZ1NldBIY'
    'CgdkZWxldGVkGAUgASgIUgdkZWxldGVkEhwKCXVwZGF0ZWRBdBgGIAEoA1IJdXBkYXRlZEF0');

@$core.Deprecated('Use driveSourcePreferencesOpDescriptor instead')
const DriveSourcePreferencesOp$json = {
  '1': 'DriveSourcePreferencesOp',
  '2': [
    {'1': 'sourceKey', '3': 1, '4': 2, '5': 9, '10': 'sourceKey'},
    {
      '1': 'prefs',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.DrivePreferenceOp',
      '10': 'prefs'
    },
    {'1': 'updatedAt', '3': 3, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveSourcePreferencesOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveSourcePreferencesOpDescriptor = $convert.base64Decode(
    'ChhEcml2ZVNvdXJjZVByZWZlcmVuY2VzT3ASHAoJc291cmNlS2V5GAEgAigJUglzb3VyY2VLZX'
    'kSKAoFcHJlZnMYAiADKAsyEi5Ecml2ZVByZWZlcmVuY2VPcFIFcHJlZnMSHAoJdXBkYXRlZEF0'
    'GAMgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveExtensionStoreOpDescriptor instead')
const DriveExtensionStoreOp$json = {
  '1': 'DriveExtensionStoreOp',
  '2': [
    {'1': 'indexUrl', '3': 1, '4': 2, '5': 9, '10': 'indexUrl'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'badgeLabel', '3': 3, '4': 1, '5': 9, '10': 'badgeLabel'},
    {'1': 'signingKey', '3': 4, '4': 1, '5': 9, '10': 'signingKey'},
    {'1': 'contactWebsite', '3': 5, '4': 1, '5': 9, '10': 'contactWebsite'},
    {'1': 'contactDiscord', '3': 6, '4': 1, '5': 9, '10': 'contactDiscord'},
    {'1': 'isLegacy', '3': 7, '4': 1, '5': 8, '10': 'isLegacy'},
    {'1': 'extensionListUrl', '3': 8, '4': 1, '5': 9, '10': 'extensionListUrl'},
    {'1': 'deleted', '3': 9, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 10, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveExtensionStoreOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveExtensionStoreOpDescriptor = $convert.base64Decode(
    'ChVEcml2ZUV4dGVuc2lvblN0b3JlT3ASGgoIaW5kZXhVcmwYASACKAlSCGluZGV4VXJsEhIKBG'
    '5hbWUYAiABKAlSBG5hbWUSHgoKYmFkZ2VMYWJlbBgDIAEoCVIKYmFkZ2VMYWJlbBIeCgpzaWdu'
    'aW5nS2V5GAQgASgJUgpzaWduaW5nS2V5EiYKDmNvbnRhY3RXZWJzaXRlGAUgASgJUg5jb250YW'
    'N0V2Vic2l0ZRImCg5jb250YWN0RGlzY29yZBgGIAEoCVIOY29udGFjdERpc2NvcmQSGgoIaXNM'
    'ZWdhY3kYByABKAhSCGlzTGVnYWN5EioKEGV4dGVuc2lvbkxpc3RVcmwYCCABKAlSEGV4dGVuc2'
    'lvbkxpc3RVcmwSGAoHZGVsZXRlZBgJIAEoCFIHZGVsZXRlZBIcCgl1cGRhdGVkQXQYCiABKANS'
    'CXVwZGF0ZWRBdA==');

@$core.Deprecated('Use driveExtensionRepoOpDescriptor instead')
const DriveExtensionRepoOp$json = {
  '1': 'DriveExtensionRepoOp',
  '2': [
    {'1': 'domain', '3': 1, '4': 2, '5': 9, '10': 'domain'},
    {'1': 'baseUrl', '3': 2, '4': 2, '5': 9, '10': 'baseUrl'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'shortName', '3': 4, '4': 1, '5': 9, '10': 'shortName'},
    {'1': 'website', '3': 5, '4': 1, '5': 9, '10': 'website'},
    {
      '1': 'signingKeyFingerprint',
      '3': 6,
      '4': 1,
      '5': 9,
      '10': 'signingKeyFingerprint'
    },
    {'1': 'deleted', '3': 7, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 8, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveExtensionRepoOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveExtensionRepoOpDescriptor = $convert.base64Decode(
    'ChREcml2ZUV4dGVuc2lvblJlcG9PcBIWCgZkb21haW4YASACKAlSBmRvbWFpbhIYCgdiYXNlVX'
    'JsGAIgAigJUgdiYXNlVXJsEhIKBG5hbWUYAyABKAlSBG5hbWUSHAoJc2hvcnROYW1lGAQgASgJ'
    'UglzaG9ydE5hbWUSGAoHd2Vic2l0ZRgFIAEoCVIHd2Vic2l0ZRI0ChVzaWduaW5nS2V5RmluZ2'
    'VycHJpbnQYBiABKAlSFXNpZ25pbmdLZXlGaW5nZXJwcmludBIYCgdkZWxldGVkGAcgASgIUgdk'
    'ZWxldGVkEhwKCXVwZGF0ZWRBdBgIIAEoA1IJdXBkYXRlZEF0');

@$core.Deprecated('Use driveSavedSearchOpDescriptor instead')
const DriveSavedSearchOp$json = {
  '1': 'DriveSavedSearchOp',
  '2': [
    {'1': 'domain', '3': 1, '4': 2, '5': 9, '10': 'domain'},
    {'1': 'source', '3': 2, '4': 2, '5': 3, '10': 'source'},
    {'1': 'name', '3': 3, '4': 2, '5': 9, '10': 'name'},
    {'1': 'query', '3': 4, '4': 1, '5': 9, '10': 'query'},
    {'1': 'filtersJson', '3': 5, '4': 1, '5': 9, '10': 'filtersJson'},
    {'1': 'deleted', '3': 6, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 7, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveSavedSearchOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveSavedSearchOpDescriptor = $convert.base64Decode(
    'ChJEcml2ZVNhdmVkU2VhcmNoT3ASFgoGZG9tYWluGAEgAigJUgZkb21haW4SFgoGc291cmNlGA'
    'IgAigDUgZzb3VyY2USEgoEbmFtZRgDIAIoCVIEbmFtZRIUCgVxdWVyeRgEIAEoCVIFcXVlcnkS'
    'IAoLZmlsdGVyc0pzb24YBSABKAlSC2ZpbHRlcnNKc29uEhgKB2RlbGV0ZWQYBiABKAhSB2RlbG'
    'V0ZWQSHAoJdXBkYXRlZEF0GAcgASgDUgl1cGRhdGVkQXQ=');

@$core.Deprecated('Use driveFeedOpDescriptor instead')
const DriveFeedOp$json = {
  '1': 'DriveFeedOp',
  '2': [
    {'1': 'domain', '3': 1, '4': 2, '5': 9, '10': 'domain'},
    {'1': 'source', '3': 2, '4': 2, '5': 3, '10': 'source'},
    {'1': 'savedSearchName', '3': 3, '4': 1, '5': 9, '10': 'savedSearchName'},
    {'1': 'global', '3': 4, '4': 1, '5': 8, '7': 'true', '10': 'global'},
    {'1': 'feedOrder', '3': 5, '4': 1, '5': 3, '10': 'feedOrder'},
    {'1': 'deleted', '3': 6, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 7, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveFeedOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveFeedOpDescriptor = $convert.base64Decode(
    'CgtEcml2ZUZlZWRPcBIWCgZkb21haW4YASACKAlSBmRvbWFpbhIWCgZzb3VyY2UYAiACKANSBn'
    'NvdXJjZRIoCg9zYXZlZFNlYXJjaE5hbWUYAyABKAlSD3NhdmVkU2VhcmNoTmFtZRIcCgZnbG9i'
    'YWwYBCABKAg6BHRydWVSBmdsb2JhbBIcCglmZWVkT3JkZXIYBSABKANSCWZlZWRPcmRlchIYCg'
    'dkZWxldGVkGAYgASgIUgdkZWxldGVkEhwKCXVwZGF0ZWRBdBgHIAEoA1IJdXBkYXRlZEF0');

@$core.Deprecated('Use driveSearchHistoryOpDescriptor instead')
const DriveSearchHistoryOp$json = {
  '1': 'DriveSearchHistoryOp',
  '2': [
    {'1': 'scope', '3': 1, '4': 2, '5': 9, '10': 'scope'},
    {'1': 'query', '3': 2, '4': 2, '5': 9, '10': 'query'},
    {'1': 'lastSearchedAt', '3': 3, '4': 1, '5': 3, '10': 'lastSearchedAt'},
  ],
};

/// Descriptor for `DriveSearchHistoryOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveSearchHistoryOpDescriptor = $convert.base64Decode(
    'ChREcml2ZVNlYXJjaEhpc3RvcnlPcBIUCgVzY29wZRgBIAIoCVIFc2NvcGUSFAoFcXVlcnkYAi'
    'ACKAlSBXF1ZXJ5EiYKDmxhc3RTZWFyY2hlZEF0GAMgASgDUg5sYXN0U2VhcmNoZWRBdA==');

@$core.Deprecated('Use driveCustomButtonOpDescriptor instead')
const DriveCustomButtonOp$json = {
  '1': 'DriveCustomButtonOp',
  '2': [
    {'1': 'name', '3': 1, '4': 2, '5': 9, '10': 'name'},
    {'1': 'isFavorite', '3': 2, '4': 1, '5': 8, '10': 'isFavorite'},
    {'1': 'sortIndex', '3': 3, '4': 1, '5': 3, '10': 'sortIndex'},
    {'1': 'content', '3': 4, '4': 1, '5': 9, '10': 'content'},
    {'1': 'longPressContent', '3': 5, '4': 1, '5': 9, '10': 'longPressContent'},
    {'1': 'onStartup', '3': 6, '4': 1, '5': 9, '10': 'onStartup'},
    {'1': 'deleted', '3': 7, '4': 1, '5': 8, '10': 'deleted'},
    {'1': 'updatedAt', '3': 8, '4': 1, '5': 3, '10': 'updatedAt'},
  ],
};

/// Descriptor for `DriveCustomButtonOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveCustomButtonOpDescriptor = $convert.base64Decode(
    'ChNEcml2ZUN1c3RvbUJ1dHRvbk9wEhIKBG5hbWUYASACKAlSBG5hbWUSHgoKaXNGYXZvcml0ZR'
    'gCIAEoCFIKaXNGYXZvcml0ZRIcCglzb3J0SW5kZXgYAyABKANSCXNvcnRJbmRleBIYCgdjb250'
    'ZW50GAQgASgJUgdjb250ZW50EioKEGxvbmdQcmVzc0NvbnRlbnQYBSABKAlSEGxvbmdQcmVzc0'
    'NvbnRlbnQSHAoJb25TdGFydHVwGAYgASgJUglvblN0YXJ0dXASGAoHZGVsZXRlZBgHIAEoCFIH'
    'ZGVsZXRlZBIcCgl1cGRhdGVkQXQYCCABKANSCXVwZGF0ZWRBdA==');

@$core.Deprecated('Use driveMergedReferenceDescriptor instead')
const DriveMergedReference$json = {
  '1': 'DriveMergedReference',
  '2': [
    {'1': 'isInfo', '3': 1, '4': 1, '5': 8, '10': 'isInfo'},
    {
      '1': 'getUpdates',
      '3': 2,
      '4': 1,
      '5': 8,
      '7': 'true',
      '10': 'getUpdates'
    },
    {'1': 'sortMode', '3': 3, '4': 1, '5': 5, '10': 'sortMode'},
    {'1': 'priority', '3': 4, '4': 1, '5': 5, '10': 'priority'},
    {'1': 'download', '3': 5, '4': 1, '5': 8, '7': 'true', '10': 'download'},
    {'1': 'entrySource', '3': 6, '4': 1, '5': 3, '10': 'entrySource'},
    {'1': 'entryUrl', '3': 7, '4': 1, '5': 9, '10': 'entryUrl'},
  ],
};

/// Descriptor for `DriveMergedReference`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveMergedReferenceDescriptor = $convert.base64Decode(
    'ChREcml2ZU1lcmdlZFJlZmVyZW5jZRIWCgZpc0luZm8YASABKAhSBmlzSW5mbxIkCgpnZXRVcG'
    'RhdGVzGAIgASgIOgR0cnVlUgpnZXRVcGRhdGVzEhoKCHNvcnRNb2RlGAMgASgFUghzb3J0TW9k'
    'ZRIaCghwcmlvcml0eRgEIAEoBVIIcHJpb3JpdHkSIAoIZG93bmxvYWQYBSABKAg6BHRydWVSCG'
    'Rvd25sb2FkEiAKC2VudHJ5U291cmNlGAYgASgDUgtlbnRyeVNvdXJjZRIaCghlbnRyeVVybBgH'
    'IAEoCVIIZW50cnlVcmw=');

@$core.Deprecated('Use driveMergedEntryOpDescriptor instead')
const DriveMergedEntryOp$json = {
  '1': 'DriveMergedEntryOp',
  '2': [
    {'1': 'mergeSource', '3': 1, '4': 2, '5': 3, '10': 'mergeSource'},
    {'1': 'mergeUrl', '3': 2, '4': 2, '5': 9, '10': 'mergeUrl'},
    {
      '1': 'references',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.DriveMergedReference',
      '10': 'references'
    },
    {'1': 'updatedAt', '3': 4, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deleted', '3': 5, '4': 1, '5': 8, '10': 'deleted'},
  ],
};

/// Descriptor for `DriveMergedEntryOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveMergedEntryOpDescriptor = $convert.base64Decode(
    'ChJEcml2ZU1lcmdlZEVudHJ5T3ASIAoLbWVyZ2VTb3VyY2UYASACKANSC21lcmdlU291cmNlEh'
    'oKCG1lcmdlVXJsGAIgAigJUghtZXJnZVVybBI1CgpyZWZlcmVuY2VzGAMgAygLMhUuRHJpdmVN'
    'ZXJnZWRSZWZlcmVuY2VSCnJlZmVyZW5jZXMSHAoJdXBkYXRlZEF0GAQgASgDUgl1cGRhdGVkQX'
    'QSGAoHZGVsZXRlZBgFIAEoCFIHZGVsZXRlZA==');

@$core.Deprecated('Use driveCustomMangaInfoOpDescriptor instead')
const DriveCustomMangaInfoOp$json = {
  '1': 'DriveCustomMangaInfoOp',
  '2': [
    {'1': 'mangaSource', '3': 1, '4': 2, '5': 3, '10': 'mangaSource'},
    {'1': 'mangaUrl', '3': 2, '4': 2, '5': 9, '10': 'mangaUrl'},
    {'1': 'title', '3': 3, '4': 1, '5': 9, '10': 'title'},
    {'1': 'author', '3': 4, '4': 1, '5': 9, '10': 'author'},
    {'1': 'artist', '3': 5, '4': 1, '5': 9, '10': 'artist'},
    {'1': 'thumbnailUrl', '3': 6, '4': 1, '5': 9, '10': 'thumbnailUrl'},
    {'1': 'description', '3': 7, '4': 1, '5': 9, '10': 'description'},
    {'1': 'genre', '3': 8, '4': 3, '5': 9, '10': 'genre'},
    {'1': 'status', '3': 9, '4': 1, '5': 3, '10': 'status'},
    {'1': 'updatedAt', '3': 10, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deleted', '3': 11, '4': 1, '5': 8, '10': 'deleted'},
  ],
};

/// Descriptor for `DriveCustomMangaInfoOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveCustomMangaInfoOpDescriptor = $convert.base64Decode(
    'ChZEcml2ZUN1c3RvbU1hbmdhSW5mb09wEiAKC21hbmdhU291cmNlGAEgAigDUgttYW5nYVNvdX'
    'JjZRIaCghtYW5nYVVybBgCIAIoCVIIbWFuZ2FVcmwSFAoFdGl0bGUYAyABKAlSBXRpdGxlEhYK'
    'BmF1dGhvchgEIAEoCVIGYXV0aG9yEhYKBmFydGlzdBgFIAEoCVIGYXJ0aXN0EiIKDHRodW1ibm'
    'FpbFVybBgGIAEoCVIMdGh1bWJuYWlsVXJsEiAKC2Rlc2NyaXB0aW9uGAcgASgJUgtkZXNjcmlw'
    'dGlvbhIUCgVnZW5yZRgIIAMoCVIFZ2VucmUSFgoGc3RhdHVzGAkgASgDUgZzdGF0dXMSHAoJdX'
    'BkYXRlZEF0GAogASgDUgl1cGRhdGVkQXQSGAoHZGVsZXRlZBgLIAEoCFIHZGVsZXRlZA==');

@$core.Deprecated('Use driveSearchTagDescriptor instead')
const DriveSearchTag$json = {
  '1': 'DriveSearchTag',
  '2': [
    {'1': 'namespace', '3': 1, '4': 1, '5': 9, '10': 'namespace'},
    {'1': 'name', '3': 2, '4': 2, '5': 9, '10': 'name'},
    {'1': 'type', '3': 3, '4': 1, '5': 5, '10': 'type'},
  ],
};

/// Descriptor for `DriveSearchTag`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveSearchTagDescriptor = $convert.base64Decode(
    'Cg5Ecml2ZVNlYXJjaFRhZxIcCgluYW1lc3BhY2UYASABKAlSCW5hbWVzcGFjZRISCgRuYW1lGA'
    'IgAigJUgRuYW1lEhIKBHR5cGUYAyABKAVSBHR5cGU=');

@$core.Deprecated('Use driveSearchTitleDescriptor instead')
const DriveSearchTitle$json = {
  '1': 'DriveSearchTitle',
  '2': [
    {'1': 'title', '3': 1, '4': 2, '5': 9, '10': 'title'},
    {'1': 'type', '3': 2, '4': 1, '5': 5, '10': 'type'},
  ],
};

/// Descriptor for `DriveSearchTitle`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveSearchTitleDescriptor = $convert.base64Decode(
    'ChBEcml2ZVNlYXJjaFRpdGxlEhQKBXRpdGxlGAEgAigJUgV0aXRsZRISCgR0eXBlGAIgASgFUg'
    'R0eXBl');

@$core.Deprecated('Use driveFlatMetadataOpDescriptor instead')
const DriveFlatMetadataOp$json = {
  '1': 'DriveFlatMetadataOp',
  '2': [
    {'1': 'mangaSource', '3': 1, '4': 2, '5': 3, '10': 'mangaSource'},
    {'1': 'mangaUrl', '3': 2, '4': 2, '5': 9, '10': 'mangaUrl'},
    {'1': 'uploader', '3': 3, '4': 1, '5': 9, '10': 'uploader'},
    {'1': 'extra', '3': 4, '4': 1, '5': 9, '10': 'extra'},
    {'1': 'indexedExtra', '3': 5, '4': 1, '5': 9, '10': 'indexedExtra'},
    {'1': 'extraVersion', '3': 6, '4': 1, '5': 5, '10': 'extraVersion'},
    {
      '1': 'tags',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.DriveSearchTag',
      '10': 'tags'
    },
    {
      '1': 'titles',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.DriveSearchTitle',
      '10': 'titles'
    },
    {'1': 'updatedAt', '3': 9, '4': 1, '5': 3, '10': 'updatedAt'},
    {'1': 'deleted', '3': 10, '4': 1, '5': 8, '10': 'deleted'},
  ],
};

/// Descriptor for `DriveFlatMetadataOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List driveFlatMetadataOpDescriptor = $convert.base64Decode(
    'ChNEcml2ZUZsYXRNZXRhZGF0YU9wEiAKC21hbmdhU291cmNlGAEgAigDUgttYW5nYVNvdXJjZR'
    'IaCghtYW5nYVVybBgCIAIoCVIIbWFuZ2FVcmwSGgoIdXBsb2FkZXIYAyABKAlSCHVwbG9hZGVy'
    'EhQKBWV4dHJhGAQgASgJUgVleHRyYRIiCgxpbmRleGVkRXh0cmEYBSABKAlSDGluZGV4ZWRFeH'
    'RyYRIiCgxleHRyYVZlcnNpb24YBiABKAVSDGV4dHJhVmVyc2lvbhIjCgR0YWdzGAcgAygLMg8u'
    'RHJpdmVTZWFyY2hUYWdSBHRhZ3MSKQoGdGl0bGVzGAggAygLMhEuRHJpdmVTZWFyY2hUaXRsZV'
    'IGdGl0bGVzEhwKCXVwZGF0ZWRBdBgJIAEoA1IJdXBkYXRlZEF0EhgKB2RlbGV0ZWQYCiABKAhS'
    'B2RlbGV0ZWQ=');
