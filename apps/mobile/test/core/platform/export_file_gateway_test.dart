import 'dart:convert';
import 'dart:io';

import 'package:envoy/core/platform/platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'fake_export_file_gateway.dart';

void main() {
  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync('envoy_export_test_');
  });

  tearDown(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  List<File> filesUnder(Directory root) {
    return root
        .listSync(recursive: true)
        .whereType<File>()
        .toList(growable: false);
  }

  group('SharePlusExportFileGateway (FEAT-014, C-017, Screen 13)', () {
    test(
      'delivers exact UTF-8 JSON bytes as one named temp file and cleans it up',
      () async {
        final List<int> bytes = utf8.encode(
          jsonEncode(<String, Object?>{'name': 'Zoë', 'exported': true}),
        );
        ShareParams? captured;
        String? sharedPath;
        List<File> filesDuringShare = <File>[];
        SharePlusExportFileGateway? gateway;
        gateway = SharePlusExportFileGateway(
          temporaryDirectory: () => tempRoot,
          share: (ShareParams params) async {
            captured = params;
            final XFile file = params.files!.single;
            sharedPath = file.path;
            filesDuringShare = filesUnder(tempRoot);
            expect(await file.readAsBytes(), bytes);
            return const ShareResult(
              'com.example.target',
              ShareResultStatus.success,
            );
          },
        );

        final ExportDeliveryResult result = await gateway.deliverExport(
          privacyRequestId: 'pr_1',
          jsonBytes: bytes,
        );

        expect(result, ExportDeliveryResult.delivered);
        expect(captured, isNotNull);
        expect(captured!.files, hasLength(1));
        expect(captured!.fileNameOverrides, <String>['envoy-export-pr_1.json']);
        expect(captured!.title, 'envoy-export-pr_1.json');
        expect(captured!.subject, 'envoy-export-pr_1.json');
        final XFile shared = captured!.files!.single;
        expect(shared.name, 'envoy-export-pr_1.json');
        expect(shared.mimeType, 'application/json');
        expect(shared.path.endsWith('envoy-export-pr_1.json'), isTrue);
        expect(filesDuringShare, hasLength(1));
        expect(filesDuringShare.single.path, sharedPath);
        expect(File(sharedPath!).existsSync(), isFalse);
        expect(filesUnder(tempRoot), isEmpty);
      },
    );

    test('maps dismissed share result to cancelled and cleans up', () async {
      String? sharedPath;
      final SharePlusExportFileGateway gateway = SharePlusExportFileGateway(
        temporaryDirectory: () => tempRoot,
        share: (ShareParams params) async {
          sharedPath = params.files!.single.path;
          expect(File(sharedPath!).existsSync(), isTrue);
          return const ShareResult('', ShareResultStatus.dismissed);
        },
      );

      final ExportDeliveryResult result = await gateway.deliverExport(
        privacyRequestId: 'pr_2',
        jsonBytes: utf8.encode('{"ok":true}'),
      );

      expect(result, ExportDeliveryResult.cancelled);
      expect(File(sharedPath!).existsSync(), isFalse);
      expect(filesUnder(tempRoot), isEmpty);
    });

    test(
      'maps unavailable share result, exceptions, and write errors to failed',
      () async {
        final SharePlusExportFileGateway unavailable =
            SharePlusExportFileGateway(
              temporaryDirectory: () => tempRoot,
              share: (ShareParams params) async => ShareResult.unavailable,
            );
        expect(
          await unavailable.deliverExport(
            privacyRequestId: 'pr_3',
            jsonBytes: <int>[123, 125],
          ),
          ExportDeliveryResult.failed,
        );
        expect(filesUnder(tempRoot), isEmpty);

        final SharePlusExportFileGateway platformFailure =
            SharePlusExportFileGateway(
              temporaryDirectory: () => tempRoot,
              share: (ShareParams params) async =>
                  throw PlatformException(code: 'share_failed'),
            );
        expect(
          await platformFailure.deliverExport(
            privacyRequestId: 'pr_4',
            jsonBytes: <int>[123, 125],
          ),
          ExportDeliveryResult.failed,
        );
        expect(filesUnder(tempRoot), isEmpty);

        final SharePlusExportFileGateway writeFailure =
            SharePlusExportFileGateway(
              temporaryDirectory: () =>
                  Directory('${tempRoot.path}${Platform.pathSeparator}missing'),
              share: (ShareParams params) async =>
                  const ShareResult('ok', ShareResultStatus.success),
            );
        expect(
          await writeFailure.deliverExport(
            privacyRequestId: 'pr_5',
            jsonBytes: <int>[123, 125],
          ),
          ExportDeliveryResult.failed,
        );
        expect(filesUnder(tempRoot), isEmpty);
      },
    );

    test(
      'rejects unsafe or empty request ids without touching the platform',
      () async {
        int shareCalls = 0;
        final SharePlusExportFileGateway gateway = SharePlusExportFileGateway(
          temporaryDirectory: () => tempRoot,
          share: (ShareParams params) async {
            shareCalls++;
            return const ShareResult('ok', ShareResultStatus.success);
          },
        );

        for (final String unsafe in <String>[
          '',
          '.',
          '..',
          '../pr_1',
          'pr/1',
          r'pr\\1',
          'pr\n1',
        ]) {
          expect(
            await gateway.deliverExport(
              privacyRequestId: unsafe,
              jsonBytes: <int>[123, 125],
            ),
            ExportDeliveryResult.failed,
            reason: unsafe,
          );
        }
        expect(shareCalls, 0);
        expect(filesUnder(tempRoot), isEmpty);
      },
    );

    test('exportFileName always names the single UTF-8 JSON attachment', () {
      expect(exportFileName('pr_123'), 'envoy-export-pr_123.json');
    });
  });

  group('FakeExportFileGateway', () {
    test('records deliveries with an immutable copy of the bytes', () async {
      final FakeExportFileGateway fake = FakeExportFileGateway(
        result: ExportDeliveryResult.cancelled,
      );
      final List<int> bytes = <int>[123, 125];

      expect(
        await fake.deliverExport(privacyRequestId: 'pr_9', jsonBytes: bytes),
        ExportDeliveryResult.cancelled,
      );
      bytes.add(32);

      expect(fake.deliveries, hasLength(1));
      expect(fake.deliveries.single.privacyRequestId, 'pr_9');
      expect(fake.deliveries.single.jsonBytes, <int>[123, 125]);
    });
  });
}
