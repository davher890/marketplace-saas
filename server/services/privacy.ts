// The privacy policy (/privacidad): a standalone page like the FAQ and
// /nosotros, with the shop's backdrop, fonts and footer. Its former address,
// /privacidad.html (Google Play links to it), redirects here (worker/index.ts).
// The wording is the owner's (last updated 29 December 2026): change it only
// with a new date. The contact email and phone come from the shop settings.
import { escapeHtml, SHOP_NAME, SITE_CSS, siteFooterHtml, stitchSvg, storeId } from './seo';
import type { ShopSettings } from './settings';

export const PRIVACY_PATH = '/privacidad';

export type PrivacySettings = Pick<ShopSettings, 'contact_email' | 'contact_phone'>;

/**
 * The address the policy published until the settings had one: a privacy
 * policy must always say how to reach the controller, so it is used when the
 * settings' contact_email is empty. The phone has no fallback: its line is
 * left out (the email is enough to exercise the rights).
 */
export const FALLBACK_CONTACT_EMAIL = 'donagalletashop@gmail.com';

export const PRIVACY_DESCRIPTION =
  'Qué datos personales recoge Doña Galleta en su tienda online y su app, para qué los usa, cuánto tiempo los guarda, qué cookies usa y cómo ejercer tus derechos.';

/**
 * When the wording last changed (ISO date): the page's dateModified and its
 * sitemap lastmod. Keep in step with "Última actualización" on the page.
 */
export const PRIVACY_UPDATED = '2026-12-29';

/** schema.org WebPage for the policy, tied to the shop's Store node. */
export function privacyJsonLd(site: string): object {
  return {
    '@context': 'https://schema.org',
    '@type': 'WebPage',
    name: 'Política de privacidad',
    url: `${site}${PRIVACY_PATH}`,
    description: PRIVACY_DESCRIPTION,
    inLanguage: 'es',
    dateModified: PRIVACY_UPDATED,
    publisher: { '@id': storeId(site) },
  };
}

/** The email to show: the settings', or [FALLBACK_CONTACT_EMAIL]. */
export function privacyEmail(settings: PrivacySettings): string {
  return settings.contact_email?.trim() || FALLBACK_CONTACT_EMAIL;
}

/** A mailto link showing the address itself, with an optional subject (already URL-encoded). */
function mailLink(email: string, subject?: string): string {
  const href = `mailto:${email}${subject ? `?subject=${subject}` : ''}`;
  return `<a href="${escapeHtml(href)}">${escapeHtml(email)}</a>`;
}

/**
 * The policy's sections: the h2's stable id (part of the page's address, so
 * never change one: `cookies` and `eliminar-cuenta` are linked from
 * elsewhere) and its heading, which is also its entry in the contents list.
 */
export const PRIVACY_SECTIONS = [
  { id: 'responsable', title: 'Quién es el responsable' },
  { id: 'datos-que-recogemos', title: 'Qué datos recogemos' },
  { id: 'finalidad-y-base-legal', title: 'Para qué los usamos y con qué base legal' },
  { id: 'conservacion', title: 'Cuánto tiempo los guardamos' },
  { id: 'proveedores', title: 'Quién nos ayuda a tratarlos' },
  { id: 'cookies', title: 'Cookies' },
  { id: 'tus-derechos', title: 'Tus derechos' },
  { id: 'eliminar-cuenta', title: 'Cómo eliminar tu cuenta' },
  { id: 'cambios', title: 'Cambios en esta política' },
] as const;

type SectionId = (typeof PRIVACY_SECTIONS)[number]['id'];

/** A section's h2, with its id. */
function h2(id: SectionId): string {
  const section = PRIVACY_SECTIONS.find((s) => s.id === id)!;
  return `<h2 id="${section.id}">${section.title}</h2>`;
}

/**
 * The contents list: a numbered list of stitched labels, one per section
 * with its full heading. A named landmark (its label is a paragraph, not a
 * heading, so the outline stays h1 + the sections' h2s).
 */
function contentsNav(): string {
  return (
    `<nav class="toc" aria-labelledby="toc-label">\n      <p class="toc-label" id="toc-label">En esta página</p>\n      <ol>` +
    PRIVACY_SECTIONS.map((s) => `<li><a href="#${s.id}">${s.title}</a></li>`).join('') +
    `</ol>\n    </nav>`
  );
}

