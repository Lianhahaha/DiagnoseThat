import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/platform/diagnosethat_deployment.dart';

void main() {
  test('FixedDiagnoseThatDeployment reports packaged flag', () {
    expect(
      const FixedDiagnoseThatDeployment(isPackagedMsix: true).isPackagedMsix,
      isTrue,
    );
    expect(
      const FixedDiagnoseThatDeployment(isPackagedMsix: false).isPackagedMsix,
      isFalse,
    );
  });
}
