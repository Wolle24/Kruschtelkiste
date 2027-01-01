<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import * as InputGroup from '$lib/components/ui/input-group'
  import PackageMinus from '@lucide/svelte/icons/package-minus'
  import PackagePlus from '@lucide/svelte/icons/package-plus'
  import ScanBarcode from '@lucide/svelte/icons/scan-barcode'
  import Undo2 from '@lucide/svelte/icons/undo-2'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import PhotoPick from '../parts/PhotoPick.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import ScanCamera from '../parts/ScanCamera.svelte'
  import Stepper from '../parts/Stepper.svelte'
  import Thumb from '../parts/Thumb.svelte'
  import { api, app, attempt, pathText, say, shortCode, shrink, type ItemDetail, type Scan } from '../lib.svelte'

  let { take }: { take: boolean } = $props()

  // The place is remembered, because the next shopping usually goes to the same one.
  const key = 'scanOrt'
  let place = $state<number | null>(Number(new URLSearchParams(location.search).get('ort') ?? localStorage.getItem(key)) || null)
  $effect(() => localStorage.setItem(key, String(place ?? '')))
  $effect(() => { if (place && app.places && !app.places.some((p) => p.id === place)) place = null })

  /** One line for each item and place, the latest on top. `times` counts the scans in it, `out` is a withdrawal. */
  type Line = Scan & { place: number; times: number; out: boolean }
  let lines = $state<Line[]>([])
  let text = $state('')
  let waiting = $state(0)
  let camera = $state(false)
  let field = $state<HTMLInputElement | null>(null)
  const mouse = matchMedia('(pointer: fine)').matches
  $effect(() => { if (mouse) field?.focus() })

  function show(done: Scan, out: boolean) {
    const at = done.path[done.path.length - 1].id
    const same = (l: Line) => l.item.id === done.item.id && l.place === at
    const old = lines.find(same)
    const line = { ...done, created: done.created || !!old?.created, place: at, out, times: (old?.times ?? 0) + 1 }
    lines = [line, ...lines.filter((l) => !same(l))]
  }

  async function book(code: string, take: boolean) {
    const label = shortCode(code)
    if (label) {
      const target = await api<{ type: string; id: number }>('GET', '/codes/' + label)
      if (target.type === 'location') {
        place = target.id
        return say(`Ort: ${app.places?.find((p) => p.id === target.id)?.name ?? 'gewählt'}`)
      }
    }
    if (!take && !place) throw new Error('Bitte zuerst den Ort wählen, an den die Ware kommt.')
    show(await api<Scan>('POST', '/scans', { code: label ?? code, location_id: place, take }), take)
  }

  // A hand scanner can be faster than the answer, so the scans wait for each other.
  let queue = Promise.resolve()
  function scan(code: string) {
    if (!code.trim()) return
    waiting++
    // Leaving for the other page must not turn a purchase into a withdrawal.
    const out = take
    queue = queue.then(async () => {
      await attempt(() => book(code.trim(), out))
      waiting--
    })
  }

  function send(e: Event) {
    e.preventDefault()
    scan(text)
    text = ''
    field?.focus()
  }

  async function refresh(line: Line) {
    const item = await api<ItemDetail>('GET', `/items/${line.item.id}`)
    const qty = item.places.find((p) => p.location_id === line.place)?.qty ?? 0
    // Changed by hand by now, so the last scan alone can no longer be taken back.
    lines = lines.map((l) => (l === line ? { ...l, item, qty, movement: qty === l.qty ? l.movement : null } : l))
  }

  const undo = (line: Line) =>
    attempt(async () => {
      // A new item that was scanned once by mistake leaves nothing behind.
      if (line.created && line.times === 1 && line.qty === 1) await api('DELETE', `/items/${line.item.id}`)
      else await api('POST', `/movements/${line.movement}/undo`)
      lines = lines.filter((l) => l !== line)
    }, 'Rückgängig gemacht')

  // The same thing can lie in several places, and the scan only guesses which one it came from.
  const others = (line: Line) => (line.out && line.movement ? line.item.places.filter((p) => p.location_id !== line.place) : [])

  const takeFrom = (line: Line, from: number) =>
    attempt(async () => {
      await api('POST', `/movements/${line.movement}/undo`)
      lines = lines.filter((l) => l !== line)
      show(await api<Scan>('POST', '/scans', { code: line.item.code, location_id: from, take: true }), true)
    }, 'Ort geändert')

  const photo = (line: Line, file: File) =>
    attempt(async () => {
      await api('PUT', `/items/${line.item.id}/photo`, await shrink(file))
      await refresh(line)
    }, 'Foto gespeichert')

  const withoutBarcode = (file: File) =>
    attempt(async () => {
      if (!place) throw new Error('Bitte zuerst den Ort wählen, an den die Ware kommt.')
      const picture = await shrink(file)
      const { id } = await api<{ id: number }>('POST', '/items', { unnamed: true, location_id: place, qty: 1 })
      await attempt(() => api('PUT', `/items/${id}/photo`, picture))
      const item = await api<ItemDetail>('GET', `/items/${id}`)
      show({ item, path: item.places[0].path, qty: 1, movement: item.movements[0].id, created: true, lookup: '' }, false)
    }, 'Eingebucht')

  const missing = { missing: 'Open Food Facts kennt es nicht.', failed: 'Open Food Facts war nicht erreichbar.' }
  const unnamed = $derived(lines.filter((l) => l.item.unnamed).length)
