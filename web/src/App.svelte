<script lang="ts">
  import { onMount } from 'svelte';
  import { Map as MapLibreMap, Marker, type GeoJSONSource } from 'maplibre-gl';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import {
    DATA_BASE,
    departuresToday,
    torinoDay,
    type Dataset,
    type Departure,
    type Route,
    type Stop,
    type TodayDeparture,
  } from './lib/gtfs';
  import {
    activeVariants,
    agencies,
    allVariants,
    badgeColors,
    routeMatchesFilters,
    type LineFilters,
    cleanStopName,
    groupLines,
    lineColor,
    searchLines,
    variantsOfGroup,
    type LineGroup,
    type Variant,
  } from './lib/lines';
  import {
    groupByLine,
    isPast,
    lineSummary,
    minutesUntilLabel,
    pickDisplayRows,
    torinoSecondsOfDay,
  } from './lib/departures';

  const STYLE_URL = 'https://tiles.openfreemap.org/styles/liberty';
  const TORINO: [number, number] = [7.6869, 45.0703];
  const TORINO_ZOOM = 13;
  // Sotto questo zoom etichette delle linee e fermate restano nascoste, come nell'app Flutter.
  const LABEL_ZOOM = 15;
  const MAX_STOP_MARKERS = 400;
  const STOP_PIN_COLOR = '#448AFF';
  const STOP_HIGHLIGHT_COLOR = '#F44336';

  // Converte tra data ISO (per <input type="date">) e formato GTFS YYYYMMDD.
  function isoFromYmd(ymd: string): string {
    return `${ymd.slice(0, 4)}-${ymd.slice(4, 6)}-${ymd.slice(6, 8)}`;
  }
  function dayOf(iso: string) {
    return torinoDay(new Date(`${iso}T12:00:00`));
  }

  let mapEl: HTMLDivElement;
  let map: MapLibreMap | undefined;
  let stopMarkers: Marker[] = [];

  let data = $state<Dataset | null>(null);
  let error = $state<string | null>(null);
  let zoom = $state(TORINO_ZOOM);

  let query = $state('');
  let selectedVariants = $state<Variant[]>([]);
  let showStops = $state(false);
  let showStopNames = $state(false);
  let leftMenuExpanded = $state(false);
  let showZoomButtons = $state(false);
  let showFilters = $state(false);
  let filters = $state<LineFilters>({ agency: 'ALL', nightOnly: false });
  let dateMode = $state<'today' | 'all' | 'date'>('today');
  let pickedDate = $state(isoFromYmd(torinoDay(new Date()).ymd));
  let highlightedStopId = $state<string | null>(null);

  // Scheda fermata: "adesso" è fissato all'apertura, come in Flutter.
  let selectedStop = $state<Stop | null>(null);
  let departures = $state<TodayDeparture[]>([]);
  let loadingDepartures = $state(false);
  let stopNow = $state(new Date());
  let stopChronological = $state(false);
  let stopChronoShown = $state(15);
  // Linee espanse nella vista per linea, con quante corse mostrano (assente = chiusa).
  let stopOpenLines = $state<Record<string, number>>({});
  const stopNowSeconds = $derived(torinoSecondsOfDay(stopNow));
  const stopGroups = $derived([...groupByLine(departures)]);

  const allLineGroups = $derived(data ? groupLines(data.routes) : []);
  const visibleRoutes = $derived.by(() => {
    const out: Record<string, Route> = {};
    if (!data) return out;
    for (const [id, route] of Object.entries(data.routes)) {
      if (routeMatchesFilters(route, filters)) out[id] = route;
    }
    return out;
  });
  const lineGroups = $derived(groupLines(visibleRoutes));
  const agencyList = $derived(data ? agencies(data.routes) : []);

  // Varianti della data scelta, sulle linee che passano i filtri.
  const pool = $derived.by(() => {
    if (!data) return [];
    let variants: Variant[];
    if (dateMode === 'all') {
      variants = allVariants(data.trips);
    } else {
      const ymd = dateMode === 'today' ? torinoDay(new Date()) : dayOf(pickedDate);
      variants = activeVariants(data.trips, data.calendar, ymd.ymd, ymd.weekdayIndex);
    }
    return variants.filter((v) => v.routeId in visibleRoutes);
  });

  const lineResults = $derived(searchLines(lineGroups, query));
  const stopResults = $derived.by(() => {
    if (!data || query.trim() === '') return [];
    const q = query.trim().toLowerCase();
    return data.stops
      .filter((s) => s.code.toLowerCase().includes(q) || s.name.toLowerCase().includes(q))
      .slice(0, 15);
  });
  const showSearchResults = $derived(query.trim() !== '');

  async function loadJson<T>(path: string): Promise<T> {
    const response = await fetch(`${DATA_BASE}/${path}`);
    if (!response.ok) throw new Error(`${path}: HTTP ${response.status}`);
    return response.json() as Promise<T>;
  }

  async function loadDataset(): Promise<Dataset> {
    const [stops, routes, trips, calendar, shapes, manifest] = await Promise.all([
      loadJson<Stop[]>('stops.json'),
      loadJson<Dataset['routes']>('routes.json'),
      loadJson<Dataset['trips']>('trips.json'),
      loadJson<Dataset['calendar']>('calendar.json'),
      loadJson<Dataset['shapes']>('shapes.json'),
      loadJson<Dataset['manifest']>('manifest.json'),
    ]);
    return { stops, routes, trips, calendar, shapes, manifest };
  }

  function addLineLayers(m: MapLibreMap) {
    m.addSource('lines', { type: 'geojson', data: { type: 'FeatureCollection', features: [] } });
    m.addLayer({
      id: 'lines-path',
      type: 'line',
      source: 'lines',
      paint: { 'line-color': ['get', 'color'], 'line-width': 4 },
      layout: { 'line-cap': 'round', 'line-join': 'round' },
    });
    m.addLayer({
      id: 'lines-label',
      type: 'symbol',
      source: 'lines',
      minzoom: LABEL_ZOOM,
      layout: {
        'symbol-placement': 'line',
        'symbol-spacing': 320,
        'text-field': ['get', 'label'],
        'text-font': ['Noto Sans Bold'],
        'text-size': 12,
        'text-allow-overlap': true,
      },
      paint: {
        'text-color': '#ffffff',
        'text-halo-color': ['get', 'color'],
        'text-halo-width': 6,
      },
    });
  }

  function updateLines() {
    if (!map || !data) return;
    const source = map.getSource('lines') as GeoJSONSource | undefined;
    if (!source) return;
    const loaded = data;
    source.setData({
      type: 'FeatureCollection',
      features: selectedVariants.flatMap((v) => {
        const shape = loaded.shapes[v.shapeId];
        const route = loaded.routes[v.routeId];
        if (!shape || shape.length < 2) return [];
        return [
          {
            type: 'Feature' as const,
            properties: { color: lineColor(route), label: route?.short ?? '' },
            geometry: {
              type: 'LineString' as const,
              coordinates: shape.map(([lat, lon]) => [lon, lat]),
            },
          },
        ];
      }),
    });
  }

  // Una linea è selezionata se tutte le sue varianti di oggi sono sulla mappa.
  function isLineSelected(group: LineGroup): boolean {
    return selectedVariants.some((v) => group.routeIds.includes(v.routeId));
  }

  // Come in Flutter le linee selezionate si accumulano; toccare di nuovo la rimuove.
  function toggleLine(group: LineGroup) {
    if (isLineSelected(group)) {
      selectedVariants = selectedVariants.filter((v) => !group.routeIds.includes(v.routeId));
    } else {
      const present = new Set(selectedVariants.map((v) => v.key));
      selectedVariants = [
        ...selectedVariants,
        ...variantsOfGroup(group, pool).filter((v) => !present.has(v.key)),
      ];
    }
    query = '';
    updateLines();
  }

  function clearLines() {
    selectedVariants = [];
    updateLines();
  }

  // Dopo un cambio di data elimina dalla selezione le varianti non più valide (come in Flutter).
  function pruneSelection() {
    const keys = new Set(pool.map((v) => v.key));
    selectedVariants = selectedVariants.filter((v) => keys.has(v.key));
    updateLines();
  }

  function setDateMode(mode: 'today' | 'all' | 'date') {
    dateMode = mode;
    pruneSelection();
  }

  const selectedLineGroups = $derived(allLineGroups.filter((g) => isLineSelected(g)));

  function toggleViewportStops() {
    showStops = !showStops;
    refreshStopMarkers();
  }

  function stopLabel(stop: Stop): string {
    return showStopNames ? cleanStopName(stop.name) : stop.code;
  }

  function clearStopMarkers() {
    for (const marker of stopMarkers) marker.remove();
    stopMarkers = [];
  }

  // Ricostruisce i badge delle fermate visibili: solo oltre la soglia di zoom e con le fermate attive.
  function refreshStopMarkers() {
    clearStopMarkers();
    if (!map || !data || !showStops || zoom < LABEL_ZOOM) return;
    const bounds = map.getBounds();
    for (const stop of data.stops) {
      if (stopMarkers.length >= MAX_STOP_MARKERS) break;
      if (!bounds.contains([stop.lon, stop.lat])) continue;
      const el = document.createElement('button');
      el.type = 'button';
      el.className = 'stop-badge';
      el.style.background = stop.id === highlightedStopId ? STOP_HIGHLIGHT_COLOR : STOP_PIN_COLOR;
      el.textContent = stopLabel(stop);
      el.title = cleanStopName(stop.name);
      el.addEventListener('click', () => void selectStop(stop));
      stopMarkers.push(new Marker({ element: el }).setLngLat([stop.lon, stop.lat]).addTo(map));
    }
  }

  function toggleStopNames() {
    showStopNames = !showStopNames;
    refreshStopMarkers();
  }

  async function loadDepartures(stop: Stop) {
    departures = [];
    loadingDepartures = true;
    try {
      const file = await loadJson<{ departures: Departure[] }>(`stops/${stop.id}.json`);
      if (!data || selectedStop?.id !== stop.id) return;
      const { ymd, weekdayIndex } = torinoDay(new Date());
      departures = departuresToday(file.departures, data, ymd, weekdayIndex);
    } catch (e) {
      departures = [];
      error = e instanceof Error ? e.message : String(e);
    } finally {
      loadingDepartures = false;
    }
  }

  async function selectStop(stop: Stop) {
    query = '';
    highlightedStopId = stop.id;
    showStops = true;
    selectedStop = stop;
    stopNow = new Date();
    stopChronoShown = 15;
    stopOpenLines = {};
    map?.flyTo({ center: [stop.lon, stop.lat], zoom: Math.max(map.getZoom(), LABEL_ZOOM + 1) });
    refreshStopMarkers();
    await loadDepartures(stop);
  }

  function closeStop() {
    selectedStop = null;
  }

  function toggleStopLine(short: string) {
    if (stopOpenLines[short] !== undefined) {
      const next = { ...stopOpenLines };
      delete next[short];
      stopOpenLines = next;
    } else {
      stopOpenLines = { ...stopOpenLines, [short]: 3 };
    }
  }

  // "Vedi linea sulla mappa": seleziona la linea e chiude la scheda, come in Flutter.
  function viewLineFromStop(short: string) {
    const group = allLineGroups.find((g) => g.shortName === short);
    if (group && !isLineSelected(group)) toggleLine(group);
    closeStop();
  }

  function zoomBy(delta: number) {
    if (!map) return;
    map.easeTo({ zoom: Math.min(19, Math.max(0, map.getZoom() + delta)) });
  }

  function resetView() {
    map?.flyTo({ center: TORINO, zoom: TORINO_ZOOM });
  }

  onMount(() => {
    const instance = new MapLibreMap({
      container: mapEl,
      style: STYLE_URL,
      center: TORINO,
      zoom: TORINO_ZOOM,
      maxZoom: 19,
    });
    map = instance;
    instance.on('zoom', () => (zoom = instance.getZoom()));
    instance.on('moveend', refreshStopMarkers);

    let active = true;
    instance.on('load', () => {
      addLineLayers(instance);
      loadDataset()
        .then((loaded) => {
          if (!active) return;
          data = loaded;
        })
        .catch((e: unknown) => {
          error = e instanceof Error ? e.message : String(e);
        });
    });

    return () => {
      active = false;
      clearStopMarkers();
      instance.remove();
      map = undefined;
    };
  });
