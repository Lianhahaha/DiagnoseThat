import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/presentation/utils/diagnosethat_user_errors.dart';
import 'package:diagnosethat/ipc/diagnosethat_ipc_client.dart';

void main() {
  test('maps offline and timeout errors to friendly copy', () {
    expect(
      DiagnoseThatUserErrors.fromMessage('CreateFile failed: 2'),
      contains('offline'),
    );
    expect(
      DiagnoseThatUserErrors.fromMessage('TimeoutException after 0:00:05.000000'),
      contains('too long'),
    );
    expect(
      DiagnoseThatUserErrors.connectionHint(IpcConnectionState.connecting),
      contains('Looking for DiagnoseThatService'),
    );
  });

  test('UAC cancel and Windows denial get different messages', () {
    final cancelled = DiagnoseThatUserErrors.fromMessage(
      'Administrator approval was cancelled. diagnosethat did not change the service.',
    );
    final denied = DiagnoseThatUserErrors.fromMessage(
      'Windows blocked the administrator request (error 5). A security '
      'policy or security software may be preventing elevation.',
    );

    expect(cancelled, contains('cancelled'));
    expect(denied, contains('error 5'));
    expect(denied, contains('services.msc'));
    expect(cancelled, isNot(equals(denied)));
  });
}
