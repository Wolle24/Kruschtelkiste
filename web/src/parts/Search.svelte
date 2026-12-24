<script lang="ts">
  import * as InputGroup from '$lib/components/ui/input-group'
  import SearchIcon from '@lucide/svelte/icons/search'

  let { value = $bindable(), label = 'Suche', placeholder = 'Name, Schlagwort oder Kurzcode', large = false }:
    { value: string; label?: string; placeholder?: string; large?: boolean } = $props()
</script>

<InputGroup.Root class={['border-border bg-card shadow-xs', large && 'h-12']}>
  <InputGroup.Addon><SearchIcon /></InputGroup.Addon>
  <InputGroup.Input type="search" aria-label={label} {placeholder} class={large ? 'text-lg md:text-lg' : ''} bind:value />
</InputGroup.Root>
