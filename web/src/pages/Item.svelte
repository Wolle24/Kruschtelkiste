<script lang="ts">
  import { amount, api, attempt, change, go, kinds, loadPlaces, parseQty, pathText, say, when, type ItemDetail, type Movement, type Place } from '../lib.svelte'
  import Photo from '../parts/Photo.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'
  import Thumb from '../parts/Thumb.svelte'
  import Stepper from '../parts/Stepper.svelte'

  let { id }: { id: number } = $props()
  let item = $state<ItemDetail | null>(null)
  let open = $state<'' | 'add' | 'move'>('')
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

  function show(what: 'add' | 'move', place: Place | null = null) {
    open = what
    from = place
    to = null
    qty = '1'
  }

  async function submit(e: Event) {
    e.preventDefault()
    const rough = item!.counting === 'rough'
    const count = rough ? level : parseQty(qty)
    if (!to || count === null) return say('Bitte Ort und Menge angeben.', true)
    const body = rough ? { location_id: to, qty: count } : { location_id: to, delta: count }
    const ok = await attempt(async () => {
      if (open === 'move') await api('POST', `/items/${id}/move`, { from: from!.location_id, to, qty: count })
      else await api('POST', `/items/${id}/stock`, body)
      await load()
    }, open === 'move' ? 'Umgelagert' : 'Eingelagert')
    if (ok) open = ''
  }

  const undo = (m: Movement) =>
    attempt(async () => {
      await api('POST', `/movements/${m.id}/undo`)
      await load()
    }, 'Rückgängig gemacht')

  const remove = () =>
    confirm(`„${item!.name}“ mit allen Mengen und dem Verlauf löschen?`) &&
    attempt(async () => {
      await api('DELETE', `/items/${id}`)
      go('/', true)
    }, 'Artikel gelöscht')
</script>

{#if item}
  <div class="head"><span><Thumb photo={item.photo} /></span><h1>{item.name}</h1></div>
  {#if item.tags.length}<p class="small quiet">{item.tags.join(' · ')}</p>{/if}
  <div class="cols">
  <div class="first">
  <p>
    Insgesamt <strong>{amount(item, item.total)}</strong>
    {#if item.low}<span class="badge">nachbestellen</span>{/if}
    {#if item.min_qty !== null}<span class="small quiet">· Nachbestellen ab {amount(item, item.min_qty)}</span>{/if}
  </p>

  <h2>Hier liegt es</h2>
  {#if item.places.length}
    <ul class="list">
      {#each item.places as p (p.location_id)}
        <li class="place">
          <a class="text" href="/orte/{p.location_id}">{pathText(p.path)}</a>
          <Stepper {item} place={p.location_id} qty={p.qty} changed={load} />
          <button onclick={() => show('move', p)}>Umlagern</button>
        </li>
      {/each}
    </ul>
  {:else}
    <p class="quiet">Gerade nirgends.</p>
  {/if}

  {#if open}
    <form onsubmit={submit}>
      {#if open === 'move'}<p>Aus {pathText(from!.path)}</p>{/if}
      <PlaceSelect bind:value={to} label={open === 'move' ? 'Neuer Ort' : 'Ort'} />
      {#if item.counting === 'exact'}
        <label>Menge <input bind:value={qty} inputmode="decimal" required /></label>
      {:else if open === 'add'}
        <label>Füllstand <select bind:value={level}><option value={2}>voll</option><option value={1}>wenig</option></select></label>
      {/if}
      <div class="bar">
        <button class="main">{open === 'move' ? 'Umlagern' : 'Einlagern'}</button>
        <button type="button" onclick={() => (open = '')}>Abbrechen</button>
      </div>
    </form>
  {:else}
    <div class="bar"><button onclick={() => show('add')}>An einem Ort einlagern</button></div>
  {/if}

  {#if item.movements.length}
    <details open={wide}>
      <summary>Verlauf</summary>
      <ul class="list">
        {#each item.movements as m, n (m.id)}
          <li>
            <span class={['text', { undone: m.undone }]}>
              {kinds[m.kind]} · {change(item, m)}
              <span class="small quiet when">{when(m)} · {m.user} · {m.location?.name ?? 'gelöschter Ort'}</span>
            </span>
            {#if n < 5 && !m.undone && m.location && m.kind !== 'undo' && m.kind !== 'move'}
              <button onclick={() => undo(m)}>Rückgängig</button>
            {/if}
          </li>
        {/each}
      </ul>
    </details>
  {/if}

  </div>
  <aside>
  <Photo url="/items/{id}/photo" photo={item.photo} name={item.name} changed={load} />
  {#if item.notes}<p class="notes">{item.notes}</p>{/if}
  <p>Kurzcode <span class="code">{item.code}</span> · <a href="/etiketten?codes={item.code}">Etikett drucken</a></p>
  <div class="bar">
    <a class="button" href="/artikel/{id}/bearbeiten">Bearbeiten</a>
    <button class="bad" onclick={remove}>Löschen</button>
  </div>
  </aside>
  </div>
{/if}

<style>
  .head { display: flex; align-items: center; gap: .75rem; }
  /* With two columns the full photo is in view anyway. */
  @container (min-width: 46rem) { .head span { display: none; } }
  .place { flex-wrap: wrap; }
  .place .text { flex-basis: 7rem; }
  .undone { text-decoration: line-through; }
  .when { display: block; }
  summary { cursor: pointer; padding: .75rem 0; font-weight: 600; }
</style>
