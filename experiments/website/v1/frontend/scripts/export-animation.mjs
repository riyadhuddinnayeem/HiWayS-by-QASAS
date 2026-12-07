// Exports the hero animations (the HiWayS wordmark and the Bangladesh ride map) as ONE standalone html file that can be
// opened by double-click, mailed or kept as a figure. Run from the frontend folder:
//     node scripts/export-animation.mjs
// It writes ../docs/figures/hiways-hero-animation.html. The page needs internet only for the web font; without it a
// system font is used. It is built from the same components as the website, so run it again after changing them.
import { build } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'
import { mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..')
const tmp = join(root, '.export-tmp')
const out = join(tmp, 'out')
const target = resolve(root, '..', 'docs', 'figures', 'hiways-hero-animation.html')

rmSync(tmp, { recursive: true, force: true })
mkdirSync(tmp, { recursive: true })

writeFileSync(
  join(tmp, 'animation.html'),
  `<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>HiWayS hero animation</title>
    <link href="https://fonts.googleapis.com/css2?family=Bricolage+Grotesque:opsz,wght@12..96,700;12..96,800&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap" rel="stylesheet" />
  </head>
  <body>
    <div id="root"></div>
    <script type="module" src="./main.jsx"></script>
  </body>
</html>
`,
)
writeFileSync(
  join(tmp, 'main.jsx'),
  `import { createRoot } from 'react-dom/client'
import Wordmark from '../src/components/Wordmark.jsx'
import BangladeshAnimation from '../src/components/BangladeshAnimation.jsx'
import '../src/index.css'

createRoot(document.getElementById('root')).render(
  <main className="mx-auto grid max-w-7xl items-center gap-10 px-5 py-10 lg:grid-cols-[1.05fr_0.95fr]">
    <div className="py-2"><Wordmark /></div>
    <div className="mx-auto w-full max-w-md lg:max-w-none"><BangladeshAnimation /></div>
  </main>,
)
`,
)

await build({
  root,
  configFile: false,
  logLevel: 'warn',
  plugins: [react(), tailwindcss()],
  build: {
    outDir: out,
    emptyOutDir: true,
    assetsInlineLimit: 100_000_000,
    cssCodeSplit: false,
    rollupOptions: { input: join(tmp, 'animation.html'), output: { codeSplitting: false } },
  },
})

// put the script and the style sheet inside the html, so that it is a single file
const files = (dir) => readdirSync(dir, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? files(join(dir, e.name)) : [join(dir, e.name)]))
const all = files(out)
const htmlPath = all.find((f) => f.endsWith('animation.html'))
let html = readFileSync(htmlPath, 'utf8')
const find = (name) => all.find((f) => f.endsWith(name.split('/').pop()))
html = html.replace(/<script[^>]*src="([^"]+)"[^>]*><\/script>/, (_, src) => {
  const code = readFileSync(find(src), 'utf8').replace(/<\/script/gi, '<\\/script')
  return `<script type="module">${code}</script>`
})
html = html.replace(/<link[^>]*rel="stylesheet"[^>]*href="([^"]+)"[^>]*>/g, (tag, href) => (href.startsWith('http') ? tag : `<style>${readFileSync(find(href), 'utf8')}</style>`))
mkdirSync(dirname(target), { recursive: true })
writeFileSync(target, html)
rmSync(tmp, { recursive: true, force: true })
console.log(`wrote ${target} (${Math.round(html.length / 1024)} KB)`)
