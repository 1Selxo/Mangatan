import 'package:mangayomi/eval/model/m_pages.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/extension_page.dart';
import 'package:mangayomi/services/local_source_browser.dart';
import 'package:mangayomi/services/perf/perf_metrics.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:mangayomi/main.dart';
part 'get_latest_updates.g.dart';

@riverpod
Future<MPages?> getLatestUpdates(
  Ref ref, {
  required Source source,
  required int page,
}) => PerfMetrics.trace(PerfFlow.browseSource, label: 'latest', () async {
  if (source.name == "local" && source.lang == "") {
    return loadLocalSourcePage(
      isar,
      itemType: source.itemType,
      page: page,
      latest: true,
    );
  }
  return fetchExtensionPage(
    ref,
    page: page,
    source: source,
    serviceType: 'getLatestUpdates',
  );
});
