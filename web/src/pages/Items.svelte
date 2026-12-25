<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import Plus from '@lucide/svelte/icons/plus'
  import Head from '../parts/Head.svelte'
  import Search from '../parts/Search.svelte'
  import SearchResults from '../parts/SearchResults.svelte'
  import Tags from '../parts/Tags.svelte'
  import { readFilter } from '../lib.svelte'

  let filter = $state(readFilter())
</script>

<Head title="Artikel"><Button href="/artikel/neu"><Plus /> Artikel anlegen</Button></Head>
<Search bind:value={filter.query} />
<Tags bind:chosen={filter.tags} bind:stocked={filter.stocked} />
<SearchResults {...filter} />
