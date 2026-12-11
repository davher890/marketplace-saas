// Frequently asked questions: a page of their own (/preguntas-frecuentes,
// FAQPage for Google) and a short version on the home page. Shipping answers
// are written from the shop settings, so they follow any change of rates.
import { contactHtml, escapeHtml, formatPrice, SHOP_NAME } from './seo';
import type { ShopSettings } from './settings';

export const FAQ_PATH = '/preguntas-frecuentes';

export type FaqSettings = Pick<
  ShopSettings,
  'shipping_flat_cents' | 'shipping_madrid_cents' | 'free_shipping_threshold_cents' | 'contact_email' | 'contact_phone'
>;

/** One question; `html` is the answer as safe HTML, `text` the same in plain text (for JSON-LD). */
export type Faq = { question: string; text: string; html: string };

/** How to reach the shop, in a sentence ("Escríbenos a … o llámanos al …"). */
function contactSentence(settings: FaqSettings): { text: string; html: string } {
  const email = settings.contact_email;
  const phone = settings.contact_phone;
  if (!email && !phone) return { text: 'Escríbenos y te ayudamos.', html: 'Escríbenos y te ayudamos.' };
  const text = [email && `escríbenos a ${email}`, phone && `llámanos al ${phone}`]
    .filter(Boolean)
    .join(' o ');
  const html = [
    email && `escríbenos a <a href="mailto:${escapeHtml(email)}">${escapeHtml(email)}</a>`,
    phone && `llámanos al <a href="tel:${escapeHtml(phone.replace(/\s/g, ''))}">${escapeHtml(phone)}</a>`,
  ]
    .filter(Boolean)
    .join(' o ');
  const capital = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
  return { text: `${capital(text)}.`, html: `${capital(html)}.` };
}

const plain = (text: string): Faq['html'] => escapeHtml(text);

/**
 * The questions, in order. Only answers the shop can stand behind (texts
 * approved by the owner). The returns answer matches the products'
 * hasMerchantReturnPolicy (returnPolicy in seo.ts): keep both in sync.
 */
