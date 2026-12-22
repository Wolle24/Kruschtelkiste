<script lang="ts">
  import { api, attempt, tree, type Location } from '../lib.svelte'

  let all = $state<Location[] | null>(null)
  attempt(async () => (all = await api('GET', '/locations')))
</script>

<h1>Orte</h1>
{#if all?.length}
  <ul class="list">
    {#each tree(all) as { place, depth } (place.id)}
      <li style:padding-left="{0.75 + Math.min(depth, 6) * 1.25}rem">
        <a class="text" href="/orte/{place.id}">{place.name}</a>
        {#if place.items}<span class="small quiet">{place.items} Artikel</span>{/if}
      </li>
    {/each}
  </ul>
{:else if all}
  <p>Noch gibt es keinen Ort.</p>
{/if}
<div class="bar"><a class="button main" href="/orte/neu">Ort anlegen</a></div>
