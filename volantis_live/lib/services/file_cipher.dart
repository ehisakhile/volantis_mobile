import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// AES-256-CBC with PKCS7 padding over whole files, a piece at a time and away
/// from the UI thread. An hour of audio is about 60 MB, which would otherwise
/// freeze the app and have to fit in memory.
Future<void> cipherFile({
  required String source,
  required String destination,
  required Uint8List key,
  required Uint8List iv,
  required bool encrypt,
}) => Isolate.run(
  () => encrypt
      ? _encrypt(source, destination, key, iv)
      : _decrypt(source, destination, key, iv),
);

const _block = 16;
const _piece = 1 << 20;

BlockCipher _cipher(bool encrypt, Uint8List key, Uint8List iv) =>
    CBCBlockCipher(AESEngine())
      ..init(encrypt, ParametersWithIV(KeyParameter(key), iv));

/// Fills [buffer] as far as the file goes
int _read(RandomAccessFile file, Uint8List buffer) {
  var filled = 0;
  while (filled < buffer.length) {
    final n = file.readIntoSync(buffer, filled);
    if (n <= 0) break;
    filled += n;
  }
  return filled;
}

void _encrypt(String source, String destination, Uint8List key, Uint8List iv) {
  final cipher = _cipher(true, key, iv);
  final input = File(source).openSync();
  final output = File(destination).openSync(mode: FileMode.write);
  try {
    final buffer = Uint8List(_piece);
    final result = Uint8List(_piece + _block);
    while (true) {
      final n = _read(input, buffer);
      final whole = n - n % _block;
      for (var i = 0; i < whole; i += _block) {
        cipher.processBlock(buffer, i, result, i);
      }
      if (n == _piece) {
        output.writeFromSync(result, 0, whole);
        continue;
      }
      final padding = _block - (n - whole);
      final last = Uint8List(_block)
        ..fillRange(0, _block, padding)
        ..setRange(0, n - whole, buffer, whole);
      cipher.processBlock(last, 0, result, whole);
      output.writeFromSync(result, 0, whole + _block);
      return;
    }
  } finally {
    input.closeSync();
    output.closeSync();
  }
}

void _decrypt(String source, String destination, Uint8List key, Uint8List iv) {
  final cipher = _cipher(false, key, iv);
  final input = File(source).openSync();
  final output = File(destination).openSync(mode: FileMode.write);
  try {
    var left = input.lengthSync();
    if (left == 0 || left % _block != 0) {
      throw const FormatException('Downloaded file is damaged');
    }
    final buffer = Uint8List(_piece);
    final result = Uint8List(_piece);
    while (left > 0) {
      final n = _read(input, buffer);
      if (n == 0 || n % _block != 0) {
        throw const FormatException('Downloaded file is damaged');
      }
      for (var i = 0; i < n; i += _block) {
        cipher.processBlock(buffer, i, result, i);
      }
      left -= n;
      var end = n;
      if (left == 0) {
        final padding = result[n - 1];
        if (padding < 1 || padding > _block) {
          throw const FormatException('Downloaded file is damaged');
        }
        end -= padding;
      }
      output.writeFromSync(result, 0, end);
    }
  } finally {
    input.closeSync();
    output.closeSync();
  }
}
