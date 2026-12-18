import 'dart:convert';

import 'package:flutter_qjs/flutter_qjs.dart';
import 'package:http/http.dart' as http;
import 'package:mangayomi/eval/http_response_extensions.dart';
import 'package:mangayomi/services/http/m_client.dart';

/// Some plugins parse an HTTP error page as an empty list or chapter.
/// Keep the failed request for an explicit user-initiated WebView retry.
class LNReaderHttpException implements Exception {
  const LNReaderHttpException(this.url, this.status, {this.challenge = false});

  final Uri url;
  final int status;
  final bool challenge;

  Uri? get verificationUrl =>
      (challenge || status == 401 || status == 403) &&
          url.scheme == 'https' &&
          url.host.isNotEmpty &&
          url.userInfo.isEmpty
      ? url
      : null;

  @override
  String toString() => challenge
      ? 'Cloudflare verification required on ${url.host} (HTTP $status).'
      : '${url.host} returned HTTP $status.';
}

class JsHttpClient {
  final JavascriptRuntime runtime;
  final http.Client? client;
  final void Function(Uri, String)? onPage;
  LNReaderHttpException? lastFailure;
  JsHttpClient(this.runtime, {this.client, this.onPage});

  void init() {
    runtime.onMessage('ln_fetch', (dynamic args) async {
      final request = http.Request(args[1], Uri.parse(args[0]));
      final headers = (args[2] as Map?).toMapStringString ?? {};
      request.headers.addAll(headers);
      final body = args[3];
      if (body != null) {
        if (args[4] == true) {
          request.body = (body as List)
              .map(
                (e) =>
                    '${Uri.encodeQueryComponent(e[0])}=${Uri.encodeQueryComponent(e[1])}',
              )
              .join('&');
          request.headers['content-type'] =
              'application/x-www-form-urlencoded; charset=UTF-8';
        } else if (body is String) {
          request.body = body;
        } else if (headers['content-type']?.contains('application/json') ??
            false) {
          request.body = jsonEncode(body);
        } else if (body is Map) {
          request.bodyFields = body.toMapStringString!;
        } else {
          request.bodyBytes = (body as List).cast<int>();
        }
      }
      // LNReader's WebView supplies a user agent even on a first visit.
      // Keep any User-Agent explicitly set by the plugin.
      final stream = await (client ?? MClient.init(useDefaultUserAgent: true))
          .send(request);
      final response = await http.Response.fromStream(stream);
      lastFailure = response.statusCode >= 400 || isCloudflare(response)
          ? LNReaderHttpException(
              request.url,
              response.statusCode,
              challenge: isCloudflare(response),
            )
          : null;
      final text =
          response.headers['content-type']?.contains('charset=') == true
          ? response.body
          : utf8.decode(response.bodyBytes, allowMalformed: true);
      if (response.statusCode == 200) onPage?.call(request.url, text);
      // Preserve raw bytes for chapter images and encrypted payloads. The
      // QuickJS binding transfers Uint8List to an ArrayBuffer directly.
      return {
        'status': response.statusCode,
        'statusText': response.reasonPhrase,
        'headers': response.headers,
        'redirected': response.isRedirect,
        'url': response.request?.url.toString() ?? args[0],
        'bytes': response.bodyBytes,
        'body': text,
      };
    });
    runtime.evaluate(r'''
class Headers {
  constructor(init = {}) {
    for (const [key, value] of Array.isArray(init) ? init : Object.entries(init)) {
      this.set(key, value);
    }
  }
  set(key, value) { this[String(key).toLowerCase()] = String(value); }
  get(key) { return this[String(key).toLowerCase()] ?? null; }
  has(key) { return this.get(key) !== null; }
  delete(key) { delete this[String(key).toLowerCase()]; }
  append(key, value) { this.set(key, this.has(key) ? this.get(key) + ', ' + value : value); }
  entries() { return Object.entries(this)[Symbol.iterator](); }
  [Symbol.iterator]() { return this.entries(); }
  forEach(fn) { for (const [key, value] of this) fn(value, key, this); }
}

class Response {
  constructor(result) {
    Object.assign(this, result);
    this.headers = new Headers(result.headers);
  }
  get ok() { return this.status >= 200 && this.status < 300; }
  async json() { return JSON.parse(this.body); }
  async text() { return this.body; }
  async arrayBuffer() { return this.bytes; }
  async blob() {
    return {bytes: this.bytes, type: this.headers.get('content-type') || 'application/octet-stream'};
  }
}

class FileReader {
  readAsDataURL(blob) {
    try {
      const base64 = sendMessage("ln_base64", JSON.stringify(Array.from(new Uint8Array(blob.bytes))));
      this.result = "data:" + blob.type + ";base64," + base64;
      this.onload?.({target: this});
    } catch (error) { this.onerror?.(error); }
    this.onloadend?.({target: this});
  }
}

async function fetchApi(url, init = {}) {
  const headers = new Headers(init.headers);
  let body = init.body;
  if (body instanceof URLSearchParams) {
    body = body.toString();
    if (!headers.has('content-type')) headers.set('content-type', 'application/x-www-form-urlencoded');
  }
  const result = await sendMessage("ln_fetch", JSON.stringify([
    String(url), (init.method || 'GET').toUpperCase(), headers, body, body instanceof FormData
  ]));
  return new Response(result);
}
async function fetchText(url, init, encoding) {
  const res = await fetchApi(url, init);
  if (encoding) return new TextDecoder(encoding).decode(await res.arrayBuffer());
  return res.text();
}
const fetch = fetchApi;
''');
  }
}
