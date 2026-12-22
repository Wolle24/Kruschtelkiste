<script lang="ts">
  import { api, attempt, go, levels, parseQty, pathText, say, showQty, shrink, type ItemDetail, type ItemWithPlaces } from '../lib.svelte'
  import PhotoPick from '../parts/PhotoPick.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'

  let { id }: { id?: number } = $props()
  let name = $state('')
  let notes = $state('')
  let tags = $state('')
  let unit = $state('Stück')
  let counting = $state<'exact' | 'rough'>('exact')
  let before = $state<'exact' | 'rough'>('exact')
  let reorder = $state(false)
  let min = $state('1')
  let place = $state<number | null>(Number(new URLSearchParams(location.search).get('ort')) || null)
  let qty = $state('1')
  let level = $state(2)
  let photo = $state<File | null>(null)
  const preview = $derived(photo && URL.createObjectURL(photo))
  $effect(() => {
    const old = preview
    return () => { if (old) URL.revokeObjectURL(old) }
  })
  // svelte-ignore state_referenced_locally
  let ready = $state(!id)
  let busy = $state(false)
  let similar = $state<ItemWithPlaces[]>([])

  $effect(() => {
    if (id) attempt(async () => {
      const i = await api<ItemDetail>('GET', `/items/${id}`)
      name = i.name
      notes = i.notes
      tags = i.tags.join(', ')
      unit = i.unit
      counting = before = i.counting
      reorder = i.min_qty !== null
      min = showQty(i.min_qty ?? 1)
      ready = true
    })
  })

  // Offers items that already exist, so the same thing is not entered twice.
  $effect(() => {
    const q = name.trim()
    if (id || q.length < 3) {
      similar = []
      return
    }
    let stale = false
    const timer = setTimeout(async () => {
      const found = await api<ItemWithPlaces[]>('GET', '/items?q=' + encodeURIComponent(q)).catch(() => [])
      if (!stale) similar = found.slice(0, 5)
    }, 250)
    return () => {
      stale = true
      clearTimeout(timer)
    }
  })

  const amountIn = () => (counting === 'rough' ? level : parseQty(qty))

  async function putInto(item: ItemWithPlaces) {
    // An existing item can be counted differently from what the form shows.
    const there = item.places.find((p) => p.location_id === place)?.qty ?? 0
    const count = item.counting === 'rough' ? 2 : counting === 'exact' ? parseQty(qty) : 1
    if (!place || count === null) return say('Bitte Ort und Menge angeben.', true)
    busy = true
    await attempt(async () => {
      await api('POST', `/items/${item.id}/stock`, { location_id: place, qty: item.counting === 'rough' ? count : there + count })
      go(`/orte/${place}`, true)
    }, `${item.name} eingelagert`)
    busy = false
  }

  async function save(e: SubmitEvent) {
    e.preventDefault()
    const print = (e.submitter as HTMLButtonElement | null)?.value === 'print'
    const minQty = parseQty(min)
    if (reorder && counting === 'exact' && minQty === null) return say('Der Mindestbestand ist keine Zahl.', true)
    if (!id && place && amountIn() === null) return say('Die Menge ist keine Zahl.', true)
    if (id && counting !== before && !confirm('Die Zählweise zu ändern setzt die Mengen zurück. Fortfahren?')) return
    busy = true
    await attempt(async () => {
      const body = {
        name, notes, unit, counting, tags: tags.split(','), min_qty: reorder ? (minQty ?? 1) : null,
        ...(!id && place ? { location_id: place, qty: amountIn() } : {}),
      }
      // Shrink first: a broken picture should not leave a half-finished item behind.
      const picture = photo ? await shrink(photo) : null
      if (id) await api('PUT', `/items/${id}`, body)
      const target = id ?? (await api<{ id: number }>('POST', '/items', body)).id
      say('Gespeichert')
      // The item is saved by now, so a failed photo must not keep the form open for a second try.
      if (picture) await attempt(() => api('PUT', `/items/${target}/photo`, picture))
      // The second button goes on to the label; the item is saved either way.
      if (print) {
        const { code } = await api<{ code: string }>('GET', `/items/${target}`)
        return go('/etiketten?codes=' + code, true)
      }
      go(!id && place ? `/orte/${place}` : `/artikel/${target}`, true)
    })
    busy = false
  }
</script>

<h1>{id ? 'Artikel bearbeiten' : place ? 'Etwas hineinlegen' : 'Artikel anlegen'}</h1>
{#if ready}
  <form class="narrow" onsubmit={save}>
    <label>Name <input bind:value={name} required maxlength="200" placeholder="z. B. Bremsbeläge" autocomplete="off" /></label>
    {#if similar.length}
      <p class="small quiet">Gibt es schon. Meinst du einen davon?</p>
      <ul class="list">
        {#each similar as s (s.id)}
          <li>
            <a class="text" href="/artikel/{s.id}"><strong>{s.name}</strong>
              <span class="small quiet">{s.places[0] ? pathText(s.places[0].path) : 'Liegt gerade nirgends'}</span></a>
            {#if place}<button type="button" disabled={busy} onclick={() => putInto(s)}>Einlagern</button>{/if}
          </li>
        {/each}
      </ul>
    {/if}

    {#if !id}
      <PlaceSelect bind:value={place} label="Ort" empty="Noch keiner" />
      {#if place && counting === 'exact'}
        <label>Menge <input bind:value={qty} inputmode="decimal" required /></label>
      {:else if place}
        <label>Füllstand
          <select bind:value={level}>{#each levels as l, n}{#if n}<option value={n}>{l}</option>{/if}{/each}</select>
        </label>
      {/if}
      <strong>Foto</strong>
      {#if preview}<img class="photo" src={preview} alt="Gewähltes Foto" />{/if}
      <div class="bar">
        <PhotoPick picked={(file) => (photo = file)} {busy} />
        {#if photo}<button type="button" onclick={() => (photo = null)}>Entfernen</button>{/if}
      </div>
    {/if}

    <label class="check"><input type="checkbox" bind:checked={reorder} /> Erinnern, wenn es knapp wird</label>
    {#if reorder && counting === 'exact'}
      <label>Nachbestellen ab <input bind:value={min} inputmode="decimal" required />
        <span class="hint small quiet">Kommt auf die Liste, sobald insgesamt nur noch so viel da ist.</span></label>
    {/if}
    <label class="check"><input type="checkbox" checked={counting === 'rough'} onchange={(e) => (counting = e.currentTarget.checked ? 'rough' : 'exact')} />
      Nur grob zählen: voll, wenig, leer</label>
    {#if counting === 'exact'}
      <label>Einheit <input bind:value={unit} list="units" /></label>
      <datalist id="units"><option>Stück</option><option>Paar</option><option>m</option><option>Packung</option><option>ml</option></datalist>
    {/if}
    <label>Schlagwörter <input bind:value={tags} placeholder="Bike, Elektronik" autocapitalize="none" />
      <span class="hint small quiet">Mit Komma trennen</span></label>
    <label>Notiz <textarea rows="3" bind:value={notes}></textarea></label>
    <div class="bar">
      <button class="main" disabled={busy}>Speichern</button>
      {#if !id}<button value="print" disabled={busy}>Speichern und Etikett drucken</button>{/if}
    </div>
  </form>
{/if}
