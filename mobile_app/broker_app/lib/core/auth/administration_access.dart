import '../../data/models/user.dart';

bool canAccessAdministration(User? user) =>
    user?.status == 'active' &&
    user!.roles.any(const {'admin', 'super_admin'}.contains);
