import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

final class Online {
  Online(this.address, this.model, this.key);
  final String address, model, key;
  static const vault = FlutterSecureStorage();
  static Future<Online> load(String id, String recipient) async {
    final raw = await vault.read(key: 'provider.$id');
    if (raw == null) throw const FormatException();
    if (jsonDecode(raw) case [String address, String model, String key]) {
      final provider = Online(address, model, key);
      if (provider.recipient == recipient) return provider;
    }
    throw const FormatException();
  }

  String get recipient => '$model · $address';
  Future<void> save(String id) => vault.write(
    key: 'provider.$id',
    value: jsonEncode([address, model, key]),
  );
  static Future<void> remove(String id) => vault.delete(key: 'provider.$id');
  HttpClient? _client;
  void cancel() => _client?.close(force: true);
  Stream<String> reply(
    String prompt, {
    String? image,
    void Function(int)? usage,
  }) async* {
    final uri = Uri.parse(address);
    if (uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        model.isEmpty ||
        key.isEmpty) {
      throw const FormatException();
    }
    final client = _client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.postUrl(uri);
      request.followRedirects = false;
      request.headers.contentType = ContentType.json;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      request.add(
        utf8.encode(
          jsonEncode({
            'model': model,
            'stream': true,
            'stream_options': {'include_usage': true},
            'messages': [
              {
                'role': 'user',
                'content': image == null
                    ? prompt
                    : [
                        {'type': 'text', 'text': prompt},
                        {
                          'type': 'image_url',
                          'image_url': {'url': image},
                        },
                      ],
              },
            ],
          }),
        ),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 60),
      );
      if (response.statusCode != 200) throw const FormatException();
      yield* decode(response, usage);
    } finally {
      client.close(force: true);
      _client = null;
    }
  }

  static Stream<String> decode(
    Stream<List<int>> source,
    void Function(int)? usage,
  ) async* {
    var text = '';
    var bytes = 0;
    await for (final line
        in source
            .timeout(const Duration(seconds: 60))
            .map((chunk) {
              bytes += chunk.length;
              if (bytes > 4000000) throw const FormatException();
              return chunk;
            })
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      if (!line.startsWith('data:')) continue;
      final data = line.substring(5).trim();
      if (data == '[DONE]') return;
      final part = jsonDecode(data);
      if (part case {'usage': {'total_tokens': int count}}) {
        usage?.call(count);
      }
      if (part case {
        'choices': [{'finish_reason': 'length' || 'content_filter'}, ...],
      }) {
        throw const FormatException();
      }
      if (part case {'choices': [{'delta': {'content': String delta}}, ...]}) {
        text += delta;
        yield text;
      }
    }
    throw const FormatException();
  }
}
