<script lang="ts">
  import { onMount } from 'svelte';
  import { loadStopDepartures } from '../lib/data';
  import { applyDelays, delayLabel, loadDelays, type DelayFeed, type LiveDeparture } from '../lib/delays';
  import { REFRESH_MS } from '../lib/vehicles';
  import { groupByLine, lineSummary, minutesUntilLabel, upcomingDepartures } from '../lib/departures';
  import { departuresToday, type Dataset, type Departure, type Stop, type TodayDeparture } from '../lib/gtfs';
  import { cleanStopName, compareShortName, lineColor } from '../lib/lines';
  import BottomSheet from './BottomSheet.svelte';
  import FavoriteButton from './FavoriteButton.svelte';
  import LineBadge from './LineBadge.svelte';
  import { isMetroOnly, metroLines, stationName } from '../lib/metro';
  import Icon from './Icon.svelte';
  import MetroBoard from './MetroBoard.svelte';
  import { torinoDay, torinoSecondsOfDay } from '../lib/time';

  let {
    stop,
    data,
    favorite,
    onfavorite,
    onviewline,
    onclose,
  }: {
    stop: Stop;
    data: Dataset;
    favorite: boolean;
    onfavorite: () => void;
    onviewline: (shortName: string) => void;
    onclose: () => void;
  } = $props();

  // Il giorno è fissato all'apertura; "adesso" avanza con gli aggiornamenti in tempo reale.
  const opened = new Date();
  const openedSeconds = torinoSecondsOfDay(opened);
  let now = $state(opened.getTime());
  const nowSeconds = $derived(openedSeconds + Math.floor((now - opened.getTime()) / 1000));

  let scheduled = $state.raw<TodayDeparture[]>([]);
  let feed = $state.raw<DelayFeed | null>(null);
  let unavailable = $state(false);
  const departures = $derived(applyDelays(scheduled, feed, now, nowSeconds));
  let loading = $state(true);
  // Valorizzato solo per le stazioni servite esclusivamente dalla metro.
  let metroDepartures = $state.raw<Departure[] | null>(null);
  let error = $state<string | null>(null);
  let chronological = $state(false);
  let chronoShown = $state(15);
  // Linee espanse nella vista per linea, con quante corse mostrano (assente = chiusa).
  let openLines = $state<Record<string, number>>({});
  const upcoming = $derived(upcomingDepartures(departures, nowSeconds));
  const groups = $derived([...groupByLine(departures)].sort(([a], [b]) => compareShortName(a, b)));
  const surfaceTitle = $derived(`${cleanStopName(stop.name)}${stop.code ? ` · ${stop.code}` : ''}`);

  onMount(async () => {
    try {
      const all = await loadStopDepartures(stop.id);
      const { ymd, weekdayIndex } = torinoDay(opened);
      if (isMetroOnly(all, data)) metroDepartures = all;
      else scheduled = departuresToday(all, data, ymd, weekdayIndex);
    } catch (e) {
      error = e instanceof Error ? e.message : String(e);
    } finally {
      loading = false;
    }
  });

  // Le previsioni si chiedono finché la scheda è aperta e la pagina in vista (la metro non ne ha).
  $effect(() => {
    if (scheduled.length === 0) return;
    let active = true;
    const refresh = async () => {
      if (document.hidden) return;
      try {
        const next = await loadDelays();
        if (!active) return;
        feed = next;
        unavailable = false;
      } catch {
        if (!active) return;
        feed = null;
        unavailable = true;
      }
      now = Date.now();
    };
    refresh();
    const timer = setInterval(refresh, REFRESH_MS);
    document.addEventListener('visibilitychange', refresh);
    return () => {
      active = false;
      clearInterval(timer);
      document.removeEventListener('visibilitychange', refresh);
    };
  });

  function toggleLine(short: string) {
    if (openLines[short] !== undefined) delete openLines[short];
    else openLines[short] = 3;
  }
</script>

