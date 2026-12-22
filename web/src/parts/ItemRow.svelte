<script lang="ts">
  import type { Snippet } from 'svelte'
  import { amount, pathText, type ItemWithPlaces } from '../lib.svelte'
  import Thumb from './Thumb.svelte'

  let { item, end }: { item: ItemWithPlaces; end?: Snippet } = $props()
</script>

<li>
  <Thumb photo={item.photo} />
  <a class="text" href="/artikel/{item.id}">
    <strong>{item.name}</strong>
    {#each item.places as p}
      <span class="small quiet place">{pathText(p.path)}: {amount(item, p.qty)}</span>
    {:else}
      <span class="small quiet">Liegt gerade nirgends</span>
    {/each}
  </a>
  {#if item.low}<span class="badge">nachbestellen</span>{/if}
  {@render end?.()}
</li>

<style>
  .place { display: block; }
</style>
