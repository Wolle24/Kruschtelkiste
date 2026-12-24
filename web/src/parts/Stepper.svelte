<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import * as Select from '$lib/components/ui/native-select'
  import Minus from '@lucide/svelte/icons/minus'
  import Plus from '@lucide/svelte/icons/plus'
  import { amount, api, attempt, levels, parseQty, showQty, type Item } from '../lib.svelte'

  let { item, place, qty, changed }: { item: Item; place: number; qty: number; changed: () => unknown } = $props()

  let busy = $state(false)
  let editing = $state(false)
  let text = $state('')

  async function send(body: object, done = '') {
    busy = true
    await attempt(async () => {
      await api('POST', `/items/${item.id}/stock`, { location_id: place, ...body })
      await changed()
    }, done)
    busy = false
  }

  function save(e: Event) {
    e.preventDefault()
    const value = parseQty(text)
    if (value === null) return
    editing = false
    send({ qty: value }, 'Menge korrigiert')
  }

  let field = $state<HTMLInputElement | null>(null)
  $effect(() => field?.select())
</script>

{#if item.counting === 'rough'}
  <Select.Root class="w-28" aria-label="Füllstand von {item.name}" value={qty} disabled={busy}
    onchange={(e) => send({ qty: Number(e.currentTarget.value) })}>
    {#each levels as l, n}<Select.Option value={n}>{l}</Select.Option>{/each}
  </Select.Root>
{:else if editing}
  <form onsubmit={save} class="flex items-center gap-2">
    <Input class="w-24 text-right" inputmode="decimal" aria-label="Neue Menge von {item.name}" bind:value={text} bind:ref={field} />
    <Button type="submit" disabled={parseQty(text) === null}>OK</Button>
  </form>
{:else}
  <div class="flex items-center rounded-full bg-secondary p-0.5">
    <Button variant="ghost" size="icon-sm" data-square class="hover:bg-card" aria-label="{item.name}: eins entnehmen" disabled={busy || qty <= 0}
      onclick={() => send({ delta: -Math.min(1, qty) })}><Minus /></Button>
    <Button variant="ghost" size="sm" class="min-w-20 px-2 tabular-nums hover:bg-card" aria-label="{amount(item, qty)}, Menge ändern" disabled={busy}
      onclick={() => { text = showQty(qty); editing = true }}>{amount(item, qty)}</Button>
    <Button variant="ghost" size="icon-sm" data-square class="hover:bg-card" aria-label="{item.name}: eins dazulegen" disabled={busy}
      onclick={() => send({ delta: 1 })}><Plus /></Button>
  </div>
{/if}
