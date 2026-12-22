<script lang="ts">
  import { api, app, attempt, type User } from '../lib.svelte'

  let users = $state<User[]>([])
  let old = $state('')
  let next = $state('')
  let name = $state('')
  let password = $state('')
  const load = async () => { users = await api('GET', '/users') }
  attempt(load)

  const logout = () =>
    attempt(async () => {
      await api('POST', '/logout')
      app.user = null
    })

  function change(e: Event) {
    e.preventDefault()
    attempt(async () => {
      await api('POST', '/password', { old, new: next })
      app.user = null
    }, 'Passwort geändert. Bitte neu anmelden.')
  }

  async function add(e: Event) {
    e.preventDefault()
    const ok = await attempt(async () => {
      await api('POST', '/users', { name, password })
      await load()
    }, 'Benutzer angelegt')
    if (ok) name = password = ''
  }

  const remove = (u: User) =>
    confirm(`Benutzer „${u.name}“ löschen?`) &&
    attempt(async () => {
      await api('DELETE', `/users/${u.id}`)
      await load()
    }, 'Benutzer gelöscht')
</script>

<div class="narrow">
<h1>Mehr</h1>
<div class="bar"><span>Angemeldet als <strong>{app.user?.name}</strong></span><button class="right" onclick={logout}>Abmelden</button></div>

<div class="bar"><a class="button" href="/etiketten">Etiketten drucken</a></div>

<h2>Benutzer</h2>
<p class="small quiet">Alle Benutzer sehen und ändern denselben Bestand.</p>
<ul class="list">
  {#each users as u (u.id)}
    <li><span class="text">{u.name}</span>{#if u.id !== app.user?.id}<button class="bad" onclick={() => remove(u)}>Löschen</button>{/if}</li>
  {/each}
</ul>
<details>
  <summary>Benutzer anlegen</summary>
  <form onsubmit={add}>
    <label>Name <input bind:value={name} required autocomplete="off" autocapitalize="none" /></label>
    <label>Passwort <input type="password" bind:value={password} required minlength="10" autocomplete="new-password" /></label>
    <button class="main">Anlegen</button>
  </form>
</details>
<details>
  <summary>Passwort ändern</summary>
  <form onsubmit={change}>
    <label>Bisheriges Passwort <input type="password" bind:value={old} required autocomplete="current-password" /></label>
    <label>Neues Passwort <input type="password" bind:value={next} required minlength="10" autocomplete="new-password" />
      <span class="hint small quiet">Mindestens 10 Zeichen. Danach meldest du dich überall neu an.</span></label>
    <button class="main">Ändern</button>
  </form>
</details>
</div>

<style>
  summary { cursor: pointer; padding: .75rem 0; font-weight: 600; }
</style>
