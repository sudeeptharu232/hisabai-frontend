import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:hisabai/features/receipts/receipt_image.dart';
import 'package:hisabai/features/receipts/receipt_scan_controller.dart';
import 'package:image_picker/image_picker.dart';

import '../../support/fake_receipt_server.dart';

/// Stands in for image_picker's ImagePicker for the "photo lost when the app was ended" lookup.
class _LostPicker extends Fake implements ImagePicker {
  _LostPicker({this.response, this.error});

  final LostDataResponse? response;
  final Object? error;

  @override
  Future<LostDataResponse> retrieveLostData() async {
    if (error != null) throw error!;
    return response ?? LostDataResponse.empty();
  }
}

/// Answers each retrieveLostData() call from a queue, so a test can make the first call hang
/// or fail and a later one succeed. Picking a photo returns a small valid JPEG.
class _QueuedPicker extends Fake implements ImagePicker {
  _QueuedPicker(this._lookups);

  final List<Future<LostDataResponse> Function()> _lookups;
  int calls = 0;

  @override
  Future<LostDataResponse> retrieveLostData() {
    calls++;
    return _lookups.removeAt(0)();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #pickImage) {
      return Future<XFile?>.value(XFile.fromData(jpegBytes(), name: 'IMG_9.jpg'));
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  group('ReceiptImagePicker.recoverLost (F0.7)', () {
    test('nothing waiting returns null', () async {
      final picker = ReceiptImagePicker(picker: _LostPicker());

      expect(await picker.recoverLost(), isNull);
    });

    test('a recovered photo is prepared like a picked one', () async {
      final picker = ReceiptImagePicker(
        picker: _LostPicker(
          response: LostDataResponse(
            file: XFile.fromData(jpegBytes(), name: 'IMG_0001.jpg'),
            type: RetrieveType.image,
          ),
        ),
      );

      final result = await picker.recoverLost();

      expect(result, isNotNull);
      expect(
        result!.filename,
        'receipt.jpg',
        reason: 'the device file name is not sent',
      );
      expect(result.mimeType, 'image/jpeg');
    });

    test('a recovery error is reported in plain words', () async {
      final picker = ReceiptImagePicker(
        picker: _LostPicker(
          response: LostDataResponse(
            exception: PlatformException(code: 'x'),
            type: RetrieveType.image,
          ),
        ),
      );

      await expectLater(
        picker.recoverLost(),
        throwsA(
          isA<ReceiptImageException>().having(
            (e) => e.message,
            'message',
            contains('could not be recovered'),
          ),
        ),
      );
    });

    test('a recovered video is ignored', () async {
      final picker = ReceiptImagePicker(
        picker: _LostPicker(
          response: LostDataResponse(
            file: XFile.fromData(jpegBytes(), name: 'clip.mp4'),
            type: RetrieveType.video,
          ),
        ),
      );

      expect(await picker.recoverLost(), isNull);
    });

    test('a recovered file that is not a supported image is refused', () async {
      final picker = ReceiptImagePicker(
        picker: _LostPicker(
          response: LostDataResponse(
            file: XFile.fromData(
              Uint8List.fromList('hello'.codeUnits),
              name: 'a.txt',
            ),
            type: RetrieveType.image,
          ),
        ),
      );

      await expectLater(
        picker.recoverLost(),
        throwsA(isA<ReceiptImageException>()),
      );
    });

    test(
      'a platform without the plugin is treated as nothing to recover',
      () async {
        final picker = ReceiptImagePicker(
          picker: _LostPicker(error: MissingPluginException('no plugin')),
        );

        expect(await picker.recoverLost(), isNull);
      },
    );

    test('an unexpected failure is reported, not thrown raw', () async {
      final picker = ReceiptImagePicker(
        picker: _LostPicker(error: PlatformException(code: 'boom')),
      );

      await expectLater(
        picker.recoverLost(),
        throwsA(isA<ReceiptImageException>()),
      );
    });
  });

  group('recovery timeout', () {
    const quick = Duration(milliseconds: 20);

    ReceiptImagePicker pickerFor(_QueuedPicker fake) =>
        ReceiptImagePicker(picker: fake, recoveryTimeout: quick);

    LostDataResponse photo(String name) => LostDataResponse(
          file: XFile.fromData(jpegBytes(), name: name),
          type: RetrieveType.image,
        );

    test('the default wait is 5 seconds', () {
      expect(ReceiptImagePicker.defaultRecoveryTimeout, const Duration(seconds: 5));
      expect(ReceiptImagePicker().recoveryTimeout, const Duration(seconds: 5));
    });

    test('a picker that never answers ends as "nothing to recover", not as an error', () async {
      final fake = _QueuedPicker([() => Completer<LostDataResponse>().future]);

      expect(await pickerFor(fake).recoverLost(), isNull);
    });

    test('an unexpected failure is still an error, not a timeout', () async {
      final fake = _QueuedPicker([() async => throw PlatformException(code: 'boom')]);

      await expectLater(
        pickerFor(fake).recoverLost(),
        throwsA(isA<ReceiptImageException>()),
      );
    });

    test('a successful recovery is unchanged', () async {
      final fake = _QueuedPicker([() async => photo('IMG_1.jpg')]);

      final result = await pickerFor(fake).recoverLost();

      expect(result, isNotNull);
      expect(result!.filename, 'receipt.jpg');
    });

    test('a late answer after the timeout is ignored and the next lookup is independent', () async {
      final late = Completer<LostDataResponse>();
      final fake = _QueuedPicker([() => late.future, () async => photo('IMG_2.jpg')]);
      final picker = pickerFor(fake);

      expect(await picker.recoverLost(), isNull); // timed out

      late.complete(photo('late.jpg')); // arrives too late
      await Future<void>.delayed(Duration.zero);

      expect(await picker.recoverLost(), isNotNull); // a fresh lookup answers for itself
      expect(fake.calls, 2);
    });

    test('a late failure after the timeout does not surface anywhere', () async {
      final late = Completer<LostDataResponse>();
      final fake = _QueuedPicker([() => late.future]);

      expect(await pickerFor(fake).recoverLost(), isNull);

      late.completeError(StateError('too late')); // would fail the test if it were unhandled
      await Future<void>.delayed(Duration.zero);
    });

    test('after a timeout the screen is idle, nothing is sent, and scanning carries on', () async {
      final h = ReceiptHarness();
      final fake = _QueuedPicker([() => Completer<LostDataResponse>().future]);
      final c = ReceiptScanController(
        repository: h.receipts,
        businessId: ReceiptHarness.businessId,
        imagePicker: pickerFor(fake),
      );

      await c.recoverLostPhoto();

      expect(c.status, ReceiptScanStatus.idle);
      expect(c.image, isNull);
      expect(c.error, isNull);
      expect(c.busy, isFalse);
      expect(c.photoWasRecovered, isFalse);
      expect(h.extractCalls, 0, reason: 'a timeout never uploads anything');
      expect(h.calls, isEmpty);

      await c.pick(ImageSource.gallery); // normal scanning still works

      expect(c.status, ReceiptScanStatus.ready);
      expect(c.image, isNotNull);
      expect(c.photoWasRecovered, isFalse);
      expect(h.extractCalls, 0, reason: 'still nothing sent until Read receipt');
    });
  });

  group('ReceiptScanController.recoverLostPhoto (F0.7)', () {
    late ReceiptHarness h;
    setUp(() => h = ReceiptHarness());

    ReceiptScanController make(FakeReceiptImagePicker picker) =>
        ReceiptScanController(
          repository: h.receipts,
          businessId: ReceiptHarness.businessId,
          imagePicker: picker,
        );

    test(
      'a recovered photo becomes the current photo and is NOT sent',
      () async {
        final c = make(
          FakeReceiptImagePicker([], recovered: [preparedImage()]),
        );

        await c.recoverLostPhoto();

        expect(c.status, ReceiptScanStatus.ready);
        expect(c.image, isNotNull);
        expect(c.photoWasRecovered, isTrue);
        expect(c.canExtract, isTrue);
        expect(h.extractCalls, 0);
        expect(h.calls, isEmpty);
      },
    );

    test('nothing to recover leaves the screen idle with no error', () async {
      final c = make(FakeReceiptImagePicker([]));

      await c.recoverLostPhoto();

      expect(c.status, ReceiptScanStatus.idle);
      expect(c.image, isNull);
      expect(c.error, isNull);
      expect(c.photoWasRecovered, isFalse);
    });

    test('a failed recovery shows its message and leaves no photo', () async {
      final c = make(
        FakeReceiptImagePicker(
          [],
          recovered: [const ReceiptImageException('Could not be recovered.')],
        ),
      );

      await c.recoverLostPhoto();

      expect(c.status, ReceiptScanStatus.idle);
      expect(c.image, isNull);
      expect(c.error, 'Could not be recovered.');
    });

    test('an already chosen photo is never replaced', () async {
      final picker = FakeReceiptImagePicker(
        [preparedImage()],
        recovered: [preparedImage()],
      );
      final c = make(picker);
      await c.pick(ImageSource.gallery);

      await c.recoverLostPhoto();

      expect(picker.recoverCalls, 0);
      expect(c.photoWasRecovered, isFalse);
    });

    test(
      'choosing a photo afterwards, or clearing, ends the "recovered" state',
      () async {
        final c = make(
          FakeReceiptImagePicker(
            [preparedImage()],
            recovered: [preparedImage()],
          ),
        );
        await c.recoverLostPhoto();
        expect(c.photoWasRecovered, isTrue);

        await c.pick(ImageSource.gallery);
        expect(c.photoWasRecovered, isFalse);

        final d = make(
          FakeReceiptImagePicker([], recovered: [preparedImage()]),
        );
        await d.recoverLostPhoto();
        d.clear();
        expect(d.photoWasRecovered, isFalse);
        expect(d.image, isNull);
      },
    );
  });
}
