<script lang="ts">
  import { amount, pathText, type ItemWithPlaces } from '../lib.svelte'
  import Thumb from './Thumb.svelte'

  let { item }: { item: ItemWithPlaces } = $props()
</script>

<li>
  <Thumb photo={item.photo} />
  <a class="text" href="/artikel/{item.id}">
    <span><strong>{item.name}</strong>{#if item.low}<span class="badge">nachbestellen</span>{/if}</span>
    <span class="small quiet">
      {#each item.places as p}
        <span class="place">{pathText(p.path)}: {amount(item, p.qty)}</span>
      {:else}Liegt gerade nirgends{/each}
    </span>
  </a>
</li>

<style>
  .place { display: block; }
  @container (min-width: 44rem) {
    .text { display: grid; grid-template-columns: minmax(0, 1fr) 55cqw; gap: 1rem; align-items: center; }
  }
</style>
