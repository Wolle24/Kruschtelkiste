<script lang="ts">
  import { api, app, go, say } from './lib.svelte'
  import Code from './pages/Code.svelte'
  import Inventory from './pages/Inventory.svelte'
  import Item from './pages/Item.svelte'
  import ItemForm from './pages/ItemForm.svelte'
  import Login from './pages/Login.svelte'
  import Place from './pages/Place.svelte'
  import PlaceForm from './pages/PlaceForm.svelte'
  import Places from './pages/Places.svelte'
  import Reorder from './pages/Reorder.svelte'
  import Search from './pages/Search.svelte'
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
    { path: '/', text: 'Suche', on: ['artikel', undefined] },
    { path: '/orte', text: 'Orte', on: ['orte'] },
    { path: '/nachbestellen', text: 'Bestellen', on: ['nachbestellen'] },
    { path: '/einstellungen', text: 'Mehr', on: ['einstellungen'] },
  ]
</script>

<svelte:window onpopstate={() => (app.path = location.pathname)} />
<svelte:document onclick={click} />

<main>
  {#if !ready}
    {#if app.problem}<button onclick={start}>Noch einmal versuchen</button>{/if}
  {:else if !app.user}
    <Login />
  {:else}
    {#key app.path}
      {#if !parts.length}<Search />
      {:else if parts[0] === 'o' && parts[1]}<Code code={parts[1]} />
      {:else if parts[0] === 'orte' && !parts[1]}<Places />
      {:else if app.path === '/orte/neu'}<PlaceForm />
      {:else if parts[0] === 'orte' && parts[2] === 'bearbeiten'}<PlaceForm {id} />
      {:else if parts[0] === 'orte' && parts[2] === 'inventar'}<Inventory {id} />
      {:else if parts[0] === 'orte'}<Place {id} />
      {:else if app.path === '/artikel/neu'}<ItemForm />
      {:else if parts[0] === 'artikel' && parts[2] === 'bearbeiten'}<ItemForm {id} />
      {:else if parts[0] === 'artikel' && parts[1]}<Item {id} />
      {:else if parts[0] === 'nachbestellen'}<Reorder />
      {:else if parts[0] === 'einstellungen'}<Settings />
      {:else}<h1>Diese Seite gibt es nicht</h1><a href="/">Zur Suche</a>
      {/if}
    {/key}
  {/if}
</main>

{#if ready && app.user}
  <nav aria-label="Hauptmenü">
    {#each tabs as t}
      <a href={t.path} aria-current={t.on.includes(parts[0]) ? 'page' : undefined}>{t.text}</a>
    {/each}
  </nav>
{/if}
<div aria-live="polite">
  {#if app.message}<div class={['message', { problem: app.problem }]}>{app.message}</div>{/if}
</div>

<style>
  nav {
    position: fixed; inset: auto 0 0; display: flex; justify-content: center; background: var(--card);
    border-top: 1px solid var(--line); padding-bottom: env(safe-area-inset-bottom);
  }
  nav a { flex: 1; max-width: 11rem; padding: 1rem .25rem; text-align: center; text-decoration: none; color: var(--quiet); border-top: 3px solid transparent; }
  nav a[aria-current] { color: var(--main); font-weight: 700; border-color: var(--main); }
</style>
