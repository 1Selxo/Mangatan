import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/services/hachidori/hachidori_sharing_client.dart';

// Opt in with a disposable host running Hachidori's hachidori-fixture.zip.
// This uses the production WebSocket transport and only performs reads.
void main() {
  final address = Platform.environment['HACHIDORI_TEST_ADDRESS']?.trim() ?? '';
  test(
    'reads the Hachidori fixture through an actual sharing relay',
    () async {
      final client = HachidoriSharingClient(
        clientName: 'Mangatan',
        clientVersion: '1.3.2',
      );
      addTearDown(client.dispose);
      const dictionary = 'hachidori-fixture';
      final probe = await client.probe(address);
      expect(
        probe.dictionaries.map((entry) => entry.title),
        contains(dictionary),
      );
      expect(client.state.linked, isFalse);
      client.link(address);
      expect((await client.status()).ready, isTrue);

      final hits = await client.lookup('食べたかった');
      final term = hits.firstWhere((entry) => entry.deinflected == '食べる').term;
      expect(term.glossaries.first.glossary, contains('to eat'));
      expect(term.frequencies.first.frequencies.first.value, 142);
      expect(term.pitches, isNotEmpty);

      final scoped = await client.lookupDictionary(
        '食べる',
        dictionary: dictionary,
      );
      expect(scoped.first.term.glossaries.first.dictName, dictionary);
      final kanji = await client.lookupKanji('食');
      expect(kanji.first.term.glossaries.first.glossary, contains('food'));
      final styles = await client.styles();
      expect(styles.any((style) => style.dictName == dictionary), isTrue);
      final media = await client.media(
        dictionary: dictionary,
        path: 'media/kanji.png',
      );
      expect(media?.take(4), [137, 80, 78, 71]);

      client.unlink();
      expect(client.state.linked, isFalse);
      client.link(address);
      expect((await client.lookup('食べる')).first.term.expression, '食べる');
    },
    skip: address.isEmpty
        ? 'Set HACHIDORI_TEST_ADDRESS to the test relay.'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
