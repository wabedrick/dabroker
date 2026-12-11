import assert from 'node:assert/strict';
import test from 'node:test';
import { canAccessAdministration } from '../src/lib/administrationAccess.ts';

test('administration requires an active assigned staff role, not preferences or direct permissions', () => {
  for (const role of ['buyer', 'seller', 'host', 'professional']) {
    assert.equal(canAccessAdministration({ roles: [role], status: 'active', preferred_role: 'admin', permissions: ['admin.verify_users'] }), false);
  }
  for (const role of ['admin', 'super_admin']) {
    assert.equal(canAccessAdministration({ roles: [role], status: 'active' }), true);
    assert.equal(canAccessAdministration({ roles: [role], status: 'banned' }), false);
    assert.equal(canAccessAdministration({ roles: [role], status: 'suspended' }), false);
  }
  assert.equal(canAccessAdministration(null), false);
});
