<script lang="ts">
  import { onMount } from 'svelte';
  import { Map as MapLibreMap, setWorkerUrl, type Marker } from 'maplibre-gl';
  import mapWorkerUrl from 'maplibre-gl/dist/maplibre-gl-worker.mjs?worker&url';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import FavoritesSheet from './components/FavoritesSheet.svelte';
  import Icon from './components/Icon.svelte';
  import LineFilters from './components/LineFilters.svelte';
  import LinePicker from './components/LinePicker.svelte';
  import NearbySheet from './components/NearbySheet.svelte';
  import SideMenu from './components/SideMenu.svelte';
  import StopSheet from './components/StopSheet.svelte';
  import TopBar from './components/TopBar.svelte';
  import VariantSheet from './components/VariantSheet.svelte';
  import { loadDataset, loadStopDepartures } from './lib/data';
  import { loadFavorites, saveFavorites, toggleFavorite, type Favorites } from './lib/favorites';
  import { defaultFilters, filtersChanged, type FilterState } from './lib/filters';
  import { currentPosition } from './lib/geolocation';
  import type { Dataset, Stop } from './lib/gtfs';
  import {
    agencies,
    buildVariants,
    groupLines,
    variantEntries,
    variantMatchesDate,
    type LineGroup,
  } from './lib/lines';
  import { findNearby, NEARBY_RADIUS, type NearbyEntry } from './lib/nearby';
  import { indexByRoute, pickerLines, selectedLines, toDateFilter, variantsOnDate } from './lib/selection';
  import { addLineLayers, createStopMarkers, drawLines, LABEL_ZOOM } from './lib/mapLayers';
  import { metroLabels, stopsOfVariants } from './lib/stopLines';
  import { formatYmd } from './lib/time';

  // Senza questo la build di produzione non include il worker della mappa.
  setWorkerUrl(mapWorkerUrl);

  const STYLE_URL = 'https://tiles.openfreemap.org/styles/liberty';
  const TORINO: [number, number] = [7.6869, 45.0703];
  const TORINO_ZOOM = 13;
  // Dicitura e link richiesti dalla licenza: https://www.gtt.to.it/gtt_gtfs_license.html
  const GTT_ATTRIBUTION =
    'Data source: GTT S.p.A. – Gruppo Torinese Trasporti (<a href="https://www.gtt.to.it" target="_blank" rel="noopener">gtt.to.it</a>)';

  let mapEl: HTMLDivElement;
  let map: MapLibreMap | undefined;
  let stopMarkers: Marker[] = [];

  let data = $state.raw<Dataset | null>(null);
  let error = $state<string | null>(null);
  let notice = $state<string | null>(null);
  let zoom = $state(TORINO_ZOOM);

  let menuExpanded = $state(false);
  let showZoomButtons = $state(true);
  let showStops = $state(false);
  let showStopNames = $state(false);
  let selectedStop = $state.raw<Stop | null>(null);

  // Sempre riassegnato, mai modificato sul posto.
  let selected = $state.raw<ReadonlySet<string>>(new Set());
  let filters = $state.raw<FilterState>(defaultFilters());
  let clock = $state.raw(new Date()); // aggiornato quando si aprono linee e filtri
  let showPicker = $state(false);
  let showFilters = $state(false);
  let variantGroup = $state.raw<LineGroup | null>(null);
  let nearby = $state.raw<NearbyEntry[] | null>(null);
  let locating = false;
  let favorites = $state.raw<Favorites>(loadFavorites());
  let showFavorites = $state(false);

  const variants = $derived(data ? buildVariants(data.trips) : []);
  const groups = $derived(data ? groupLines(data.routes) : []);
  const byRoute = $derived(indexByRoute(variants));
  const agencyIds = $derived.by(() => {
    const order = (id: string) => (id === 'U' ? 0 : id === 'E' ? 1 : 2);
    return data ? agencies(data.routes).sort((a, b) => order(a) - order(b)) : [];
  });

  const lines = $derived(data ? pickerLines(groups, byRoute, data, filters, clock) : []);
  const chips = $derived(data ? selectedLines(groups, byRoute, data.routes, selected) : []);
  const metro = $derived(data ? metroLabels(data) : new Map<string, string>());
  const dataDate = $derived(data ? formatYmd(data.manifest.feed_version) : null);

  const entries = $derived(
    data && variantGroup
      ? variantEntries(lines.find((l) => l.group === variantGroup)?.variants ?? [], data.calendar)
      : [],
  );

  function setSelection(next: ReadonlySet<string>) {
    selected = next;
    if (map && data) drawLines(map, data, variants.filter((v) => next.has(v.key)));
    refreshStopMarkers();
  }

  function setVariants(keys: string[], select: boolean) {
    const next = new Set(selected);
    for (const key of keys) {
      if (select) next.add(key);
      else next.delete(key);
    }
    setSelection(next);
  }

  // Ricerca e "Vedi linea": aggiunge le varianti di oggi, a prescindere dai filtri.
  function showLine(group: LineGroup) {
    if (!data) return;
    const today = toDateFilter(defaultFilters(), new Date());
    setVariants(variantsOnDate(group, byRoute, data.calendar, today).map((v) => v.key), true);
  }

  // Un filtro di data più stretto toglie dalla mappa le varianti che non vi rientrano.
  function changeFilters(next: FilterState) {
    const dateChanged =
      next.dateMode !== filters.dateMode || next.pickedDate !== filters.pickedDate || next.runningNow !== filters.runningNow;
    filters = next;
    clock = new Date();
    if (!dateChanged || !data) return;
    const calendar = data.calendar;
    const filter = toDateFilter(next, clock);
    setSelection(
      new Set(variants.filter((v) => selected.has(v.key) && variantMatchesDate(v, calendar, filter)).map((v) => v.key)),
    );
  }

  function openPicker() {
    clock = new Date();
    showPicker = true;
  }

  function closePicker() {
    showPicker = false;
    showFilters = false;
    variantGroup = null;
  }

  // Ricostruisce i badge: le fermate delle linee selezionate sempre, come in Flutter;
  // tutte quelle in vista solo se attive e oltre la soglia di zoom.
  function refreshStopMarkers() {
    for (const marker of stopMarkers) marker.remove();
    stopMarkers = [];
    if (!map || !data) return;
    const ofLines = stopsOfVariants(data.stops, data.stopVariants, selected);
    const inView = showStops && map.getZoom() >= LABEL_ZOOM ? data.stops : [];
    stopMarkers = createStopMarkers(map, [...new Set([...ofLines, ...inView])], {
      metroLabels: metro,
      showNames: showStopNames,
      favoriteIds: new Set(favorites.stops),
      onSelect: selectStop,
    });
  }

  let noticeTimer: ReturnType<typeof setTimeout> | undefined;
  function showNotice(message: string, duration = 4000) {
    notice = message;
    clearTimeout(noticeTimer);
    noticeTimer = setTimeout(() => (notice = null), duration);
  }

  // Centra la mappa sull'utente ed elenca le linee in servizio ora nei dintorni.
  async function showNearby() {
    if (!data || !map || locating) return;
    locating = true;
    showNotice('Ricerca della posizione…', 20000);
    try {
      const position = await currentPosition();
      notice = null;
      map.flyTo({ center: [position.longitude, position.latitude], zoom: Math.max(map.getZoom(), LABEL_ZOOM) });
      const { stopCount, entries } = await findNearby(position, data, groups, byRoute, new Date(), loadStopDepartures);
      if (stopCount === 0) showNotice(`Nessuna fermata entro ${NEARBY_RADIUS}m`);
      else if (entries.length === 0) showNotice(`Nessuna linea in servizio ora entro ${NEARBY_RADIUS}m`);
      else nearby = entries;
    } catch (e) {
      showNotice(e instanceof Error ? e.message : String(e));
    } finally {
      locating = false;
    }
  }

  function toggleStops() {
    showStops = !showStops;
    if (showStops && map && map.getZoom() < LABEL_ZOOM) {
      showNotice("Effettua uno zoom più ravvicinato per mostrare le fermate nell'area");
    }
    refreshStopMarkers();
  }

  function toggleStopNames() {
    showStopNames = !showStopNames;
    refreshStopMarkers();
  }

  function selectStop(stop: Stop) {
    showStops = true;
    selectedStop = stop;
    map?.flyTo({ center: [stop.lon, stop.lat], zoom: Math.max(map.getZoom(), LABEL_ZOOM + 1) });
    refreshStopMarkers();
  }

  function viewLineFromStop(shortName: string) {
    const group = groups.find((g) => g.shortName === shortName);
    if (group) showLine(group);
    selectedStop = null;
  }

  function toggle(kind: keyof Favorites, id: string) {
    favorites = toggleFavorite(favorites, kind, id);
    if (!saveFavorites(favorites)) showNotice('Il browser non permette di salvare i preferiti');
    if (kind === 'stops') refreshStopMarkers();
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
      attributionControl: { customAttribution: GTT_ATTRIBUTION },
    });
    map = instance;
    instance.on('zoom', () => (zoom = instance.getZoom()));
    instance.on('moveend', refreshStopMarkers);

    let active = true;
    instance.on('load', () => {
      addLineLayers(instance);
      loadDataset()
        .then((loaded) => {
          if (active) data = loaded;
        })
        .catch((e: unknown) => {
          error = e instanceof Error ? e.message : String(e);
        });
    });

    return () => {
      active = false;
      clearTimeout(noticeTimer);
      instance.remove();
      map = undefined;
    };
  });
