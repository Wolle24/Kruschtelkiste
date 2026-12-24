<script lang="ts">
  import * as InputGroup from '$lib/components/ui/input-group'
  import Minus from '@lucide/svelte/icons/minus'
  import Plus from '@lucide/svelte/icons/plus'
  import { parseQty, showQty } from '../lib.svelte'
  import Labelled from './Labelled.svelte'

  // The text stays editable, for quantities like 2,5.
  let { value = $bindable(), label, hint = '' }: { value: string; label: string; hint?: string } = $props()
  const qty = $derived(parseQty(value) ?? 0)
  const step = (by: number) => (value = showQty(Math.max(0, Math.round((qty + by) * 1000) / 1000)))
</script>

<Labelled {label} {hint}>
  {#snippet children(id)}
    <InputGroup.Root class="max-w-56">
      <InputGroup.Addon>
        <InputGroup.Button size="icon-sm" aria-label="{label}: eins weniger" disabled={qty <= 0} onclick={() => step(-1)}><Minus /></InputGroup.Button>
      </InputGroup.Addon>
      <InputGroup.Input {id} class="text-center tabular-nums" bind:value inputmode="decimal" autocomplete="off" required />
      <InputGroup.Addon align="inline-end">
        <InputGroup.Button size="icon-sm" aria-label="{label}: eins mehr" onclick={() => step(1)}><Plus /></InputGroup.Button>
      </InputGroup.Addon>
    </InputGroup.Root>
  {/snippet}
</Labelled>