export function faqs(settings: FaqSettings): Faq[] {
  const flat = formatPrice(settings.shipping_flat_cents);
  const madrid = settings.shipping_madrid_cents;
  const threshold = settings.free_shipping_threshold_cents;
  const shipping =
    (madrid !== null
      ? `El envío cuesta ${formatPrice(madrid)} a la provincia de Madrid y ${flat} al resto de la península.`
      : `El envío cuesta ${flat} a cualquier punto de la península.`) +
    (threshold !== null ? ` A partir de ${formatPrice(threshold)} de compra, el envío es gratis.` : '');
  const contact = contactSentence(settings);
  // Returns: the shop's email (from the settings) as a link in the page.
  const email = settings.contact_email;
  const returnsStart =
    'Los productos personalizados (grabados, bordados, con nombre…) no admiten cambios ni devoluciones, salvo defecto de fabricación o error nuestro. ' +
    'Los productos sin personalizar puedes devolverlos en los 7 días siguientes a recibirlos: avísanos antes';
  const returnsEnd =
    ', el producto debe estar como llegó y el envío de vuelta corre de tu cuenta. Te devolvemos el importe del producto (sin el envío).';
  const returns = {
    text: `${returnsStart}${email ? ` por email a ${email}` : ''}${returnsEnd}`,
    html:
      escapeHtml(returnsStart) +
      (email ? ` por email a <a href="mailto:${escapeHtml(email)}">${escapeHtml(email)}</a>` : '') +
      escapeHtml(returnsEnd),
  };

  const list: Faq[] = [
    {
      question: '¿Hacéis envíos a toda España?',
      text: 'Sí, a toda la península. Para Baleares, Canarias, Ceuta y Melilla, consúltanos antes de hacer el pedido. Si lo prefieres, también puedes recogerlo en la tienda sin gastos de envío.',
      html: plain(
        'Sí, a toda la península. Para Baleares, Canarias, Ceuta y Melilla, consúltanos antes de hacer el pedido. Si lo prefieres, también puedes recogerlo en la tienda sin gastos de envío.',
      ),
    },
    {
      question: '¿Cuánto cuesta el envío?',
      text: shipping,
      html: plain(shipping),
    },
    {
      question: '¿Cuánto tarda en llegar mi pedido?',
      text: 'Cada pieza se hace a mano por encargo: tardamos entre 3 y 7 días laborables en prepararla, y después la mensajería la entrega en 24-48 horas. En campañas como Navidad o el Día de la Madre y del Padre el plazo puede alargarse un poco; si es así, te avisamos.',
      html: plain(
        'Cada pieza se hace a mano por encargo: tardamos entre 3 y 7 días laborables en prepararla, y después la mensajería la entrega en 24-48 horas. En campañas como Navidad o el Día de la Madre y del Padre el plazo puede alargarse un poco; si es así, te avisamos.',
      ),
    },
    {
      question: '¿Cómo indico el nombre o la frase que quiero?',
      text:
        'En la página de cada producto personalizable hay un campo para escribir el nombre, las iniciales o la frase antes de añadirlo al carrito. Después del pedido te contactamos para confirmar los detalles de la personalización.',
      html: plain(
        'En la página de cada producto personalizable hay un campo para escribir el nombre, las iniciales o la frase antes de añadirlo al carrito. Después del pedido te contactamos para confirmar los detalles de la personalización.',
      ),
    },
    {
      question: '¿Cómo se paga?',
      text: 'Al hacer el pedido no se cobra nada: te contactamos para confirmar el pago y los detalles de la personalización antes de empezar a prepararlo.',
      html: plain(
        'Al hacer el pedido no se cobra nada: te contactamos para confirmar el pago y los detalles de la personalización antes de empezar a prepararlo.',
      ),
    },
    {
      question: '¿Puedo recoger el pedido en la tienda?',
      text: 'Sí. Al hacer el pedido elige «Recogida en tienda»: no pagas envío y te avisamos cuando esté listo para recoger.',
      html: plain('Sí. Al hacer el pedido elige «Recogida en tienda»: no pagas envío y te avisamos cuando esté listo para recoger.'),
    },
    {
      question: '¿Puedo hacer un pedido para toda la clase o para un evento?',
      text: `Sí, hacemos regalos conjuntos para la clase y detalles para invitados de bodas, comuniones y cumpleaños. Algunos productos tienen un pedido mínimo, indicado en su página. Cuéntanos tu idea: ${contact.text.charAt(0).toLowerCase()}${contact.text.slice(1)}`,
      html: `Sí, hacemos regalos conjuntos para la clase y detalles para invitados de bodas, comuniones y cumpleaños. Algunos productos tienen un pedido mínimo, indicado en su página. Cuéntanos tu idea: ${contact.html.charAt(0).toLowerCase()}${contact.html.slice(1)}`,
    },
    {
      question: '¿Cómo sé en qué estado está mi pedido?',
      text: 'Con tu cuenta, en «Mis pedidos» ves cada pedido y su estado: recibido, en preparación, listo, enviado o entregado. También te avisamos por email cuando cambia.',
      html: plain(
        'Con tu cuenta, en «Mis pedidos» ves cada pedido y su estado: recibido, en preparación, listo, enviado o entregado. También te avisamos por email cuando cambia.',
      ),
    },
    {
      question: '¿Puedo cambiar o devolver mi pedido?',
      text: returns.text,
      html: returns.html,
    },
    {
      question: '¿Qué hago si mi pedido llega dañado o con un error?',
      text: 'Escríbenos en las 48 horas siguientes a recibirlo, con fotos del producto y del embalaje, y te lo reponemos sin coste.',
      html: plain('Escríbenos en las 48 horas siguientes a recibirlo, con fotos del producto y del embalaje, y te lo reponemos sin coste.'),
    },
    {
      question: '¿Tienes otra pregunta?',
      text: contact.text,
      html: contact.html,
    },
  ];
  return list;
}

/** schema.org FAQPage for [list]. */
export function faqJsonLd(list: Faq[]): object {
  return {
    '@context': 'https://schema.org',
    '@type': 'FAQPage',
    mainEntity: list.map((faq) => ({
      '@type': 'Question',
      name: faq.question,
      acceptedAnswer: { '@type': 'Answer', text: faq.text },
    })),
  };
}

/** Questions and answers as HTML: a heading per question, for featured snippets. */
export function faqHtml(list: Faq[], heading: 'h2' | 'h3' = 'h2'): string {
  return list.map((faq) => `<${heading}>${escapeHtml(faq.question)}</${heading}><p>${faq.html}</p>`).join('');
}

const FAQ_DESCRIPTION =
  'Envíos y plazos de entrega, cómo personalizar tu regalo, pago, recogida en tienda, pedidos para eventos, cambios y devoluciones en Doña Galleta.';

/**
 * The full page: a standalone page like privacidad.html (no Flutter), in the
 * brand's colours and fonts (CLAUDE.md).
 */
