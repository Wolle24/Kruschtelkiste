<script lang="ts">
  import SearchResults from '../parts/SearchResults.svelte'

  let query = $state(new URLSearchParams(location.search).get('q') ?? '')
</script>

<div class="bar">
  <h1>Artikel</h1>
  <a class="button main right" href="/artikel/neu">Artikel anlegen</a>
</div>
<input type="search" aria-label="Suche" placeholder="Name, Schlagwort oder Kurzcode" bind:value={query} />
<SearchResults {query} />

<style>
  h1 { margin: 0; }
</style>
