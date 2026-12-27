// node serve.mjs FOLDER [--port 8020] [--host 127.0.0.1]: hands out a page that Godot exported for the browser, packed files first (pack.mjs). The game runs on the visitor's computer:
// this only sends files. It listens on this computer alone unless told otherwise; `tailscale serve --bg --https=8450 http://127.0.0.1:8020` shows it to a private network.
import { createServer } from 'node:http'
import { createReadStream, existsSync, realpathSync, statSync } from 'node:fs'
import { extname, join, sep } from 'node:path'
import { pathToFileURL } from 'node:url'
import { VERSION } from './publish.mjs'

const KINDS = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.wasm': 'application/wasm', '.png': 'image/png', '.json': 'application/json' }

// "gzip, br;q=0" names br to refuse it, and * stands for whatever is not named.
export function takes(said = '', kind) {
  const all = new Map(said.toLowerCase().split(',').map((one) => { const [name, ...more] = one.split(';').map((w) => w.trim()); return [name, Number(more.find((w) => w.startsWith('q='))?.slice(2) ?? 1)] }))
  return (all.get(kind) ?? all.get('*') ?? 0) > 0
}

export function handler(folder) {
  const root = realpathSync(folder)
  return (ask, answer) => {
    if (ask.method !== 'GET' && ask.method !== 'HEAD') return answer.writeHead(405).end()
    let file
    try {
      file = realpathSync(join(root, decodeURIComponent(new URL(ask.url, 'http://x').pathname)))
      if (file === root) file = join(root, 'index.html')
      if (!file.startsWith(root + sep) || !statSync(file).isFile()) throw 0
    } catch { return answer.writeHead(404).end() }
    const packed = takes(ask.headers['accept-encoding'], 'br') && existsSync(file + '.br')
    const from = packed ? file + '.br' : file
    const { size, mtimeMs } = statSync(from)
    // The names stay the same from one build to the next, so a browser asks each time whether its copy still holds, and gets no bytes if it does. A folder of publish.mjs never changes.
    const mark = `"${size.toString(36)}-${Math.floor(mtimeMs).toString(36)}"`
    const heads = { 'content-type': KINDS[extname(file)] ?? 'application/octet-stream', 'cache-control': VERSION.test(file.slice(root.length + 1).split(sep)[0]) ? 'public, max-age=31536000, immutable' : 'no-cache', etag: mark, vary: 'accept-encoding', 'x-content-type-options': 'nosniff' }
    if (ask.headers['if-none-match'] === mark) return answer.writeHead(304, heads).end()
    answer.writeHead(200, { ...heads, 'content-length': size, ...(packed ? { 'content-encoding': 'br' } : {}) })
    if (ask.method === 'HEAD') return answer.end()
    createReadStream(from).on('error', () => answer.destroy()).pipe(answer)
  }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const args = process.argv.slice(2)
  const told = (name, otherwise) => (args.includes(name) ? args[args.indexOf(name) + 1] : otherwise)
  const port = Number(told('--port', 8020)), host = told('--host', '127.0.0.1')
  createServer(handler(args[0])).listen(port, host, () => console.log(`http://${host}:${port}/`))
}
