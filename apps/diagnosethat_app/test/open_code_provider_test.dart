import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/assistant/local_ai_chat.dart';
import 'package:diagnosethat/assistant/local_ai_types.dart';
import 'package:diagnosethat/assistant/providers/open_code_provider.dart';

void main() {
  OpenCodeProvider provider({bool enabled = true, String? token = 'sk-test'}) =>
      OpenCodeProvider(
        isEnabled: () => enabled,
        readToken: () => token,
        redact: (value) => value.replaceAll('DESKTOP-ABC', '[computer]'),
      );

  test('stays off until the user enables it', () async {
    final status = await provider(enabled: false).probe();
    expect(status.state, LocalAiConnectionState.unavailable);
    expect(status.detail, contains('off'));
  });

  test('asks for a key when none is saved', () async {
    final status = await provider(token: null).probe();
    expect(status.state, LocalAiConnectionState.unavailable);
    expect(status.detail, contains('API key'));
  });

  test('pins the model and redacts every outgoing string', () {
    final body = OpenCodeProvider.buildRequestBody(
      const LocalAiChatRequest(
        modelId: 'whatever-the-caller-asked',
        messages: [
          LocalAiChatMessage(
            role: LocalAiMessageRole.user,
            content: 'Crash on DESKTOP-ABC in C:\\Users\\jane\\app.exe',
          ),
        ],
      ),
      redact: (value) => value.replaceAll('DESKTOP-ABC', '[computer]'),
    );

    expect(body['model'], OpenCodeProvider.modelId);
    expect(body['model'], 'deepseek-v4.1-flash');
    expect(body['stream'], isFalse);
    final messages = body['messages'] as List;
    final content = (messages.single as Map)['content'] as String;
    expect(content, contains('[computer]'));
    expect(content, isNot(contains('DESKTOP-ABC')));
  });

  test('sends tool definitions in the OpenAI shape', () {
    final body = OpenCodeProvider.buildRequestBody(
      const LocalAiChatRequest(
        modelId: 'unused',
        messages: [LocalAiChatMessage(role: LocalAiMessageRole.user, content: 'hi')],
        tools: [
          LocalAiToolDefinition(
            name: 'get_health',
            description: 'Current health sample',
            parameters: {'type': 'object', 'properties': {}},
          ),
        ],
      ),
    );

    final tools = body['tools'] as List;
    final function = (tools.single as Map)['function'] as Map;
    expect(function['name'], 'get_health');
    expect(function['parameters'], isA<Map>());
  });

  test('parses text and tool calls from a completion', () {
    final turn = OpenCodeProvider.parseResponse('''
      {"choices":[{"finish_reason":"tool_calls","message":{
        "content":null,
        "tool_calls":[{"id":"c1","type":"function",
          "function":{"name":"get_health","arguments":"{\\"fast\\":true}"}}]
      }}]}
    ''');

    expect(turn.content, isNull);
    expect(turn.toolCalls, hasLength(1));
    expect(turn.toolCalls.single.name, 'get_health');
    expect(turn.toolCalls.single.arguments['fast'], isTrue);
    expect(turn.finishReason, 'tool_calls');
  });

  test('rejects a completion without choices', () {
    expect(
      () => OpenCodeProvider.parseResponse('{"choices":[]}'),
      throwsA(isA<LocalAiChatException>()),
    );
  });
}
