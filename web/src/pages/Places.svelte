<script lang="ts">
  import { Button } from '$lib/components/ui/button'
  import Archive from '@lucide/svelte/icons/archive'
  import Plus from '@lucide/svelte/icons/plus'
  import Printer from '@lucide/svelte/icons/printer'
  import { app, tree } from '../lib.svelte'
  import Head from '../parts/Head.svelte'
  import Nothing from '../parts/Nothing.svelte'
  import Row from '../parts/Row.svelte'
  import Rows from '../parts/Rows.svelte'
  import Thumb from '../parts/Thumb.svelte'
</script>

<div class="max-w-3xl">
  <Head title="Orte">
    <Button variant="secondary" href="/etiketten"><Printer /> Etiketten</Button>
    <Button href="/orte/neu"><Plus /> Ort anlegen</Button>
  </Head>
  {#if app.places?.length}
    <Rows>
      {#each tree(app.places) as { place, depth } (place.id)}
        <Row class="hover:bg-muted/50">
          <span style:width="{Math.min(depth, 6) * 1.25}rem" class="-mr-3 shrink-0"></span>
          <Thumb photo={place.photo} place />
          <a class="min-w-0 flex-1 font-medium wrap-anywhere after:absolute after:inset-0" href="/orte/{place.id}">{place.name}</a>
          {#if place.items}<span class="quiet">{place.items} Artikel</span>{/if}
        </Row>
      {/each}
    </Rows>
  {:else if app.places}
    <Nothing icon={Archive} title="Noch gibt es keinen Ort" text="Lege zum Beispiel den Hobbyraum an." />
  {/if}
</div>
