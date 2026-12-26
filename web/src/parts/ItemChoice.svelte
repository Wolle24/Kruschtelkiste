<script lang="ts" generics="T extends Item">
  import { Button } from '$lib/components/ui/button'
  import { Checkbox } from '$lib/components/ui/checkbox'
  import type { Item } from '../lib.svelte'

  /** Ticks off some of the items, each with a detail below its name. */
  let { chosen = $bindable(), items, detail }: { chosen: number[]; items: T[]; detail: (item: T) => string } = $props()
  const id = $props.id()
</script>

<div>
  <div class="mb-2 flex items-center justify-between">
    <span class="text-sm font-medium">{chosen.length} von {items.length} Artikeln</span>
    <Button variant="ghost" size="sm" onclick={() => (chosen = chosen.length === items.length ? [] : items.map((i) => i.id))}>
      {chosen.length === items.length ? 'Keinen auswählen' : 'Alle auswählen'}</Button>
  </div>
  <ul class="max-h-52 overflow-y-auto rounded-2xl border px-3 py-1">
    {#each items as i (i.id)}
      <li class="flex items-center gap-3">
        <Checkbox id="{id}-{i.id}" class="size-5" checked={chosen.includes(i.id)}
          onCheckedChange={(on) => (chosen = on ? [...chosen, i.id] : chosen.filter((c) => c !== i.id))} />
        <label for="{id}-{i.id}" class="min-w-0 flex-1 py-2 text-sm wrap-anywhere">{i.name}{#if detail(i)}<span class="quiet block">{detail(i)}</span>{/if}</label>
      </li>
    {/each}
  </ul>
</div>
