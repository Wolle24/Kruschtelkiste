<script lang="ts">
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

<div class="narrow">
<h1>Kruschtelkiste</h1>
{#if app.setup}
  <p>Willkommen! Lege den ersten Benutzer an. Den Einrichtungscode findest du im Log des Containers.</p>
{/if}
<form onsubmit={submit}>
  {#if app.setup}
    <label>Einrichtungscode <input bind:value={code} required autocomplete="off" autocapitalize="characters" /></label>
  {/if}
  <label>Name <input bind:value={name} required autocomplete="username" autocapitalize="none" /></label>
  <label>Passwort
    <input type="password" bind:value={password} required autocomplete={app.setup ? 'new-password' : 'current-password'} />
    {#if app.setup}<span class="hint small quiet">Mindestens 10 Zeichen</span>{/if}
  </label>
  <button class="main" disabled={busy}>{app.setup ? 'Loslegen' : 'Anmelden'}</button>
</form>
</div>
