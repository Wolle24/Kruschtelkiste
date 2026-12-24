<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import KeyRound from '@lucide/svelte/icons/key-round'
  import LogOut from '@lucide/svelte/icons/log-out'
  import Printer from '@lucide/svelte/icons/printer'
  import UserPlus from '@lucide/svelte/icons/user-plus'
  import Head from '../parts/Head.svelte'
  import Labelled from '../parts/Labelled.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Sheet from '../parts/Sheet.svelte'
  import { api, app, ask, attempt, type User } from '../lib.svelte'

  let users = $state<User[]>([])
  let old = $state('')
  let next = $state('')
  let name = $state('')
  let password = $state('')
  let adding = $state(false)
  let changing = $state(false)
  const load = async () => { users = await api('GET', '/users') }
  attempt(load)

  const logout = () =>
    attempt(async () => {
      await api('POST', '/logout')
      app.user = null
    })

  const change = () =>
    attempt(async () => {
      await api('POST', '/password', { old, new: next })
      app.user = null
    }, 'Passwort geändert. Bitte neu anmelden.')

  async function add() {
    const ok = await attempt(async () => {
      await api('POST', '/users', { name, password })
      await load()
    }, 'Benutzer angelegt')
    if (!ok) return
    name = password = ''
    adding = false
  }

  const remove = async (u: User) =>
    (await ask({ title: `Benutzer „${u.name}“ löschen?`, action: 'Löschen', danger: true })) &&
    attempt(async () => {
      await api('DELETE', `/users/${u.id}`)
      await load()
    }, 'Benutzer gelöscht')
</script>

<div class="max-w-3xl">
  <Head title="Mehr" />
  <Rows>
    <Row><span class="flex-1">Angemeldet als <strong>{app.user?.name}</strong></span></Row>
    <Row><Button variant="ghost" class="-mx-2 flex-1 justify-start" href="/etiketten"><Printer /> Etiketten drucken</Button></Row>
    <Row><Button variant="ghost" class="-mx-2 flex-1 justify-start" onclick={() => (changing = true)}><KeyRound /> Passwort ändern</Button></Row>
    <Row><Button variant="ghost" class="-mx-2 flex-1 justify-start text-destructive" onclick={logout}><LogOut /> Abmelden</Button></Row>
  </Rows>

  <h2 class="section-title mt-8">Benutzer</h2>
  <Rows>
    {#each users as u (u.id)}
      <Row><span class="flex-1">{u.name}</span>{#if u.id !== app.user?.id}<Button variant="destructive" size="sm" onclick={() => remove(u)}>Löschen</Button>{/if}</Row>
    {/each}
  </Rows>
  <p class="quiet my-3 px-1">Alle Benutzer sehen und ändern denselben Bestand.</p>
  <Button variant="secondary" onclick={() => (adding = true)}><UserPlus /> Benutzer anlegen</Button>
</div>

<Sheet bind:open={adding} title="Benutzer anlegen" action="Anlegen" submit={add}>
  <Labelled label="Name">{#snippet children(id)}<Input {id} bind:value={name} required autocomplete="off" autocapitalize="none" />{/snippet}</Labelled>
  <Labelled label="Passwort" hint="Mindestens 10 Zeichen">
    {#snippet children(id)}<Input {id} type="password" bind:value={password} required minlength={10} autocomplete="new-password" />{/snippet}
  </Labelled>
</Sheet>

<Sheet bind:open={changing} title="Passwort ändern" action="Ändern" submit={change}>
  <Labelled label="Bisheriges Passwort">
    {#snippet children(id)}<Input {id} type="password" bind:value={old} required autocomplete="current-password" />{/snippet}
  </Labelled>
  <Labelled label="Neues Passwort" hint="Mindestens 10 Zeichen. Danach meldest du dich überall neu an.">
    {#snippet children(id)}<Input {id} type="password" bind:value={next} required minlength={10} autocomplete="new-password" />{/snippet}
  </Labelled>
</Sheet>
