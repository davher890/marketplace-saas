import assert from 'node:assert/strict';
import { test } from 'node:test';

import { updateProfileSchema } from './profiles';

test('birth date: a real past date, or empty to clear it', () => {
  const parse = (birth_date: unknown) => updateProfileSchema.safeParse({ birth_date });
  assert.equal(parse('2000-02-29').data?.birth_date, '2000-02-29');
  assert.equal(parse('').data?.birth_date, '');
  assert.equal(parse(null).data?.birth_date, null);
  assert.equal(updateProfileSchema.parse({}).birth_date, undefined);
  for (const bad of ['2001-02-29', '1899-12-31', '3000-01-01', '01/02/2000', 'mañana']) {
    assert.equal(parse(bad).success, false, bad);
  }
});