export function faqPage(site: string, settings: FaqSettings): string {
  // Not a module constant: seo.ts imports this file, so SHOP_NAME is only
  // ready once both have loaded.
  const FAQ_TITLE = `Preguntas frecuentes · ${SHOP_NAME}`;
  const list = faqs(settings);
  const url = `${site}${FAQ_PATH}`;
  const jsonLd = JSON.stringify(faqJsonLd(list)).replace(/</g, '\\u003c');
  return `<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(FAQ_TITLE)}</title>
  <meta name="description" content="${escapeHtml(FAQ_DESCRIPTION)}">
  <link rel="canonical" href="${escapeHtml(url)}">
  <meta property="og:site_name" content="${SHOP_NAME}">
  <meta property="og:locale" content="es_ES">
  <meta property="og:type" content="website">
  <meta property="og:title" content="${escapeHtml(FAQ_TITLE)}">
  <meta property="og:description" content="${escapeHtml(FAQ_DESCRIPTION)}">
  <meta property="og:url" content="${escapeHtml(url)}">
  <meta property="og:image" content="${escapeHtml(site)}/icons/Icon-512.png">
  <link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Amatic+SC:wght@700&family=Raleway:wght@400;600&family=Sacramento&display=swap" rel="stylesheet">
  <script type="application/ld+json">${jsonLd}</script>
  <style>
    :root { --sage: #B9C9BE; --sage-light: #DCE5DF; --forest: #37453B; --cream: #EEE4E0;
            --cocoa: #493C36; --chocolate: #3E2717; --ink: #251E1B; --mauve: #A5848D; --surface: #FFFFFF; }
    * { box-sizing: border-box; }
    /* A column as tall as the screen: the footer stays at the bottom. */
    body { margin: 0; color: var(--ink); font: 17px/1.65 Raleway, Georgia, serif;
           display: flex; flex-direction: column; min-height: 100vh; min-height: 100dvh;
           background: linear-gradient(var(--sage) 0, var(--sage) 140px, var(--sage-light) 100%); }
    header { text-align: center; padding: 20px 16px 8px; }
    header a { font-family: Sacramento, cursive; font-size: 46px; color: var(--chocolate); text-decoration: none; }
    /* width: 100% because a flex item with auto margins would shrink to its content. */
    main { flex: 1 0 auto; width: 100%; max-width: 760px; margin: 0 auto; padding: 8px 16px 48px; }
    h1 { font-family: "Amatic SC", cursive; font-size: 52px; letter-spacing: 1.2px; line-height: 1.05;
         color: var(--chocolate); text-align: center; margin: 8px 0 4px; }
    .stitch { text-align: center; color: var(--mauve); letter-spacing: 4px; margin: 0 0 24px; }
    .intro { text-align: center; margin: 0 auto 28px; max-width: 600px; }
    section { background: var(--surface); border-radius: 14px; padding: 4px 24px 12px;
              box-shadow: 0 4px 10px rgb(62 39 23 / 7%); }
    h2 { font-size: 19px; font-weight: 600; color: var(--forest); margin: 22px 0 4px; }
    p { margin: 0 0 8px; }
    a { color: var(--forest); }
    .back { text-align: center; margin-top: 28px; }
    .back a { display: inline-block; background: var(--forest); color: var(--cream); text-decoration: none;
              padding: 12px 26px; border-radius: 999px; font-weight: 600; }
    a:focus-visible { outline: 3px solid var(--forest); outline-offset: 3px; border-radius: 6px; }
    /* The shared footer (contactHtml), as on /nosotros. */
    footer { background: var(--cocoa); color: var(--cream); text-align: center; padding: 18px 16px; font-size: 14px; }
    footer p { margin: 0 0 4px; line-height: 2; }
    /* Keep each link (the phone number above all) on one line, with room to tap. */
    footer a { color: var(--cream); white-space: nowrap; }
    footer a:focus-visible { outline-color: var(--cream); }
    /* Only a short lift, never a fade: the answers are readable even if the
       animation doesn't run (slow devices, crawlers, printing). */
    @media (prefers-reduced-motion: no-preference) {
      section { animation: rise 320ms cubic-bezier(.2,.7,.3,1); }
    }
    @keyframes rise { from { transform: translateY(12px); } to { transform: none; } }
  </style>
</head>
<body>
  <header><a href="/">${SHOP_NAME}</a></header>
  <main>
    <h1>Preguntas frecuentes</h1>
    <p class="stitch" aria-hidden="true">- - - - - ♥ - - - - -</p>
    <p class="intro">Todo lo que suele preguntarse antes de pedir un regalo personalizado hecho a mano.</p>
    <section>${faqHtml(list)}</section>
    <p class="back"><a href="/">Ver la tienda</a></p>
  </main>
  ${contactHtml(settings)}
</body>
</html>
`;
}
