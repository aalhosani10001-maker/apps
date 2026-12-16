// يجمع اللعبة كلها في صفحة واحدة: ../web/index.html
import { build } from 'esbuild'; import { readFileSync, writeFileSync, mkdirSync } from 'fs';
const o = { bundle: true, minify: true, write: false, target: 'safari15', legalComments: 'none' };
const js = (await build({ ...o, entryPoints: ['src/main.js'], format: 'iife', loader: { '.jpg': 'dataurl' } })).outputFiles[0].text, css = (await build({ ...o, entryPoints: ['src/style.css'], loader: { '.woff2': 'dataurl' } })).outputFiles[0].text;
let h = readFileSync('src/index.html', 'utf8').replace('/*CSS*/', () => css.trim()).replace('/*JS*/', () => js.replace(/<\/script/g, '<\\/script')); mkdirSync('../web', { recursive: true }); writeFileSync('../web/index.html', h); console.log('ok', (h.length / 1024 | 0) + 'KB');
