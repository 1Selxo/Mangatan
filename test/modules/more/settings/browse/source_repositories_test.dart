import 'dart:async';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:mangayomi/modules/more/settings/browse/source_repositories.dart';
import 'package:mangayomi/services/fetch_item_sources.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

const _index = 'https://example.test/new/index.pb';

void main() {
  Future<void> openRepositories(
    WidgetTester tester, {
    _ExistingRepoState? repositories,
    Future<Repo?>? index,
    Future<void> Function()? onRefresh,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          extensionsRepoStateProvider(ItemType.anime)
              .overrideWith(() => repositories ?? _ExistingRepoState()),
          repoSourceCountsProvider(ItemType.anime)
              .overrideWith((_) => const Stream.empty()),
          if (index != null)
            getRepoInfosProvider(jsonUrl: _index).overrideWith((_) => index),
          if (onRefresh != null)
            fetchItemSourcesListProvider(
              reFresh: true,
              itemType: ItemType.anime,
            ).overrideWith((_) => onRefresh()),
        ],
        child: MaterialApp(
          builder: BotToastInit(),
          navigatorObservers: [BotToastNavigatorObserver()],
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SourceRepositories(itemType: ItemType.anime),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> openAddDialog(
    WidgetTester tester, {
    _ExistingRepoState? repositories,
    Future<Repo?>? index,
  }) async {
    await openRepositories(tester, repositories: repositories, index: index);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
  }

  ShioriButton addButton(WidgetTester tester) => tester.widget<ShioriButton>(
    find.descendant(
      of: find.byType(ShioriDialog),
      matching: find.widgetWithText(ShioriButton, 'Add'),
    ),
  );

  testWidgets('a pasted protobuf index enables Add without a field error', (
    tester,
  ) async {
    await openAddDialog(tester);
    expect(addButton(tester).onPressed, isNull);

    // Pasted links often carry a trailing newline.
    await tester.enterText(
      find.byType(TextFormField),
      'https://example.test/repo/index.min.pb\n',
    );
    await tester.pump();

    expect(addButton(tester).onPressed, isNotNull);
    expect(
      tester.state<FormFieldState<String>>(find.byType(TextFormField)).hasError,
      isFalse,
    );
  });

  testWidgets('the field and Add agree on rejected links', (tester) async {
    await openAddDialog(tester);

    for (final link in [
      'ftp://example.test/index.json',
      'http:index.json',
      'https:///index.pb',
      'https://example.test/existing/index.min.json/',
    ]) {
      await tester.enterText(find.byType(TextFormField), link);
      await tester.pump();
      expect(addButton(tester).onPressed, isNull, reason: link);
    }
    expect(find.text('Repository already exists!'), findsOneWidget);
  });

  testWidgets(
    'cancelling a pending index does not subscribe during dismissal',
    (tester) async {
      final repositories = _ExistingRepoState();
      final index = Completer<Repo?>();
      await openAddDialog(
        tester,
        repositories: repositories,
        index: index.future,
      );
      await tester.enterText(find.byType(TextFormField), _index);
      await tester.pump();
      addButton(tester).onPressed!();
      await tester.pump();
      expect(find.byType(ShioriLoading), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      index.complete(Repo(jsonUrl: _index, name: 'Cancelled'));
      await tester.pumpAndSettle();
      expect(repositories.writes, isEmpty);
      expect(find.text('Cancelled'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('adding a repository retains changes made during the lookup', (
    tester,
  ) async {
    final repositories = _ExistingRepoState();
    final index = Completer<Repo?>();
    await openAddDialog(
      tester,
      repositories: repositories,
      index: index.future,
    );
    await tester.enterText(find.byType(TextFormField), _index);
    await tester.pump();
    addButton(tester).onPressed!();
    await tester.pump();
    await repositories.set([
      Repo(jsonUrl: 'https://example.org/live.json', name: 'Live'),
    ]);
    index.complete(Repo(jsonUrl: _index, name: 'New'));
    await tester.pumpAndSettle();
    expect(repositories.writes.last.map((r) => r.name), ['Live', 'New']);
    expect(find.byType(ShioriDialog), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
  });

  testWidgets('refresh can be retried after a provider failure', (
    tester,
  ) async {
    var calls = 0;
    await openRepositories(
      tester,
      onRefresh: () async {
        if (++calls == 1) throw Exception('Offline');
      },
    );
    final refresh = find.byIcon(Symbols.refresh_rounded);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(refresh, findsOneWidget);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(refresh, findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
  });
}

class _ExistingRepoState extends ExtensionsRepoState {
  final writes = <List<Repo>>[];

  @override
  Future<void> set(List<Repo> value) async {
    writes.add(value);
    state = value;
  }

  @override
  List<Repo> build(ItemType itemType) => [
    Repo(
      name: 'Existing',
      jsonUrl: 'https://example.test/existing/index.min.json',
    ),
  ];
}
