<script lang="ts">
  import * as Select from '$lib/components/ui/native-select'
  import { app, tree } from '../lib.svelte'
  import Labelled from './Labelled.svelte'

  let { value = $bindable(), label, empty = 'Bitte wählen', without = null }:
    { value: number | null; label: string; empty?: string; without?: number | null } = $props()

  // A place cannot be put into itself, so its whole branch is left out.
  const options = $derived.by(() => {
    let skip = Infinity
    return tree(app.places ?? []).filter(({ place, depth }) => {
      if (depth <= skip) skip = place.id === without ? depth : Infinity
      return depth < skip
    })
  })
</script>

<Labelled {label}>
  {#snippet children(id)}
    <!-- An option for null would never show up as selected. -->
    <Select.Root {id} class="w-full" bind:value={() => value ?? 0, (id) => (value = id || null)}>
      <Select.Option value={0}>{empty}</Select.Option>
      {#each options as o (o.place.id)}<Select.Option value={o.place.id}>{o.path}</Select.Option>{/each}
    </Select.Root>
  {/snippet}
</Labelled>
