<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import { Input } from '$lib/components/ui/input'
  import { Textarea } from '$lib/components/ui/textarea'
  import Printer from '@lucide/svelte/icons/printer'
  import Head from '../parts/Head.svelte'
  import Labelled from '../parts/Labelled.svelte'
  import { api, attempt, go, say, shrink, type LocationDetail } from '../lib.svelte'
  import NewPhoto from '../parts/NewPhoto.svelte'
  import PlaceSelect from '../parts/PlaceSelect.svelte'

  let { id }: { id?: number } = $props()
  let name = $state('')
  let notes = $state('')
  let parent = $state<number | null>(Number(new URLSearchParams(location.search).get('in')) || null)
  let photo = $state<File | null>(null)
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
      // Shrink first: a broken picture should not leave a half-finished place behind.
      const shrunk = photo ? await shrink(photo) : null
      if (id) await api('PUT', `/locations/${id}`, body)
      const target = id ?? (await api<{ id: number }>('POST', '/locations', body)).id
      say('Gespeichert')
      // The place is saved by now, so a failed photo must not keep the form open for a second try.
      if (shrunk) await attempt(() => api('PUT', `/locations/${target}/photo`, shrunk))
      // The second button goes on to the label; the place is saved either way.
      if (print) {
        const { code } = await api<{ code: string }>('GET', `/locations/${target}`)
        return go('/etiketten?codes=' + code, true)
      }
      go(`/orte/${target}`, true)
    })
    busy = false
  }
</script>

<Head title={id ? 'Ort bearbeiten' : 'Ort anlegen'} />
{#if ready}
  <form class="grid max-w-2xl gap-6" onsubmit={save}>
    <div class="panel grid gap-5 p-5">
      <Labelled label="Name">{#snippet children(id)}<Input {id} bind:value={name} required maxlength={200} placeholder="z. B. Box 1" />{/snippet}</Labelled>
      <PlaceSelect bind:value={parent} label="Liegt in" empty="Ganz oben" without={id ?? null} />
      <Labelled label="Notiz">{#snippet children(id)}<Textarea {id} rows={3} bind:value={notes} />{/snippet}</Labelled>
      {#if !id}<NewPhoto bind:photo {busy} />{/if}
    </div>
    <div class="flex flex-wrap gap-2">
      <Button type="submit" size="lg" disabled={busy}>Speichern</Button>
      {#if !id}<Button type="submit" size="lg" variant="secondary" value="print" disabled={busy}><Printer /> Speichern und Etikett drucken</Button>{/if}
    </div>
  </form>
{/if}
