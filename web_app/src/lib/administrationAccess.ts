export function canAccessAdministration(user: { roles: string[]; status?: string } | null): boolean {
  return user?.status === 'active' && user.roles.some(role => role === 'admin' || role === 'super_admin');
}
