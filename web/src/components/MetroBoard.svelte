<script lang="ts">
  import { onMount } from 'svelte';
  import { torinoSecondsOfDay } from '../lib/departures';
  import type { Dataset, Departure } from '../lib/gtfs';
  import { metroBoard, waitLabel } from '../lib/metro';

  let { departures, data, stopName }: { departures: Departure[]; data: Dataset; stopName: string } = $props();

  // A differenza delle altre fermate il tabellone si aggiorna da solo.
  let now = $state.raw(new Date());
  onMount(() => {
    const timer = setInterval(() => (now = new Date()), 5000);
    return () => clearInterval(timer);
  });

  const board = $derived(metroBoard(departures, data, stopName, now, torinoSecondsOfDay(now)));
</script>

<div class="board">
  {#each board as direction (direction.destination)}
    {@const [first, ...later] = direction.next}
    <section aria-label={`Direzione ${direction.destination}`}>
      <h3><span aria-hidden="true">→</span> {direction.destination}</h3>
      {#if first}
        <div class="first">
          <strong>{waitLabel(first)}</strong>
          <span>{first.time}</span>
        </div>
        {#if later.length > 0}
          <ul>
            {#each later as next (next.wait)}
              <li><b>{waitLabel(next)}</b> {next.time}</li>
            {/each}
          </ul>
        {/if}
      {:else}
        <p>Nessuna partenza in programma</p>
      {/if}
    </section>
  {/each}
</div>
<p class="note">Orari da programma, non in tempo reale.</p>

<style>
  .board {
    display: grid;
    gap: 8px;
  }
  section {
    padding: 12px 16px;
    border-radius: 12px;
    background: #111418;
    color: #fff;
  }
  h3 {
    margin: 0;
    font-size: 1.1rem;
    font-weight: 700;
    letter-spacing: 0.04em;
  }
  .first {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    color: #ffc233;
    font-variant-numeric: tabular-nums;
  }
  strong {
    font-size: 3rem;
    line-height: 1.2;
  }
  .first span {
    font-size: 1.1rem;
  }
  ul {
    display: flex;
    gap: 24px;
    margin: 4px 0 0;
    padding: 8px 0 0;
    border-top: 1px solid #33383f;
    list-style: none;
    color: #b7bcc4;
    font-size: 0.85rem;
    font-variant-numeric: tabular-nums;
  }
  b {
    color: #fff;
    font-size: 1rem;
  }
  section p {
    margin: 12px 0 0;
    color: #b7bcc4;
  }
  .note {
    margin: 8px 0 0;
    color: var(--on-surface-variant);
    font-size: 0.8rem;
  }
</style>