</script>

<div class="max-w-3xl">
  <Head title={take ? 'Ware ausbuchen' : 'Einkauf einbuchen'}>
    <Button variant={take ? 'secondary' : 'default'} aria-current={take ? undefined : 'page'} href="/scannen/einkauf"><PackagePlus /> Einkauf</Button>
    <Button variant={take ? 'default' : 'secondary'} aria-current={take ? 'page' : undefined} href="/scannen/entnahme"><PackageMinus /> Entnahme</Button>
  </Head>

  <div class="panel grid gap-5 p-5">
    <PlaceSelect bind:value={place} label={take ? 'Zuerst aus' : 'Neues kommt nach'} empty={take ? 'Egal, woher' : 'Bitte wählen'} />
    {#if !take || place}<p class="quiet -mt-2">
      {take ? 'Liegt es dort nicht, wird es an seinem Platz ausgebucht.' : 'Was hier oder weiter innen schon einen Platz hat, wird dort eingebucht.'}
    </p>{/if}
    <form onsubmit={send} class="flex gap-2">
      <InputGroup.Root>
        <InputGroup.Addon><ScanBarcode /></InputGroup.Addon>
        <InputGroup.Input aria-label="Barcode oder Kurzcode" placeholder="Barcode scannen oder eintippen" autocomplete="off" autocapitalize="characters" bind:value={text} bind:ref={field} />
      </InputGroup.Root>
      <Button type="submit" disabled={!text.trim()}>Buchen</Button>
    </form>
    <ScanCamera bind:on={camera} found={scan} />
    {#if !take}
      <div>
        <p class="quiet mb-2">Kein Barcode drauf? Dann genügt ein Foto, der Name kommt später.</p>
        <PhotoPick picked={withoutBarcode} />
      </div>
    {/if}
  </div>

  <div class="mt-8 mb-2.5 flex flex-wrap items-center justify-between gap-2 px-1" aria-live="polite">
    <h2 class="font-semibold">Gerade gebucht</h2>
    {#if waiting}<span class="quiet">Wird gebucht …</span>
    {:else if unnamed}<Button variant="link" size="sm" href="/benennen">{unnamed} noch benennen</Button>{/if}
  </div>
  {#if lines.length}
    <Rows>
      {#each lines as l (l.item.id + '-' + l.place)}
        <Row class="items-start!">
          <Thumb photo={l.item.photo} />
          <div class="grid min-w-0 flex-1 gap-2">
            <div>
              <a class="font-medium wrap-anywhere hover:underline" href="/artikel/{l.item.id}">{l.item.name}</a>
              <div class="quiet">{pathText(l.path)}</div>
              {#if l.item.unnamed && (l.lookup === 'missing' || l.lookup === 'failed')}<div class="text-sm text-warning">{missing[l.lookup]}</div>{/if}
            </div>
            <div class="flex flex-wrap items-center gap-2">
              <Stepper item={l.item} place={l.place} qty={l.qty} changed={() => refresh(l)} />
              {#if l.movement}<Button variant="ghost" size="sm" onclick={() => undo(l)}><Undo2 /> Rückgängig</Button>{/if}
            </div>
            {#if others(l).length}
              <div class="flex flex-wrap items-center gap-2">
                <span class="quiet">Woanders entnommen?</span>
                {#each others(l) as p (p.location_id)}
                  <Button variant="secondary" size="sm" class="h-auto min-h-8 whitespace-normal" onclick={() => takeFrom(l, p.location_id)}>{pathText(p.path)}</Button>
                {/each}
              </div>
            {/if}
            {#if l.item.unnamed && !l.item.photo}<div class="flex flex-wrap gap-2"><PhotoPick picked={(file) => photo(l, file)} /></div>{/if}
          </div>
        </Row>
      {/each}
    </Rows>
  {:else}
    <Nothing icon={ScanBarcode} title="Noch nichts gescannt" text={take ? 'Jeder Scan nimmt ein Stück heraus.' : 'Jeder Scan legt ein Stück dazu.'} />
  {/if}
</div>
