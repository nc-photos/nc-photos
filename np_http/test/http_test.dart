import 'dart:io';

import 'package:cronet_http/cronet_http.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart';
import 'package:np_http/np_http.dart';

void main() {
  group("isOfflineException", () {
    test("recognizes Cronet internet disconnected errors", () {
      expect(isOfflineException(_NetworkException(-106)), isTrue);
    });

    test("does not classify other Cronet failures as offline", () {
      for (final code in [-105, -118, -102, -200, -21, 106]) {
        expect(
          isOfflineException(_NetworkException(code)),
          isFalse,
          reason: "Cronet internal error code $code",
        );
      }
    });

    test("does not infer offline status from exception messages or URLs", () {
      final uri = Uri.parse("https://example.com/ERR_INTERNET_DISCONNECTED");
      for (final error in [
        null,
        Exception("ERR_INTERNET_DISCONNECTED"),
        ClientException("ERR_INTERNET_DISCONNECTED", uri),
        CronetException("ERR_INTERNET_DISCONNECTED", uri),
        const SocketException("Failed host lookup"),
        const HandshakeException("Certificate verification failed"),
      ]) {
        expect(isOfflineException(error), isFalse);
      }
    });
  });
}

// Cronet's constructor is private; only the structured code is needed here.
class _NetworkException implements NetworkException {
  _NetworkException(this.cronetInternalErrorCode);

  @override
  final int cronetInternalErrorCode;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