<BottomSheet label="Fermata" {onclose}>
  {#snippet title()}
    {#if metroDepartures}
      {#each metroLines(metroDepartures, data) as route (route.short)}
        <span class="metro" style:background={lineColor(route)}>{route.short}</span>{' '}
      {/each}
      {stationName(stop.name)}
    {:else}
      {surfaceTitle}
    {/if}
  {/snippet}

  {#snippet actions()}
    <FavoriteButton active={favorite} ontoggle={onfavorite} />
  {/snippet}

  {#if !metroDepartures}
    <div class="choices views" role="group" aria-label="Vista partenze">
      <button type="button" class:active={!chronological} onclick={() => (chronological = false)}>Per linea</button>
      <button type="button" class:active={chronological} onclick={() => (chronological = true)}>Cronologico</button>
    </div>
  {/if}
  {#if unavailable}
    <p class="empty">Tempo reale non disponibile: mostro gli orari programmati.</p>
  {/if}
  {#if loading}
    <p class="empty">Caricamento…</p>
  {:else if error}
    <p class="empty">Orari non disponibili: {error}. Chiudi la scheda e riprova.</p>
  {:else if metroDepartures}
    <MetroBoard departures={metroDepartures} {data} stopName={stop.name} />
  {:else if departures.length === 0}
    <p class="empty">Nessuna partenza programmata oggi.</p>
  {:else if chronological}
    {#each upcoming.slice(0, chronoShown) as d, i (i)}
      {@render departureRow(d, true)}
    {:else}
      <p class="empty">Nessun'altra partenza oggi.</p>
    {/each}
    {#if chronoShown < upcoming.length}
      <button
        type="button"
        class="more"
        onclick={() => (chronoShown = Math.min(chronoShown + 10, upcoming.length))}
      >
        Mostra altre corse
      </button>
    {/if}
  {:else}
    {#each groups as [short, rows] (short)}
      {@const summary = lineSummary(rows, nowSeconds)}
      {@const shown = openLines[short]}
      {@const next = upcomingDepartures(rows, nowSeconds)}
      <div class="line-group">
        <div class="line-head">
          <button type="button" class="line-toggle" onclick={() => toggleLine(short)} aria-expanded={shown !== undefined}>
            <LineBadge route={rows[0].route} label={short} small />
            <span class="line-text">
              <span class="line-title">{summary.headsign ? `${short} → ${summary.headsign}` : short}</span>
              <span class="eta">{summary.phrase}</span>
            </span>
          </button>
          <button type="button" class="view-line" onclick={() => onviewline(short)} title="Vedi linea sulla mappa" aria-label={`Vedi linea ${short} sulla mappa`}>
            <Icon name="map" size={20} />
          </button>
        </div>
        {#if shown !== undefined}
          {#each next.slice(0, shown) as d, i (i)}
            {@render departureRow(d, false)}
          {:else}
            <p class="empty">Nessun'altra partenza oggi.</p>
          {/each}
          {#if shown < next.length}
            <button type="button" class="more" onclick={() => (openLines[short] = shown + 5)}>
              Mostra altre corse
            </button>
          {/if}
        {/if}
      </div>
    {/each}
  {/if}
</BottomSheet>

{#snippet departureRow(d: LiveDeparture, withBadge: boolean)}
  <div class="dep">
    {#if withBadge}
      <LineBadge route={d.route} label={d.route?.short ?? '?'} small />
    {/if}
    <span class="dep-time">{d.time}</span>
    <span class="dep-when">{d.cancelled ? 'soppressa' : minutesUntilLabel(d.seconds, nowSeconds)}</span>
    <span class="dep-head">{d.headsign ? `→ ${d.headsign}` : ''}</span>
    {#if d.live}
      <span class="dep-src live">
        <Icon name="live" size={14} />
        {delayLabel(d.live.delayMinutes)}
      </span>
    {:else}
      <span class="dep-src" role="img" aria-label="Orario da programma"><Icon name="schedule" size={14} /></span>
    {/if}
  </div>
{/snippet}

<style>
  .dep-src.live {
    line-height: 1;
    display: inline-flex;
    align-items: center;
    gap: 2px;
    color: #2e7d32;
    font-size: 0.75rem;
    font-weight: 700;
    white-space: nowrap;
  }
  .metro {
    display: inline-block;
    padding: 0 8px;
    border-radius: 6px;
    color: #fff;
    font-weight: 700;
  }
  .views {
    margin-bottom: 12px;
  }
  .empty {
    color: var(--on-surface-variant);
  }
  .line-group {
    border-bottom: 1px solid #f0f0f0;
    padding: 0.2rem 0;
  }
  .line-head {
    display: flex;
    align-items: center;
    gap: 0.4rem;
  }
  .line-toggle {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 0.6rem;
    border: none;
    background: none;
    padding: 0.4rem 0;
    cursor: pointer;
    text-align: left;
    font: inherit;
  }
  .line-text {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }
  .line-title {
    font-weight: 600;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .eta {
    color: var(--primary);
    font-size: 0.8rem;
  }
  .view-line {
    border: none;
    background: none;
    color: #555;
    cursor: pointer;
    padding: 0.4rem;
  }
  .dep {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    padding: 0.35rem 0.2rem 0.35rem 0.6rem;
    font-size: 0.9rem;
    border-bottom: 1px solid #f5f5f5;
  }
  .dep-time {
    font-variant-numeric: tabular-nums;
    font-weight: 600;
  }
  .dep-when {
    color: var(--primary);
    font-size: 0.8rem;
    white-space: nowrap;
  }
  .dep-head {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .dep-src {
    color: #9e9e9e;
    flex-shrink: 0;
    line-height: 0;
  }
  .more {
    border: none;
    background: none;
    color: var(--primary);
    font-weight: 600;
    padding: 0.4rem 0.6rem;
    cursor: pointer;
  }
</style>
