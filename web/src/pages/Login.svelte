<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import Labelled from '../parts/Labelled.svelte'
  import { api, app, attempt, type User } from '../lib.svelte'

  let code = $state('')
  let name = $state('')
  let password = $state('')
  let busy = $state(false)

  async function submit(e: Event) {
    e.preventDefault()
    busy = true
    await attempt(async () => {
      const res = await api<{ user: User }>('POST', app.setup ? '/setup' : '/login', { code, name, password })
      app.setup = false
      app.user = res.user
    })
    busy = false
  }
</script>

<div class="w-full max-w-sm">
  <div class="mb-6 text-center">
    <img src="/icon.svg" alt="" class="mx-auto mb-4 size-16" />
    <h1 class="text-2xl font-bold tracking-tight">Kruschtelkiste</h1>
    {#if app.setup}<p class="quiet mt-2">Willkommen! Lege den ersten Benutzer an. Den Einrichtungscode findest du im Log des Containers.</p>{/if}
  </div>
  <form onsubmit={submit} class="panel grid gap-5 p-6">
    {#if app.setup}
      <Labelled label="Einrichtungscode">
        {#snippet children(id)}<Input {id} bind:value={code} required autocomplete="off" autocapitalize="characters" />{/snippet}
      </Labelled>
    {/if}
    <Labelled label="Name">
      {#snippet children(id)}<Input {id} bind:value={name} required autocomplete="username" autocapitalize="none" />{/snippet}
    </Labelled>
    <Labelled label="Passwort" hint={app.setup ? 'Mindestens 10 Zeichen' : ''}>
      {#snippet children(id)}<Input {id} type="password" bind:value={password} required autocomplete={app.setup ? 'new-password' : 'current-password'} />{/snippet}
    </Labelled>
    <Button type="submit" size="lg" disabled={busy}>{app.setup ? 'Loslegen' : 'Anmelden'}</Button>
  </form>
</div>
