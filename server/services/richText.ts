/**
 * Product descriptions with basic formatting, kept as a tiny Markdown subset:
 *
 * - `**negrita**`
 * - `*cursiva*`
 * - `__subrayado__`
 * - `\*`, `\_` and `\\` for a literal `*`, `_` or `\`.
 *
 * A marker without its closing pair is shown as typed, so descriptions saved
 * as plain text before this existed look the same. Nothing here is HTML: the
 * text is always escaped where it's shown, so a `<b>` typed by hand is shown
 * as typed too.
 *
 * The app parses it the same way (`app/lib/core/rich_text.dart`): keep both in
 * step.
 */

export type RichSpan = { text: string; bold: boolean; italic: boolean; underline: boolean };

type Style = 'bold' | 'italic' | 'underline';
type Token = { text: string } | { marker: Style; raw: string };

const ESCAPABLE = new Set(['*', '_', '\\']);

function tokenize(source: string): Token[] {
  const tokens: Token[] = [];
  let text = '';
  const flush = () => {
    if (text) tokens.push({ text });
    text = '';
  };
  for (let i = 0; i < source.length; i++) {
    const c = source[i];
    const next = source[i + 1];
    if (c === '\\' && next !== undefined && ESCAPABLE.has(next)) {
      text += next;
      i++;
    } else if (c === '*' && next === '*') {
      flush();
      tokens.push({ marker: 'bold', raw: '**' });
      i++;
    } else if (c === '_' && next === '_') {
      flush();
      tokens.push({ marker: 'underline', raw: '__' });
      i++;
    } else if (c === '*') {
      flush();
      tokens.push({ marker: 'italic', raw: '*' });
    } else {
      text += c;
    }
  }
  flush();
  return tokens;
}

/** The text split into runs of the same style. Unpaired markers stay as text. */
export function parseRichText(source: string | null | undefined): RichSpan[] {
  const tokens = tokenize(source ?? '');
  // Each style's markers pair up in order; an odd one out is plain text.
  const counts: Record<Style, number> = { bold: 0, italic: 0, underline: 0 };
  for (const t of tokens) if ('marker' in t) counts[t.marker]++;
  const seen: Record<Style, number> = { bold: 0, italic: 0, underline: 0 };
  const style = { bold: false, italic: false, underline: false };
  const spans: RichSpan[] = [];
  const push = (text: string) => {
    const last = spans[spans.length - 1];
    if (last && last.bold === style.bold && last.italic === style.italic && last.underline === style.underline) {
      last.text += text;
    } else {
      spans.push({ text, ...style });
    }
  };
  for (const t of tokens) {
    if ('text' in t) {
      push(t.text);
    } else if (counts[t.marker] % 2 === 1 && seen[t.marker] === counts[t.marker] - 1) {
      push(t.raw);
    } else {
      seen[t.marker]++;
      style[t.marker] = !style[t.marker];
    }
  }
  return spans.filter((s) => s.text);
}

/** The text without formatting marks, for meta tags, search and the like. */
export function plainText(source: string | null | undefined): string {
  return parseRichText(source)
    .map((s) => s.text)
    .join('');
}

/**
 * What gets saved: Windows line ends made `\n`, control characters (other than
 * line ends and tabs) removed, trimmed. Markers are kept as typed (an unpaired
 * one is just text), so nothing the admin wrote is lost.
 */
export function sanitizeRichText(source: string): string {
  return source
    .replace(/\r\n?/g, '\n')
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '')
    .trim();
}

function escapeHtml(text: string): string {
  return text.replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);
}

function spanHtml(span: RichSpan): string {
  let html = escapeHtml(span.text).replace(/\n/g, '<br>');
  if (span.underline) html = `<u>${html}</u>`;
  if (span.italic) html = `<em>${html}</em>`;
  if (span.bold) html = `<strong>${html}</strong>`;
  return html;
}

/**
 * The text as HTML paragraphs (a blank line between them; a single line end is
 * `<br>`), everything escaped, formatting as `<strong>`, `<em>` and `<u>` only.
 */
export function richTextHtml(source: string | null | undefined): string {
  const paragraphs: RichSpan[][] = [[]];
  for (const span of parseRichText(source)) {
    const parts = span.text.split(/\n\s*\n/);
    parts.forEach((text, index) => {
      if (index > 0) paragraphs.push([]);
      if (text) paragraphs[paragraphs.length - 1].push({ ...span, text });
    });
  }
  return paragraphs
    .map((spans) => {
      // Trim the paragraph as a whole: leading/trailing spaces may span runs.
      while (spans.length) {
        spans[0] = { ...spans[0], text: spans[0].text.trimStart() };
        if (spans[0].text) break;
        spans.shift();
      }
      while (spans.length) {
        const last = spans.length - 1;
        spans[last] = { ...spans[last], text: spans[last].text.trimEnd() };
        if (spans[last].text) break;
        spans.pop();
      }
      return spans.length ? `<p>${spans.map(spanHtml).join('')}</p>` : '';
    })
    .join('');
}
