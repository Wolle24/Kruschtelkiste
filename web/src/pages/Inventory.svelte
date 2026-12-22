<script lang="ts">
  import { amount, api, attempt, go, levels, parseQty, pathText, showQty, type Item, type ItemWithPlaces, type LocationDetail } from '../lib.svelte'

  let { id }: { id: number } = $props()
  type Row = { item: Item; before: number; text: string; checked: boolean }

  let place = $state<LocationDetail | null>(null)
  let rows = $state<Row[]>([])
  let query = $state('')
  let found = $state<ItemWithPlaces[]>([])
  let busy = $state(false)

  $effect(() => {
    attempt(async () => {
      const l = await api<LocationDetail>('GET', `/locations/${id}`)
      rows = l.contents.map((c) => ({ item: c, before: c.qty, text: showQty(c.qty), checked: false }))
      place = l
    })
  })

  $effect(() => {
    const q = query.trim()
    if (!q) {
      found = []
      return
    }
    let stale = false
    const timer = setTimeout(async () => {
      const all = await api<ItemWithPlaces[]>('GET', '/items?q=' + encodeURIComponent(q)).catch(() => [])
      if (!stale) found = all.filter((i) => !rows.some((r) => r.item.id === i.id)).slice(0, 6)
    }, 200)
    return () => {
      stale = true
      clearTimeout(timer)
    }
  })

  const after = (r: Row) => {
    const qty = parseQty(r.text)
    return qty === null ? '?' : amount(r.item, qty)
  }

  function add(item: Item) {
    rows.push({ item, before: 0, text: item.counting === 'rough' ? '2' : '1', checked: true })
    query = ''
  }

  const changes = $derived(rows.filter((r) => parseQty(r.text) !== r.before))
  const broken = $derived(rows.some((r) => parseQty(r.text) === null))
  const left = $derived(rows.filter((r) => !r.checked).length)

  async function save() {
    if (left && !confirm(`${left} Artikel sind noch nicht geprüft. Trotzdem speichern?`)) return
    busy = true
    // Only what was counted is sent, so a booking made meanwhile elsewhere stays untouched.
    const counts = rows.filter((r) => r.checked).map((r) => ({ item_id: r.item.id, qty: parseQty(r.text) }))
    await attempt(async () => {
      await api('POST', `/locations/${id}/inventory`, { counts })
      go(`/orte/${id}`, true)
    }, 'Inventar gespeichert')
    busy = false
  }
</script>

{#if place}
<div class="narrow">
  <p class="small quiet">{pathText(place.path)}</p>
  <h1>Inventar: {place.name}</h1>
  <p>Hake ab, was stimmt, oder trage die richtige Menge ein. Was fehlt, setzt du auf 0.</p>

  {#if rows.length}
    <ul class="list">
      {#each rows as r (r.item.id)}
        <li>
          <label class="check text"><input type="checkbox" bind:checked={r.checked} /> {r.item.name}</label>
          {#if r.item.counting === 'rough'}
            <select class="qty" aria-label="Füllstand von {r.item.name}" bind:value={r.text} onchange={() => (r.checked = true)}>
              {#each levels as l, n}<option value={String(n)}>{l}</option>{/each}
            </select>
          {:else}
            <input class="qty" inputmode="decimal" aria-label="Menge von {r.item.name}" aria-invalid={parseQty(r.text) === null}
              bind:value={r.text} oninput={() => (r.checked = true)} />
            <span class="small quiet unit">{r.item.unit}</span>
          {/if}
        </li>
      {/each}
    </ul>
  {:else}
    <p class="quiet">Laut Liste ist hier nichts. Füge hinzu, was du findest.</p>
  {/if}

  <label>Liegt noch etwas drin?
    <input type="search" bind:value={query} placeholder="Artikel suchen" />
  </label>
  {#if found.length}
    <ul class="list">
      {#each found as i (i.id)}<li><span class="text">{i.name}</span><button onclick={() => add(i)}>Hinzufügen</button></li>{/each}
    </ul>
  {:else if query.trim()}
    <p class="small quiet">Nichts gefunden. Neue Artikel legst du nach dem Speichern über „Etwas hineinlegen“ an.</p>
  {/if}

  <h2>Abweichungen</h2>
  {#if changes.length}
    <ul class="list">
      {#each changes as r (r.item.id)}
        <li><span class="text">{r.item.name}</span>{amount(r.item, r.before)} → {after(r)}</li>
      {/each}
    </ul>
  {:else}
    <p class="quiet">Keine.</p>
  {/if}
  <div class="bar">
    <button class="main" disabled={busy || broken || left === rows.length} onclick={save}>Inventar speichern</button>
    <a class="button" href="/orte/{id}">Abbrechen</a>
    {#if left}<span class="small quiet">{left} noch offen</span>{/if}
  </div>
</div>
{/if}

<style>
  label.check { margin: 0; font-weight: 400; }
  .unit { width: 3.5rem; }
  [aria-invalid='true'] { border-color: var(--bad); }
</style>
