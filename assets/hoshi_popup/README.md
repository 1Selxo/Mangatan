# Hoshi Reader popup renderer

Mangatan adapts the [Hoshi Reader](https://github.com/Manhhao/Hoshi-Reader) popup to Flutter. The host in `lib/modules/mining/widgets/hoshi_dictionary_popup.dart` handles dictionary media, nested and kanji lookups, audio, navigation, and Anki. On Linux, the reader overlay and dictionary search share the WebKitGTK surface in `lib/modules/widgets/reader_browser.dart`. The popup sends an array containing the handler name and payload through the WebKit reply API. A load failure or WebKit process exit switches the view to the Flutter dictionary renderer.

The selection engine, language utilities, four language policies, theme and pointer gestures come from [Hoshi Reader Android at 65ed5cf](https://github.com/HuangAntimony/Hoshi-Reader-Android/tree/65ed5cf214a817fa5e6d21b17e0b5975897d430b/app/src/main/assets/hoshi-web). The files named `selection*.js`, `language-*.js`, `popup-theme.css` and `popup-gestures.js` are unmodified. Update them together when refreshing the Android integration.

`popup.js` and `popup.css` retain the Mangatan host protocol, dictionary style isolation, glossary selection and card controls. The renderer incorporates Android's dictionary media observer and pitch graphs. Its scroll adapter targets the web view's own document. Mangatan binds bundled scripts to `window.hoshiBridge` to preserve the native `window.webkit.messageHandlers` object.

The upstream copyright and SPDX notices are retained. The renderer is distributed under GPL-3.0-or-later. See `LICENSE`.
