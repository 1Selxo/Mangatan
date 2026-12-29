import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/eval/mihon/bridge_protocol.dart';
import 'package:mangayomi/eval/model/source_preference.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/services/reconcile_mihon_sources.dart';

void main() {
  final children = List.generate(40, (id) => Source(id: id));
  final descriptors = [
    for (final source in children)
      MihonSourceDescriptor(
        id: '${source.id}',
        name: 'Site',
        lang: 'en',
        baseUrl: '',
      ),
  ];

  test('a 40-language factory without preferences is rebuilt once', () async {
    var requests = 0;
    final result = await fetchMihonFactoryDescriptors(
      children,
      preferencesFor: (_) => const [],
      fetch: (_, _) async {
        requests++;
        return descriptors;
      },
    );
    expect(requests, 1);
    expect(result, same(descriptors));
  });

  test('each configured child still applies preferences in order', () async {
    final calls = <int?>[];
    final last = descriptors.sublist(0, 3);
    final result = await fetchMihonFactoryDescriptors(
      children,
      preferencesFor: (s) => [0, 3, 22].contains(s.id)
          ? [SourcePreference(key: 'server-${s.id}')]
          : const [],
      fetch: (source, preferences) async {
        calls.add(source.id);
        expect(preferences.single.key, 'server-${source.id}');
        return source.id == 22 ? last : descriptors;
      },
    );
    expect(calls, [0, 3, 22]);
    expect(result, same(last));
  });

  test(
    'a missing or unavailable first child falls back to a sibling',
    () async {
      final calls = <int?>[];
      final result = await fetchMihonFactoryDescriptors(
        children,
        preferencesFor: (_) => const [],
        fetch: (s, _) async {
          calls.add(s.id);
          if (s.id == 0) return null;
          if (s.id == 1) return [];
          return descriptors;
        },
      );
      expect(calls, [0, 1, 2]);
      expect(result, same(descriptors));
    },
  );
  test(
    'never reconciles a partial response after a configured child fails',
    () async {
      final result = await fetchMihonFactoryDescriptors(
        children,
        preferencesFor: (s) =>
            s.id == 3 ? [SourcePreference(key: 'library')] : const [],
        fetch: (s, _) async => s.id == 3 ? null : descriptors,
      );
      expect(result, isNull);
    },
  );
}
