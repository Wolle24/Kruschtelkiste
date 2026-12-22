<script lang="ts">
  import { app, tree } from '../lib.svelte'
</script>

<div class="narrow">
  <h1>Orte</h1>
  {#if app.places?.length}
    <ul class="list">
      {#each tree(app.places) as { place, depth } (place.id)}
        <li style:padding-left="{0.75 + Math.min(depth, 6) * 1.25}rem">
          <a class="text" href="/orte/{place.id}">{place.name}</a>
          {#if place.items}<span class="small quiet">{place.items} Artikel</span>{/if}
        </li>
      {/each}
    </ul>
  {:else if app.places}
    <p>Noch gibt es keinen Ort.</p>
  {/if}
  <div class="bar"><a class="button main" href="/orte/neu">Ort anlegen</a><a class="button" href="/etiketten">Etiketten drucken</a></div>
</div>