/**
 * A table the width of the text. The first cell of each row is its header
 * (scope="row"), and every data cell carries its column's name in data-label:
 * on phones the rows stack as small cards that show those labels instead of
 * squeezing (or hiding) the columns. The wrapper is focusable and named so
 * keyboard users can scroll it if it ever overflows.
 */
function table(label: string, head: string[], rows: string[][]): string {
  return (
    `<div class="table-wrap" role="region" aria-label="${escapeHtml(label)}" tabindex="0">\n      <table>\n` +
    `        <thead><tr>${head.map((h) => `<th scope="col">${h}</th>`).join('')}</tr></thead>\n        <tbody>\n` +
    rows
      .map(
        ([first, ...cells]) =>
          `        <tr><th scope="row">${first}</th>` +
          cells.map((c, i) => `<td data-label="${escapeHtml(head[i + 1])}">${c}</td>`).join('') +
          `</tr>\n`,
      )
      .join('') +
    `        </tbody>\n      </table>\n    </div>`
  );
}

/**
 * The full page: standalone (no Flutter), in the brand's colours and fonts
 * (CLAUDE.md), with the shop's backdrop, type scale and footer (SITE_CSS).
 */
export function privacyPage(site: string, settings: PrivacySettings): string {
  // Not module constants: seo.ts imports this file, so SHOP_NAME is only
  // ready once both have loaded.
  const title = `Política de privacidad · ${SHOP_NAME}`;
  const url = `${site}${PRIVACY_PATH}`;
  const jsonLd = JSON.stringify(privacyJsonLd(site)).replace(/</g, '\\u003c');
  const email = privacyEmail(settings);
  const phone = settings.contact_phone?.trim();
  const phoneItem = phone
    ? `\n      <li><strong>Teléfono:</strong> <a href="tel:${escapeHtml(phone.replace(/\s/g, ''))}">${escapeHtml(phone)}</a></li>`
    : '';
  return `<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(title)}</title>
  <meta name="description" content="${escapeHtml(PRIVACY_DESCRIPTION)}">
  <link rel="canonical" href="${escapeHtml(url)}">
  <meta property="og:site_name" content="${SHOP_NAME}">
  <meta property="og:locale" content="es_ES">
  <meta property="og:type" content="website">
  <meta property="og:title" content="${escapeHtml(title)}">
  <meta property="og:description" content="${escapeHtml(PRIVACY_DESCRIPTION)}">
  <meta property="og:url" content="${escapeHtml(url)}">
  <meta property="og:image" content="${escapeHtml(site)}/icons/Icon-512.png">
  <meta property="og:image:width" content="512">
  <meta property="og:image:height" content="512">
  <meta property="og:image:alt" content="Logotipo de ${SHOP_NAME}">
  <meta name="twitter:card" content="summary">
  <link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Amatic+SC:wght@700&family=Raleway:wght@400;500;600;700&family=Sacramento&display=swap" rel="stylesheet">
  <script type="application/ld+json">${jsonLd}</script>
  <style>${SITE_CSS}
    /* This page's own pieces, on top of the shared look. */
    :root { --chocolate-shadow: rgb(62 39 23 / 8%); --mauve-tape: rgb(165 132 141 / 55%); }

    /* width: 100% because a flex item with auto margins would shrink to its content. */
    main { flex: 1 0 auto; width: 100%; max-width: 800px; margin: 0 auto; padding: 8px 16px 24px; }
    /* The title as the app's SectionTitle, the date as the home's kicker. */
    .page-title { text-align: center; padding: 32px 0 24px; }
    .updated { margin: 6px 0 0; color: var(--forest); font-weight: 700; font-size: 12px; line-height: 16px;
               letter-spacing: 2px; text-transform: uppercase; text-wrap: balance; }

    /* The policy as a long sheet of paper pinned with a strip of mauve tape. */
    .policy { position: relative; background: var(--surface); border-radius: 4px; padding: 36px 22px 24px;
              box-shadow: 0 10px 24px var(--chocolate-shadow); }
    .policy::before { content: ""; position: absolute; top: -12px; left: 50%; width: 120px; height: 26px;
                      margin-left: -60px; background: var(--mauve-tape); transform: rotate(-2deg); }
    @media (min-width: 700px) { .policy { padding: 48px 48px 32px; } }
    .policy > p:first-child { font-size: 18px; line-height: 28px; }

    /* Contents: the sections as numbered fabric labels sewn on the sheet
       (sageLight, a dashed mauve seam, a sage eyelet with the number in the
       headings' hand), one under another; two columns, read downwards, once
       the sheet is wide enough. The kicker above is in the date's style. */
    .toc { margin: 24px 0 8px; padding: 18px 0 0; border-top: 2px dashed var(--sage-light); }
    .toc-label { margin: 0 0 10px; color: var(--forest); font-weight: 700; font-size: 12px; line-height: 16px;
                 letter-spacing: 2px; text-transform: uppercase; }
    .policy .toc ol { list-style: none; margin: 0; padding: 0; display: grid; gap: 8px; counter-reset: toc; }
    @media (min-width: 700px) {
      .policy .toc ol { grid-template-columns: 1fr 1fr; grid-template-rows: repeat(5, auto); grid-auto-flow: column;
                        gap: 10px 16px; }
    }
    .policy .toc li { margin: 0; max-width: none; counter-increment: toc; }
    /* height: 100%: labels side by side in a row are the same height. */
    .toc a { display: flex; align-items: center; gap: 10px; height: 100%; min-height: 40px; padding: 6px 16px 6px 8px;
             background: var(--sage-light); color: var(--forest); text-decoration: none; border-radius: 6px 20px 20px 6px;
             outline: 1.5px dashed var(--mauve); outline-offset: -5px;
             font-size: 14px; line-height: 20px; font-weight: 600; letter-spacing: .1px; }
    /* The eyelet and its number: decoration (the list is already ordered), so screen readers skip it. */
    .toc a::before { content: counter(toc); content: counter(toc) / ""; flex: none; width: 28px; height: 28px;
                     border-radius: 50%; background: var(--sage); box-shadow: inset 0 2px 3px var(--chocolate-shadow);
                     font: 700 20px/28px var(--hand); text-align: center; color: var(--chocolate); }
    .toc li:nth-child(even) a { rotate: -.4deg; }
    .toc li:nth-child(3n) a { rotate: .5deg; }
    .toc a:hover { background: var(--sage); outline-color: var(--forest); }
    .toc a:hover::before { background: var(--sage-light); }
    /* The seam is an outline: put the site's focus ring back on top of it. */
    .toc a:focus-visible { outline: 3px solid var(--forest); outline-offset: 3px; border-radius: 6px 20px 20px 6px; }
    @media (pointer: coarse) { .toc a { min-height: 44px; } }
    /* Each section opens with a short running stitch, like the app's dividers. */
    .policy h2 { margin: 36px 0 8px; scroll-margin-top: 16px; }
    .policy h2::before { content: ""; display: block; width: 72px; height: 2px; margin-bottom: 14px;
                         background: linear-gradient(90deg, var(--mauve) 0 7px, transparent 7px 12px) 0 0 / 12px 2px repeat-x; }
    .policy p, .policy li { max-width: 68ch; }
    .policy ul { padding-left: 22px; margin: 0 0 12px; }
    .policy li { margin-bottom: 6px; }
    .policy li::marker { color: var(--mauve); }
    .policy strong { color: var(--chocolate); }
    /* Long addresses wrap instead of pushing the sheet wider than a phone. */
    .policy a { overflow-wrap: anywhere; }
    /* On touch screens the contact links are 44 px tall, like the footer's. */
    @media (pointer: coarse) {
      .policy .contact li { margin-bottom: 0; }
      .policy .contact a { display: inline-flex; align-items: center; min-height: 44px; }
    }
    .policy code { font: 600 14px/20px Raleway, Georgia, serif; background: var(--sage-light); color: var(--forest);
                   padding: 1px 6px; border-radius: 6px; }

    /* Tables: sageLight header row, sage rules, white cells; on phones the
       wrapper scrolls sideways instead of squeezing the columns. */
    .table-wrap { overflow-x: auto; margin: 12px 0 16px; border: 2px solid var(--sage-light); border-radius: 12px;
                  -webkit-overflow-scrolling: touch; }
    .table-wrap:focus-visible { outline: 3px solid var(--forest); outline-offset: 3px; }
    .table-wrap table { width: 100%; min-width: 520px; border-collapse: collapse; background: var(--surface);
                        font-size: 15px; line-height: 22px; }
    .table-wrap th, .table-wrap td { text-align: left; vertical-align: top; padding: 10px 14px; }
    .table-wrap thead th { background: var(--sage-light); color: var(--chocolate); font-family: var(--hand); font-weight: 700;
                           font-size: 22px; line-height: 28px; letter-spacing: 1.2px; }
    .table-wrap tbody th, .table-wrap td { border-top: 1px solid var(--sage); }
    .table-wrap tbody th { font-weight: 600; color: var(--forest); width: 34%; }
    /* Phones: no sideways scrolling. Each row becomes a small card (its
       header on top, then each cell under its column's name); the column
       header row is hidden visually but kept for screen readers. */
    @media screen and (max-width: 599px) {
      .table-wrap { overflow: visible; border: 0; border-radius: 0; }
      .table-wrap table, .table-wrap tbody, .table-wrap tr, .table-wrap th, .table-wrap td { display: block; }
      .table-wrap table { min-width: 0; background: none; }
      .table-wrap thead { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
      .table-wrap tbody tr { margin: 0 0 10px; border: 2px solid var(--sage-light); border-radius: 12px;
                             background: var(--surface); overflow: hidden; }
      .table-wrap tbody th { width: auto; border: 0; background: var(--sage-light); padding: 8px 14px; }
      .table-wrap tbody th code { background: var(--surface); }
      .table-wrap td { border: 0; padding: 8px 14px 0; }
      .table-wrap td:last-child { padding-bottom: 12px; }
      .table-wrap td::before { content: attr(data-label); content: attr(data-label) / ""; display: block;
                               font: 700 18px/24px var(--hand); letter-spacing: 1.2px; color: var(--chocolate); }
    }
    @media (prefers-reduced-motion: no-preference) {
      .page-title, .policy { animation: rise 320ms cubic-bezier(.2,.7,.3,1) both; }
      .policy { animation-delay: 80ms; }
      .back a { transition: background-color 200ms ease; }
      .toc a { transition: background-color 200ms ease, rotate 200ms ease; }
      .toc a:hover { rotate: 0deg; }
    }

    /* Printed or saved as PDF: just the policy, ink on white, tables as
       tables, no row or heading split across pages. */
    @media print {
      html, body { background: var(--surface); }
      body::before, body::after, .policy::before, .toc, .back, .site-footer { display: none; }
      .page-title, .policy { animation: none; }
      .site-header { padding-top: 0; }
      .page-title { padding: 8px 0 16px; }
      .policy { box-shadow: none; padding: 0; border-radius: 0; }
      h1, h2, .wordmark, .updated, .policy strong, .policy a, .table-wrap th { color: var(--ink); }
      .policy h2 { break-after: avoid; }
      .table-wrap { overflow: visible; border-color: var(--ink); border-radius: 0; }
      .table-wrap table { min-width: 0; }
      .table-wrap thead th { background: none; }
      .table-wrap tbody th, .table-wrap td { border-top-color: var(--ink); }
      .table-wrap tr { break-inside: avoid; }
      .policy a[href^="http"]::after { content: " (" attr(href) ")"; font-size: 12px; }
    }
    @keyframes rise { from { transform: translateY(12px); } to { transform: none; } }
  </style>
</head>
<body>
  <header class="site-header"><a class="wordmark" href="/">${SHOP_NAME}</a></header>
  <main>
    <div class="page-title">
      <h1>Política de privacidad</h1>
      ${stitchSvg(140, 'title-stitch')}
      <p class="updated">Última actualización: <time datetime="${PRIVACY_UPDATED}">29 de diciembre de 2026</time></p>
    </div>
    <article class="policy">
    <p>Esta política explica qué datos personales recoge Doña Galleta en su tienda online y en su app
      para Android, para qué los usa y qué derechos tienes sobre ellos.</p>
    ${contentsNav()}

    ${h2('responsable')}
    <ul class="contact">
      <li><strong>Responsable:</strong> Doña Galleta</li>
      <li><strong>Email:</strong> ${mailLink(email)}</li>${phoneItem}
    </ul>

    ${h2('datos-que-recogemos')}
    ${table('Qué datos recogemos', ['Cuándo', 'Datos'], [
      ['Al crear tu cuenta', 'Email, contraseña (guardada cifrada, nunca la vemos) y nombre.'],
      ['En tu perfil, si los añades', 'Nombre, teléfono y fecha de nacimiento (opcional).'],
      ['Si aceptas recibir novedades y ofertas por email', `Tu elección y su justificante: tu email, la
          fecha, dónde lo aceptaste (o te diste de baja) y el texto que aceptaste.`],
      ['Al hacer un pedido', `Nombre, teléfono, email de contacto, dirección de envío, notas del pedido,
          textos de personalización (por ejemplo, un nombre para bordar) y los productos que compras.`],
      ['Mientras compras', 'Los productos que añades al carrito.'],
      ['Si usas la app de Android y permites las notificaciones', `Un identificador de la instalación
          de la app, para poder enviarte notificaciones. Si has iniciado sesión, queda ligado a tu cuenta.`],
    ])}
    <p>En la web, y solo si lo aceptas, usamos cookies de analítica (ver <a href="#cookies">Cookies</a>). No
      usamos cookies de publicidad ni te seguimos en otras webs o apps. La app y la web guardan tu sesión en tu
      dispositivo para que no tengas que iniciarla cada vez.</p>
    <p>Los pagos se acuerdan directamente contigo después del pedido: la tienda no recoge ni guarda datos de
      tarjetas.</p>

    ${h2('finalidad-y-base-legal')}
    <ul>
      <li><strong>Gestionar tu cuenta y tus pedidos</strong> (preparar, personalizar y enviar lo que compras, y
        contactarte sobre el pago o el envío). Te enviamos un email al hacer el pedido y cada vez que cambia
        su estado (pagado, en preparación, listo, enviado, entregado o cancelado). Base legal: la ejecución del
        contrato de compra.</li>
      <li><strong>Enviarte novedades y ofertas por email</strong>. Base legal: tu consentimiento, que das al
        responder «Sí, quiero» cuando creas tu cuenta (no hay ninguna respuesta elegida de antemano) o al
        marcar la casilla al hacer un pedido o en <em>Mi perfil</em> (nunca viene marcada), y puedes retirar
        cuando quieras desde el enlace que llevan todos esos emails o en <em>Mi perfil</em>. Si te das de
        baja, seguirás recibiendo los emails de tus pedidos.</li>
      <li><strong>Poder tener un detalle contigo por tu cumpleaños</strong>, si añades tu fecha de nacimiento. Base
        legal: tu consentimiento, que das al añadirla y retiras al borrarla en <em>Mi perfil</em>. Solo te
        escribiremos por ello si además has aceptado recibir novedades y ofertas por email.</li>
      <li><strong>Enviarte notificaciones en la app de Android</strong>, como novedades de la tienda. Base legal:
        tu consentimiento, que das al permitir las notificaciones y puedes retirar cuando quieras desde los
        ajustes de Android.</li>
      <li><strong>Cumplir obligaciones legales</strong> de facturación y contabilidad. Base legal: obligación
        legal.</li>
      <li><strong>Saber cómo se usa la web para mejorarla</strong> (páginas visitadas, de dónde llegan las
        visitas, qué dispositivo se usa). Base legal: tu consentimiento, que puedes retirar cuando quieras.</li>
    </ul>
    <p>No vendemos ni cedemos tus datos a terceros. Solo te enviamos novedades de la tienda si las has
      aceptado: por email, si respondiste «Sí, quiero» o marcaste la casilla, o por notificación, si las
      permitiste en la app.</p>

    ${h2('conservacion')}
    <ul>
      <li><strong>Datos de la cuenta, perfil y carrito:</strong> hasta que elimines tu cuenta.</li>
      <li><strong>Tu permiso para recibir novedades y ofertas por email:</strong> hasta que lo retires o
        elimines tu cuenta. Para poder demostrar que nos lo diste, guardamos su justificante (email, fecha,
        dónde y texto aceptado, y las bajas) mientras tengas cuenta y tres años después de eliminarla;
        entonces se borra automáticamente.</li>
      <li><strong>Identificador para notificaciones:</strong> hasta que desinstales la app o dejes de recibir
        notificaciones.</li>
      <li><strong>Pedidos:</strong> durante los plazos que exige la ley para la contabilidad y los impuestos
        (en general, seis años). Si eliminas tu cuenta, los pedidos se conservan sin estar ligados a ella.</li>
    </ul>

    ${h2('proveedores')}
    <p>Usamos estos proveedores, que tratan los datos solo para prestarnos su servicio:</p>
    <ul>
      <li><strong>Supabase</strong>: base de datos, cuentas de usuario y almacenamiento de imágenes.</li>
      <li><strong>Cloudflare</strong>: alojamiento de la web y de su servidor.</li>
      <li><strong>Google Fonts</strong>: la app descarga sus tipos de letra de los servidores de Google, que
        reciben tu dirección IP.</li>
      <li><strong>Google Analytics y Google Tag Manager</strong> (Google Ireland Ltd.): solo si aceptas las
        cookies de analítica, para medir el uso de la web.</li>
      <li><strong>Firebase Cloud Messaging</strong> (Google Ireland Ltd.): envío de notificaciones a la app de
        Android.</li>
      <li><strong>Gmail</strong> (Google Ireland Ltd.): envío de los emails de tu cuenta.</li>
      <li><strong>Resend</strong>: envío de los emails de tus pedidos y, si lo aceptas, de los de novedades y ofertas,
        y gestión de las bajas. Para estos últimos le damos solo tu email.</li>
    </ul>
    <p>Algunos de estos proveedores pueden tratar datos fuera del Espacio Económico Europeo. En ese caso lo
      hacen con las garantías que exige el RGPD, como las cláusulas contractuales tipo de la Comisión Europea.</p>

    ${h2('cookies')}
    <p>Una cookie es un pequeño fichero que una web guarda en tu navegador. La web de Doña Galleta usa:</p>
    ${table('Cookies', ['Cookie', 'Para qué', 'Duración'], [
      ['Sesión de la tienda (almacenamiento local, no una cookie)', `Mantenerte con la sesión
          iniciada y recordar tu elección sobre cookies. Necesarias: no piden permiso.`, `Hasta que cierres
          sesión o borres los datos del navegador`],
      ['<code>_ga</code>, <code>_ga_&lt;id&gt;</code> (Google Analytics)', `Distinguir visitas y
          sesiones para obtener estadísticas de uso. Solo se instalan si las aceptas.`, '2 años'],
    ])}
    <p>La primera vez que entras en la web te preguntamos si aceptas las cookies de analítica. Rechazarlas no
      cambia nada de la tienda. Puedes cambiar tu elección cuando quieras desde el enlace <em>Cookies</em> al pie
      de la página: si las rechazas después de haberlas aceptado, las borramos. También puedes borrarlas desde
      la configuración de tu navegador. La app de Android no usa cookies de analítica.</p>

    ${h2('tus-derechos')}
    <p>Puedes pedir acceder a tus datos, rectificarlos, suprimirlos, oponerte a su tratamiento, limitarlo o
      recibirlos en un formato portable escribiendo a
      ${mailLink(email)}. Tu nombre, teléfono y fecha
      de nacimiento puedes cambiarlos tú mismo en <em>Mi perfil</em>.</p>
    <p>Si aceptaste recibir novedades y ofertas por email, puedes retirar tu consentimiento cuando quieras con el
      enlace para darte de baja que lleva cada uno de esos emails, en <em>Mi perfil</em> o escribiéndonos. Retirarlo
      no afecta a los emails que ya te enviamos.</p>
    <p>Si crees que no hemos tratado bien tus datos, puedes reclamar ante la
      <a href="https://www.aepd.es">Agencia Española de Protección de Datos</a>.</p>

    ${h2('eliminar-cuenta')}
    <ul>
      <li><strong>Desde la app o la web:</strong> inicia sesión, abre tu avatar &gt; <em>Mi perfil</em> &gt;
        <em>Eliminar cuenta</em> y confirma con tu contraseña.</li>
      <li><strong>Por email:</strong> escríbenos a
        ${mailLink(email, 'Eliminar%20mi%20cuenta')}
        desde el email de tu cuenta y la eliminaremos en un plazo máximo de 30 días.</li>
    </ul>
    <p>Al eliminarla se borran tus datos de acceso, tu perfil y tu carrito. Los pedidos se conservan sin estar
      ligados a tu cuenta durante el plazo legal indicado arriba. Si alguna vez aceptaste recibir novedades y
      ofertas por email, dejamos de enviártelas y guardamos solo el justificante de ese permiso durante tres años.</p>

    ${h2('cambios')}
    <p>Si cambiamos esta política, publicaremos la nueva versión en esta página con su fecha de actualización.</p>
    </article>
    <p class="back"><a href="/">Ver la tienda</a></p>
  </main>
  ${siteFooterHtml(settings, PRIVACY_PATH)}
</body>
</html>
`;
}
