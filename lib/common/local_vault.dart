import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dabaitu_clash/common/path.dart';
import 'package:dabaitu_clash/common/print.dart';
import 'package:dabaitu_clash/enum/enum.dart';

/// Encrypts locally persisted secrets (login token, subscription URL) at rest.
///
/// The master key lives in a separate per-user application data file. This
/// protects the data from casual inspection of the database/preferences files;
/// a hardware-backed keystore is not used.
class LocalVault {
  LocalVault._();

  static final LocalVault instance = LocalVault._();

  static const _prefix = 'enc:v1:';
  static const _keyFileName = '.local_vault_key';

  Uint8List? _subKey;
  Future<void>? _initFuture;

  Future<void> ensureInitialized() => _initFuture ??= _load();

  bool isEncrypted(String value) => value.startsWith(_prefix);

  Future<void> _load() async {
    try {
      final dir = Directory(await appPath.homeDirPath);
      await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}$_keyFileName');
      Uint8List master;
      if (await file.exists()) {
        final raw = (await file.readAsString()).trim();
        master = base64.decode(raw);
        if (master.length != 32) {
          throw const FormatException('invalid vault key length');
        }
      } else {
        final random = Random.secure();
        master = Uint8List.fromList(
          List<int>.generate(32, (_) => random.nextInt(256)),
        );
        await file.writeAsString(base64.encode(master), flush: true);
        if (!Platform.isWindows) {
          try {
            await Process.run('chmod', ['600', file.path]);
          } catch (_) {
            // 权限收紧失败不影响加密功能
          }
        }
      }
      _subKey = Uint8List.fromList(
        Hmac(
          sha256,
          master,
        ).convert(utf8.encode('dabaitu-local-vault-v1')).bytes,
      );
    } catch (error) {
      commonPrint.log(
        'LocalVault init failed: $error',
        logLevel: LogLevel.warning,
      );
      _subKey = null;
    }
  }

  String encrypt(String value) {
    if (value.isEmpty || isEncrypted(value)) return value;
    final key = _subKey;
    if (key == null) return value;
    try {
      final nonce = Uint8List(16);
      final random = Random.secure();
      for (var i = 0; i < nonce.length; i++) {
        nonce[i] = random.nextInt(256);
      }
      final data = utf8.encode(value);
      final cipher = Uint8List(data.length);
      final mac = Hmac(sha256, key);
      for (
        var offset = 0, block = 0;
        offset < data.length;
        offset += 32, block++
      ) {
        final stream = _keystream(mac, nonce, block);
        final end = offset + 32 < data.length ? offset + 32 : data.length;
        for (var i = offset; i < end; i++) {
          cipher[i] = data[i] ^ stream[i - offset];
        }
      }
      final tag = mac.convert([...nonce, ...cipher]).bytes.sublist(0, 16);
      final blob = Uint8List(16 + cipher.length + 16);
      blob.setRange(0, 16, nonce);
      blob.setRange(16, 16 + cipher.length, cipher);
      blob.setRange(16 + cipher.length, blob.length, tag);
      return '$_prefix${base64.encode(blob)}';
    } catch (error) {
      commonPrint.log(
        'LocalVault encrypt failed: $error',
        logLevel: LogLevel.warning,
      );
      return value;
    }
  }

  String decrypt(String value) {
    if (!isEncrypted(value)) return value;
    final key = _subKey;
    if (key == null) return '';
    try {
      final blob = base64.decode(value.substring(_prefix.length));
      if (blob.length < 32) return '';
      final nonce = Uint8List.sublistView(blob, 0, 16);
      final cipherLength = blob.length - 32;
      final cipher = Uint8List.sublistView(blob, 16, 16 + cipherLength);
      final tag = Uint8List.sublistView(blob, 16 + cipherLength, blob.length);
      final mac = Hmac(sha256, key);
      final expected = mac.convert([...nonce, ...cipher]).bytes;
      var diff = 0;
      for (var i = 0; i < 16; i++) {
        diff |= tag[i] ^ expected[i];
      }
      if (diff != 0) return '';
      final plain = Uint8List(cipherLength);
      for (
        var offset = 0, block = 0;
        offset < cipherLength;
        offset += 32, block++
      ) {
        final stream = _keystream(mac, nonce, block);
        final end = offset + 32 < cipherLength
            ? offset + 32
            : cipherLength;
        for (var i = offset; i < end; i++) {
          plain[i] = cipher[i] ^ stream[i - offset];
        }
      }
      return utf8.decode(plain);
    } catch (error) {
      commonPrint.log(
        'LocalVault decrypt failed: $error',
        logLevel: LogLevel.warning,
      );
      return '';
    }
  }

  List<int> _keystream(Hmac mac, Uint8List nonce, int block) {
    final input = Uint8List(24);
    input.setRange(0, 16, nonce);
    var counter = block;
    for (var i = 23; i >= 16; i--) {
      input[i] = counter & 0xff;
      counter >>= 8;
    }
    return mac.convert(input).bytes;
  }
}

final localVault = LocalVault.instance;
