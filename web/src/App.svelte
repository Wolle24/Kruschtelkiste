<script lang="ts">
  import { Button, buttonVariants } from '$lib/components/ui/button'
  import * as Alert from '$lib/components/ui/alert-dialog'
  import { Toaster } from '$lib/components/ui/sonner'
  import Archive from '@lucide/svelte/icons/archive'
  import House from '@lucide/svelte/icons/house'
  import Package from '@lucide/svelte/icons/package'
  import Settings2 from '@lucide/svelte/icons/settings'
  import ShoppingCart from '@lucide/svelte/icons/shopping-cart'
  import { api, app, attempt, go, loadPlaces, say } from './lib.svelte'
  import Dashboard from './pages/Dashboard.svelte'
  import Items from './pages/Items.svelte'
  import Head from './parts/Head.svelte'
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
  import Naming from './pages/Naming.svelte'
  import Scan from './pages/Scan.svelte'
  import Settings from './pages/Settings.svelte'

  let ready = $state(false)
  let failed = $state(false)

  async function start() {
    failed = false
    try {
      const s = await api<{ setup: boolean; user: typeof app.user }>('GET', '/status')
      app.setup = s.setup
      app.user = s.user
      ready = true
    } catch (e) {
      failed = true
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
    { path: '/', text: 'Start', icon: House, on: undefined },
    { path: '/orte', text: 'Orte', icon: Archive, on: 'orte' },
    { path: '/artikel', text: 'Artikel', icon: Package, on: 'artikel' },
    { path: '/nachbestellen', text: 'Bestellen', icon: ShoppingCart, on: 'nachbestellen' },
    { path: '/einstellungen', text: 'Mehr', icon: Settings2, on: 'einstellungen' },
  ]

  // Keeps the last question while the dialog fades out.
  let asked = $state(app.question)
  $effect(() => { if (app.question) asked = app.question })

  function answer(yes: boolean) {
    app.question?.answer(yes)
    app.question = null
  }
</script>

<svelte:window onpopstate={() => (app.path = location.pathname)} />
<svelte:document onclick={click} />

{#if ready && app.user}
  <div class="md:grid md:grid-cols-[13rem_minmax(0,1fr)] lg:grid-cols-[18rem_minmax(0,1fr)]">
    <!-- A floating bar on the phone, a side bar from the tablet up. -->
    <div class="side md:sticky md:top-0 md:h-dvh md:overflow-y-auto md:border-r md:bg-card md:p-4">
      <a class="mb-5 hidden items-center gap-2.5 px-2 pt-1 font-semibold md:flex" href="/"><img src="/icon.svg" alt="" class="size-8" /> Kruschtelkiste</a>
      <nav aria-label="Hauptmenü"
        class="fixed inset-x-3 bottom-[max(0.75rem,env(safe-area-inset-bottom))] z-10 mx-auto flex max-w-lg justify-between rounded-full bg-popover/75 p-1.5 shadow-lg ring-1 ring-foreground/10 backdrop-blur-xl backdrop-saturate-150 md:static md:flex-col md:gap-1 md:rounded-none md:bg-transparent md:p-0 md:shadow-none md:ring-0 md:backdrop-blur-none">
        {#each tabs as t}
          <a href={t.path} aria-current={t.on === parts[0] ? 'page' : undefined}
            class="flex min-w-0 flex-1 flex-col items-center gap-0.5 rounded-full px-1 py-1.5 text-[0.7rem] font-medium text-muted-foreground transition-colors hover:text-foreground aria-[current]:bg-accent aria-[current]:text-primary md:flex-none md:flex-row md:gap-3 md:rounded-2xl md:px-3 md:py-2.5 md:text-sm md:hover:bg-muted md:aria-[current]:bg-accent">
            <t.icon class="size-5" /> {t.text}
          </a>
        {/each}
      </nav>
      <div class="tree mt-6 hidden border-t pt-5 lg:block">
        <h2 class="mb-1.5 px-3 text-xs font-semibold text-muted-foreground">Orte</h2>
        <PlaceTree current={parts[0] === 'orte' ? id : 0} />
      </div>
    </div>

    <!-- Columns depend on the room next to the side bar, not on the size of the screen. -->
    <main class="@container mx-auto w-full max-w-6xl px-4 pt-6 pb-32 md:px-8 md:py-10">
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
        {:else if parts[0] === 'scannen'}<Scan take={parts[1] === 'entnahme'} />
        {:else if parts[0] === 'benennen'}<Naming />
        {:else if parts[0] === 'etiketten'}<Labels />
        {:else if parts[0] === 'einstellungen'}<Settings />
        {:else}<Head title="Diese Seite gibt es nicht" /><Button href="/">Zur Startseite</Button>
        {/if}
  {/key}
    </main>
  </div>
{:else}
  <main class="grid min-h-dvh place-items-center p-4">
    {#if ready}<Login />{:else if failed}<Button onclick={start}>Noch einmal versuchen</Button>{/if}
  </main>
{/if}

<Alert.Root bind:open={() => app.question !== null, (open) => { if (!open) answer(false) }}>
  <Alert.Content>
    <Alert.Header>
      <Alert.Title>{asked?.title}</Alert.Title>
      {#if asked?.text}<Alert.Description>{asked.text}</Alert.Description>{/if}
    </Alert.Header>
    <Alert.Footer>
      <Alert.Cancel>Abbrechen</Alert.Cancel>
      <Alert.Action class={buttonVariants({ variant: asked?.danger ? 'destructive' : 'default' })} onclick={() => answer(true)}>{asked?.action}</Alert.Action>
    </Alert.Footer>
  </Alert.Content>
</Alert.Root>
<!-- On the phone above the floating bar. -->
<Toaster position="bottom-center" mobileOffset={{ bottom: '6.5rem' }} />
