<script lang="ts">
  import { api, app, attempt, tree, type ItemWithPlaces } from '../lib.svelte'
  import ItemRow from './ItemRow.svelte'

  let { query }: { query: string } = $props()
  let items = $state<ItemWithPlaces[] | null>(null)

  let latest = 0
  $effect(() => {
    const q = query.trim()
    const run = ++latest
    const timer = setTimeout(() => {
      // Keeps the search when coming back from an item.
      history.replaceState(null, '', location.pathname + (q ? '?q=' + encodeURIComponent(q) : ''))
      attempt(async () => {
        const found = await api<ItemWithPlaces[]>('GET', '/items?q=' + encodeURIComponent(q))
        if (run === latest) items = found
      })
    }, items ? 200 : 0)
    return () => clearTimeout(timer)
  })

  const places = $derived.by(() => {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean)
    if (!words.length) return []
    return tree(app.places ?? []).filter(({ place }) => words.every((w) => (place.name + ' ' + place.code).toLowerCase().includes(w)))
  })
</script>

{#if places.length}
  <h2>Orte</h2>
  <ul class="list">
    {#each places as m (m.place.id)}<li><a class="text" href="/orte/{m.place.id}">{m.path}</a></li>{/each}
  </ul>
{/if}
{#if items}
  <h2>Artikel ({items.length === 1000 ? 'die ersten 1000' : items.length})</h2>
  {#if items.length}
    <ul class="list">{#each items as item (item.id)}<ItemRow {item} />{/each}</ul>
  {:else}
    <p class="quiet">{query.trim() ? 'Kein Artikel gefunden.' : 'Noch gibt es keinen Artikel.'}</p>
  {/if}
{/if}
