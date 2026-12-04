import 'package:broker_app/data/models/lodging.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const listing = {'id': 'lodging-1', 'title': 'Kampala guest house'};
  const host = {'id': 9, 'name': 'Example Guest Houses Ltd'};

  test('parses a public host without account or verification details', () {
    final lodging = Lodging.fromJson({...listing, 'host': host});
    expect(lodging.host?.name, host['name']);
    expect(lodging.host?.isSuperhost, isFalse);
    expect(Lodging.fromJson(listing).host, isNull);
  });

  test('displays the distinction supplied by the server', () {
    final lodging = Lodging.fromJson({
      ...listing, 'host': {...host, 'is_superhost': true},
    });
    expect(lodging.host?.isSuperhost, isTrue);
  });

  test('inspection is independent of identity and defaults to false for older responses', () {
    final older = Lodging.fromJson({
      ...listing, 'identity_checks': {'identity_verified': true},
    });
    expect(older.identityChecks?.physicallyInspected, isFalse);
    final inspected = Lodging.fromJson({
      ...listing, 'identity_checks': {'physically_inspected': true},
    });
    expect(inspected.identityChecks?.physicallyInspected, isTrue);
    expect(inspected.identityChecks?.identityVerified, isFalse);
  });
}
