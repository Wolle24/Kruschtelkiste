<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import { Textarea } from '$lib/components/ui/textarea'
  import Printer from '@lucide/svelte/icons/printer'
  import Amount from '../parts/Amount.svelte'
  import Head from '../parts/Head.svelte'
  import Labelled from '../parts/Labelled.svelte'
  import LevelSelect from '../parts/LevelSelect.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import TagInput from '../parts/TagInput.svelte'
  import Toggle from '../parts/Toggle.svelte'
  import { api, ask, attempt, go, parseQty, pathText, say, showQty, shrink, type ItemDetail, type ItemWithPlaces } from '../lib.svelte'
  import PhotoPick from '../parts/PhotoPick.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'

  let { id }: { id?: number } = $props()
  let name = $state('')
  let notes = $state('')
  let barcodes = $state('')
  // Put away by scanning or with a photo only, so the name is still open.
  let unnamed = $state(false)
  let picture = $state('')
  let tags = $state('')
  let unit = $state('Stück')
  let rough = $state(false)
  const counting = $derived(rough ? 'rough' : 'exact')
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
      name = i.unnamed ? '' : i.name
      unnamed = i.unnamed
      picture = i.photo
      barcodes = i.barcodes.join(', ')
      notes = i.notes
      tags = i.tags.join(', ')
      unit = i.unit
      before = i.counting
      rough = i.counting === 'rough'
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
    if (id && counting !== before && !(await ask({ title: 'Zählweise ändern?', text: 'Das setzt die Mengen zurück.', action: 'Ändern' }))) return
    busy = true
    await attempt(async () => {
      const body = {
        name, notes, unit, counting, tags: tags.split(','), barcodes: barcodes.split(','), min_qty: reorder ? (minQty ?? 1) : null,
        ...(!id && place ? { location_id: place, qty: amountIn() } : {}),
      }
      // Shrink first: a broken picture should not leave a half-finished item behind.
      const shrunk = photo ? await shrink(photo) : null
      if (id) await api('PUT', `/items/${id}`, body)
      const target = id ?? (await api<{ id: number }>('POST', '/items', body)).id
      say('Gespeichert')
      // The item is saved by now, so a failed photo must not keep the form open for a second try.
      if (shrunk) await attempt(() => api('PUT', `/items/${target}/photo`, shrunk))
      // The second button goes on to the label; the item is saved either way.
      if (print) {
        const { code } = await api<{ code: string }>('GET', `/items/${target}`)
        return go('/etiketten?codes=' + code, true)
      }
      if (unnamed) return go('/benennen', true)
      go(!id && place ? `/orte/${place}` : `/artikel/${target}`, true)
    })
    busy = false
  }
</script>

<Head title={unnamed ? 'Artikel benennen' : id ? 'Artikel bearbeiten' : place ? 'Etwas hineinlegen' : 'Artikel anlegen'} />
{#if ready}
  <form class="grid max-w-2xl gap-6" onsubmit={save}>
    <div class="panel grid gap-5 p-5">
      {#if unnamed && picture}<img class="max-h-72 w-full rounded-2xl object-contain" src="/api/photos/{picture}" alt="Foto des Artikels" />{/if}
      <Labelled label="Name">
        {#snippet children(id)}<Input {id} bind:value={name} required maxlength={200} placeholder="z. B. Bremsbeläge" autocomplete="off" />{/snippet}
      </Labelled>
      {#if similar.length}
        <div>
          <p class="quiet mb-2">Gibt es schon. Meinst du einen davon?</p>
          <Rows>
            {#each similar as s (s.id)}
              <Row>
                <div class="min-w-0 flex-1">
                  <a class="font-medium wrap-anywhere hover:underline" href="/artikel/{s.id}">{s.name}</a>
                  <div class="quiet">{s.places[0] ? pathText(s.places[0].path) : 'Liegt gerade nirgends'}</div>
                </div>
                {#if place}<Button variant="secondary" size="sm" disabled={busy} onclick={() => putInto(s)}>Einlagern</Button>{/if}
              </Row>
            {/each}
          </Rows>
        </div>
      {/if}
      {#if !id}
        <PlaceSelect bind:value={place} label="Ort" empty="Noch keiner" />
        {#if place && !rough}
          <Amount label="Menge" bind:value={qty} />
        {:else if place}
          <LevelSelect bind:value={level} />
        {/if}
        <div>
          <div class="mb-3 text-sm font-medium">Foto</div>
          {#if preview}<img class="mb-3 max-h-72 w-full rounded-2xl object-cover" src={preview} alt="Gewähltes Foto" />{/if}
          <div class="flex flex-wrap gap-2">
            <PhotoPick picked={(file) => (photo = file)} {busy} />
            {#if photo}<Button variant="ghost" size="sm" onclick={() => (photo = null)}>Entfernen</Button>{/if}
          </div>
        </div>
      {/if}
    </div>

    <div class="panel grid gap-5 p-5">
      <Toggle bind:checked={reorder} label="Erinnern, wenn es knapp wird" />
      {#if reorder && !rough}
        <Amount label="Nachbestellen ab" hint="Kommt auf die Liste, sobald insgesamt nur noch so viel da ist." bind:value={min} />
      {/if}
      <Toggle bind:checked={rough} label="Nur grob zählen" hint="Voll, wenig oder leer statt einer Zahl" />
      {#if !rough}
        <Labelled label="Einheit">{#snippet children(id)}<Input {id} bind:value={unit} list="units" />{/snippet}</Labelled>
        <datalist id="units"><option>Stück</option><option>Paar</option><option>m</option><option>Packung</option><option>ml</option></datalist>
      {/if}
    </div>

    <div class="panel grid gap-5 p-5">
      <TagInput bind:value={tags} />
      <Labelled label="Barcode" hint="Mehrere mit Komma trennen">{#snippet children(id)}<Input {id} bind:value={barcodes} inputmode="numeric" autocomplete="off" />{/snippet}</Labelled>
      <Labelled label="Notiz">{#snippet children(id)}<Textarea {id} rows={3} bind:value={notes} />{/snippet}</Labelled>
    </div>
    <div class="flex flex-wrap gap-2">
      <Button type="submit" size="lg" disabled={busy}>Speichern</Button>
      {#if !id}<Button type="submit" size="lg" variant="secondary" value="print" disabled={busy}><Printer /> Speichern und Etikett drucken</Button>{/if}
    </div>
  </form>
{/if}
