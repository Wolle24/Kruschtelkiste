<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import Plus from '@lucide/svelte/icons/plus'
  import Head from '../parts/Head.svelte'
  import Search from '../parts/Search.svelte'
  import SearchResults from '../parts/SearchResults.svelte'

  let query = $state(new URLSearchParams(location.search).get('q') ?? '')
</script>

<Head title="Artikel"><Button href="/artikel/neu"><Plus /> Artikel anlegen</Button></Head>
<Search bind:value={query} />
<SearchResults {query} />
