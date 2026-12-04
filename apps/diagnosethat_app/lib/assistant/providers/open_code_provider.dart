import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../local_ai_chat.dart';
import '../local_ai_provider.dart';
import '../local_ai_types.dart';

/// OpenCode Console, model DeepSeek V4.1 Flash.
///
/// This is the only provider that leaves the PC. It is off until the user
/// enables it and saves an OpenCode API key; every message is passed through
/// the personal-data redactor before it is serialised. The endpoint is pinned
/// to `https://opencode.ai` (no redirects, no proxy), so a settings change
/// cannot point it somewhere else.
class OpenCodeProvider implements LocalAiProvider {
  OpenCodeProvider({
    required this.isEnabled,
    required this.readToken,
    this.redact,
    this.timeout = const Duration(seconds: 120),
    HttpOverrides? overrides,
  }) : _httpOverrides = overrides;

  static const String modelId = 'deepseek-v4.1-flash';
  static const String modelLabel = 'DeepSeek V4.1 Flash';
  static const String host = 'opencode.ai';
  static final Uri endpointBase = Uri.parse('https://$host/inference/openai/v1');

  final bool Function() isEnabled;
  final String? Function() readToken;

  /// Applied to every outgoing string. Cloud requests must not carry the user
  /// or computer name, so the assistant passes the redactor here.
  final String Function(String)? redact;

  final Duration timeout;
  final HttpOverrides? _httpOverrides;

  @override
  String get id => 'opencode';

  @override
  String get displayName => 'OpenCode ($modelLabel)';

  @override
  Uri get baseUri => endpointBase;

  /// False by design: this provider talks to a remote service.
  @override
  bool get isLocal => false;

  String? get _token {
    final token = readToken()?.trim();
    return token == null || token.isEmpty ? null : token;
  }

  @override
  Future<LocalAiProviderStatus> probe() async {
    if (!isEnabled()) {
      return LocalAiProviderStatus.unavailable(
        detail:
            'OpenCode is off. Turn it on in Settings → Assistant and add your '
            'OpenCode API key to send questions to DeepSeek V4.1 Flash.',
      );
    }
    final token = _token;
    if (token == null) {
      return LocalAiProviderStatus.unavailable(
        detail: 'Add your OpenCode API key in Settings → Assistant.',
      );
    }

    try {
      final response = await _send(
        'GET',
        endpointBase.replace(path: '${endpointBase.path}/models'),
        token: token,
        timeout: const Duration(seconds: 20),
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        return LocalAiProviderStatus.unavailable(
          detail: 'opencode.ai rejected the saved API key. Replace it in '
              'Settings → Assistant.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return LocalAiProviderStatus.error(
          message: 'HTTP ${response.statusCode}',
          detail: 'opencode.ai returned HTTP ${response.statusCode}.',
        );
      }
      return const LocalAiProviderStatus(
        state: LocalAiConnectionState.ready,
        models: [LocalAiModel(id: modelId, displayName: modelLabel)],
      );
    } catch (e) {
      return LocalAiProviderStatus.unavailable(
        detail: 'Could not reach opencode.ai: $e',
      );
    }
  }

  @override
  Future<LocalAiChatTurn> chat(LocalAiChatRequest request) async {
    if (!isEnabled()) {
      throw const LocalAiChatException(
        'OpenCode is off. Enable it in Settings → Assistant.',
      );
    }
    final token = _token;
    if (token == null) {
      throw const LocalAiChatException(
        'Add your OpenCode API key in Settings → Assistant.',
      );
    }
    request.cancelToken?.throwIfCancelled();

    final body = buildRequestBody(request, redact: redact);
    final response = await _send(
      'POST',
      endpointBase.replace(path: '${endpointBase.path}/chat/completions'),
      token: token,
      body: jsonEncode(body),
      timeout: request.timeout,
    );
    request.cancelToken?.throwIfCancelled();

    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const LocalAiChatException(
        'opencode.ai rejected the API key. Replace it in Settings → Assistant.',
        code: 'unauthorized',
      );
    }
    if (response.statusCode == 429) {
      throw const LocalAiChatException(
        'opencode.ai is rate limiting this key. Try again shortly.',
        code: 'rate_limited',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw LocalAiChatException(
        'opencode.ai returned HTTP ${response.statusCode}. '
        '${_shortBody(response.body)}',
        code: 'http_${response.statusCode}',
      );
    }

    final turn = parseResponse(response.body);
    if (request.stream && turn.content != null) {
      // The UI asks for a stream; this provider answers in one piece. Emit the
      // whole answer so the bubble still fills in.
      request.onTextDelta?.call(turn.content!);
    }
    return turn;
  }

