# CLAUDE.md

Guidance for Claude Code in this repository. README.md covers the architecture,
setup and deployment.

## Frontend aesthetics

<frontend_aesthetics>
You tend to converge toward generic, "on distribution" outputs. In frontend design,
this creates what users call the "AI slop" aesthetic. Avoid this: make creative,
distinctive frontends that surprise and delight, **within Doña Galleta's brand**
(below). Focus on:

**Color & Theme: keep the existing palette.** It comes from the shop's logo and
former site, and it's not up for change. Use only these colours, from `AppColors` in
[`app/lib/core/theme.dart`](app/lib/core/theme.dart), never new hex values in
widgets:

| Name | Hex | Use |
| --- | --- | --- |
| `sage` | `#B9C9BE` | Page background (the logo's own background, so it blends in) |
| `sageLight` | `#DCE5DF` | Cards, surfaces, navigation rail |
| `forest` | `#37453B` | Primary actions, selected items, snack bars |
| `cream` | `#EEE4E0` | Text on dark backgrounds |
| `cocoa` | `#493C36` | Footer |
| `chocolate` | `#3E2717` | Titles (the logo's handwriting) |
| `ink` | `#251E1B` | Body text |
| `mauve` | `#A5848D` | Accent |
| `surface` | `#FFFFFF` | Cards, inputs |

Status colours (order statuses, paid/unpaid, coupons in
[`app/lib/widgets/common.dart`](app/lib/widgets/common.dart) and the admin screens)
are part of the system too: reuse them, don't invent new ones. Commit to this
palette: dominant sage and forest with sharp mauve or chocolate accents beat timid,
evenly spread colour. If something truly needs a new colour, add it to `AppColors`
with a comment, derived from the palette (a tint or shade of an existing colour).
In HTML (server-rendered pages in `server/services/seo.ts`, emails in
`server/services/orderEmails.ts`, `app/web/*.html`), declare the same hex values as
CSS variables and use those.

**Typography: keep the brand fonts.** Sacramento for the "Doña Galleta" wordmark
(`AppTheme.wordmark`), Amatic SC for headings, Raleway for body text, all through
`google_fonts`. They are already distinctive: don't replace them, and never fall back
to Inter, Roboto, Arial or system fonts. Go through `Theme.of(context).textTheme`
rather than hard-coded `TextStyle`s. Play with scale, weight, letter spacing and
contrast between the handwritten headings and the clean body text.

**Motion:** use animation for effects and micro-interactions. In Flutter, prefer
implicit animations (`AnimatedOpacity`, `AnimatedSlide`, `AnimatedSwitcher`,
`TweenAnimationBuilder`) and staggered `Interval`s; in HTML, CSS-only. Focus on
high-impact moments: one well-orchestrated page load with staggered reveals (a
product grid fading in card by card) creates more delight than scattered
micro-interactions. Keep it fast (≈150–400 ms), respect reduced motion
(`MediaQuery.disableAnimations`, `prefers-reduced-motion`), and never cause layout
shift (CLS was fixed once; see `app/web/index.html`).

**Backgrounds:** create atmosphere and depth rather than flat fills: layered
gradients between `sage` and `sageLight`, subtle patterns or textures that suit a
handmade, personalised-gifts shop, soft shadows in `forest`/`chocolate` at low
opacity. Product photos are the stars: backgrounds support them, never compete.

Avoid generic AI-generated aesthetics:
- Overused font families (Inter, Roboto, Arial, system fonts)
- Clichéd color schemes (particularly purple gradients on white backgrounds), or any
  colour outside the palette above
- Predictable layouts and component patterns (stock Material look with default
  shapes and spacing)
- Cookie-cutter design that lacks context-specific character

Interpret creatively and make unexpected choices that feel genuinely designed for
this shop: warm, handmade, a little playful, personalised gifts. Within the fixed
palette and fonts, vary layouts, composition, imagery and motion rather than
converging on the same patterns: it is critical that you think outside the box!
</frontend_aesthetics>
