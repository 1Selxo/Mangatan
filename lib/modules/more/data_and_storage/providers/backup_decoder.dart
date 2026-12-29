// Decoding a mangayomi-format backup's JSON contents, transparently
// handling AES-encrypted backups. Kept apart from restore.dart: this only
// reads and decrypts a file, it never touches Isar.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/modules/more/data_and_storage/widgets/backup_encryption_password_dialog.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/services/backup_password_storage.dart';

// Passwords belong to the local restore session. Legacy archives can
// contain a password field, even in plain JSON. Never use that as a credential.
final _restorePasswords = Expando<String>();

/// A cancelled preview or a merge must leave this device's settings alone.
Future<void> rememberRestoredPassword(
  Map<String, dynamic> backup,
  BuildContext context,
) async {
  final password = _restorePasswords[backup];
  _restorePasswords[backup] = null;
  if (password == null || !context.mounted) return;
  final settings = backup['settings'];
  if (settings is List &&
      settings.any((row) => row['backupEncryptionEnabled'] == true)) {
    await persistResolvedPassword(password, context);
  }
}

/// Tries the locally stored password before prompting. A successful
/// decryption can be previewed before the user decides whether to restore.
Future<Map<String, dynamic>> decodeMangayomiBackup(
  String path,
  BuildContext context,
) async {
  String? passwordToTry;
  var triedStoredPassword = false;
  var wasIncorrect = false;
  final l10n = l10nLocalizations(context)!;

  while (true) {
    try {
      final backup = await readMangayomiBackupJson(path, passwordToTry);

      if (passwordToTry != null) _restorePasswords[backup] = passwordToTry;
      return backup;
    } catch (error) {
      if (!isBackupPasswordError(error, triedPassword: passwordToTry != null)) {
        rethrow;
      }
      if (!triedStoredPassword) {
        triedStoredPassword = true;
        final stored = await BackupPasswordStorage.get();
        if (stored != null) {
          passwordToTry = stored;
          continue;
        }
      }
      if (!context.mounted) rethrow;
      final entered = await showBackupDecryptPasswordDialog(
        context,
        wasIncorrect: wasIncorrect,
      );
      if (entered == null) {
        throw Exception(l10n.password_required_to_restore);
      }
      passwordToTry = entered;
      wasIncorrect = true;
    }
  }
}

/// Whether [error], from reading a backup, means its password is missing or
/// wrong, as opposed to the file being unreadable: a corrupt or empty file
/// is reported as it is instead of asking for a password over and over.
bool isBackupPasswordError(Object error, {required bool triedPassword}) {
  if (error is FileSystemException || error is BackupIntegrityError) {
    return false;
  }
  if (error is ArchiveException && error.message.contains('password')) {
    return true;
  }
  // ZipCrypto's only password check lets one wrong password in 256 through,
  // and the entry then fails to inflate or decode like a corrupt one.
  return triedPassword;
}

/// Decompresses (and decrypts, given [password]) the backup at [path] and
/// parses its JSON on a background isolate, so a large backup doesn't block
/// the UI. Any error reaches the caller as it did when this ran inline.
/// Kept apart from [decodeMangayomiBackup] so the isolate's closure captures
/// nothing but these two arguments.
Future<Map<String, dynamic>> readMangayomiBackupJson(
  String path,
  String? password,
) => Isolate.run(() => _readBackupJson(path, password));

Map<String, dynamic> _readBackupJson(String path, String? password) {
  final stream = InputFileStream(path);
  try {
    final archive = ZipDecoder().decodeStream(stream, password: password);
    // decodeStream() only parses headers and buffers raw compressed
    // bytes - it doesn't verify/decrypt content (and so won't throw on a
    // wrong password) until the content is actually read, hence forcing
    // that access here rather than after returning.
    final jsonFile = archive.files.where((f) => f.isFile).firstOrNull;
    if (jsonFile == null) {
      throw const FormatException('Empty backup archive');
    }
    final bytes = jsonFile.content as List<int>;
    final checksum = jsonFile.crc32;
    // AE-2 archives use an authenticated payload and store a zero CRC.
    if (bytes.length != jsonFile.size ||
        (checksum != null && checksum != 0 && getCrc32(bytes) != checksum)) {
      throw const BackupIntegrityError(
        'The archive is damaged. Try an earlier backup.',
      );
    }
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const BackupIntegrityError('Missing backup object.');
    }
    verifyBackupSections(decoded);
    decoded.remove('backupEncryptionPassword');
    return decoded;
  } finally {
    stream.close();
  }
}

class BackupIntegrityError extends FormatException {
  const BackupIntegrityError(super.message);
}

/// Partial exports are valid. Only validate sections that were selected.
void verifyBackupSections(Map<String, dynamic> data) {
  if (!const ['1', '2'].contains(data['version'])) {
    throw const BackupIntegrityError(
      'Unsupported backup version. Check the export format.',
    );
  }
  var found = false;
  for (final key in [
    'manga',
    'categories',
    'chapters',
    'downloads',
    'tracks',
    'history',
    'updates',
    'settings',
    'extensions_preferences',
    'trackPreferences',
    'extensions',
    'customButtons',
  ]) {
    if (!data.containsKey(key)) continue;
    final rows = data[key];
    if (rows is! List || rows.any((row) => row is! Map<String, dynamic>)) {
      throw BackupIntegrityError(
        'The $key section is incomplete. Try another backup.',
      );
    }
    found = true;
  }
  if (!found) {
    throw const BackupIntegrityError(
      'There are no restorable sections in this file.',
    );
  }
}