</script>

<div class="app">
  <TopBar
    {data}
    {groups}
    {menuExpanded}
    ontogglemenu={() => (menuExpanded = !menuExpanded)}
    online={showLine}
    onstop={selectStop}
  />

  <main>
    <div class="map" bind:this={mapEl}></div>

    <SideMenu
      expanded={menuExpanded}
      {showStops}
      {showZoomButtons}
      {dataDate}
      onlines={openPicker}
      onfavorites={() => (showFavorites = true)}
      ontogglestops={toggleStops}
      onnearby={showNearby}
      ontogglezoom={() => (showZoomButtons = !showZoomButtons)}
    />

    {#if (showStops || selected.size > 0) && zoom >= LABEL_ZOOM}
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
        <button type="button" class="fab" onclick={() => zoomBy(1)} aria-label="Zoom avanti"><Icon name="add" /></button>
        <button type="button" class="fab" onclick={() => zoomBy(-1)} aria-label="Zoom indietro"><Icon name="remove" /></button>
      {/if}
      <button type="button" class="fab" onclick={resetView} aria-label="Torna al centro di Torino">
        <Icon name="myLocation" />
      </button>
    </div>

    {#if error}
      <p class="message error">Errore: {error}</p>
    {:else if notice}
      <p class="message" role="status">{notice}</p>
    {/if}
  </main>

  {#if showPicker}
    <LinePicker
      {lines}
      {chips}
      {selected}
      filtersChanged={filtersChanged(filters)}
      onclose={closePicker}
      onfilters={() => (showFilters = true)}
      onset={setVariants}
      onclear={() => setSelection(new Set())}
      onvariants={(group) => (variantGroup = group)}
    />
  {/if}

  {#if showFilters}
    <LineFilters {filters} {agencyIds} onchange={changeFilters} onclose={() => (showFilters = false)} />
  {/if}

  {#if variantGroup}
    {@const name = variantGroup.shortName}
    <VariantSheet
      group={variantGroup}
      {entries}
      {selected}
      favorite={favorites.lines.includes(name)}
      onfavorite={() => toggle('lines', name)}
      onset={setVariants}
      onclose={() => (variantGroup = null)}
    />
  {/if}

  {#if showFavorites && data}
    <FavoritesSheet
      {favorites}
      {data}
      {groups}
      onstop={(stop) => {
        showFavorites = false;
        selectStop(stop);
      }}
      online={(group) => {
        showFavorites = false;
        showLine(group);
      }}
      ontoggle={toggle}
      onclose={() => (showFavorites = false)}
    />
  {/if}

  {#if nearby && data}
    <NearbySheet
      entries={nearby}
      {data}
      onshow={(keys) => {
        setVariants(keys, true);
        nearby = null;
      }}
      onstop={(stop) => {
        nearby = null;
        selectStop(stop);
      }}
      onclose={() => (nearby = null)}
    />
  {/if}

  {#if selectedStop && data}
    {#key selectedStop.id}
      {@const id = selectedStop.id}
      <StopSheet
        stop={selectedStop}
        {data}
        favorite={favorites.stops.includes(id)}
        onfavorite={() => toggle('stops', id)}
        onviewline={viewLineFromStop}
        onclose={() => (selectedStop = null)}
      />
    {/key}
  {/if}
</div>

<style>
  .app {
    display: flex;
    flex-direction: column;
    height: 100vh;
    height: 100dvh;
    width: 100vw;
    overflow: hidden;
  }
  main {
    position: relative;
    flex: 1;
    min-height: 0;
  }
  .map {
    position: absolute;
    inset: 0;
  }
  .names {
    position: absolute;
    top: 12px;
    right: 12px;
    z-index: 2;
    font-size: 0.8rem;
    font-weight: 700;
  }
  .fabs {
    position: absolute;
    right: 12px;
    bottom: calc(28px + env(safe-area-inset-bottom));
    display: flex;
    flex-direction: column;
    gap: 8px;
    z-index: 2;
  }
  .message {
    position: absolute;
    left: 12px;
    right: 72px;
    bottom: calc(28px + env(safe-area-inset-bottom));
    z-index: 3;
    margin: 0;
    padding: 12px 16px;
    border-radius: 4px;
    background: #2e3135;
    color: #eff0f7;
    font-size: 0.9rem;
  }
  .error {
    background: #ffdad6;
    color: #93000a;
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
</style>
