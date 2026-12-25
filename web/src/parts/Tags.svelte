<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import X from '@lucide/svelte/icons/x'
  import { api, attempt, type Tag } from '../lib.svelte'

  let { chosen = $bindable(), stocked = $bindable() }: { chosen: string[]; stocked: boolean } = $props()
  let tags = $state<Tag[]>([])

  let latest = 0
  $effect(() => {
    const run = ++latest
    const query = encodeURIComponent(chosen.join(','))
    attempt(async () => {
      const found = await api<Tag[]>('GET', '/tags?tags=' + query)
      if (run === latest) tags = found
    })
  })

  const same = (a: string) => (b: string) => a.toLowerCase() === b.toLowerCase()
  // The chosen ones stay in front, so that they can always be switched off again.
  const others = $derived(tags.filter((t) => !chosen.some(same(t.name))))
</script>

{#if chosen.length || others.length || stocked}
  <div class="mt-3 flex flex-wrap gap-2" role="group" aria-label="Filtern">
    <Button size="sm" variant={stocked ? 'default' : 'outline'} aria-pressed={stocked} onclick={() => (stocked = !stocked)}>Vorrätig {#if stocked}<X />{/if}</Button>
    {#each chosen as name (name)}
      <Button size="sm" aria-pressed="true" onclick={() => (chosen = chosen.filter((t) => t !== name))}>{name} <X /></Button>
    {/each}
    {#each others as t (t.name)}
      <Button size="sm" variant="secondary" aria-pressed="false" onclick={() => (chosen = [...chosen, t.name])}>{t.name} <span class="quiet">{t.count}</span></Button>
    {/each}
  </div>
{/if}
