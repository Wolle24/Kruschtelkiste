<script module lang="ts">
  // Paper and printer stay the same for a long time, so this device remembers them.
  const key = 'etiketten'
  type Saved = { format: string; dx: string; dy: string }

  function stored(): Saved {
    const fallback = { format: '', dx: '0', dy: '0' }
    try {
      return { ...fallback, ...JSON.parse(localStorage.getItem(key) ?? '{}') }
    } catch {
      return fallback
    }
  }
</script>

<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Checkbox } from '$lib/components/ui/checkbox'
  import { Input } from '$lib/components/ui/input'
  import * as Select from '$lib/components/ui/native-select'
  import ChevronDown from '@lucide/svelte/icons/chevron-down'
  import Printer from '@lucide/svelte/icons/printer'
  import Head from '../parts/Head.svelte'
  import Labelled from '../parts/Labelled.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Search from '../parts/Search.svelte'
  import Toggle from '../parts/Toggle.svelte'
  import { api, app, attempt, tree, type ItemWithPlaces } from '../lib.svelte'

  type Format = { id: string; name: string; sheet: number }

  let address = $state<string | null>(null)
  let formats = $state<Format[]>([])
  let editing = $state(false)
  let text = $state('')
  let saved = $state(stored())
  let skip = $state(0)
  let frame = $state(false)
  // How many labels each code gets; the order of selection is the order on the sheet.
  let copies = $state<Record<string, number | null>>(
    Object.fromEntries((new URLSearchParams(location.search).get('codes') ?? '').split(',').filter(Boolean).map((c) => [c, 1])),
  )
  let filter = $state('')
  // '' for everything, 'neu' for the newest items, 'auswahl' for what is chosen, or the id of a place.
  let list = $state(new URLSearchParams(location.search).get('liste') ?? '')
  let items = $state<ItemWithPlaces[]>([])

  attempt(async () => {
    const s = await api<{ address: string; formats: Format[] }>('GET', '/labels')
    formats = s.formats
    if (!formats.some((f) => f.id === saved.format)) saved.format = formats[0].id
    address = s.address
    text = s.address || location.origin
    editing = !s.address
  })
  attempt(async () => (items = await api('GET', '/items')))
  $effect(() => localStorage.setItem(key, JSON.stringify(saved)))

  async function saveAddress(e: Event) {
    e.preventDefault()
    await attempt(async () => {
      await api('PUT', '/labels', { address: text })
      address = (await api<{ address: string }>('GET', '/labels')).address
      text = address
      editing = false
    }, 'Adresse gespeichert')
  }

  const badCopies = $derived(Object.values(copies).some((n) => !Number.isInteger(n) || n! < 1 || n! > 480))
  const codes = $derived(badCopies ? [] : Object.entries(copies).flatMap(([code, n]) => Array<string>(n!).fill(code)))

  function pick(code: string, on: boolean) {
    if (on) copies[code] = 1
    else delete copies[code]
  }

  const format = $derived(formats.find((f) => f.id === saved.format))
  const has = (s: string) => s.toLowerCase().includes(filter.trim().toLowerCase())
  const all = $derived(tree(app.places ?? []))
  /** The chosen place and everything in it. */
  const within = $derived.by(() => {
    const ids = new Set([Number(list)])
    for (const { place } of all) if (place.parent_id !== null && ids.has(place.parent_id)) ids.add(place.id)
    return ids
  })
  const places = $derived(all.filter(({ path, place }) =>
    has(path + ' ' + place.code) && (list === '' || (list === 'auswahl' ? place.code in copies : within.has(place.id)))))
  const goods = $derived.by(() => {
    const found = items.filter((i) => has(i.name + ' ' + i.tags.join(' ') + ' ' + i.code))
    if (list === '') return found
    if (list === 'neu') return found.sort((a, b) => b.id - a.id).slice(0, 30)
    if (list === 'auswahl') return found.filter((i) => i.code in copies)
    return found.filter((i) => i.places.some((p) => within.has(p.location_id)))
  })

  function pickAll(codes: string[]) {
    const on = !codes.every((c) => c in copies)
    for (const c of codes) if (on !== c in copies) pick(c, on)
  }
  const shift = (v: string) => Number(v.trim().replace(',', '.') || 0)
  const badShift = $derived([saved.dx, saved.dy].some((v) => !(Math.abs(shift(v)) <= 10)))
  const tooMany = $derived(codes.length > 480)
  const sheets = $derived(format?.sheet ? Math.ceil((codes.length + skip) / format.sheet) : 0)

  const url = $derived(
    '/api/labels.pdf?' +
      new URLSearchParams({
        format: saved.format, codes: codes.join(','), skip: String(format?.sheet ? skip : 0),
        dx: String(shift(saved.dx)), dy: String(shift(saved.dy)), frame: frame ? '1' : '0',
      }),
  )
