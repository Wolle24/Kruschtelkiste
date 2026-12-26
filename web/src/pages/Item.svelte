<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import ArrowRightLeft from '@lucide/svelte/icons/arrow-right-left'
  import ChevronDown from '@lucide/svelte/icons/chevron-down'
  import PackageOpen from '@lucide/svelte/icons/package-open'
  import Plus from '@lucide/svelte/icons/plus'
  import Printer from '@lucide/svelte/icons/printer'
  import Undo2 from '@lucide/svelte/icons/undo-2'
  import Amount from '../parts/Amount.svelte'
  import Head from '../parts/Head.svelte'
  import LevelSelect from '../parts/LevelSelect.svelte'
  import Low from '../parts/Low.svelte'
  import More from '../parts/More.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Sheet from '../parts/Sheet.svelte'
  import { amount, api, ask, attempt, change, go, kinds, loadPlaces, parseQty, pathText, say, when, type ItemDetail, type Movement, type Place } from '../lib.svelte'
  import Photo from '../parts/Photo.svelte'
  import PlaceScan from '../parts/PlaceScan.svelte'
  import Stepper from '../parts/Stepper.svelte'

  let { id }: { id: number } = $props()
  let item = $state<ItemDetail | null>(null)
  let open = $state(false)
  let what = $state<'add' | 'move'>('add')
  let from = $state<Place | null>(null)
  let to = $state<number | null>(null)
  let qty = $state('1')
  let level = $state(2)
  const wide = matchMedia('(min-width: 64rem)').matches

  const load = async () => {
    item = await api('GET', `/items/${id}`)
    await loadPlaces()
  }
  $effect(() => { attempt(load) })

  function show(which: 'add' | 'move', place: Place | null = null) {
    what = which
    open = true
    from = place
    to = null
    qty = '1'
  }

  async function submit() {
    const rough = item!.counting === 'rough'
    const count = rough ? level : parseQty(qty)
    if (!to || count === null) return say('Bitte Ort und Menge angeben.', true)
    const body = rough ? { location_id: to, qty: count } : { location_id: to, delta: count }
    const ok = await attempt(async () => {
      if (what === 'move') await api('POST', `/items/${id}/move`, { from: from!.location_id, to, qty: count })
      else await api('POST', `/items/${id}/stock`, body)
      await load()
    }, what === 'move' ? 'Umgelagert' : 'Eingelagert')
    if (ok) open = false
  }

  const undo = (m: Movement) =>
    attempt(async () => {
      await api('POST', `/movements/${m.id}/undo`)
      await load()
    }, 'Rückgängig gemacht')

  const remove = async () =>
    (await ask({ title: `„${item!.name}“ löschen?`, text: 'Alle Mengen und der Verlauf gehen dabei verloren.', action: 'Löschen', danger: true })) &&
    attempt(async () => {
      await api('DELETE', `/items/${id}`)
      go('/', true)
    }, 'Artikel gelöscht')
</script>

{#if item}
  <Head title={item.name}>
    <Button onclick={() => show('add')}><Plus /> Neue Ware einlagern</Button>
    {#if item.unnamed}<Button variant="secondary" href="/artikel/{id}/bearbeiten">Benennen</Button>{/if}
    <More edit="/artikel/{id}/bearbeiten" {remove} />
  </Head>

  <div class="grid items-start gap-8 @3xl:grid-cols-[minmax(0,5fr)_minmax(0,3fr)]">
    <div class="min-w-0">
      <div class="panel flex flex-wrap items-end justify-between gap-3 p-5">
        <div>
          <div class="quiet">Insgesamt</div>
          <div class="text-3xl font-semibold tabular-nums">{amount(item, item.total)}</div>
        </div>
        <div class="grid justify-items-end gap-1.5">
          {#if item.low}<Low />{/if}
          {#if item.min_qty !== null}<span class="quiet">Nachbestellen ab {amount(item, item.min_qty)}</span>{/if}
        </div>
      </div>

      <h2 class="section-title mt-8">Hier liegt es</h2>
      {#if item.places.length}
        <Rows>
          {#each item.places as p (p.location_id)}
            <Row class="flex-col items-stretch! @2xl:flex-row @2xl:items-center!">
              <a class="min-w-0 flex-1 font-medium wrap-anywhere hover:underline" href="/orte/{p.location_id}">{pathText(p.path)}</a>
              <div class="flex flex-wrap items-center gap-2">
                <Stepper {item} place={p.location_id} qty={p.qty} changed={load} />
                <Button variant="ghost" size="sm" onclick={() => show('move', p)}><ArrowRightLeft /> Umlagern</Button>
              </div>
            </Row>
          {/each}
        </Rows>
      {:else}
        <Nothing icon={PackageOpen} title="Gerade nirgends" />
      {/if}

      {#if item.movements.length}
        <details open={wide} class="group mt-8">
          <summary class="mb-2.5 flex list-none items-center gap-1 px-1 font-semibold [&::-webkit-details-marker]:hidden">
            Verlauf <ChevronDown class="size-4 transition-transform group-open:rotate-180" />
          </summary>
          <Rows>
            {#each item.movements as m, n (m.id)}
              <Row>
                <div class="min-w-0 flex-1">
                  <div class={['text-sm font-medium', m.undone && 'line-through']}>{kinds[m.kind]} · {change(item, m)}</div>
                  <div class="quiet">{when(m)} · {m.user} · {m.location?.name ?? 'gelöschter Ort'}</div>
                </div>
                {#if n < 5 && !m.undone && m.location && m.kind !== 'undo' && m.kind !== 'move'}
                  <Button variant="ghost" size="sm" onclick={() => undo(m)}><Undo2 /> Rückgängig</Button>
                {/if}
              </Row>
            {/each}
          </Rows>
        </details>
      {/if}
    </div>

    <aside class="panel grid min-w-0 gap-4 p-4">
      <div><Photo url="/items/{id}/photo" photo={item.photo} name={item.name} changed={load} /></div>
      {#if item.tags.length}
        <div class="flex flex-wrap gap-1.5">{#each item.tags as t}<a class="rounded-full bg-secondary px-2.5 py-1 text-xs font-medium hover:underline" href="/artikel?tags={encodeURIComponent(t)}">{t}</a>{/each}</div>
      {/if}
      {#if item.notes}<p class="text-sm whitespace-pre-wrap wrap-anywhere">{item.notes}</p>{/if}
      {#if item.barcodes.length}<p class="quiet">Barcode <span class="font-mono text-foreground">{item.barcodes.join(', ')}</span></p>{/if}
      <div class="flex flex-wrap items-center justify-between gap-2 border-t pt-4">
        <span class="quiet">Kurzcode <span class="code font-mono tracking-widest text-foreground">{item.code}</span></span>
        <Button variant="secondary" size="sm" href="/etiketten?codes={item.code}"><Printer /> Etikett drucken</Button>
      </div>
    </aside>
  </div>

  <Sheet bind:open title={what === 'move' ? 'Umlagern' : 'Neue Ware einlagern'} text={what === 'move' && from ? `Aus ${pathText(from.path)}` : ''}
    action={what === 'move' ? 'Umlagern' : 'Einlagern'} {submit}>
    <PlaceScan bind:value={to} label={what === 'move' ? 'Neuer Ort' : 'Ort'} />
    {#if item.counting === 'exact'}
      <Amount label="Menge" bind:value={qty} />
    {:else if what === 'add'}
      <LevelSelect bind:value={level} />
    {/if}
  </Sheet>
{/if}
