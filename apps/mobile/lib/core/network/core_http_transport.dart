/// Transport seam for the single Core Service contract client.
///
/// Production uses [DartIoCoreHttpTransport] over HTTPS (`NFR-013`); unit and
/// widget tests inject deterministic fakes and never make live network calls
/// (`apps/mobile/AGENTS.md` test scope).
library;

import 'dart:convert';
import 'dart:io';

import 'core_exceptions.dart';

enum CoreHttpMethod {
  get('GET'),
  post('POST'),
  put('PUT'),
  patch('PATCH'),
  delete('DELETE');

  const CoreHttpMethod(this.wire);
  final String wire;
}

/// One HTTP request sent to the Core Service.
class CoreHttpRequest {
  const CoreHttpRequest({
    required this.method,
    required this.uri,
    this.headers = const <String, String>{},
    this.body,
  });

  final CoreHttpMethod method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;
}

/// One HTTP response returned by a [CoreHttpTransport].
class CoreHttpResponse {
  CoreHttpResponse({
    required this.statusCode,
    Map<String, String> headers = const <String, String>{},
    this.body = '',
  }) : headers = Map<String, String>.unmodifiable(<String, String>{
         for (final MapEntry<String, String> entry in headers.entries)
           entry.key.toLowerCase(): entry.value,
       });

  final int statusCode;
  final Map<String, String> headers;
  final String body;

  /// Case-insensitive header lookup.
  String? header(String name) {
    final String? exact = headers[name.toLowerCase()];
    if (exact != null) {
      return exact;
    }
    for (final MapEntry<String, String> entry in headers.entries) {
      if (entry.key.toLowerCase() == name.toLowerCase()) {
        return entry.value;
      }
    }
    return null;
  }
}

/// Injectable HTTP boundary used by [CoreServiceClient] and tests.
abstract interface class CoreHttpTransport {
  Future<CoreHttpResponse> send(CoreHttpRequest request);

  /// Releases any transport resources. Fakes may leave this as a no-op.
  void close() {}
}

/// HTTPS transport backed by `dart:io` `HttpClient`, avoiding an extra
/// package dependency in the mobile manifest.
class DartIoCoreHttpTransport implements CoreHttpTransport {
  DartIoCoreHttpTransport({HttpClient? httpClient})
    : _client = httpClient ?? HttpClient(),
      _ownsClient = httpClient == null;

  final HttpClient _client;
  final bool _ownsClient;

  @override
  Future<CoreHttpResponse> send(CoreHttpRequest request) async {
    try {
      final HttpClientRequest httpRequest = await _client.openUrl(
        request.method.wire,
        request.uri,
      );
      for (final MapEntry<String, String> entry in request.headers.entries) {
        httpRequest.headers.set(entry.key, entry.value);
      }
      final String? body = request.body;
      if (body != null) {
        httpRequest.headers.contentType = ContentType.json;
        final List<int> bytes = utf8.encode(body);
        httpRequest.contentLength = bytes.length;
        httpRequest.add(bytes);
      }
      final HttpClientResponse httpResponse = await httpRequest.close();
      final String responseBody = await utf8.decodeStream(httpResponse);
      final Map<String, String> headers = <String, String>{};
      httpResponse.headers.forEach((String name, List<String> values) {
        headers[name.toLowerCase()] = values.join(', ');
      });
      return CoreHttpResponse(
        statusCode: httpResponse.statusCode,
        headers: headers,
        body: responseBody,
      );
    } on SocketException catch (error) {
      throw CoreTransportException(
        message: 'Could not reach Envoy. Check your connection and try again.',
        cause: error,
      );
    } on HandshakeException catch (error) {
      throw CoreTransportException(
        message: 'A secure connection could not be established.',
        cause: error,
      );
    } on HttpException catch (error) {
      throw CoreTransportException(
        message: 'The request could not be completed. Please try again.',
        cause: error,
      );
    }
  }

  @override
  void close() {
    if (_ownsClient) {
      _client.close(force: true);
    }
  }
}
