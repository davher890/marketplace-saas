// "Sobre nosotras" (/nosotros): who makes the gifts, how and the team. A
// standalone page like the FAQ (faq.ts), with AboutPage data for Google.
// Texts approved by the owner; the photos are static files in
// app/web/nosotros/ (served by Cloudflare, not the Worker).
import { escapeHtml, internationalPhone, SHOP_NAME, SITE_CSS, siteFooterHtml, SOCIAL_PROFILES, stitchSvg, storeId, TAGLINE } from './seo';
import type { ShopSettings } from './settings';

export const ABOUT_PATH = '/nosotros';

export type AboutSettings = Pick<ShopSettings, 'contact_email' | 'contact_phone'>;

/** A team member, with a portrait in /nosotros/. */
export type TeamMember = { name: string; jobTitle: string; founder: boolean; photo: string; width: number; height: number; alt: string };

export const TEAM: TeamMember[] = [
  {
    name: 'Ruth Gallego',
    jobTitle: 'Fundadora y producción',
    founder: true,
    photo: '/nosotros/ruth-gallego.jpg',
    width: 600,
    height: 700,
    alt: 'Retrato de Ruth Gallego, fundadora de Doña Galleta y responsable de producción',
  },
  {
    name: 'Henar Sanz',
    jobTitle: 'Diseño y cocreación',
    founder: false,
    photo: '/nosotros/henar-sanz.jpg',
    width: 600,
    height: 699,
    alt: 'Retrato de Henar Sanz, responsable de diseño y cocreación en Doña Galleta',
  },
];

/** Decorative banner of products, above the fold (not lazy). */
const BANNER = {
  src: '/nosotros/cabecera.jpg',
  width: 1600,
  height: 223,
  alt: 'Regalos personalizados de Doña Galleta: neceseres, tazas, bolas de Navidad, tablas y bolsos con nombre',
};

/**
 * The image for links shared on social networks and chats: the logo, like
 * the FAQ. Not the banner: at 1600×223 it is below Facebook's 200 px minimum
 * height, and the 1.91:1 / 2:1 previews would crop it to a sliver.
 */
const SHARE_IMAGE = { src: '/icons/Icon-512.png', width: 512, height: 512, alt: 'Logotipo de Doña Galleta' };

const ABOUT_DESCRIPTION =
  'Conoce Doña Galleta, un pequeño taller de regalos personalizados hechos a mano por encargo: nuestra historia, cómo trabajamos y el equipo.';

const VALUES: { title: string; text: string }[] = [
  {
    title: 'Hecho a mano con esmero.',
    text: 'Cuidamos cada costura, cada color y cada acabado para que te llegue una pieza perfecta.',
  },
  {
    title: 'Cercanía.',
    text: 'No hay dos familias iguales: nos adaptamos a ti para que cada pieza cuente vuestra historia. ¿Tienes una idea especial? Escríbenos antes de hacer el pedido.',
  },
  {
    title: 'Detalles que emocionan.',
    text: 'Queremos que, al abrir tu paquete de Doña Galleta, sientas la ilusión con la que lo preparamos.',
  },
];

function person(site: string, member: TeamMember): object {
  // The same @id in founder and employee: one person, not two.
  const id = `${site}${ABOUT_PATH}#${member.photo.replace(/^.*\/|\.\w+$/g, '')}`;
  return { '@type': 'Person', '@id': id, name: member.name, jobTitle: member.jobTitle, image: `${site}${member.photo}` };
}

/** schema.org AboutPage about the shop, with its founder and team. */
export function aboutJsonLd(site: string, settings: AboutSettings): object {
  const founder = TEAM.find((m) => m.founder);
  return {
    '@context': 'https://schema.org',
    '@type': 'AboutPage',
    name: 'Sobre nosotras',
    url: `${site}${ABOUT_PATH}`,
    description: ABOUT_DESCRIPTION,
    inLanguage: 'es',
    mainEntity: {
      '@type': 'Store',
      '@id': storeId(site),
      name: SHOP_NAME,
      description: TAGLINE,
      url: `${site}/`,
      logo: `${site}/icons/Icon-512.png`,
      image: `${site}${BANNER.src}`,
      email: settings.contact_email || undefined,
      telephone: internationalPhone(settings.contact_phone),
      areaServed: { '@type': 'Country', name: 'ES' },
      sameAs: SOCIAL_PROFILES,
      founder: founder ? person(site, founder) : undefined,
      employee: TEAM.map((m) => person(site, m)),
    },
  };
}

