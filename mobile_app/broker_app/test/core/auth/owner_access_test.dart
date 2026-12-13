import 'package:broker_app/core/auth/owner_access.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:flutter_test/flutter_test.dart';

User user(List<String> roles, {String preferred = 'owner'}) => User(
  id: 1,
  name: 'Demo account',
  roles: roles,
  preferredRole: preferred,
  status: 'active',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  test(
    'only server-granted owner and administration roles open owner workspace',
    () {
      for (final role in ['owner', 'seller', 'host', 'admin', 'super_admin']) {
        expect(canManageOwnerAccount(user([role], preferred: 'buyer')), true);
      }
      for (final roles in <List<String>>[
        [],
        ['buyer'],
        ['tenant'],
        ['agent'],
      ]) {
        expect(canManageOwnerAccount(user(roles)), false);
      }
      expect(canManageOwnerAccount(null), false);
    },
  );
}
