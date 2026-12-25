import { toast } from 'svelte-sonner'

export type Ref = { id: number; name: string }
export type Location = {
  id: number; parent_id: number | null; name: string; notes: string; code: string; photo: string; items: number
}
export type Item = {
  id: number; name: string; notes: string; tags: string[]; unit: string; counting: 'exact' | 'rough'
  min_qty: number | null; code: string; photo: string; total: number; low: boolean
  barcodes: string[]; unnamed: boolean
}
export type Content = Item & { qty: number }
export type Place = { location_id: number; path: Ref[]; qty: number }
export type ItemWithPlaces = Item & { places: Place[] }
export type Movement = {
  id: number; at: string; user: string; location: Ref | null; kind: string; delta: number; qty_after: number; undone: boolean
}
export type ItemDetail = ItemWithPlaces & { movements: Movement[] }
export type LocationDetail = Location & { path: Ref[]; children: Location[]; contents: Content[] }
export type Recent = Movement & { item: Item }
/** One piece booked by scanning. `lookup` says how the search for a new barcode ended. */
export type Scan = {
  item: ItemWithPlaces; path: Ref[]; qty: number; movement: number | null; created: boolean; lookup: '' | 'found' | 'missing' | 'failed'
}
export type Dashboard = { items: number; unnamed: number; reorder: ItemWithPlaces[]; movements: Recent[] }
export type User = { id: number; name: string }

export const app = $state({
  path: location.pathname,
  user: null as User | null,
  // All places, shared by the tree, the search and the forms; null until loaded.
  places: null as Location[] | null,
  setup: false,
  question: null as Question | null,
})

export function go(path: string, replace = false) {
  history[replace ? 'replaceState' : 'pushState'](null, '', path)
  app.path = location.pathname
  scrollTo(0, 0)
}

export const say = (message: string, problem = false) =>
  void (problem ? toast.error(message, { duration: 6000 }) : toast.success(message, { duration: 2500 }))

/** Asks before something that cannot be taken back. */
export type Question = { title: string; text?: string; action: string; danger?: boolean; answer: (yes: boolean) => void }
export const ask = (question: Omit<Question, 'answer'>) =>
  new Promise<boolean>((answer) => (app.question = { ...question, answer }))

export async function api<T = void>(method: string, path: string, body?: unknown): Promise<T> {
  let res: Response
  try {
    res = await fetch('/api' + path, {
      method,
      body: body === undefined || body instanceof Blob ? (body as Blob | undefined) : JSON.stringify(body),
    })
  } catch {
    throw new Error('Der Server ist nicht erreichbar.')
  }
  const data = res.headers.get('Content-Type')?.startsWith('application/json') ? await res.json() : null
  if (res.ok) return data as T
  if (res.status === 401 && path !== '/login') app.user = null
  throw new Error(data?.error ?? `Der Server antwortet mit Fehler ${res.status}.`)
}

/** Runs an action and shows its error, if any. Returns whether it worked. */
export async function attempt(action: () => Promise<unknown>, done = ''): Promise<boolean> {
  try {
    await action()
    if (done) say(done)
    return true
  } catch (e) {
    say((e as Error).message, true)
    return false
  }
}

export const loadPlaces = async () => { app.places = await api<Location[]>('GET', '/locations') }

export const kinds: Record<string, string> = {
  add: 'Eingelagert', take: 'Entnommen', correct: 'Korrigiert', inventory: 'Inventar', move: 'Umgelagert', undo: 'Rückgängig',
}

const date = new Intl.DateTimeFormat('de-DE', { dateStyle: 'short', timeStyle: 'short' })
export const when = (m: Movement) => date.format(new Date(m.at))

export const change = (item: Item, m: Movement) =>
  item.counting === 'rough'
    ? `jetzt ${levels[m.qty_after] ?? '–'}`
    : `${m.delta > 0 ? '+' : '−'}${amount(item, Math.abs(m.delta))}`

export const levels = ['leer', 'wenig', 'voll']

const number = new Intl.NumberFormat('de-DE', { maximumFractionDigits: 3 })

export function amount(item: Pick<Item, 'counting' | 'unit'>, qty: number): string {
  return item.counting === 'rough' ? levels[qty] : `${number.format(qty)} ${item.unit}`
}

/** The search and the tags in the address, so both survive going to an item and back. */
export function readFilter() {
  const p = new URLSearchParams(location.search)
  return { query: p.get('q') ?? '', tags: (p.get('tags') ?? '').split(',').filter(Boolean), stocked: p.has('stocked') }
}

export function filterQuery(query: string, tags: string[], stocked = false) {
  const p = new URLSearchParams()
  if (query) p.set('q', query)
  if (tags.length) p.set('tags', tags.join(','))
  if (stocked) p.set('stocked', '1')
  return p.size ? '?' + p : ''
}

/** Finds the short code in a scanned label (`https://…/o/7K3MQ`) or in typed text. */
export function shortCode(text: string): string | null {
  const code = (text.match(/^https?:\/\/[^/]+\/o\/([A-Za-z0-9]+)\/?$/i)?.[1] ?? text).toUpperCase()
  return /^[2-9A-HJ-KM-NP-TV-Z]{5}$/.test(code) ? code : null
}

/** Reads a quantity the way people type it here, with a comma or a point. */
export function parseQty(text: string): number | null {
  const clean = text.trim().replace(',', '.')
  return /^\d+(\.\d+)?$/.test(clean) ? Number(clean) : null
}

export const showQty = (qty: number) => String(qty).replace('.', ',')

export type Tag = { name: string; count: number }

export const pathText = (path: Ref[]) => path.map((p) => p.name).join(' → ')

/** Lists all places in tree order, with their depth and full path. */
export function tree(all: Location[]) {
  const byParent = Map.groupBy(all, (l) => l.parent_id)
  const out: { place: Location; depth: number; path: string }[] = []
  const walk = (parent: number | null, depth: number, prefix: string) => {
    for (const place of byParent.get(parent) ?? []) {
      const path = prefix + place.name
      out.push({ place, depth, path })
      walk(place.id, depth + 1, path + ' → ')
    }
  }
  walk(null, 0, '')
  return out
}

/** Scales a photo down before upload; phones otherwise send several megabytes. */
export async function shrink(file: File): Promise<Blob> {
  const url = URL.createObjectURL(file)
  try {
    const img = new Image()
    img.src = url
    await img.decode().catch(() => {
      throw new Error('Dieses Bild lässt sich nicht öffnen.')
    })
    const scale = Math.min(1, 1600 / Math.max(img.naturalWidth, img.naturalHeight))
    const canvas = document.createElement('canvas')
    canvas.width = Math.round(img.naturalWidth * scale)
    canvas.height = Math.round(img.naturalHeight * scale)
    canvas.getContext('2d')!.drawImage(img, 0, 0, canvas.width, canvas.height)
    return await new Promise((ok, no) =>
      canvas.toBlob((b) => (b ? ok(b) : no(new Error('Das Foto konnte nicht verkleinert werden.'))), 'image/jpeg', 0.85))
  } finally {
    URL.revokeObjectURL(url)
  }
}
