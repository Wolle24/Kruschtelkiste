<script lang="ts">
  import { api, app, attempt, filterQuery, tree, type ItemWithPlaces } from '../lib.svelte'
  import PackageSearch from '@lucide/svelte/icons/package-search'
  import ItemRow from './ItemRow.svelte'
  import Nothing from './Nothing.svelte'
  import Row from './Row.svelte'
  import Rows from './Rows.svelte'
  import Thumb from './Thumb.svelte'

  let { query, tags }: { query: string; tags: string[] } = $props()
  let items = $state<ItemWithPlaces[] | null>(null)

  let latest = 0
  $effect(() => {
    const search = filterQuery(query.trim(), tags)
    const run = ++latest
    const timer = setTimeout(() => {
      // Keeps the search when coming back from an item.
      history.replaceState(null, '', location.pathname + search)
      attempt(async () => {
        const found = await api<ItemWithPlaces[]>('GET', '/items' + search)
        if (run === latest) items = found
      })
    }, items ? 200 : 0)
    return () => clearTimeout(timer)
  })

  const places = $derived.by(() => {
    const words = query.toLowerCase().split(/\s+/).filter(Boolean)
    // Places have no tags.
    if (!words.length || tags.length) return []
    return tree(app.places ?? []).filter(({ place }) => words.every((w) => (place.name + ' ' + place.code).toLowerCase().includes(w)))
  })
</script>

<div class="mt-6">
  {#if places.length}
    <h2 class="section-title">Orte</h2>
    <Rows>
      {#each places as m (m.place.id)}
        <Row class="hover:bg-muted/50"><Thumb photo={m.place.photo} place /><a class="flex-1 font-medium after:absolute after:inset-0" href="/orte/{m.place.id}">{m.path}</a></Row>
      {/each}
    </Rows>
  {/if}
  {#if items}
    <h2 class="section-title">Artikel ({items.length === 1000 ? 'die ersten 1000' : items.length})</h2>
    {#if items.length}
      <Rows>{#each items as item (item.id)}<ItemRow {item} />{/each}</Rows>
    {:else}
      <Nothing icon={PackageSearch} title={query.trim() || tags.length ? 'Kein Artikel gefunden' : 'Noch gibt es keinen Artikel'} />
    {/if}
  {/if}
</div>
