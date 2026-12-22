<script lang="ts">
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

  const focus = (el: HTMLInputElement) => el.select()
</script>

{#if item.counting === 'rough'}
  <select class="qty" aria-label="Füllstand von {item.name}" value={qty} disabled={busy}
    onchange={(e) => send({ qty: Number(e.currentTarget.value) })}>
    {#each levels as l, n}<option value={n}>{l}</option>{/each}
  </select>
{:else if editing}
  <form onsubmit={save}>
    <input class="qty" inputmode="decimal" aria-label="Neue Menge von {item.name}" bind:value={text} {@attach focus} />
    <button class="main" disabled={parseQty(text) === null}>OK</button>
  </form>
{:else}
  <div class="stepper">
    <button aria-label="{item.name}: eins entnehmen" disabled={busy || qty <= 0} onclick={() => send({ delta: -Math.min(1, qty) })}>−</button>
    <button class="value" aria-label="{amount(item, qty)}, Menge ändern" disabled={busy}
      onclick={() => { text = showQty(qty); editing = true }}>{amount(item, qty)}</button>
    <button aria-label="{item.name}: eins dazulegen" disabled={busy} onclick={() => send({ delta: 1 })}>+</button>
  </div>
{/if}

<style>
  .stepper, form { display: flex; gap: .25rem; align-items: center; }
  .stepper button { padding: 0; width: 2.75rem; font-size: 1.2rem; }
  .stepper button.value { width: auto; min-width: 4.5rem; padding: 0 .4rem; font-size: 1rem; border-color: transparent; background: none; }
</style>
