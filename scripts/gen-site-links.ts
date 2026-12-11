// Writes app/lib/core/site_links.g.dart from shared/site_links.json, so the
// Flutter app's footer uses the same links as the standalone pages.
// Usage: npm run gen:site-links (after editing shared/site_links.json).
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';

import { SITE_LINKS_DART_PATH, siteLinksDart } from '../server/services/siteLinks';

const target = join(__dirname, '..', SITE_LINKS_DART_PATH);
writeFileSync(target, siteLinksDart());
console.log(`Wrote ${SITE_LINKS_DART_PATH}`);
