<script lang="ts">
  import { api, attempt, tree, type ItemWithPlaces, type Location } from '../lib.svelte'
  import ItemRow from '../parts/ItemRow.svelte'

  let query = $state(new URLSearchParams(location.search).get('q') ?? '')
  let items = $state<ItemWithPlaces[] | null>(null)
  let places = $state<Location[]>([])
  attempt(async () => (places = await api('GET', '/locations')))

  let latest = 0
  $effect(() => {
    const q = query.trim()
    const run = ++latest
    const timer = setTimeout(() => {
      // Keeps the search when coming back from an item.
      history.replaceState(null, '', q ? '/?q=' + encodeURIComponent(q) : '/')
      attempt(async () => {
        const found = await api<ItemWithPlaces[]>('GET', '/items?q=' + encodeURIComponent(q))
        if (run === latest) items = found
      })
    }, items ? 200 : 0)
    return () => clearTimeout(timer)
  })

  const matches = $derived.by(() => {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean)
    if (!words.length) return []
    return tree(places).filter(({ place }) => words.every((w) => (place.name + ' ' + place.code).toLowerCase().includes(w)))
  })
</script>

<h1>Was suchst du?</h1>
<input type="search" aria-label="Suche" placeholder="Name, Schlagwort oder Kurzcode" bind:value={query} />

{#if matches.length}
  <h2>Orte</h2>
  <ul class="list">
    {#each matches as m (m.place.id)}<li><a class="text" href="/orte/{m.place.id}">{m.path}</a></li>{/each}
  </ul>
{/if}
{#if items}
  <h2>{query.trim() ? 'Artikel' : 'Alle Artikel'} ({items.length === 1000 ? 'die ersten 1000' : items.length})</h2>
  {#if items.length}
    <ul class="list">{#each items as item (item.id)}<ItemRow {item} />{/each}</ul>
  {:else if query.trim()}
    <p class="quiet">Kein Artikel gefunden.</p>
  {:else if !places.length}
    <p>Noch ist alles leer. Lege zuerst einen Ort an, zum Beispiel den Hobbyraum.</p>
    <a class="button main" href="/orte/neu">Ersten Ort anlegen</a>
  {/if}
{/if}
<div class="bar"><a class="button" href="/artikel/neu">Artikel anlegen</a></div>
