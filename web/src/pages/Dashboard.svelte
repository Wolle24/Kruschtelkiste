<script lang="ts">
  import { Badge } from '$lib/components/ui/badge'
  import { Button } from '$lib/components/ui/button'
  import Archive from '@lucide/svelte/icons/archive'
  import CircleCheck from '@lucide/svelte/icons/circle-check'
  import History from '@lucide/svelte/icons/history'
  import PackageMinus from '@lucide/svelte/icons/package-minus'
  import PackagePlus from '@lucide/svelte/icons/package-plus'
  import Plus from '@lucide/svelte/icons/plus'
  import PencilLine from '@lucide/svelte/icons/pencil-line'
  import { amount, api, app, attempt, change, kinds, readFilter, when, type Dashboard } from '../lib.svelte'
  import PlaceTree from '../parts/PlaceTree.svelte'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Search from '../parts/Search.svelte'
  import SearchResults from '../parts/SearchResults.svelte'
  import Tags from '../parts/Tags.svelte'
  import Thumb from '../parts/Thumb.svelte'

  const shown = 6
  let filter = $state(readFilter())
  const filtering = $derived(filter.query.trim() !== '' || filter.tags.length > 0 || filter.stocked)
  let data = $state<Dashboard | null>(null)
  attempt(async () => (data = await api('GET', '/dashboard')))

  $effect(() => {
    if (!filtering) history.replaceState(null, '', '/')
  })
</script>

<Head title="Was suchst du?">
  <Button href="/scannen/einkauf"><PackagePlus /> Einkauf</Button>
  <Button variant="secondary" href="/scannen/entnahme"><PackageMinus /> Entnahme</Button>
  <Button variant="secondary" href="/artikel/neu"><Plus /> Artikel anlegen</Button>
</Head>
<Search large bind:value={filter.query} />
<Tags bind:chosen={filter.tags} bind:stocked={filter.stocked} />

{#if filtering}
  <SearchResults {...filter} />
{:else if data && app.places}
  {#if !app.places.length}
    <div class="mt-6">
      <Nothing icon={Archive} title="Noch ist alles leer" text="Lege zuerst einen Ort an, zum Beispiel den Hobbyraum.">
        <Button href="/orte/neu">Ersten Ort anlegen</Button>
      </Nothing>
    </div>
  {:else}
    <p class="quiet mt-3 px-1">{data.items} Artikel an {app.places.length} {app.places.length === 1 ? 'Ort' : 'Orten'}</p>
    {#if data.unnamed}<Button class="mt-3" variant="secondary" href="/benennen"><PencilLine /> {data.unnamed} Artikel noch zu benennen</Button>{/if}
    <div class="mt-8 grid items-start gap-8 @3xl:grid-cols-2">
      <section class="min-w-0">
        <h2 class="section-title flex items-center gap-2">Nachbestellen
          {#if data.reorder.length}<Badge class="bg-warning/12 text-warning">{data.reorder.length}</Badge>{/if}</h2>
        {#if data.reorder.length}
          <Rows>
            {#each data.reorder.slice(0, shown) as i (i.id)}
              <Row class="hover:bg-muted/50"><Thumb photo={i.photo} /><a class="min-w-0 flex-1 font-medium wrap-anywhere after:absolute after:inset-0" href="/artikel/{i.id}">{i.name}</a>
                <span class="quiet">noch {amount(i, i.total)}</span></Row>
            {/each}
          </Rows>
          {#if data.reorder.length > shown}<Button class="mt-2" variant="link" href="/nachbestellen">Alle {data.reorder.length} anzeigen</Button>{/if}
        {:else}
          <Nothing icon={CircleCheck} title="Nichts ist knapp" />
        {/if}
      </section>
      <!-- On wide screens the tree is always visible in the side bar. -->
      <section class="min-w-0 lg:hidden">
        <h2 class="section-title">Orte</h2>
        <div class="panel p-2"><PlaceTree /></div>
      </section>
      <section class="min-w-0">
        <h2 class="section-title">Letzte Buchungen</h2>
        {#if data.movements.length}
          <Rows>
            {#each data.movements as m (m.id)}
              <Row class="hover:bg-muted/50">
                <div class="min-w-0 flex-1">
                  <a class={['font-medium wrap-anywhere after:absolute after:inset-0', m.undone && 'line-through']} href="/artikel/{m.item.id}">{m.item.name}</a>
                  <div class="quiet">{kinds[m.kind]} · {m.location?.name ?? 'gelöschter Ort'} · {when(m)}</div>
                </div>
                <span class={['text-sm tabular-nums', m.undone && 'line-through']}>{m.kind === 'move' && m.item.counting === 'exact' ? amount(m.item, m.delta) : change(m.item, m)}</span>
              </Row>
            {/each}
          </Rows>
        {:else}
          <Nothing icon={History} title="Noch wurde nichts gebucht" />
        {/if}
      </section>
    </div>
  {/if}
{/if}
