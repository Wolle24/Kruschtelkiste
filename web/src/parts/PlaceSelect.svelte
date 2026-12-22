<script lang="ts">
  import { api, attempt, tree, type Location } from '../lib.svelte'

  let { value = $bindable(), label, empty = 'Bitte wählen', without = null }:
    { value: number | null; label: string; empty?: string; without?: number | null } = $props()

  let all = $state<Location[]>([])
  attempt(async () => (all = await api('GET', '/locations')))

  // A place cannot be put into itself, so its whole branch is left out.
  const options = $derived.by(() => {
    let skip = Infinity
    return tree(all).filter(({ place, depth }) => {
      if (depth <= skip) skip = place.id === without ? depth : Infinity
      return depth < skip
    })
  })
</script>

<label>{label}
  <select bind:value>
    <option value={null}>{empty}</option>
    {#each options as o (o.place.id)}<option value={o.place.id}>{o.path}</option>{/each}
  </select>
</label>
