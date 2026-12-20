import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/anime/widgets/subtitle_view.dart';
import 'package:mangayomi/modules/mining/widgets/hoshi_dictionary_popup.dart';

void main() {
  test('only the currently dismissed popup clears the subtitle highlight', () {
    expect(
      subtitleHighlightDismissalIsCurrent(
        popupGeneration: 4,
        currentGeneration: 4,
      ),
      isTrue,
    );
    expect(
      subtitleHighlightDismissalIsCurrent(
        popupGeneration: 3,
        currentGeneration: 4,
      ),
      isFalse,
    );
  });

  test('subtitle lookup starts at the hovered Japanese character', () {
    final selection = subtitleLookupSelectionForTesting('夜払いがきます', 1);

    expect(selection.text, '払いがきます');
    expect(selection.start, 1);
    expect(selection.end, 7);
  });

  test('subtitle lookup expands to the complete hovered ASCII word', () {
    final selection = subtitleLookupSelectionForTesting('please pay now', 9);

    expect(selection.text, 'pay');
    expect(selection.start, 7);
    expect(selection.end, 10);
  });

  test('highlight geometry covers only the confirmed match', () {
    final match = subtitleHighlightRectsForTesting(
      text: '夜払いがきます',
      start: 1,
      end: 3,
    );
    final fullTail = subtitleHighlightRectsForTesting(
      text: '夜払いがきます',
      start: 1,
      end: 7,
    );

    expect(match, hasLength(1));
    expect(fullTail, hasLength(1));
    expect(match.single.width, lessThan(fullTail.single.width));
  });

  test('subtitle zero position clears the seek bar at every player size', () {
    final largeInset = subtitleBottomInsetForSeekBar(
      playerHeight: 1440,
      seekBarTop: 1300,
    );
    final compactInset = subtitleBottomInsetForSeekBar(
      playerHeight: 360,
      seekBarTop: 220,
    );

    expect(1440 - largeInset, lessThan(1300));
    expect(360 - compactInset, lessThan(220));
    expect(
      subtitleBottomInset(seekBarInset: largeInset, position: 0),
      largeInset,
    );
    expect(subtitleBottomInset(seekBarInset: 0, position: 0), 24);
  });

  test('subtitle offsets respect the timeline and the safe area', () {
    expect(subtitleBottomInset(seekBarInset: 0, position: -10), 14);
    expect(subtitleBottomInset(seekBarInset: 0, position: 40), 64);
    expect(subtitleBottomInset(seekBarInset: 120, position: -10), 120);
    expect(subtitleBottomInset(seekBarInset: 120, position: 150), 174);
    expect(
      subtitleBottomInset(seekBarInset: 0, position: -40, safeBottom: 16),
      16,
    );
  });

  test('legacy subtitle settings default position to zero', () {
    final settings = PlayerSubtitleSettings.fromJson({'fontSize': 45});

    expect(settings.position, 0);
    expect(settings.fontWeight, isNull);
    expect(settings.outlineThickness, isNull);
    expect(settings.shadowThickness, 0);
    expect(effectiveSubtitleOutlineThickness(settings), closeTo(3.375, 0.001));
    expect(settings.toJson()['position'], 0);
  });

  test('subtitle appearance settings map to the rendered text style', () {
    final settings = PlayerSubtitleSettings(
      fontSize: 48,
      fontWeight: 500,
      outlineThickness: 4.5,
      shadowThickness: 6,
    );

    final style = subtitleTextStyleFromSettings(settings);

    expect(style.fontSize, 48);
    expect(style.fontWeight, FontWeight.w500);
    expect(style.decorationThickness, 4.5);
    expect(style.shadows, hasLength(1));
    expect(style.shadows!.single.blurRadius, 6);
  });

  test(
    'persistent Hoshi renderer refreshes payload without reloading shell',
    () {
      final script = hoshiReplaceRenderScriptForEntries([
        {'expression': '払う'},
      ]);

      expect(script, contains('__mangayomiHoshiRenderToken'));
      expect(script, contains('window.lookupEntries = [{"expression":"払う"}]'));
      expect(
        script,
        contains('window.entryCount = window.lookupEntries.length'),
      );
      expect(script, contains('entries-container'));
      expect(script, contains('window.renderPopup()'));
      expect(script, isNot(contains('location.reload')));
    },
  );
}
