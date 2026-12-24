<script module lang="ts">
  const key = 'offene-orte'

  function stored(): number[] {
    try {
      const v = JSON.parse(localStorage.getItem(key) ?? '[]')
      return Array.isArray(v) ? v : []
    } catch {
      return []
    }
  }
  let open = $state(stored())
</script>

<script lang="ts">
  import ChevronRight from '@lucide/svelte/icons/chevron-right'
  import { app, type Location } from '../lib.svelte'

  let { current = 0 }: { current?: number } = $props()

  const children = $derived(Map.groupBy(app.places ?? [], (l) => l.parent_id))
  // Everything around the current place stays open, whatever was folded before.
  const around = $derived.by(() => {
    const parent = new Map((app.places ?? []).map((l) => [l.id, l.parent_id]))
    const out: number[] = []
    for (let id = parent.get(current); id; id = parent.get(id)) out.push(id)
    return out
  })

  const expanded = (id: number) => open.includes(id) || around.includes(id)

  function toggle(id: number) {
    open = open.includes(id) ? open.filter((o) => o !== id) : [...open, id]
    localStorage.setItem(key, JSON.stringify(open))
  }
</script>

{#snippet branch(parent: number | null)}
  <ul class={parent === null ? '' : 'pl-4'}>
    {#each children.get(parent) ?? [] as place (place.id)}{@render row(place)}{/each}
  </ul>
{/snippet}

{#snippet row(place: Location)}
  <li>
    <div class="flex items-center">
      {#if children.has(place.id)}
        <button class="grid h-9 w-7 shrink-0 place-items-center rounded-lg text-muted-foreground disabled:opacity-60" aria-expanded={expanded(place.id)}
          aria-label="Orte in {place.name}" disabled={around.includes(place.id)} onclick={() => toggle(place.id)}>
          <ChevronRight class={['size-4 transition-transform', expanded(place.id) && 'rotate-90']} />
        </button>
      {:else}<span class="w-7 shrink-0"></span>{/if}
      <a href="/orte/{place.id}" aria-current={place.id === current ? 'page' : undefined}
        class="flex min-w-0 flex-1 items-center gap-2 rounded-xl px-2 py-2 text-sm hover:bg-muted aria-[current]:bg-accent aria-[current]:font-semibold aria-[current]:text-primary">
        <span class="min-w-0 flex-1 wrap-anywhere">{place.name}</span>
        {#if place.items}<span class="text-xs font-normal text-muted-foreground" title="Artikel direkt an diesem Ort">{place.items}</span>{/if}
      </a>
    </div>
    {#if expanded(place.id) && children.has(place.id)}{@render branch(place.id)}{/if}
  </li>
{/snippet}

{#if app.places?.length}
  {@render branch(null)}
{:else if app.places}
  <p class="quiet px-3">Noch keiner</p>
{/if}
