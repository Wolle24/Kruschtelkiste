<script lang="ts">
  import { amount, pathText, type ItemWithPlaces } from '../lib.svelte'
  import Low from './Low.svelte'
  import Row from './Row.svelte'
  import TagLine from './TagLine.svelte'
  import Thumb from './Thumb.svelte'

  let { item }: { item: ItemWithPlaces } = $props()
</script>

<Row class="hover:bg-muted/50">
  <Thumb photo={item.photo} />
  <div class="grid min-w-0 flex-1 gap-x-4 gap-y-0.5 @2xl:grid-cols-2 @2xl:items-center">
    <div class="min-w-0">
      <div class="flex flex-wrap items-center gap-x-2 gap-y-1">
        <a class="font-medium wrap-anywhere after:absolute after:inset-0" href="/artikel/{item.id}">{item.name}</a>
        {#if item.low}<Low />{/if}
      </div>
      <TagLine tags={item.tags} />
    </div>
    <div class="quiet">
      {#each item.places as p}
        <div>{pathText(p.path)}: {amount(item, p.qty)}</div>
      {:else}Liegt gerade nirgends{/each}
    </div>
  </div>
</Row>