</script>

<div class="app">
  <div class="map" bind:this={mapEl}></div>

  <header class="searchbar">
    <div class="search-field">
      <span class="icon" aria-hidden="true">⌕</span>
      <input
        type="search"
        placeholder="Cerca linea o fermata"
        bind:value={query}
        disabled={!data}
        aria-label="Cerca linea o fermata"
      />
      {#if query !== ''}
        <button type="button" class="clear" onclick={() => (query = '')} aria-label="Cancella ricerca">×</button>
      {/if}
    </div>

    {#if showSearchResults}
      <div class="results">
        {#if lineResults.length === 0 && stopResults.length === 0}
          <p class="empty">Nessun risultato</p>
        {/if}
        {#each lineResults as group (group.shortName)}
          {@const route = data?.routes[group.routeIds[0]]}
          {@const colors = badgeColors(route)}
          <button type="button" class="result" onclick={() => toggleLine(group)}>
            <span class="badge" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
              {group.shortName}
            </span>
            <span class="text">{group.longName ? `${group.shortName} - ${group.longName}` : group.shortName}</span>
          </button>
        {/each}
        {#each stopResults as stop (stop.id)}
          <button type="button" class="result" onclick={() => selectStop(stop)}>
            <span class="pin" aria-hidden="true">●</span>
            <span class="text">
              {cleanStopName(stop.name)}
              <small>Fermata {stop.code}</small>
            </span>
          </button>
        {/each}
      </div>
    {/if}
  </header>

  <button
    type="button"
    class="fab menu-toggle"
    onclick={() => (leftMenuExpanded = !leftMenuExpanded)}
    aria-label={leftMenuExpanded ? 'Chiudi menu' : 'Apri menu'}
    aria-expanded={leftMenuExpanded}
  >
    ☰
  </button>

  {#if leftMenuExpanded}
    <div class="left-menu">
      <button type="button" class="menu-item" onclick={() => (showFilters = true)}>
        <span class="fab-icon" aria-hidden="true">🚌</span> Linee e filtri
      </button>
      <button type="button" class="menu-item" class:active={showStops} onclick={toggleViewportStops}>
        <span class="fab-icon" aria-hidden="true">📍</span> Fermate in vista
      </button>
      <button type="button" class="menu-item" class:active={showZoomButtons} onclick={() => (showZoomButtons = !showZoomButtons)}>
        <span class="fab-icon" aria-hidden="true">＋</span> Pulsanti zoom
      </button>
    </div>
  {/if}

  {#if selectedLineGroups.length > 0 && !showSearchResults}
    <div class="selection">
      {#each selectedLineGroups as group (group.shortName)}
        {@const colors = badgeColors(data?.routes[group.routeIds[0]])}
        <button type="button" class="chip" onclick={() => toggleLine(group)} aria-label={`Rimuovi linea ${group.shortName}`}>
          <span class="badge small" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
            {group.shortName}
          </span>
          ×
        </button>
      {/each}
      <button type="button" class="chip clear-all" onclick={clearLines}>Deseleziona tutte</button>
    </div>
  {/if}

  {#if showFilters}
    <div class="backdrop" role="presentation" onclick={() => (showFilters = false)}></div>
    <section class="sheet" aria-label="Filtri linee">
      <div class="sheet-head">
        <h2>Filtri linee</h2>
        <button type="button" class="close" onclick={() => (showFilters = false)} aria-label="Chiudi filtri">×</button>
      </div>
      <label class="field">
        Agenzia
        <select bind:value={filters.agency}>
          <option value="ALL">Tutte</option>
          {#each agencyList as agency (agency)}
            <option value={agency}>{agency}</option>
          {/each}
        </select>
      </label>
      <label class="switch">
        <input type="checkbox" bind:checked={filters.nightOnly} />
        Solo linee notturne
      </label>
      <div class="date-modes" role="group" aria-label="Data">
        <button type="button" class:active={dateMode === 'today'} onclick={() => setDateMode('today')}>Attive oggi</button>
        <button type="button" class:active={dateMode === 'all'} onclick={() => setDateMode('all')}>Tutte le varianti</button>
        <button type="button" class:active={dateMode === 'date'} onclick={() => setDateMode('date')}>Scegli data</button>
      </div>
      {#if dateMode === 'date'}
        <input
          type="date"
          value={pickedDate}
          onchange={(e) => {
            pickedDate = e.currentTarget.value;
            pruneSelection();
          }}
        />
      {/if}
    </section>
  {/if}

  {#if showStops && zoom >= LABEL_ZOOM}
    <button
      type="button"
      class="fab names"
      onclick={toggleStopNames}
      title={showStopNames ? 'Mostra il codice palina' : 'Mostra il nome della fermata'}
      aria-label={showStopNames ? 'Mostra il codice palina' : 'Mostra il nome della fermata'}
    >
      {showStopNames ? 'abc' : '123'}
    </button>
  {/if}

  <div class="fabs">
    {#if showZoomButtons}
      <button type="button" class="fab" onclick={() => zoomBy(1)} aria-label="Zoom avanti">+</button>
      <button type="button" class="fab" onclick={() => zoomBy(-1)} aria-label="Zoom indietro">−</button>
    {/if}
    <button type="button" class="fab" onclick={resetView} aria-label="Torna al centro di Torino">
      <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
        <path
          fill="currentColor"
          d="M12 8c-2.21 0-4 1.79-4 4s1.79 4 4 4 4-1.79 4-4-1.79-4-4-4zm8.94 3c-.46-4.17-3.77-7.48-7.94-7.94V1h-2v2.06C6.83 3.52 3.52 6.83 3.06 11H1v2h2.06c.46 4.17 3.77 7.48 7.94 7.94V23h2v-2.06c4.17-.46 7.48-3.77 7.94-7.94H23v-2h-2.06zM12 19c-3.87 0-7-3.13-7-7s3.13-7 7-7 7 3.13 7 7-3.13 7-7 7z"
        />
      </svg>
    </button>
  </div>

  {#if error}
    <p class="error">Errore: {error}</p>
  {/if}

  {#if selectedStop}
    <div class="backdrop" role="presentation" onclick={closeStop}></div>
    <section class="sheet stop-sheet" aria-label="Fermata">
      <div class="sheet-head">
        <h2>{cleanStopName(selectedStop.name)}{selectedStop.code ? ` · ${selectedStop.code}` : ''}</h2>
        <button type="button" class="close" onclick={closeStop} aria-label="Chiudi">×</button>
      </div>
      <div class="date-modes" role="group" aria-label="Vista partenze">
        <button type="button" class:active={!stopChronological} onclick={() => (stopChronological = false)}>Per linea</button>
        <button type="button" class:active={stopChronological} onclick={() => (stopChronological = true)}>Cronologico</button>
      </div>
      {#if loadingDepartures}
        <p class="empty">Caricamento…</p>
      {:else if departures.length === 0}
        <p class="empty">Nessuna partenza programmata oggi.</p>
      {:else if stopChronological}
        {#each departures.slice(0, stopChronoShown) as d, i (i)}
          {@render departureRow(d, true)}
        {/each}
        {#if stopChronoShown < departures.length}
          <button
            type="button"
            class="more"
            onclick={() => (stopChronoShown = Math.min(stopChronoShown + 10, departures.length))}
          >
            Mostra altre corse
          </button>
        {/if}
      {:else}
        {#each stopGroups as [short, rows] (short)}
          {@const summary = lineSummary(rows, stopNowSeconds)}
          {@const shown = stopOpenLines[short]}
          {@const colors = badgeColors(rows[0].route)}
          <div class="line-group">
            <div class="line-head">
              <button type="button" class="line-toggle" onclick={() => toggleStopLine(short)} aria-expanded={shown !== undefined}>
                <span class="badge small" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
                  {short}
                </span>
                <span class="line-text">
                  <span class="line-title">{summary.headsign ? `${short} → ${summary.headsign}` : short}</span>
                  <span class="eta">{summary.phrase}</span>
                </span>
              </button>
              <button type="button" class="view-line" onclick={() => viewLineFromStop(short)} title="Vedi linea sulla mappa" aria-label={`Vedi linea ${short} sulla mappa`}>
                <svg viewBox="0 0 24 24" width="20" height="20" aria-hidden="true">
                  <path fill="currentColor" d="M20.5 3l-.16.03L15 5.1 9 3 3.36 4.9c-.21.07-.36.25-.36.48V20.5c0 .28.22.5.5.5l.16-.03L9 18.9l6 2.1 5.64-1.9c.21-.07.36-.25.36-.48V3.5c0-.28-.22-.5-.5-.5zM15 19l-6-2.11V5l6 2.11V19z" />
                </svg>
              </button>
            </div>
            {#if shown !== undefined}
              {#each shown >= rows.length ? rows : pickDisplayRows(rows, stopNowSeconds, shown) as d, i (i)}
                {@render departureRow(d, false)}
              {/each}
              {#if shown < rows.length}
                <button type="button" class="more" onclick={() => (stopOpenLines[short] = Math.min(shown + 5, rows.length))}>
                  Mostra altre corse
                </button>
              {/if}
            {/if}
          </div>
        {/each}
      {/if}
    </section>
  {/if}

  {#snippet departureRow(d: TodayDeparture, withBadge: boolean)}
    {@const past = isPast(d.seconds, stopNowSeconds)}
    {@const colors = badgeColors(d.route)}
    <div class="dep" class:past>
      {#if withBadge}
        <span class="badge small" style:background={colors.fill} style:border={colors.border ? `2px solid ${colors.border}` : 'none'}>
          {d.route?.short ?? '?'}
        </span>
      {/if}
      <span class="dep-time">{d.time}</span>
      <span class="dep-when">{past ? 'Corsa passata' : minutesUntilLabel(d.seconds, stopNowSeconds)}</span>
      <span class="dep-head">{d.headsign ? `→ ${d.headsign}` : ''}</span>
      <svg class="dep-src" viewBox="0 0 24 24" width="14" height="14" aria-label="Orario da programma">
        <path fill="currentColor" d="M11.99 2C6.47 2 2 6.48 2 12s4.47 10 9.99 10C17.52 22 22 17.52 22 12S17.52 2 11.99 2zM12 20c-4.42 0-8-3.58-8-8s3.58-8 8-8 8 3.58 8 8-3.58 8-8 8zm.5-13H11v6l5.25 3.15.75-1.23-4.5-2.67z" />
      </svg>
    </div>
  {/snippet}
</div>

<style>
  .app {
    position: relative;
    height: 100vh;
    height: 100dvh;
    width: 100vw;
    font-family: system-ui, sans-serif;
    overflow: hidden;
  }
  .map {
    position: absolute;
    inset: 0;
  }

  .searchbar {
    position: absolute;
    top: 12px;
    left: 64px;
    right: 12px;
    max-width: 560px;
    z-index: 2;
  }
  .menu-toggle {
    position: absolute;
    top: 12px;
    left: 12px;
    z-index: 3;
    font-size: 1.2rem;
  }
  .left-menu {
    position: absolute;
    top: 64px;
    left: 12px;
    display: flex;
    flex-direction: column;
    gap: 8px;
    z-index: 3;
  }
  .menu-item {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    border: none;
    border-radius: 20px;
    background: #ffffff;
    color: #333;
    padding: 0.45rem 0.9rem 0.45rem 0.5rem;
    font-size: 0.9rem;
    box-shadow: 0 2px 6px rgba(0, 0, 0, 0.3);
    cursor: pointer;
    white-space: nowrap;
  }
  .menu-item.active {
    background: #448aff;
    color: #fff;
  }
  .fab-icon {
    width: 28px;
    height: 28px;
    border-radius: 50%;
    display: inline-flex;
    align-items: center;
    justify-content: center;
    background: #f0f0f0;
  }
  .menu-item.active .fab-icon {
    background: rgba(255, 255, 255, 0.25);
  }
  .selection {
    position: absolute;
    top: 64px;
    left: 64px;
    right: 12px;
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
    z-index: 2;
  }
  .chip {
    display: inline-flex;
    align-items: center;
    gap: 0.35rem;
    border: none;
    border-radius: 16px;
    padding: 0.2rem 0.6rem 0.2rem 0.2rem;
    background: #ffffff;
    box-shadow: 0 1px 4px rgba(0, 0, 0, 0.25);
    font-size: 0.9rem;
    cursor: pointer;
  }
  .chip.clear-all {
    padding: 0.3rem 0.8rem;
    color: #448aff;
    font-weight: 600;
  }
  .badge.small {
    min-width: 28px;
    height: 28px;
    font-size: 11px;
  }
  .backdrop {
    position: absolute;
    inset: 0;
    background: rgba(0, 0, 0, 0.25);
    z-index: 4;
  }
  .sheet {
    position: absolute;
    left: 0;
    right: 0;
    bottom: 0;
    max-height: 70vh;
    overflow-y: auto;
    background: #ffffff;
    border-radius: 16px 16px 0 0;
    padding: 0.8rem 1.1rem 1.4rem;
    box-shadow: 0 -2px 12px rgba(0, 0, 0, 0.3);
    z-index: 5;
    box-sizing: border-box;
  }
  .sheet-head {
    display: flex;
    justify-content: space-between;
    align-items: center;
  }
  .sheet h2 {
    margin: 0.2rem 0 0.6rem;
    font-size: 1.1rem;
  }
  .field {
    display: flex;
    flex-direction: column;
    gap: 0.3rem;
    margin-bottom: 0.8rem;
    font-size: 0.9rem;
  }
  .field select,
  .sheet input[type='date'] {
    font-size: 1rem;
    padding: 0.4rem;
    border-radius: 8px;
    border: 1px solid #ccc;
  }
  .switch {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    margin-bottom: 0.8rem;
    font-size: 0.95rem;
  }
  .date-modes {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
    margin-bottom: 0.8rem;
  }
  .date-modes button {
    border: 1px solid #ccc;
    border-radius: 16px;
    background: #fff;
    padding: 0.35rem 0.8rem;
    font-size: 0.85rem;
    cursor: pointer;
  }
  .date-modes button.active {
    background: #448aff;
    border-color: #448aff;
    color: #fff;
  }

  .search-field {
    display: flex;
    align-items: center;
    gap: 0.4rem;
    background: #ffffff;
    border-radius: 24px;
    padding: 0 0.8rem;
    height: 44px;
    box-sizing: border-box;
    box-shadow: 0 2px 6px rgba(0, 0, 0, 0.25);
  }
  .search-field input {
    flex: 1;
    border: none;
    outline: none;
    font-size: 1rem;
    background: transparent;
    min-width: 0;
  }
  .icon {
    color: #666;
    font-size: 1.2rem;
  }
  .clear {
    border: none;
    background: none;
    font-size: 1.3rem;
    cursor: pointer;
    color: #555;
  }
  .results {
    margin-top: 8px;
    background: #ffffff;
    border-radius: 12px;
    box-shadow: 0 2px 8px rgba(0, 0, 0, 0.25);
    max-height: 320px;
    overflow-y: auto;
  }
  .empty {
    padding: 1rem;
    margin: 0;
    color: #666;
  }
  .result {
    display: flex;
    align-items: center;
    gap: 0.7rem;
    width: 100%;
    padding: 0.6rem 0.9rem;
    border: none;
    background: none;
    text-align: left;
    cursor: pointer;
    font-size: 0.95rem;
  }
  .result:hover {
    background: #f3f3f3;
  }
  .result small {
    display: block;
    color: #666;
    font-size: 0.8rem;
  }
  .badge {
    display: inline-flex;
    align-items: center;
    justify-content: center;
    min-width: 36px;
    height: 36px;
    padding: 0 4px;
    box-sizing: border-box;
    border-radius: 18px;
    color: #fff;
    font-weight: 700;
    font-size: 12px;
    flex-shrink: 0;
  }
  .pin {
    color: #448aff;
    width: 36px;
    text-align: center;
    flex-shrink: 0;
  }

  .fabs {
    position: absolute;
    right: 12px;
    bottom: 12px;
    display: flex;
    flex-direction: column;
    gap: 8px;
    z-index: 2;
  }
  .fab {
    width: 40px;
    height: 40px;
    border-radius: 50%;
    border: none;
    background: #ffffff;
    color: #333;
    font-size: 1.3rem;
    box-shadow: 0 2px 6px rgba(0, 0, 0, 0.3);
    cursor: pointer;
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 0;
  }
  .fab.names {
    position: absolute;
    right: 12px;
    top: 72px;
    font-size: 0.75rem;
    font-weight: 700;
    z-index: 2;
  }

  :global(.stop-badge) {
    height: 24px;
    max-width: 140px;
    box-sizing: border-box;
    padding: 3px 6px;
    border: 1.5px solid #ffffff;
    border-radius: 10px;
    color: #fff;
    font: 700 10px/16px system-ui, sans-serif;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    cursor: pointer;
    box-shadow: 0 1px 3px rgba(0, 0, 0, 0.3);
  }

  .error {
    position: absolute;
    left: 12px;
    bottom: 12px;
    margin: 0;
    padding: 0.4rem 0.7rem;
    background: #fff;
    color: #c62828;
    border-radius: 8px;
    z-index: 2;
  }

  .stop-sheet {
    max-height: 60vh;
  }
  .close {
    border: none;
    background: none;
    font-size: 1.4rem;
    cursor: pointer;
    color: #555;
  }
  .stop-sheet h2 {
    font-size: 1.05rem;
  }
  .empty {
    color: #666;
    font-size: 0.9rem;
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
    color: #448aff;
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
  .dep.past {
    color: #9e9e9e;
  }
  .dep-time {
    font-variant-numeric: tabular-nums;
    font-weight: 600;
  }
  .dep.past .dep-time {
    color: #9e9e9e;
  }
  .dep-when {
    color: #448aff;
    font-size: 0.8rem;
    white-space: nowrap;
  }
  .dep.past .dep-when {
    color: #9e9e9e;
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
  }
  .more {
    border: none;
    background: none;
    color: #448aff;
    font-weight: 600;
    padding: 0.4rem 0.6rem;
    cursor: pointer;
  }
  @media (max-width: 600px) {
    .searchbar {
      max-width: none;
    }
    .left-menu {
      top: 68px;
    }
    .menu-item {
      padding: 0.6rem 1rem 0.6rem 0.6rem;
      font-size: 1rem;
    }
    .selection {
      top: 68px;
      left: 64px;
      right: 64px;
    }
    .chip {
      min-height: 36px;
      padding: 0.35rem 0.7rem 0.35rem 0.35rem;
      font-size: 0.95rem;
    }
    .fab {
      width: 48px;
      height: 48px;
      font-size: 1.4rem;
    }
    .fab.names {
      top: 76px;
    }
    .fabs {
      bottom: calc(12px + env(safe-area-inset-bottom));
    }
    .sheet {
      max-height: 75vh;
      max-height: 75dvh;
      padding-bottom: calc(1.4rem + env(safe-area-inset-bottom));
    }
    .stop-sheet {
      max-height: 70vh;
      max-height: 70dvh;
    }
    .results {
      max-height: 50vh;
      max-height: 50dvh;
    }
    .result {
      padding: 0.8rem 0.9rem;
    }
    .date-modes button {
      padding: 0.5rem 0.9rem;
    }
    .close {
      padding: 0.4rem;
      font-size: 1.6rem;
    }
    .view-line,
    .more {
      padding: 0.6rem;
    }
    .dep {
      padding: 0.5rem 0.3rem 0.5rem 0.6rem;
    }
    .error {
      right: 72px;
      bottom: calc(12px + env(safe-area-inset-bottom));
    }
  }
</style>
