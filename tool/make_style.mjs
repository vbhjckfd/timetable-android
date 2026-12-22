// Regenerates assets/map/style.json. Run from a folder where @protomaps/basemaps is installed
// (timetable-frontend has it): node <this file> <output path>
import { writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { pathToFileURL } from 'node:url';
const require = createRequire(process.cwd() + '/');
const { layers, namedFlavor } = await import(pathToFileURL(require.resolve('@protomaps/basemaps')).href);

const style = {
  version: 8,
  // Bundled in the app: labels work offline and no third-party host is contacted.
  glyphs: 'asset://flutter_assets/assets/map/fonts/{fontstack}/{range}.pbf',
  sources: {
    protomaps: {
      type: 'vector',
      // Same archive as the website; bump both together (see the site's src/utils/basemap.js).
      url: 'pmtiles://https://tiles.lad.lviv.ua/lviv-basemap-20260828.pmtiles',
      attribution: '© OpenStreetMap · Protomaps',
    },
  },
  // Icon-only layers need a sprite sheet the app does not ship.
  layers: layers('protomaps', namedFlavor('light'), { lang: 'uk' })
    .filter((l) => !(l.layout?.['icon-image'] && !l.layout?.['text-field']))
    .map((l) => {
      if (l.layout) for (const k of Object.keys(l.layout)) if (k.startsWith('icon-')) delete l.layout[k];
      return l;
    }),
};
// Every character range a label uses must have a file in assets/map/fonts, or MapLibre leaves the
// whole tile blank. Scripts we do not ship have empty stubs there; recheck after a new extract.
// Flutter percent-encodes asset paths and MapLibre decodes them, so a font folder with a space is never found.
writeFileSync(process.argv[2], JSON.stringify(style).replaceAll('Noto Sans Devanagari Regular v1', 'NotoSansRegular').replace(/Noto Sans (Regular|Medium|Italic)/g, 'NotoSans$1'));
console.log(style.layers.length, 'layers');
