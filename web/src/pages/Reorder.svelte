<script lang="ts">
  import { amount, api, attempt, say, type ItemWithPlaces } from '../lib.svelte'

  let items = $state<ItemWithPlaces[] | null>(null)
  attempt(async () => (items = await api('GET', '/reorder')))

  const text = () => items!.map((i) => `${i.name} (noch ${amount(i, i.total)})`).join('\n')

  async function share() {
    try {
      if (navigator.share) await navigator.share({ text: text() })
      else {
        await navigator.clipboard.writeText(text())
        say('Liste kopiert')
      }
    } catch (e) {
      if ((e as Error).name !== 'AbortError') say('Teilen hat nicht geklappt.', true)
    }
  }
</script>

<div class="narrow">
<h1>Nachbestellen</h1>
{#if items?.length}
  <ul class="list">
    {#each items as i (i.id)}
      <li>
        <a class="text" href="/artikel/{i.id}"><strong>{i.name}</strong>
          <span class="small quiet">Nachbestellen ab {amount(i, i.min_qty!)}</span></a>
        <span>noch {amount(i, i.total)}</span>
      </li>
    {/each}
  </ul>
  <div class="bar"><button onclick={share}>Liste teilen</button></div>
{:else if items}
  <p>Alles da. Hier erscheinen Artikel, bei denen du „Erinnern, wenn es knapp wird“ eingeschaltet hast.</p>
{/if}
</div>
