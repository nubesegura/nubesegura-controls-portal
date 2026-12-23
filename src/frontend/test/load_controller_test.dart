import 'dart:async';

import 'package:controls_portal/api/api_client.dart';
import 'package:controls_portal/api/load_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an older answer does not replace a newer 403', () async {
    final List<Completer<String>> requests = <Completer<String>>[];
    final LoadController<String> controller = LoadController<String>(() {
      requests.add(Completer<String>());
      return requests.last.future;
    });
    final Future<void> older = controller.load();
    final Future<void> newer = controller.load();

    requests[1].completeError(const ApiFailure(ApiFailureKind.forbidden));
    await newer;
    requests[0].complete('old rows');
    await older;

    expect(controller.state, isA<Failed<String>>());
  });
}
