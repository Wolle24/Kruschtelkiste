<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import { api, attempt, type Tag } from '../lib.svelte'
  import Labelled from './Labelled.svelte'

  // One text with commas; the tags that exist already are offered below while typing.
  let { value = $bindable(), label = 'Schlagwörter' }: { value: string; label?: string } = $props()
  let tags = $state<Tag[]>([])
  let field = $state<HTMLInputElement | null>(null)
  attempt(async () => (tags = await api('GET', '/tags')))

  const parts = $derived(value.split(',').map((t) => t.trim()))
  const typing = $derived(parts[parts.length - 1].toLowerCase())
  const used = $derived(new Set(parts.slice(0, -1).map((t) => t.toLowerCase())))
  const offers = $derived(
    tags.filter((t) => { const n = t.name.toLowerCase(); return n.includes(typing) && n !== typing && !used.has(n) }).slice(0, 8),
  )

  function take(name: string) {
    value = [...parts.slice(0, -1).filter(Boolean), name].join(', ') + ', '
    field?.focus()
  }
</script>

<Labelled {label} hint="Mit Komma trennen">
  {#snippet children(id)}
    <Input {id} bind:value bind:ref={field} placeholder="Bike, Elektronik" autocapitalize="none" autocomplete="off" />
    {#if offers.length}
      <div class="flex flex-wrap gap-2" role="group" aria-label="Vorhandene Schlagwörter">
        {#each offers as t (t.name)}<Button size="sm" variant="secondary" onclick={() => take(t.name)}>{t.name}</Button>{/each}
      </div>
    {/if}
  {/snippet}
</Labelled>
