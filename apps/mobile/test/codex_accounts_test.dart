import 'package:ccpocket/services/codex_accounts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('keeps selection on reconnect and ignores stale quota responses', () {
    final accounts = CodexAccounts();
    const servers = ['codex1', 'codex2', 'codex3'];
    accounts.announce(servers, true);
    accounts.select('codex3');
    accounts.updateUsage({
      'accountServer': 'codex1',
      'usage': {
        'fiveHour': {'utilization': 5},
      },
    });
    expect(accounts.remaining, isNull);
    accounts.updateUsage({
      'accountServer': 'codex3',
      'usage': {
        'sevenDay': {'utilization': 30},
      },
    });
    expect(accounts.remaining, '7d 70%');
    accounts.disconnected();
    accounts.announce(servers, true);
    expect(accounts.selected, 'codex3');
    expect(accounts.remaining, isNull);
    accounts.announce([], false);
    expect(accounts.selected, isNull);
  });
}