  /// Pure so tests can assert the wire shape and the redaction.
  static Map<String, Object?> buildRequestBody(
    LocalAiChatRequest request, {
    String Function(String)? redact,
  }) {
    String clean(String value) => redact?.call(value) ?? value;
    return {
      'model': modelId,
      'stream': false,
      'messages': [
        for (final message in request.messages) _encodeMessage(message, clean),
      ],
      if (request.tools.isNotEmpty)
        'tools': [
          for (final tool in request.tools)
            {
              'type': 'function',
              'function': {
                'name': tool.name,
                'description': tool.description,
                'parameters': tool.parameters,
              },
            },
        ],
    };
  }

  static Map<String, Object?> _encodeMessage(
    LocalAiChatMessage message,
    String Function(String) clean,
  ) {
    final content = message.content;
    return switch (message.role) {
      LocalAiMessageRole.tool => {
          'role': 'tool',
          'tool_call_id': message.toolCallId ?? '',
          'content': clean(content ?? ''),
        },
      LocalAiMessageRole.assistant => {
          'role': 'assistant',
          'content': content == null ? null : clean(content),
          if (message.toolCalls.isNotEmpty)
            'tool_calls': [
              for (final call in message.toolCalls)
                {
                  'id': call.id,
                  'type': 'function',
                  'function': {
                    'name': call.name,
                    'arguments': jsonEncode(call.arguments),
                  },
                },
            ],
        },
      LocalAiMessageRole.system => {
          'role': 'system',
          'content': clean(content ?? ''),
        },
      LocalAiMessageRole.user => {
          'role': 'user',
          'content': clean(content ?? ''),
        },
    };
  }

  static LocalAiChatTurn parseResponse(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      throw const LocalAiChatException('opencode.ai returned a malformed body.');
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw const LocalAiChatException('opencode.ai returned no answer.');
    }
    final first = choices.first;
    if (first is! Map) {
      throw const LocalAiChatException('opencode.ai returned a malformed choice.');
    }
    final message = first['message'];
    if (message is! Map) {
      throw const LocalAiChatException('opencode.ai returned no message.');
    }

    final calls = <LocalAiToolCall>[];
    final rawCalls = message['tool_calls'];
    if (rawCalls is List) {
      for (final raw in rawCalls) {
        if (raw is! Map) continue;
        final function = raw['function'];
        if (function is! Map) continue;
        final name = function['name']?.toString() ?? '';
        if (name.isEmpty) continue;
        Map<String, Object?> arguments = const {};
        final rawArguments = function['arguments'];
        if (rawArguments is Map) {
          arguments = rawArguments.map((key, value) => MapEntry('$key', value));
        } else if (rawArguments is String && rawArguments.trim().isNotEmpty) {
          final parsed = jsonDecode(rawArguments);
          if (parsed is Map) {
            arguments = parsed.map((key, value) => MapEntry('$key', value));
          }
        }
        calls.add(LocalAiToolCall(
          id: raw['id']?.toString() ?? name,
          name: name,
          arguments: arguments,
        ));
      }
    }

    final content = message['content']?.toString();
    return LocalAiChatTurn(
      content: (content == null || content.isEmpty) ? null : content,
      toolCalls: calls,
      finishReason: first['finish_reason']?.toString(),
    );
  }

  Future<_HttpReply> _send(
    String method,
    Uri uri, {
    required String token,
    String? body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (uri.scheme != 'https' || uri.host != host) {
      throw ArgumentError('Refusing non-OpenCode endpoint: $uri');
    }

    final previous = HttpOverrides.current;
    HttpOverrides.global = _httpOverrides ?? previous;
    final client = HttpClient()
      ..findProxy = ((_) => 'DIRECT')
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.openUrl(method, uri).timeout(timeout);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(body);
      }
      final response = await request.close().timeout(timeout);
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      return _HttpReply(response.statusCode, text);
    } finally {
      client.close(force: true);
      HttpOverrides.global = previous;
    }
  }

  static String _shortBody(String body) {
    final text = body.trim();
    return text.length <= 180 ? text : '${text.substring(0, 180)}…';
  }
}

class _HttpReply {
  const _HttpReply(this.statusCode, this.body);

  final int statusCode;
  final String body;
}
