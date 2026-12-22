<script lang="ts">
  import { api, app, attempt, go, loadPlaces, say } from './lib.svelte'
  import Dashboard from './pages/Dashboard.svelte'
  import Items from './pages/Items.svelte'
  import PlaceTree from './parts/PlaceTree.svelte'
  import Code from './pages/Code.svelte'
  import Inventory from './pages/Inventory.svelte'
  import Item from './pages/Item.svelte'
  import ItemForm from './pages/ItemForm.svelte'
  import Labels from './pages/Labels.svelte'
  import Login from './pages/Login.svelte'
  import Place from './pages/Place.svelte'
  import PlaceForm from './pages/PlaceForm.svelte'
  import Places from './pages/Places.svelte'
  import Reorder from './pages/Reorder.svelte'
  import Settings from './pages/Settings.svelte'

  let ready = $state(false)

  async function start() {
    try {
      const s = await api<{ setup: boolean; user: typeof app.user }>('GET', '/status')
      app.setup = s.setup
      app.user = s.user
      ready = true
    } catch (e) {
      say((e as Error).message, true)
    }
  }
  start()

  $effect(() => {
    if (app.user) attempt(loadPlaces)
  })

  // Plain links stay plain links; this only keeps the page from reloading.
  function click(e: MouseEvent) {
    const a = (e.target as Element).closest?.('a')
    if (!a || e.defaultPrevented || e.button || e.metaKey || e.ctrlKey || e.shiftKey || a.origin !== location.origin || a.target) return
    e.preventDefault()
    go(a.pathname + a.search)
  }

  const parts = $derived(app.path.split('/').filter(Boolean))
  const id = $derived(Number(parts[1]))
  const tabs = [
    { path: '/', text: 'Start', on: undefined },
    { path: '/orte', text: 'Orte', on: 'orte' },
    { path: '/artikel', text: 'Artikel', on: 'artikel' },
    { path: '/nachbestellen', text: 'Bestellen', on: 'nachbestellen' },
    { path: '/einstellungen', text: 'Mehr', on: 'einstellungen' },
  ]
</script>

<svelte:window onpopstate={() => (app.path = location.pathname)} />
<svelte:document onclick={click} />

<div class={{ shell: ready && app.user }}>
<main>
  {#if !ready}
    {#if app.problem}<button onclick={start}>Noch einmal versuchen</button>{/if}
  {:else if !app.user}
    <Login />
  {:else}
    {#key app.path}
      {#if !parts.length}<Dashboard />
      {:else if parts[0] === 'o' && parts[1]}<Code code={parts[1]} />
      {:else if parts[0] === 'orte' && !parts[1]}<Places />
      {:else if app.path === '/orte/neu'}<PlaceForm />
      {:else if parts[0] === 'orte' && parts[2] === 'bearbeiten'}<PlaceForm {id} />
      {:else if parts[0] === 'orte' && parts[2] === 'inventar'}<Inventory {id} />
      {:else if parts[0] === 'orte'}<Place {id} />
      {:else if parts[0] === 'artikel' && !parts[1]}<Items />
      {:else if app.path === '/artikel/neu'}<ItemForm />
      {:else if parts[0] === 'artikel' && parts[2] === 'bearbeiten'}<ItemForm {id} />
      {:else if parts[0] === 'artikel' && parts[1]}<Item {id} />
      {:else if parts[0] === 'nachbestellen'}<Reorder />
      {:else if parts[0] === 'etiketten'}<Labels />
      {:else if parts[0] === 'einstellungen'}<Settings />
      {:else}<h1>Diese Seite gibt es nicht</h1><a href="/">Zur Suche</a>
      {/if}
    {/key}
  {/if}
</main>

{#if ready && app.user}
  <div class="side">
  <a class="brand" href="/"><img src="/icon.svg" alt="" /> Kruschtelkiste</a>
  <nav aria-label="Hauptmenü">
    {#each tabs as t}
      <a href={t.path} aria-current={t.on === parts[0] ? 'page' : undefined}>{t.text}</a>
    {/each}
  </nav>
  <div class="tree">
    <h2>Orte</h2>
    <PlaceTree current={parts[0] === 'orte' ? id : 0} />
  </div>
  </div>
{/if}
</div>
<div aria-live="polite">
  {#if app.message}<div class={['message', { problem: app.problem }]}>{app.message}</div>{/if}
</div>

<style>
  .brand, .tree { display: none; }
  nav {
    position: fixed; inset: auto 0 0; display: flex; justify-content: center; background: var(--card);
    border-top: 1px solid var(--line); padding-bottom: env(safe-area-inset-bottom);
  }
  nav a { flex: 1; max-width: 11rem; padding: 1rem .25rem; text-align: center; text-decoration: none; color: var(--quiet); border-top: 3px solid transparent; }
  @media (min-width: 48rem) {
    .shell { display: grid; grid-template-columns: 11rem minmax(0, 1fr); }
    .shell main { grid-area: 1 / 2; width: 100%; }
    .side {
      grid-area: 1 / 1; position: sticky; top: 0; height: 100dvh; overflow-y: auto; padding: 1.25rem .75rem;
      background: var(--card); border-right: 1px solid var(--line);
    }
    .brand { display: flex; align-items: center; gap: .5rem; padding: 0 .25rem; margin-bottom: 1.25rem; color: inherit; font-weight: 700; text-decoration: none; }
    .brand img { width: 1.8rem; }
    nav { position: static; flex-direction: column; background: none; border: 0; padding: 0; }
    nav a { flex: none; max-width: none; padding: .65rem .75rem; text-align: left; border: 0; border-radius: .6rem; }
    nav a[aria-current] { background: var(--bg); }
  }
  @media (min-width: 64rem) {
    .shell { grid-template-columns: 17rem minmax(0, 1fr); }
    .tree { display: block; margin-top: 1.5rem; padding-top: .25rem; border-top: 1px solid var(--line); }
    .tree h2 { margin: 1rem .75rem .25rem; color: var(--quiet); font-size: .875rem; }
  }
  nav a[aria-current] { color: var(--main); font-weight: 700; border-color: var(--main); }
</style>