function teamHtml(): string {
  return TEAM.map(
    (m) =>
      `<li class="member"><figure>` +
      `<img src="${escapeHtml(m.photo)}" alt="${escapeHtml(m.alt)}" width="${m.width}" height="${m.height}" loading="lazy" decoding="async">` +
      `<figcaption><strong class="member-name">${escapeHtml(m.name)}</strong>` +
      `<span class="member-role">${escapeHtml(m.jobTitle)}</span></figcaption>` +
      `</figure></li>`,
  ).join('');
}

/**
 * The full page: standalone (no Flutter), in the brand's colours and fonts
 * (CLAUDE.md), with the shop's backdrop, type scale and footer (SITE_CSS).
 */
export function aboutPage(site: string, settings: AboutSettings): string {
  // Not module constants: seo.ts imports this file, so SHOP_NAME is only
  // ready once both have loaded.
  // The whole title: nothing appends the shop's name to it again.
  const title = `Sobre nosotras · ${SHOP_NAME}, regalos hechos a mano`;
  const url = `${site}${ABOUT_PATH}`;
  const jsonLd = JSON.stringify(aboutJsonLd(site, settings)).replace(/</g, '\\u003c');
  return `<!DOCTYPE html>
<html lang="es">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(title)}</title>
  <meta name="description" content="${escapeHtml(ABOUT_DESCRIPTION)}">
  <link rel="canonical" href="${escapeHtml(url)}">
  <meta property="og:site_name" content="${SHOP_NAME}">
  <meta property="og:locale" content="es_ES">
  <meta property="og:type" content="website">
  <meta property="og:title" content="${escapeHtml(title)}">
  <meta property="og:description" content="${escapeHtml(ABOUT_DESCRIPTION)}">
  <meta property="og:url" content="${escapeHtml(url)}">
  <meta property="og:image" content="${escapeHtml(site)}${SHARE_IMAGE.src}">
  <meta property="og:image:width" content="${SHARE_IMAGE.width}">
  <meta property="og:image:height" content="${SHARE_IMAGE.height}">
  <meta property="og:image:alt" content="${escapeHtml(SHARE_IMAGE.alt)}">
  <meta name="twitter:card" content="summary">
  <link rel="icon" type="image/png" sizes="32x32" href="/favicon-32.png">
  <link rel="preconnect" href="https://fonts.googleapis.com">
  <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
  <link href="https://fonts.googleapis.com/css2?family=Amatic+SC:wght@700&family=Raleway:wght@400;500;600;700&family=Sacramento&display=swap" rel="stylesheet">
  <script type="application/ld+json">${jsonLd}</script>
  <style>${SITE_CSS}
    /* This page's own pieces, on top of the shared look. */
    :root { --chocolate-shadow: rgb(62 39 23 / 14%); --mauve-tape: rgb(165 132 141 / 55%);
            --forest-tape: rgb(55 69 59 / 22%); --cream-stitch: rgb(238 228 224 / 35%); }

    /* The banner as a slim stitched ribbon of products, not a hero. */
    .banner { margin: 8px 0 0; position: relative; background: var(--cocoa);
              box-shadow: 0 6px 16px var(--chocolate-shadow); }
    .banner img { display: block; width: 100%; height: 112px; object-fit: cover; object-position: 0 50%; }
    .banner::before, .banner::after { content: ""; position: absolute; left: 0; right: 0; height: 0;
              border-top: 2px dashed var(--cream); opacity: .85; pointer-events: none; }
    /* Narrow phones see only one end of the ribbon: show the right end, so the
       round logo in the middle is never sliced in half (it fits whole from 406px). */
    @media (max-width: 405px) { .banner img { object-position: 100% 50%; } }
    .banner::before { top: 6px; }
    .banner::after { bottom: 6px; }
    @media (min-width: 700px) {
      .banner img { height: auto; aspect-ratio: 1600 / 223; object-position: center; }
    }

    /* width: 100% because a flex item with auto margins would shrink to its content. */
    .about { flex: 1 0 auto; width: 100%; max-width: 1040px; margin: 0 auto; padding: 8px 20px 24px; }

    /* Hero: the app's SectionTitle (displaySmall + stitch), with the tagline
       in the home's kicker style (labelLarge, 700, 3 px tracking, capitals). */
    .hero { text-align: center; padding: 32px 0 24px; }
    .tagline { margin: 4px 0 0; color: var(--forest); font-weight: 700; font-size: 14px; line-height: 20px;
               letter-spacing: 3px; text-transform: uppercase; }
    .intro { margin: 0 auto 40px; max-width: 640px; text-align: center; }

    /* Story and craft: a pinned paper note next to a dark workshop panel. */
    .editorial { display: grid; gap: 28px; margin: 0 0 56px; }
    .about-section { position: relative; }
    .story { background: var(--surface); border-radius: 4px; padding: 34px 26px 24px;
             box-shadow: 0 10px 24px var(--chocolate-shadow); transform: rotate(-.6deg); }
    .story::before { content: ""; position: absolute; top: -12px; left: 50%; width: 120px; height: 26px;
                     margin-left: -60px; background: var(--mauve-tape); transform: rotate(-3deg); }
    .craft { background: var(--forest); color: var(--cream); border-radius: 22px 22px 22px 4px;
             padding: 30px 26px 26px; box-shadow: 0 10px 24px var(--chocolate-shadow); }
    .craft::after { content: ""; position: absolute; inset: 9px; border: 2px dashed var(--cream-stitch);
                    border-radius: 16px 16px 16px 2px; pointer-events: none; }
    .craft h2 { color: var(--cream); }
    @media (min-width: 820px) {
      .editorial { grid-template-columns: 1.15fr 1fr; gap: 40px; align-items: start; }
      .story { padding: 44px 40px 32px; }
      .craft { margin-top: 72px; padding: 36px 34px 32px; }
    }

    /* Values: three stitched gift tags, each hanging a little differently. */
    .values { margin: 0 0 64px; text-align: center; }
    .values > h2 { margin-bottom: 16px; }
    .values-list { list-style: none; margin: 0; padding: 0; display: grid; gap: 22px; counter-reset: value;
                   text-align: left; }
    .values-list li { counter-increment: value; position: relative; padding: 30px 22px 22px 58px;
                      background: var(--sage-light); border-radius: 6px 26px 26px 6px;
                      box-shadow: 0 6px 14px var(--chocolate-shadow); }
    .values-list li::after { content: ""; position: absolute; inset: 7px; border: 2px dashed var(--mauve);
                             border-radius: 3px 20px 20px 3px; pointer-events: none; }
    /* The tag's eyelet, with its number. */
    .values-list li::before { content: counter(value); position: absolute; left: 14px; top: 26px; width: 30px; height: 30px;
                              border-radius: 50%; background: var(--sage); box-shadow: inset 0 2px 3px var(--chocolate-shadow);
                              font: 700 22px/30px var(--hand); text-align: center; color: var(--chocolate); }
    .values-list li:nth-child(2) { background: var(--surface); }
    .values-list li:nth-child(3) { background: var(--cream); }
    /* Each tag's title: headlineSmall (24/32). */
    .values-list strong { display: block; font-family: var(--hand); font-weight: 700; font-size: 24px; line-height: 32px;
                          letter-spacing: 1.2px; color: var(--chocolate); margin: 0 0 4px; }
    @media (min-width: 820px) {
      .values-list { grid-template-columns: repeat(3, 1fr); gap: 26px; align-items: start; }
      .values-list li { padding: 64px 26px 28px; border-radius: 30px 30px 6px 6px; }
      .values-list li::after { border-radius: 24px 24px 3px 3px; }
      .values-list li::before { left: 50%; top: 18px; margin-left: -15px; }
      .values-list li:nth-child(1) { transform: rotate(-2deg); }
      .values-list li:nth-child(2) { transform: translateY(18px); }
      .values-list li:nth-child(3) { transform: rotate(2deg); }
    }

    /* Team: polaroids taped to the page. */
    .team { text-align: center; margin: 0 0 48px; }
    .team-list { list-style: none; margin: 8px auto 0; padding: 0; display: grid; gap: 40px; max-width: 640px;
                 grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); }
    .member figure { position: relative; margin: 0 auto; max-width: 300px; background: var(--surface);
                     padding: 14px 14px 18px; box-shadow: 0 12px 26px var(--chocolate-shadow); transform: rotate(-2.5deg); }
    .member:nth-child(2) figure { transform: rotate(2deg); margin-top: 0; }
    .member figure::before { content: ""; position: absolute; z-index: 1; top: -12px; left: 50%; width: 96px; height: 24px;
                             margin-left: -48px; background: var(--forest-tape); transform: rotate(4deg); }
    .member:nth-child(2) figure::before { background: var(--mauve-tape); transform: rotate(-5deg); }
    .member img { display: block; width: 100%; height: auto; aspect-ratio: 600 / 700; object-fit: cover; }
    .member figcaption { padding-top: 12px; }
    /* Name: headlineSmall (24/32); role: titleSmall (14/20, 500) in forest. */
    .member-name { display: block; font-family: var(--hand); font-weight: 700; font-size: 24px; line-height: 32px;
                   letter-spacing: 1.2px; color: var(--chocolate); }
    .member-role { display: block; color: var(--forest); font-size: 14px; line-height: 20px; font-weight: 500;
                   letter-spacing: .1px; }
    @media (min-width: 640px) {
      .member:nth-child(2) figure { margin-top: 36px; }
    }

    /* The closing line: headlineMedium (28/36), with a mauve heart. */
    .thanks { max-width: 560px; margin: 0 auto; text-align: center; font-family: var(--hand); font-weight: 700;
              font-size: 28px; line-height: 36px; letter-spacing: 1.2px; color: var(--chocolate); }
    .thanks::after { content: "♥"; content: "♥" / ""; display: block; margin-top: 6px; font: 20px/1 Raleway, Georgia, serif; color: var(--mauve); }

    /* A staggered lift on load: transform only, never a fade, so the text is
       readable even if the animation doesn't run. Hover straightens the photos. */
    @media (prefers-reduced-motion: no-preference) {
      .hero, .editorial > *, .values-list li, .member figure, .thanks {
        animation: rise 360ms cubic-bezier(.2,.7,.3,1) both; }
      .hero { animation-duration: 300ms; }
      .story { animation-delay: 80ms; }
      .craft { animation-delay: 160ms; }
      .values-list li:nth-child(2), .member:nth-child(2) figure { animation-delay: 80ms; }
      .values-list li:nth-child(3) { animation-delay: 160ms; }
      .member figure { transition: transform 250ms ease; }
      .member figure:hover { transform: rotate(0) scale(1.02); }
      .back a { transition: background-color 200ms ease, transform 200ms ease; }
      .back a:hover { transform: translateY(-2px); }
    }
    @keyframes rise { from { translate: 0 14px; } to { translate: 0 0; } }
  </style>
</head>
<body>
  <header class="site-header"><a class="wordmark" href="/">${SHOP_NAME}</a></header>
  <figure class="banner"><img src="${BANNER.src}" alt="${escapeHtml(BANNER.alt)}" width="${BANNER.width}" height="${BANNER.height}" fetchpriority="high"></figure>
  <main class="about">
    <div class="hero">
      <h1>Sobre nosotras</h1>
      <p class="tagline">Siempre en busca de inspiración</p>
      ${stitchSvg(140, 'title-stitch')}
    </div>
    <p class="intro">Doña Galleta es un pequeño taller de regalos personalizados hechos a mano. Diseñamos y preparamos cada pieza por encargo, con el nombre, las iniciales o la frase que nos pidas, para cumpleaños, comuniones, bodas, Navidad y regalos a profes.</p>
    <div class="editorial">
    <section class="about-section story" aria-labelledby="historia">
      <h2 id="historia">Nuestra historia: de una chispa de ilusión a tu casa</h2>
      <p>Doña Galleta nació del sueño de crear algo propio: un proyecto artesanal donde la creatividad y la personalización fueran de la mano. Empezó como un rincón para pequeños encargos llenos de significado y ha crecido gracias a la confianza de las familias que buscan algo diferente, exclusivo y hecho con alma.</p>
    </section>
    <section class="about-section craft" aria-labelledby="como-trabajamos">
      <h2 id="como-trabajamos">Cómo trabajamos</h2>
      <p>Cada pedido se hace a mano en nuestro taller, en 3 a 7 días laborables. Grabamos y cortamos madera natural, bordamos y estampamos textiles de algodón, y hacemos piezas en impresión 3D con filamentos resistentes. Como la madera es natural, sus vetas y su tono cambian un poco de una pieza a otra: por eso cada regalo es único.</p>
    </section>
    </div>
    <section class="about-section values" aria-labelledby="lo-que-nos-importa">
      <h2 id="lo-que-nos-importa">Lo que nos importa</h2>
      <ul class="values-list">${VALUES.map((v) => `<li><strong>${escapeHtml(v.title)}</strong> ${escapeHtml(v.text)}</li>`).join('')}</ul>
    </section>
    <section class="about-section team" aria-labelledby="equipo">
      <h2 id="equipo">El equipo</h2>
      <ul class="team-list">${teamHtml()}</ul>
    </section>
    <p class="thanks">Gracias por dejarnos formar parte de vuestros mejores recuerdos.</p>
    <p class="back"><a href="/">Ver la tienda</a></p>
  </main>
  ${siteFooterHtml(settings, ABOUT_PATH)}
</body>
</html>
`;
}
