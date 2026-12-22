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
  <ul>
    {#each children.get(parent) ?? [] as place (place.id)}{@render row(place)}{/each}
  </ul>
{/snippet}

{#snippet row(place: Location)}
  <li>
    <div>
      {#if children.has(place.id)}
        <button aria-expanded={expanded(place.id)} aria-label="Orte in {place.name}" disabled={around.includes(place.id)} onclick={() => toggle(place.id)}>
          <span class={{ expanded: expanded(place.id) }}>›</span>
        </button>
      {:else}<span class="gap"></span>{/if}
      <a href="/orte/{place.id}" aria-current={place.id === current ? 'page' : undefined}>{place.name}</a>
      {#if place.items}<span class="small quiet" title="Artikel direkt an diesem Ort">{place.items}</span>{/if}
    </div>
    {#if expanded(place.id) && children.has(place.id)}{@render branch(place.id)}{/if}
  </li>
{/snippet}

{#if app.places?.length}
  {@render branch(null)}
{:else if app.places}
  <p class="small quiet">Noch keiner</p>
{/if}

<style>
  ul { list-style: none; margin: 0; padding: 0; }
  ul ul { padding-left: .9rem; }
  div { display: flex; align-items: center; padding-right: .6rem; }
  a { flex: 1; min-width: 0; padding: .55rem .4rem; border-radius: .5rem; color: inherit; text-decoration: none; overflow-wrap: anywhere; }
  a[aria-current] { background: var(--bg); color: var(--main); font-weight: 700; }
  button, .gap { flex: none; width: 2rem; min-height: 2.5rem; padding: 0; border: 0; background: none; font-size: 1.3rem; color: var(--quiet); }
  button span { transition: rotate .15s; }
  .expanded { rotate: 90deg; }
  p { padding: 0 .75rem; }
  @media (hover: hover) { a:hover { text-decoration: underline; } }
</style>
