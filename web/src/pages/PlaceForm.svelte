<script lang="ts">
  import { api, attempt, go, type LocationDetail } from '../lib.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'

  let { id }: { id?: number } = $props()
  let name = $state('')
  let notes = $state('')
  let parent = $state<number | null>(Number(new URLSearchParams(location.search).get('in')) || null)
  // svelte-ignore state_referenced_locally
  let ready = $state(!id)
  let busy = $state(false)

  $effect(() => {
    if (id) attempt(async () => {
      const l = await api<LocationDetail>('GET', `/locations/${id}`)
      name = l.name
      notes = l.notes
      parent = l.parent_id
      ready = true
    })
  })

  async function save(e: SubmitEvent) {
    e.preventDefault()
    const print = (e.submitter as HTMLButtonElement | null)?.value === 'print'
    busy = true
    await attempt(async () => {
      const body = { name, notes, parent_id: parent }
      if (id) await api('PUT', `/locations/${id}`, body)
      const target = id ?? (await api<{ id: number }>('POST', '/locations', body)).id
      // The second button goes on to the label; the place is saved either way.
      if (print) {
        const { code } = await api<{ code: string }>('GET', `/locations/${target}`)
        return go('/etiketten?codes=' + code, true)
      }
      go(`/orte/${target}`, true)
    }, 'Gespeichert')
    busy = false
  }
</script>

<h1>{id ? 'Ort bearbeiten' : 'Ort anlegen'}</h1>
{#if ready}
  <form class="narrow" onsubmit={save}>
    <label>Name <input bind:value={name} required maxlength="200" placeholder="z. B. Box 1" /></label>
    <PlaceSelect bind:value={parent} label="Liegt in" empty="Ganz oben" without={id ?? null} />
    <label>Notiz <textarea rows="3" bind:value={notes}></textarea></label>
    <div class="bar">
      <button class="main" disabled={busy}>Speichern</button>
      {#if !id}<button value="print" disabled={busy}>Speichern und Etikett drucken</button>{/if}
    </div>
  </form>
{/if}
