// Stands in for nodemailer in the Cloudflare build (wrangler.jsonc → alias):
// Workers can't open SMTP connections, so emails go through Resend there
// (server/services/email.ts).
export default {
  createTransport(): never {
    throw new Error('SMTP is not available on Cloudflare Workers: set RESEND_API_KEY instead');
  },
};
