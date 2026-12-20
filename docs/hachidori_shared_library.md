# Hachidori shared dictionary library

Mangatan can use the read-only dictionary library exposed by a Hachidori host.
Use Hachidori to import, update, reorder, enable or remove shared dictionaries. Unlinking immediately restores Mangatan's local
Yomitan dictionary controls without deleting local dictionaries.

![Hachidori connection and linked read-only library states](screenshots/hachidori-shared-library.png)

## Link a library

1. Install [Hachidori Relay for Anki](https://github.com/bee-san/hachidori-anki)
   and keep Anki open. Use a relay version that accepts the
   `hoshi://hoshidicts` origin on `/link`.
2. Keep the browser running with [Hachidori](https://github.com/bee-san/hachidori)
   and sharing enabled. Enable network sharing only when connecting from
   another device on a trusted network. The WebSocket connection is unencrypted.
3. In Mangatan, open **More → Settings → Dictionaries & audio**. Enter
   `127.0.0.1` on the same computer, or the host address shown by Hachidori
   on another device. The default port is `8771`.
4. Select **Test connection** and confirm the host before choosing
   **Link library**. The host manages the displayed list and its ordering.
5. Use standalone dictionary search or tap text in the reader. A linked
   installation needs no local dictionaries. If the host disconnects, Mangatan
   waits for it to return. Choose **Unlink** to resume local lookups.

## Test the live connection

Use a disposable Hachidori profile. From the Hachidori source directory,
run `node test/make-fixture.mjs` and import
`test/fixtures/hachidori-fixture.zip` in the extension. With sharing enabled,
run the following from the Mangatan project root. Change the port if needed.

```sh
HACHIDORI_TEST_ADDRESS=127.0.0.1:8771 \
  flutter test test/services/hachidori/hachidori_live_test.dart
```

The test probes the host, reads its status, checks deinflection, frequency,
pitch, dictionary-specific search, kanji, CSS and a PNG, then reconnects.
It leaves the app's saved connection and the shared library unchanged.
Without the environment variable the live test is skipped.

## Manual verification checklist

- [ ] Start with at least one local Mangatan dictionary and confirm import,
      enable/disable, reorder, rename, update, and remove controls are visible.
- [ ] Probe an invalid address and confirm the failure is actionable and
      **Link library** remains disabled.
- [ ] Probe a real Hachidori host and confirm its name, version, and dictionary
      count before linking.
- [ ] Link and confirm every host dictionary appears in host order with the
      correct enabled or disabled status.
- [ ] Confirm all local mutation controls are absent while linked.
- [ ] Look up a term with plain and structured glossary content. Verify
      frequencies, pitch data, dictionary CSS, and glossary media.
- [ ] Look up a Kanji entry and open a nested popup lookup.
- [ ] Change the host dictionary library and confirm Mangatan refreshes reads
      without mixing in local results.
- [ ] Disconnect and reconnect the host. Confirm the UI reports state changes
      and resumes the same linked library.
- [ ] Unlink and confirm the original local dictionaries and mutation controls
      return unchanged.
- [ ] On iOS, accept Local Network access and test a release-signed physical
      device on the same LAN.
- [ ] On Android, verify release-build cleartext `ws://` reachability on the
      same LAN.
- [ ] On desktop, verify loopback and LAN addresses, then repeat after an app
      restart to confirm the link setting is restored.
