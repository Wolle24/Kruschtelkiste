<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Checkbox } from '$lib/components/ui/checkbox'
  import { Input } from '$lib/components/ui/input'
  import * as Select from '$lib/components/ui/native-select'
  import PackageOpen from '@lucide/svelte/icons/package-open'
  import Plus from '@lucide/svelte/icons/plus'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Search from '../parts/Search.svelte'
  import { amount, api, ask, attempt, go, levels, parseQty, pathText, showQty, type Item, type ItemWithPlaces, type LocationDetail } from '../lib.svelte'

  let { id }: { id: number } = $props()
  type Line = { item: Item; before: number; text: string; checked: boolean }

  let place = $state<LocationDetail | null>(null)
  let rows = $state<Line[]>([])
  let query = $state('')
  let found = $state<ItemWithPlaces[]>([])
  let busy = $state(false)

  $effect(() => {
    attempt(async () => {
      const l = await api<LocationDetail>('GET', `/locations/${id}`)
      rows = l.contents.map((c) => ({ item: c, before: c.qty, text: showQty(c.qty), checked: false }))
      place = l
    })
  })

  $effect(() => {
    const q = query.trim()
    if (!q) {
      found = []
      return
    }
    let stale = false
    const timer = setTimeout(async () => {
      const all = await api<ItemWithPlaces[]>('GET', '/items?q=' + encodeURIComponent(q)).catch(() => [])
      if (!stale) found = all.filter((i) => !rows.some((r) => r.item.id === i.id)).slice(0, 6)
    }, 200)
    return () => {
      stale = true
      clearTimeout(timer)
    }
  })

  const after = (r: Line) => {
    const qty = parseQty(r.text)
    return qty === null ? '?' : amount(r.item, qty)
  }

  function add(item: Item) {
    rows.push({ item, before: 0, text: item.counting === 'rough' ? '2' : '1', checked: true })
    query = ''
  }

  const changes = $derived(rows.filter((r) => parseQty(r.text) !== r.before))
  const broken = $derived(rows.some((r) => parseQty(r.text) === null))
  const left = $derived(rows.filter((r) => !r.checked).length)

  async function save() {
    if (left && !(await ask({ title: `${left} Artikel sind noch nicht geprüft`, text: 'Ihre Mengen bleiben, wie sie sind.', action: 'Trotzdem speichern' }))) return
    busy = true
    // Only what was counted is sent, so a booking made meanwhile elsewhere stays untouched.
    const counts = rows.filter((r) => r.checked).map((r) => ({ item_id: r.item.id, qty: parseQty(r.text) }))
    await attempt(async () => {
      await api('POST', `/locations/${id}/inventory`, { counts })
      go(`/orte/${id}`, true)
    }, 'Inventar gespeichert')
    busy = false
  }
</script>

{#if place}
  <div class="max-w-3xl">
    <p class="quiet mb-1">{pathText(place.path)}</p>
    <Head title="Inventar: {place.name}" />
    <p class="quiet mb-4 px-1">Hake ab, was stimmt, oder trage die richtige Menge ein. Was fehlt, setzt du auf 0.</p>

    {#if rows.length}
      <Rows>
        {#each rows as r (r.item.id)}
          <Row>
            <Checkbox id="r{r.item.id}" class="size-6 rounded-full [&_svg]:size-4!" bind:checked={r.checked} />
            <label for="r{r.item.id}" class="min-w-0 flex-1 py-1.5 font-medium wrap-anywhere">{r.item.name}</label>
            {#if r.item.counting === 'rough'}
              <Select.Root class="w-28" aria-label="Füllstand von {r.item.name}" bind:value={r.text} onchange={() => (r.checked = true)}>
                {#each levels as l, n}<Select.Option value={String(n)}>{l}</Select.Option>{/each}
              </Select.Root>
            {:else}
              <Input class="w-20 text-right" inputmode="decimal" aria-label="Menge von {r.item.name}" aria-invalid={parseQty(r.text) === null}
                bind:value={r.text} oninput={() => (r.checked = true)} />
              <span class="quiet w-12 truncate">{r.item.unit}</span>
            {/if}
          </Row>
        {/each}
      </Rows>
    {:else}
      <Nothing icon={PackageOpen} title="Laut Liste ist hier nichts" text="Füge hinzu, was du findest." />
    {/if}

    <h2 class="section-title">Liegt noch etwas drin?</h2>
    <Search bind:value={query} label="Artikel suchen" placeholder="Artikel suchen" />
    {#if found.length}
      <Rows class="mt-3">
        {#each found as i (i.id)}
          <Row><span class="min-w-0 flex-1 wrap-anywhere">{i.name}</span><Button variant="secondary" size="sm" onclick={() => add(i)}><Plus /> Hinzufügen</Button></Row>
        {/each}
      </Rows>
    {:else if query.trim()}
      <p class="quiet mt-3 px-1">Nichts gefunden. Neue Artikel legst du nach dem Speichern über „Etwas hineinlegen“ an.</p>
    {/if}

    {#if changes.length}
      <h2 class="section-title">Abweichungen</h2>
      <Rows>
        {#each changes as r (r.item.id)}
          <Row><span class="min-w-0 flex-1 wrap-anywhere">{r.item.name}</span><span class="text-sm tabular-nums">{amount(r.item, r.before)} → {after(r)}</span></Row>
        {/each}
      </Rows>
    {/if}
    <div class="mt-6 flex flex-wrap items-center gap-3">
      <Button size="lg" disabled={busy || broken || left === rows.length} onclick={save}>Inventar speichern</Button>
      <Button size="lg" variant="secondary" href="/orte/{id}">Abbrechen</Button>
      {#if left}<span class="quiet">{left} noch offen</span>{/if}
    </div>
  </div>
{/if}
