import assert from 'node:assert/strict';
import test from 'node:test';

import { sendEmail } from './email';

test('sendEmail posts to Resend when RESEND_API_KEY is set', async (t) => {
  t.after(() => {
    delete process.env.RESEND_API_KEY;
    delete process.env.EMAIL_FROM;
  });
  process.env.RESEND_API_KEY = 're_test';
  process.env.EMAIL_FROM = 'Shop <orders@example.com>';
  const fetchMock = t.mock.method(globalThis, 'fetch', async () => new Response('{"id":"1"}', { status: 200 }));

  const sent = await sendEmail({ to: 'a@example.com', subject: 'Hi', html: '<p>Hi</p>', text: 'Hi', replyTo: 'r@example.com' });

  assert.equal(sent, true);
  const [url, init] = fetchMock.mock.calls[0].arguments as [string, RequestInit];
  assert.equal(url, 'https://api.resend.com/emails');
  assert.equal((init.headers as Record<string, string>).Authorization, 'Bearer re_test');
  assert.deepEqual(JSON.parse(init.body as string), {
    from: 'Shop <orders@example.com>',
    to: ['a@example.com'],
    reply_to: 'r@example.com',
    subject: 'Hi',
    html: '<p>Hi</p>',
    text: 'Hi',
  });
});

test('sendEmail reports a Resend error without throwing', async (t) => {
  t.after(() => {
    delete process.env.RESEND_API_KEY;
    delete process.env.EMAIL_FROM;
  });
  process.env.RESEND_API_KEY = 're_test';
  process.env.EMAIL_FROM = 'orders@example.com';
  t.mock.method(globalThis, 'fetch', async () => new Response('bad', { status: 422 }));
  t.mock.method(console, 'error', () => {});

  assert.equal(await sendEmail({ to: 'a@example.com', subject: 'Hi', html: '', text: '' }), false);
});

test('sendEmail sends nothing without RESEND_API_KEY or SMTP_HOST', async () => {
  assert.equal(await sendEmail({ to: 'a@example.com', subject: 'Hi', html: '', text: '' }), false);
});
