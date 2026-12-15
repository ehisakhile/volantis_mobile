import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/export.dart';
import 'package:volantis_live/features/recordings/data/models/recording_model.dart';
import 'package:volantis_live/services/download_manager.dart';
import 'package:volantis_live/services/file_cipher.dart';

void main() {
  group('file cipher', () {
    late Directory dir;
    final random = Random(7);
    Uint8List bytes(int n) =>
        Uint8List.fromList(List.generate(n, (_) => random.nextInt(256)));
    final key = bytes(32);
    final iv = bytes(16);

    setUp(() => dir = Directory.systemTemp.createTempSync('cipher'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<Uint8List> run(Uint8List data, {required bool encrypt}) async {
      final from = File('${dir.path}/from')..writeAsBytesSync(data);
      final to = File('${dir.path}/to');
      await cipherFile(
        source: from.path,
        destination: to.path,
        key: key,
        iv: iv,
        encrypt: encrypt,
      );
      return to.readAsBytesSync();
    }

    // The way files already on people's phones were written
    Uint8List before(Uint8List data) =>
        (PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
              ..init(
                true,
                PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
                  ParametersWithIV(KeyParameter(key), iv),
                  null,
                ),
              ))
            .process(data);

    const piece = 1 << 20;
    for (final size in [1, 15, 16, 17, piece - 1, piece, piece + 1, piece * 2]) {
      test('$size bytes: same as before, and back again', () async {
        final data = bytes(size);
        final encrypted = await run(data, encrypt: true);
        expect(base64Encode(encrypted) == base64Encode(before(data)), isTrue);
        final back = await run(encrypted, encrypt: false);
        expect(base64Encode(back) == base64Encode(data), isTrue);
      });
    }

    test('a cut off file is refused', () async {
      final encrypted = await run(bytes(1000), encrypt: true);
      expect(
        run(Uint8List.sublistView(encrypted, 0, 999), encrypt: false),
        throwsA(isA<Exception>()),
      );
    });
  });

  test('Wi-Fi only decides which networks may download', () {
    bool allowed(List<ConnectivityResult> n, bool wifiOnly) =>
        DownloadManager.isNetworkAllowed(n, wifiOnly: wifiOnly);
    const wifi = ConnectivityResult.wifi;
    const mobile = ConnectivityResult.mobile;
    const vpn = ConnectivityResult.vpn;
    const none = ConnectivityResult.none;

    expect(allowed([wifi], true), isTrue);
    expect(allowed([vpn, wifi], true), isTrue);
    expect(allowed([mobile], true), isFalse);
    expect(allowed([mobile], false), isTrue);
    expect(allowed([none], false), isFalse);
    expect(allowed([], false), isFalse);
  });

  test('a waiting download is the same after being saved and read back', () {
    final task = DownloadTask(
      recording: Recording(
        id: 5,
        companyId: 1,
        title: 'Sunday service - Recording',
        s3Url: 's3',
        streamingUrl: '/recordings/stream/5',
        createdAt: DateTime(2026, 12, 13),
      ),
      downloadUrl: 'https://example.test/5.mp3',
      fileType: 'audio',
      companyName: 'Noble',
    );
    final json = jsonEncode(task);
    final back = DownloadTask.fromJson(jsonDecode(json));
    expect(back.id, 5);
    expect(jsonEncode(back), json);
  });
}
