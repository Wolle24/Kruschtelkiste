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
  const places = $derived(tree(app.places ?? []).filter((p) => has(p.path + ' ' + p.place.code)))
  const goods = $derived(items.filter((i) => has(i.name + ' ' + i.tags.join(' ') + ' ' + i.code)))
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
  <li>
    <label class="check text"><input type="checkbox" checked={code in copies} onchange={(e) => pick(code, e.currentTarget.checked)} /> {name}</label>
    {#if code in copies}
      {#if stock > 1 && stock <= 480 && copies[code] !== stock}
        <button aria-label="{name}: ein Etikett für jedes der {stock} vorhandenen" onclick={() => (copies[code] = stock)}>alle {stock}</button>
      {/if}
      <input class="count" type="number" min="1" max="480" aria-label="Anzahl Etiketten für {name}" bind:value={copies[code]} />
    {/if}
  </li>
{/snippet}

<h1>Etiketten</h1>
{#if address !== null}
  <div class="cols">
    <div>
      <h2>Was soll ein Etikett bekommen?</h2>
      <input type="search" aria-label="Auswahl filtern" placeholder="Filtern" bind:value={filter} />
      <div class="bar">
        <span>{Object.keys(copies).length} ausgewählt</span>
        {#if Object.keys(copies).length}<button class="right" onclick={() => (copies = {})}>Auswahl aufheben</button>{/if}
      </div>
      {#if places.length}
        <h3>Orte</h3>
        <ul class="list pick">
          {#each places as p (p.place.id)}
            {@render row(p.place.code, p.path)}
          {/each}
        </ul>
      {/if}
      {#if goods.length}
        <h3>Artikel</h3>
        <ul class="list pick">
          {#each goods as i (i.id)}
            {@render row(i.code, i.name, i.counting === 'exact' && Number.isInteger(i.total) ? i.total : 0)}
          {/each}
        </ul>
      {/if}
    </div>

    <aside>
      <h2>Drucken</h2>
      {#if editing}
        <form onsubmit={saveAddress}>
          <label>Adresse in den QR-Codes
            <input bind:value={text} type="url" required placeholder="https://lager.example.de" /></label>
          <p class="small quiet">Trage hier die Adresse ein, unter der du die Kruschtelkiste auch unterwegs öffnest. Sie steht fest in jedem Etikett. Änderst du sie später, führen alte Etiketten weiter zur alten Adresse.</p>
          <div class="bar">
            <button class="main">Adresse speichern</button>
            {#if address}<button type="button" onclick={() => { text = address!; editing = false }}>Abbrechen</button>{/if}
          </div>
        </form>
      {:else}
        <p class="small">QR-Codes führen zu <strong class="address">{address}</strong></p>
        <button onclick={() => (editing = true)}>Adresse ändern</button>
      {/if}

      <label>Etiketten
        <select bind:value={saved.format}>{#each formats as f}<option value={f.id}>{f.name}</option>{/each}</select>
      </label>

      {#if format?.sheet}
        <fieldset>
          <legend>Erstes freies Etikett auf dem Bogen</legend>
          <div class="sheet">
            {#each { length: format.sheet } as _, n}
              <button type="button" aria-label="Etikett {n + 1}" aria-pressed={n === skip}
                class={{ used: n < skip, print: n >= skip && n < skip + codes.length }} onclick={() => (skip = n)}>{n + 1}</button>
            {/each}
          </div>
        </fieldset>
        <label class="check"><input type="checkbox" bind:checked={frame} /> Rahmen mitdrucken, zum Testen auf normalem Papier</label>
      {/if}
      <details open={shift(saved.dx) !== 0 || shift(saved.dy) !== 0}>
        <summary>Der Druck sitzt nicht genau</summary>
        <div class="shift">
          <label>Nach rechts (mm) <input bind:value={saved.dx} /></label>
          <label>Nach unten (mm) <input bind:value={saved.dy} /></label>
        </div>
        <p class="small quiet">Mit Minus verschiebst du nach links oder oben.</p>
        {#if badShift}<p class="small bad">Bitte Zahlen zwischen −10 und 10 eingeben.</p>{/if}
      </details>

      {#if badCopies}<p class="bad">Bitte bei jeder Auswahl eine Anzahl ab 1 eintragen.</p>{/if}
      {#if tooMany}<p class="bad">Bitte höchstens 480 Etiketten auf einmal drucken.</p>{/if}
      <div class="bar">
        {#if codes.length && !tooMany && !badShift && !editing}
          <a class="button main" href={url} target="_blank">PDF öffnen</a>
          <span class="small quiet">{codes.length} {codes.length === 1 ? 'Etikett' : 'Etiketten'}{#if sheets}, {sheets} {sheets === 1 ? 'Bogen' : 'Bögen'}{/if}</span>
        {:else}
          <button class="main" disabled>PDF öffnen</button>
        {/if}
      </div>
      <p class="small quiet">Drucke in Originalgröße, also mit 100 % und ohne „An Seite anpassen“. Auf iPhone und iPad findest du „Drucken“ im Teilen-Menü.</p>
    </aside>
  </div>
{/if}

<style>
  h3 { font-size: 1rem; margin: 1.25rem 0 .25rem; }
  label.check { margin: 0; font-weight: 400; }
  label.check input { flex: none; }
  /* Keeps the print settings within reach below long lists. */
  .pick { max-height: 24rem; overflow-y: auto; }
  .count { width: 4.75rem; margin: 0; text-align: right; }
  .address { overflow-wrap: anywhere; }
  .bad { color: var(--bad); }
  fieldset { border: 0; padding: 0; margin: 1rem 0; }
  legend { padding: 0; font-weight: 600; margin-bottom: .4rem; }
  .sheet { display: grid; grid-template-columns: repeat(3, 1fr); gap: 3px; max-width: 16rem; padding: .6rem; background: var(--card); border: 1px solid var(--line); }
  .sheet button { min-height: 2rem; padding: 0; border-radius: .2rem; font-size: .8rem; color: var(--quiet); }
  .sheet .used { opacity: .35; }
  .sheet .print { background: var(--main); border-color: var(--main); color: var(--on-main); }
  .sheet [aria-pressed='true'] { outline: 2px solid var(--ink); outline-offset: 1px; }
  .shift { display: grid; grid-template-columns: 1fr 1fr; gap: 1rem; }
  summary { cursor: pointer; padding: .75rem 0; font-weight: 600; }
</style>