</script>

{#snippet row(code: string, name: string, stock = 0)}
  <Row>
    <Checkbox id="l{code}" class="size-5" checked={code in copies} onCheckedChange={(on) => pick(code, on)} />
    <label for="l{code}" class="min-w-0 flex-1 py-1.5 text-sm wrap-anywhere">{name}</label>
    {#if code in copies}
      {#if stock > 1 && stock <= 480 && copies[code] !== stock}
        <Button variant="secondary" size="sm" aria-label="{name}: ein Etikett für jedes der {stock} vorhandenen" onclick={() => (copies[code] = stock)}>alle {stock}</Button>
      {/if}
      <Input class="w-20 text-right" type="number" min="1" max="480" aria-label="Anzahl Etiketten für {name}" bind:value={copies[code]} />
    {/if}
  </Row>
{/snippet}

{#snippet heading(title: string, codes: string[])}
  <div class="mb-1 flex items-center justify-between px-1">
    <h3 class="quiet font-medium">{title}</h3>
    <Button variant="ghost" size="sm" aria-label={codes.every((c) => c in copies) ? `Alle ${title} abwählen` : `Alle ${title} auswählen`}
      onclick={() => pickAll(codes)}>{codes.every((c) => c in copies) ? 'Alle abwählen' : 'Alle auswählen'}</Button>
  </div>
{/snippet}

<Head title="Etiketten" />
{#if address !== null}
  <div class="grid items-start gap-8 @3xl:grid-cols-[minmax(0,5fr)_minmax(0,3fr)]">
    <div class="min-w-0">
      <h2 class="section-title">Was soll ein Etikett bekommen?</h2>
      <div class="grid gap-3 @lg:grid-cols-2">
        <Select.Root class="w-full" aria-label="Liste" bind:value={list}>
          <Select.Option value="">Alle Orte und Artikel</Select.Option>
          <Select.Option value="neu">Zuletzt angelegte Artikel</Select.Option>
          <Select.Option value="auswahl">Nur ausgewählte</Select.Option>
          <Select.OptGroup label="Ort mit Inhalt">
            {#each all as p (p.place.id)}<Select.Option value={String(p.place.id)}>{p.path}</Select.Option>{/each}
          </Select.OptGroup>
        </Select.Root>
        <Search bind:value={filter} label="Auswahl filtern" placeholder="Filtern" />
      </div>
      <div class="my-3 flex min-h-8 items-center justify-between px-1">
        <span class="quiet">{Object.keys(copies).length} ausgewählt</span>
        {#if Object.keys(copies).length}<Button variant="ghost" size="sm" onclick={() => (copies = {})}>Auswahl aufheben</Button>{/if}
      </div>
      <!-- Limited height keeps the print settings within reach below long lists. -->
      {#if places.length}
        {@render heading('Orte', places.map((p) => p.place.code))}
        <Rows class="mb-5 max-h-96 overflow-y-auto">{#each places as p (p.place.id)}{@render row(p.place.code, p.path)}{/each}</Rows>
      {/if}
      {#if goods.length}
        {@render heading('Artikel', goods.map((i) => i.code))}
        <Rows class="max-h-96 overflow-y-auto">
          {#each goods as i (i.id)}{@render row(i.code, i.name, i.counting === 'exact' && Number.isInteger(i.total) ? i.total : 0)}{/each}
        </Rows>
      {/if}
    </div>

    <aside class="min-w-0">
      <h2 class="section-title">Drucken</h2>
      <div class="panel grid gap-5 p-5">
        {#if editing}
          <form onsubmit={saveAddress} class="grid gap-4">
            <Labelled label="Adresse in den QR-Codes"
              hint="Trage hier die Adresse ein, unter der du die Kruschtelkiste auch unterwegs öffnest. Sie steht fest in jedem Etikett. Änderst du sie später, führen alte Etiketten weiter zur alten Adresse.">
              {#snippet children(id)}<Input {id} bind:value={text} type="url" required placeholder="https://lager.example.de" />{/snippet}
            </Labelled>
            <div class="flex flex-wrap gap-2">
              <Button type="submit">Adresse speichern</Button>
              {#if address}<Button variant="secondary" onclick={() => { text = address!; editing = false }}>Abbrechen</Button>{/if}
            </div>
          </form>
        {:else}
          <div class="flex flex-wrap items-center justify-between gap-2">
            <div class="min-w-0"><div class="quiet">QR-Codes führen zu</div><div class="text-sm font-medium wrap-anywhere">{address}</div></div>
            <Button variant="secondary" size="sm" onclick={() => (editing = true)}>Adresse ändern</Button>
          </div>
        {/if}

        <Labelled label="Etiketten">
          {#snippet children(id)}
            <Select.Root {id} class="w-full" bind:value={saved.format}>{#each formats as f}<Select.Option value={f.id}>{f.name}</Select.Option>{/each}</Select.Root>
          {/snippet}
        </Labelled>

        {#if format?.sheet}
          <fieldset>
            <legend class="mb-3 text-sm font-medium">Erstes freies Etikett auf dem Bogen</legend>
            <div class="grid max-w-64 grid-cols-3 gap-1 rounded-xl bg-muted p-2.5">
              {#each { length: format.sheet } as _, n}
                <button type="button" aria-label="Etikett {n + 1}" aria-pressed={n === skip} onclick={() => (skip = n)}
                  class={['h-8 rounded-md text-xs tabular-nums outline-offset-1 aria-pressed:outline-2 aria-pressed:outline-foreground',
                    n < skip ? 'text-muted-foreground opacity-50' : n < skip + codes.length ? 'bg-primary text-primary-foreground' : 'bg-card text-muted-foreground']}>{n + 1}</button>
              {/each}
            </div>
          </fieldset>
          <Toggle bind:checked={frame} label="Rahmen mitdrucken" hint="Zum Testen auf normalem Papier" />
        {/if}
        <details class="group" open={shift(saved.dx) !== 0 || shift(saved.dy) !== 0}>
          <summary class="flex list-none items-center gap-1 text-sm font-medium [&::-webkit-details-marker]:hidden">
            Der Druck sitzt nicht genau <ChevronDown class="size-4 transition-transform group-open:rotate-180" />
          </summary>
          <div class="mt-4 grid grid-cols-2 gap-4">
            <Labelled label="Nach rechts (mm)">{#snippet children(id)}<Input {id} bind:value={saved.dx} />{/snippet}</Labelled>
            <Labelled label="Nach unten (mm)">{#snippet children(id)}<Input {id} bind:value={saved.dy} />{/snippet}</Labelled>
          </div>
          <p class="quiet mt-3">Mit Minus verschiebst du nach links oder oben.</p>
          {#if badShift}<p class="mt-2 text-sm text-destructive">Bitte Zahlen zwischen −10 und 10 eingeben.</p>{/if}
        </details>

        {#if badCopies}<p class="text-sm text-destructive">Bitte bei jeder Auswahl eine Anzahl ab 1 eintragen.</p>{/if}
        {#if tooMany}<p class="text-sm text-destructive">Bitte höchstens 480 Etiketten auf einmal drucken.</p>{/if}
        <div class="flex flex-wrap items-center gap-3">
          {#if codes.length && !tooMany && !badShift && !editing}
            <Button size="lg" href={url} target="_blank"><Printer /> PDF öffnen</Button>
            <span class="quiet">{codes.length} {codes.length === 1 ? 'Etikett' : 'Etiketten'}{#if sheets}, {sheets} {sheets === 1 ? 'Bogen' : 'Bögen'}{/if}</span>
          {:else}
            <Button size="lg" disabled><Printer /> PDF öffnen</Button>
          {/if}
        </div>
        <p class="quiet">Drucke in Originalgröße, also mit 100 % und ohne „An Seite anpassen“. Auf iPhone und iPad findest du „Drucken“ im Teilen-Menü.</p>
      </div>
    </aside>
  </div>
{/if}
