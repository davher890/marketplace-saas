import type { Transporter } from 'nodemailer';

// Sending email. This is the only file that knows how, in one of two ways:
//
// 1. Resend's HTTP API (https://resend.com), which works everywhere, including
//    Cloudflare Workers (they can't open SMTP connections):
//      RESEND_API_KEY  the API key (secret)
//      EMAIL_FROM      required, an address on a domain verified in Resend,
//                      e.g. Doña Galleta <pedidos@xn--doagalleta-u9a.es>
//
// 2. Plain SMTP, on Node only (the local dev server; Workers can't): the shop's Gmail account
//    (an app password, the same one Supabase Auth uses for its own emails).
//      SMTP_HOST      smtp.gmail.com
//      SMTP_PORT      465 (TLS) or 587 (STARTTLS)
//      SMTP_USER      donagalletashop@gmail.com
//      SMTP_PASSWORD  the app password (secret)
//      EMAIL_FROM     optional, defaults to "Doña Galleta <SMTP_USER>"
//
// RESEND_API_KEY wins when both are set. With neither, nothing is sent (and
// nothing fails).

export interface Email {
  to: string | string[];
  subject: string;
  html: string;
  text: string;
  /** Where replies go; defaults to the sender. */
  replyTo?: string;
}

interface SmtpConfig {
  host: string;
  port: number;
  user: string;
  password: string;
  from: string;
}

function smtpConfig(): SmtpConfig | null {
  const host = process.env.SMTP_HOST;
  if (!host) return null;
  const user = process.env.SMTP_USER ?? '';
  const password = process.env.SMTP_PASSWORD ?? '';
  if (!user || !password) throw new Error('SMTP_HOST is set but SMTP_USER or SMTP_PASSWORD is missing');
  return {
    host,
    port: Number(process.env.SMTP_PORT ?? 465),
    user,
    password,
    from: process.env.EMAIL_FROM || `"Doña Galleta" <${user}>`,
  };
}

export function emailConfigured(): boolean {
  return Boolean(process.env.RESEND_API_KEY || process.env.SMTP_HOST);
}

// Reused while the function instance stays warm.
let transporter: Transporter | null = null;

async function transport(config: SmtpConfig): Promise<Transporter> {
  // Loaded only when SMTP is used: the Cloudflare build replaces it with a stub
  // (wrangler.jsonc → alias), as Workers can't open SMTP connections.
  const nodemailer = (await import('nodemailer')).default;
  transporter ??= nodemailer.createTransport({
    host: config.host,
    port: config.port,
    secure: config.port === 465,
    auth: { user: config.user, pass: config.password },
    // A slow mail server must not hold the request (and the order) for long.
    connectionTimeout: 10_000,
    greetingTimeout: 10_000,
    socketTimeout: 15_000,
  });
  return transporter;
}

/**
 * Sends one email. Never throws: an email that can't be sent is logged and
 * must not fail the request that caused it (an order, a status change).
 * Returns whether it was sent.
 */
export async function sendEmail(email: Email): Promise<boolean> {
  const recipients = (Array.isArray(email.to) ? email.to : [email.to]).filter(Boolean);
  if (recipients.length === 0) return false;
  try {
    const resendKey = process.env.RESEND_API_KEY;
    if (resendKey) {
      await sendWithResend(resendKey, recipients, email);
      return true;
    }
    const config = smtpConfig();
    if (!config) return false;
    await (await transport(config)).sendMail({
      from: config.from,
      to: recipients,
      replyTo: email.replyTo,
      subject: email.subject,
      html: email.html,
      text: email.text,
    });
    return true;
  } catch (error) {
    console.error(`Could not send "${email.subject}" to ${recipients.join(', ')}`, error);
    return false;
  }
}

async function sendWithResend(apiKey: string, recipients: string[], email: Email): Promise<void> {
  const from = process.env.EMAIL_FROM;
  if (!from) throw new Error('RESEND_API_KEY is set but EMAIL_FROM is missing');
  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      from,
      to: recipients,
      reply_to: email.replyTo,
      subject: email.subject,
      html: email.html,
      text: email.text,
    }),
    // A slow provider must not hold the request (and the order) for long.
    signal: AbortSignal.timeout(15_000),
  });
  if (!response.ok) throw new Error(`Resend answered ${response.status}: ${await response.text()}`);
}
