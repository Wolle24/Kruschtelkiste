<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Checkbox } from '$lib/components/ui/checkbox'
  import X from '@lucide/svelte/icons/x'
  import { api, attempt, say, type Item } from '../lib.svelte'
  import Sheet from './Sheet.svelte'
  import TagInput from './TagInput.svelte'

  /** Changes the tags of several items at once. With `all`, every item starts out chosen. */
  let { open = $bindable(), items, all = false, changed }:
    { open: boolean; items: Item[]; all?: boolean; changed: () => unknown } = $props()

  let chosen = $state<number[]>([])
  let add = $state('')
  let remove = $state<string[]>([])
  let busy = $state(false)

  // Starts afresh each time it opens.
  let was = false
  $effect.pre(() => {
    if (open && !was) {
      chosen = all ? items.map((i) => i.id) : []
      add = ''
      remove = []
    }
    was = open
  })

  const present = $derived.by(() => {
    const names = new Map<string, string>()
    for (const i of items) if (chosen.includes(i.id)) for (const t of i.tags) if (!names.has(t.toLowerCase())) names.set(t.toLowerCase(), t)
    return [...names.values()].sort((a, b) => a.localeCompare(b, 'de'))
  })

  async function submit() {
    const added = add.split(',').map((t) => t.trim()).filter(Boolean)
    const removed = remove.filter((t) => present.includes(t))
    if (!chosen.length) return say('Bitte mindestens einen Artikel auswählen.', true)
    if (!added.length && !removed.length) return say('Bitte ein Schlagwort angeben.', true)
    busy = true
    if (await attempt(async () => {
      await api('POST', '/items/tags', { items: chosen, add: added, remove: removed })
      await changed()
    }, `Schlagwörter bei ${chosen.length} Artikeln geändert`)) open = false
    busy = false
  }
</script>

<Sheet bind:open title="Schlagwörter ändern" action="Ändern" {busy} {submit}>
  <div>
    <div class="mb-2 flex items-center justify-between">
      <span class="text-sm font-medium">{chosen.length} von {items.length} Artikeln</span>
      <Button variant="ghost" size="sm" onclick={() => (chosen = chosen.length === items.length ? [] : items.map((i) => i.id))}>
        {chosen.length === items.length ? 'Keinen auswählen' : 'Alle auswählen'}</Button>
    </div>
    <ul class="max-h-52 overflow-y-auto rounded-2xl border px-3 py-1">
      {#each items as i (i.id)}
        <li class="flex items-center gap-3">
          <Checkbox id="t{i.id}" class="size-5" checked={chosen.includes(i.id)}
            onCheckedChange={(on) => (chosen = on ? [...chosen, i.id] : chosen.filter((c) => c !== i.id))} />
          <label for="t{i.id}" class="min-w-0 flex-1 py-2 text-sm wrap-anywhere">{i.name}{#if i.tags.length}<span class="quiet block">{i.tags.join(', ')}</span>{/if}</label>
        </li>
      {/each}
    </ul>
  </div>
  <TagInput bind:value={add} label="Hinzufügen" />
  {#if present.length}
    <div role="group" aria-label="Entfernen">
      <div class="mb-3 text-sm font-medium">Entfernen</div>
      <div class="flex flex-wrap gap-2">
        {#each present as t (t)}
          <Button size="sm" variant={remove.includes(t) ? 'destructive' : 'secondary'} aria-pressed={remove.includes(t)}
            onclick={() => (remove = remove.includes(t) ? remove.filter((r) => r !== t) : [...remove, t])}>{t} <X /></Button>
        {/each}
      </div>
    </div>
  {/if}
</Sheet>
