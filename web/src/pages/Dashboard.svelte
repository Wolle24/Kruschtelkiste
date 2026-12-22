<script lang="ts">
  import { amount, api, app, attempt, change, kinds, when, type Dashboard } from '../lib.svelte'
  import PlaceTree from '../parts/PlaceTree.svelte'
  import SearchResults from '../parts/SearchResults.svelte'
  import Thumb from '../parts/Thumb.svelte'

  const shown = 6
  let query = $state(new URLSearchParams(location.search).get('q') ?? '')
  let data = $state<Dashboard | null>(null)
  attempt(async () => (data = await api('GET', '/dashboard')))

  function clear() {
    if (!query) history.replaceState(null, '', '/')
  }
</script>

<h1>Was suchst du?</h1>
<input class="search" type="search" aria-label="Suche" placeholder="Name, Schlagwort oder Kurzcode" bind:value={query} oninput={clear} />

{#if query.trim()}
  <SearchResults {query} />
{:else if data && app.places}
  {#if !app.places.length}
    <p>Noch ist alles leer. Lege zuerst einen Ort an, zum Beispiel den Hobbyraum.</p>
    <a class="button main" href="/orte/neu">Ersten Ort anlegen</a>
  {:else}
    <div class="bar">
      <a class="button main" href="/artikel/neu">Artikel anlegen</a>
      <span class="small quiet">{data.items} Artikel an {app.places.length} {app.places.length === 1 ? 'Ort' : 'Orten'}</span>
    </div>
    <div class="cards">
      <section>
        <h2>Nachbestellen {#if data.reorder.length}<span class="badge">{data.reorder.length}</span>{/if}</h2>
        {#if data.reorder.length}
          <ul class="list">
            {#each data.reorder.slice(0, shown) as i (i.id)}
              <li><Thumb photo={i.photo} /><a class="text" href="/artikel/{i.id}"><strong>{i.name}</strong></a> noch {amount(i, i.total)}</li>
            {/each}
          </ul>
          {#if data.reorder.length > shown}<a href="/nachbestellen">Alle {data.reorder.length} anzeigen</a>{/if}
        {:else}
          <p class="quiet">Nichts ist knapp.</p>
        {/if}
      </section>
      <section class="places">
        <h2>Orte</h2>
        <div class="box"><PlaceTree /></div>
      </section>
      <section>
        <h2>Letzte Buchungen</h2>
        {#if data.movements.length}
          <ul class="list">
            {#each data.movements as m (m.id)}
              <li>
                <a class="text" href="/artikel/{m.item.id}">
                  <strong class={{ undone: m.undone }}>{m.item.name}</strong>
                  <span class="small quiet">{kinds[m.kind]} · {m.location?.name ?? 'gelöschter Ort'} · {when(m)}</span>
                </a>
                <span class={{ undone: m.undone }}>{m.kind === 'move' && m.item.counting === 'exact' ? amount(m.item, m.delta) : change(m.item, m)}</span>
              </li>
            {/each}
          </ul>
        {:else}
          <p class="quiet">Noch wurde nichts gebucht.</p>
        {/if}
      </section>
    </div>
  {/if}
{/if}

<style>
  .search { font-size: 1.2rem; min-height: 3.5rem; padding: .75rem 1rem; margin: 0; }
  .undone { text-decoration: line-through; }
  .box { background: var(--card); border: 1px solid var(--line); border-radius: .8rem; padding: .5rem; }
  @container (min-width: 46rem) {
    .cards { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0 1.5rem; align-items: start; }
  }
  /* From here on the tree is always visible in the side bar. */
  @media (min-width: 64rem) { .places { display: none; } }
</style>
