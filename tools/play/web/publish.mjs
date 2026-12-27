// node publish.mjs PAGE PLACE [--keep 3]: lays a finished page (pack.mjs) where a server hands it out, beside the ones before.
//
//   PLACE/index.html            says which version counts now, and is written last
//   PLACE/v-1a2b3c4d/           the game: everything of the page but its parts
//   PLACE/parts-5e6f7a8b/       what comes while somebody plays
//
// A folder is named after what is in it and never changes. So who has a page open goes on with its own parts while a newer version is laid beside it, and who comes again fetches only the
// folder that is new. serve.mjs tells a browser that it need not ask for these files a second time. Versions older than the last few are taken away; what else lies in PLACE is left alone.
import { constants, cpSync, existsSync, mkdirSync, readdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs'
import { createHash } from 'node:crypto'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import { brotliCompressSync } from 'node:zlib'

export const VERSION = /^(?:v|parts)-[0-9a-f]{12}$/

function mark(folder, names) {
  const all = createHash('sha256')
  for (const name of names) all.update(name + '\0').update(createHash('sha256').update(readFileSync(join(folder, name))).digest())
  return all.digest('hex').slice(0, 12)
}

const files = (folder) => readdirSync(folder, { recursive: true, withFileTypes: true }).filter((f) => f.isFile()).map((f) => join(f.parentPath, f.name).slice(folder.length + 1)).sort()

export function publish(page, place, keep = 3) {
  const all = files(page), parts = all.filter((f) => f.startsWith('parts/')), rest = all.filter((f) => !f.startsWith('parts/') && !f.startsWith('index.html'))
  const html = readFileSync(join(page, 'index.html'), 'utf8')
  if (html.split('<head>').length !== 2) throw new Error('index.html: no head, or two')
  const now = { page: 'v-' + mark(page, rest), parts: parts.length ? 'parts-' + mark(page, parts) : null }
  mkdirSync(place, { recursive: true })
  const lay = (name, list, from) => {
    if (existsSync(join(place, name))) return false
    // Under another name until it is whole.
    const half = join(place, '.half-' + name)
    rmSync(half, { recursive: true, force: true })
    for (const f of list) cpSync(join(page, f), join(half, f.slice(from)), { mode: constants.COPYFILE_FICLONE, preserveTimestamps: true })
    renameSync(half, join(place, name))
    return true
  }
  const fresh = [lay(now.page, rest, 0), now.parts ? lay(now.parts, parts, 6) : false]
  const book = join(place, 'versions.json')
  const before = existsSync(book) ? JSON.parse(readFileSync(book, 'utf8')) : []
  const versions = [now, ...before.filter((v) => v.page !== now.page || v.parts !== now.parts)].slice(0, keep)
  const words = html.replace('<head>', `<head>\n<base href="${now.page}/">${now.parts ? `\n<script>window.atumParts = '../${now.parts}/'</script>` : ''}`)
  for (const [name, bytes] of [['versions.json', JSON.stringify(versions, null, 1)], ['index.html.br', brotliCompressSync(words)], ['index.html', words]]) {
    writeFileSync(join(place, '.half-' + name), bytes)
    renameSync(join(place, '.half-' + name), join(place, name))
  }
  const wanted = new Set(versions.flatMap((v) => [v.page, v.parts]))
  const gone = readdirSync(place).filter((name) => VERSION.test(name) && !wanted.has(name))
  for (const name of gone) rmSync(join(place, name), { recursive: true })
  return { now, fresh, gone }
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const args = process.argv.slice(2), at = args.indexOf('--keep')
  const { now, fresh, gone } = publish(args[0].replace(/\/$/, ''), args[1], at < 0 ? 3 : Number(args[at + 1]))
  console.log(`${now.page}${fresh[0] ? ' is new' : ''}, ${now.parts ?? 'no parts'}${fresh[1] ? ' are new' : ''}${gone.length ? `; taken away: ${gone.join(' ')}` : ''}`)
}
