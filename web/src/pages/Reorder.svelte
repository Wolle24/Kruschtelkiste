<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import CircleCheck from '@lucide/svelte/icons/circle-check'
  import Share from '@lucide/svelte/icons/share'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Thumb from '../parts/Thumb.svelte'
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

<div class="max-w-3xl">
  <Head title="Nachbestellen">
    {#if items?.length}<Button variant="secondary" onclick={share}><Share /> Liste teilen</Button>{/if}
  </Head>
  {#if items?.length}
    <Rows>
      {#each items as i (i.id)}
        <Row class="hover:bg-muted/50">
          <Thumb photo={i.photo} />
          <div class="min-w-0 flex-1">
            <a class="font-medium wrap-anywhere after:absolute after:inset-0" href="/artikel/{i.id}">{i.name}</a>
            <div class="quiet">Nachbestellen ab {amount(i, i.min_qty!)}</div>
          </div>
          <span class="text-sm">noch {amount(i, i.total)}</span>
        </Row>
      {/each}
    </Rows>
  {:else if items}
    <Nothing icon={CircleCheck} title="Alles da" text="Hier erscheinen Artikel, bei denen du „Erinnern, wenn es knapp wird“ eingeschaltet hast." />
  {/if}
</div>
