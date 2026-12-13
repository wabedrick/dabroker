import 'package:broker_app/data/models/user.dart';

bool canManageOwnerAccount(User? user) =>
    user != null &&
    user.roles.any(
      const {'owner', 'seller', 'host', 'admin', 'super_admin'}.contains,
    );
