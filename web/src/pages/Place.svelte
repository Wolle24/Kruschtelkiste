<script lang="ts">
  import { api, attempt, go, loadPlaces, type LocationDetail } from '../lib.svelte'
  import Photo from '../parts/Photo.svelte'
  import Stepper from '../parts/Stepper.svelte'
  import Thumb from '../parts/Thumb.svelte'

  let { id }: { id: number } = $props()
  let place = $state<LocationDetail | null>(null)
  const load = async () => {
    place = await api('GET', `/locations/${id}`)
    await loadPlaces()
  }
  $effect(() => { attempt(load) })

  const remove = () =>
    confirm(`„${place!.name}“ löschen?`) &&
    attempt(async () => {
      await api('DELETE', `/locations/${id}`)
      go(place!.parent_id ? `/orte/${place!.parent_id}` : '/orte', true)
    }, 'Ort gelöscht')
</script>

{#if place}
  <p class="small">
    <a href="/orte">Orte</a>
    {#each place.path.slice(0, -1) as p}{' → '}<a href="/orte/{p.id}">{p.name}</a>{/each}
  </p>
  <h1>{place.name}</h1>
  {#if place.notes}<p class="notes">{place.notes}</p>{/if}

  <div class="cols">
  <div class="first">
  <h2>Inhalt</h2>
  {#if place.contents.length}
    <ul class="list">
      {#each place.contents as c (c.id)}
        <li>
          <Thumb photo={c.photo} />
          <a class="text" href="/artikel/{c.id}">
            <strong>{c.name}</strong>
            {#if c.low}<span class="badge">nachbestellen</span>{/if}
          </a>
          <Stepper item={c} place={id} qty={c.qty} changed={load} />
        </li>
      {/each}
    </ul>
  {:else}
    <p class="quiet">Hier liegt direkt nichts.</p>
  {/if}
  <div class="bar">
    <a class="button main" href="/artikel/neu?ort={id}">Etwas hineinlegen</a>
    <a class="button" href="/orte/{id}/inventar">Inventar</a>
  </div>

  <h2>Orte darin</h2>
  {#if place.children.length}
    <ul class="list">
      {#each place.children as c (c.id)}
        <li>
          <Thumb photo={c.photo} />
          <a class="text" href="/orte/{c.id}">{c.name}</a>
          {#if c.items}<span class="small quiet">{c.items} Artikel</span>{/if}
        </li>
      {/each}
    </ul>
  {/if}
  <div class="bar"><a class="button" href="/orte/neu?in={id}">Ort darin anlegen</a></div>

  </div>
  <aside>
  <h2>Über diesen Ort</h2>
  <p>Kurzcode <span class="code">{place.code}</span> · <a href="/etiketten?codes={place.code}">Etikett drucken</a></p>
  <Photo url="/locations/{id}/photo" photo={place.photo} name={place.name} changed={load} />
  <div class="bar">
    <a class="button" href="/orte/{id}/bearbeiten">Bearbeiten oder umhängen</a>
    <button class="bad" onclick={remove}>Löschen</button>
  </div>
  </aside>
  </div>
{/if}
