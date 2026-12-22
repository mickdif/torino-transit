<script lang="ts">
  import { onMount } from 'svelte';
  import { Map as MapLibreMap, type Marker } from 'maplibre-gl';
  import 'maplibre-gl/dist/maplibre-gl.css';
  import Icon from './components/Icon.svelte';
  import LineFilters from './components/LineFilters.svelte';
  import LinePicker, { type PickerLine } from './components/LinePicker.svelte';
  import NearbySheet from './components/NearbySheet.svelte';
  import SideMenu from './components/SideMenu.svelte';
  import StopSheet from './components/StopSheet.svelte';
  import TopBar from './components/TopBar.svelte';
  import VariantSheet from './components/VariantSheet.svelte';
  import { loadDataset, loadJson } from './lib/data';
  import { torinoSecondsOfDay } from './lib/departures';
  import { defaultFilters, filtersChanged, type FilterState } from './lib/filters';
  import { torinoDay, type Dataset, type Departure, type Stop } from './lib/gtfs';
  import {
    agencies,
    buildVariants,
    groupLines,
    routeMatchesFilters,
    variantEntries,
    variantMatchesDate,
    type DateFilter,
    type LineGroup,
    type Variant,
  } from './lib/lines';
  import { NEARBY_RADIUS, nearbyEntries, nearbyStops, type NearbyEntry } from './lib/nearby';
  import { addLineLayers, createStopMarkers, drawLines, LABEL_ZOOM } from './lib/mapLayers';

  const STYLE_URL = 'https://tiles.openfreemap.org/styles/liberty';
  const TORINO: [number, number] = [7.6869, 45.0703];
  const TORINO_ZOOM = 13;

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
  let highlightedStopId: string | null = null;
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

  const variants = $derived(data ? buildVariants(data.trips) : []);
  const groups = $derived(data ? groupLines(data.routes) : []);
  const byRoute = $derived.by(() => {
    const out = new Map<string, Variant[]>();
    for (const v of variants) {
      const list = out.get(v.routeId);
      if (list) list.push(v);
      else out.set(v.routeId, [v]);
    }
    return out;
  });
  const agencyIds = $derived.by(() => {
    const order = (id: string) => (id === 'U' ? 0 : id === 'E' ? 1 : 2);
    return data ? agencies(data.routes).sort((a, b) => order(a) - order(b)) : [];
  });

  function dateFilter(f: FilterState, now: Date): DateFilter {
    const day = torinoDay(f.dateMode === 'date' ? new Date(`${f.pickedDate}T12:00:00`) : now);
    return { mode: f.dateMode, ...day, runningNow: f.runningNow, nowSeconds: torinoSecondsOfDay(now) };
  }

  // Varianti di una linea che passano il filtro data.
  function onDate(group: LineGroup, filter: DateFilter): Variant[] {
    if (!data) return [];
    const calendar = data.calendar;
    return group.routeIds
      .flatMap((id) => byRoute.get(id) ?? [])
      .filter((v) => variantMatchesDate(v, calendar, filter));
  }

  // Linee mostrate nella griglia: filtri di agenzia, notturne e data; la metro per prima.
  const pickerLines = $derived.by(() => {
    if (!data) return [];
    const loaded = data;
    const filter = dateFilter(filters, clock);
    const lines: PickerLine[] = [];
    for (const group of groups) {
      const routeIds = group.routeIds.filter((id) => routeMatchesFilters(loaded.routes[id], filters));
      if (routeIds.length === 0) continue;
      const found = onDate({ ...group, routeIds }, filter);
      if (found.length > 0) lines.push({ group, route: loaded.routes[routeIds[0]], variants: found });
    }
    const isMetro = (line: PickerLine) => line.route.type === 1;
    return [...lines.filter(isMetro), ...lines.filter((l) => !isMetro(l))];
  });

  const chips = $derived.by(() => {
    if (!data) return [];
    const loaded = data;
    return groups.flatMap((group) => {
      const found = group.routeIds.flatMap((id) => byRoute.get(id) ?? []).filter((v) => selected.has(v.key));
      return found.length > 0 ? [{ group, route: loaded.routes[found[0].routeId], variants: found }] : [];
    });
  });

  const entries = $derived(
    data && variantGroup
      ? variantEntries(pickerLines.find((l) => l.group === variantGroup)?.variants ?? [], data.calendar)
      : [],
  );

  function setSelection(next: ReadonlySet<string>) {
    selected = next;
    if (map && data) drawLines(map, data, variants.filter((v) => next.has(v.key)));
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
    const today = dateFilter(defaultFilters(), new Date());
    setVariants(onDate(group, today).map((v) => v.key), true);
  }

  // Un filtro di data più stretto toglie dalla mappa le varianti che non vi rientrano.
  function changeFilters(next: FilterState) {
    const dateChanged =
      next.dateMode !== filters.dateMode || next.pickedDate !== filters.pickedDate || next.runningNow !== filters.runningNow;
    filters = next;
    clock = new Date();
    if (!dateChanged || !data) return;
    const calendar = data.calendar;
    const filter = dateFilter(next, clock);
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

  // Ricostruisce i badge: solo con le fermate attive e oltre la soglia di zoom.
  function refreshStopMarkers() {
    for (const marker of stopMarkers) marker.remove();
    stopMarkers = [];
    if (!map || !data || !showStops || map.getZoom() < LABEL_ZOOM) return;
    stopMarkers = createStopMarkers(map, data.stops, {
      showNames: showStopNames,
      highlightedId: highlightedStopId,
      onSelect: selectStop,
    });
  }

  let noticeTimer: ReturnType<typeof setTimeout> | undefined;
  function showNotice(message: string, duration = 4000) {
    notice = message;
    clearTimeout(noticeTimer);
    noticeTimer = setTimeout(() => (notice = null), duration);
  }

  function currentPosition(): Promise<GeolocationPosition> {
    return new Promise((resolve, reject) =>
      navigator.geolocation.getCurrentPosition(resolve, reject, { enableHighAccuracy: true, timeout: 15000 }),
    );
  }

  // Centra la mappa sull'utente ed elenca le linee in servizio ora nei dintorni.
  async function showNearby() {
    if (!data || !map || locating) return;
    if (!window.isSecureContext || !navigator.geolocation) {
      showNotice('La posizione è disponibile solo su una connessione sicura (HTTPS)');
      return;
    }
    locating = true;
    showNotice('Ricerca della posizione…', 20000);
    try {
      const { latitude, longitude } = (await currentPosition()).coords;
      notice = null;
      map.flyTo({ center: [longitude, latitude], zoom: Math.max(map.getZoom(), LABEL_ZOOM) });
      const found = nearbyStops(data.stops, latitude, longitude);
      if (found.length === 0) {
        showNotice(`Nessuna fermata entro ${NEARBY_RADIUS}m`);
        return;
      }
      const stops = await Promise.all(
        found.map(async (s) => ({
          ...s,
          // Le fermate senza partenze non hanno un file.
          departures: await loadJson<{ departures: Departure[] }>(`stops/${s.stop.id}.json`).then(
            (file) => file.departures,
            () => [],
          ),
        })),
      );
      const now = new Date();
      const running = dateFilter({ ...defaultFilters(now), runningNow: true }, now);
      const entries = nearbyEntries(stops, data, groups, (g) => onDate(g, running).map((v) => v.key), {
        ...torinoDay(now),
        seconds: torinoSecondsOfDay(now),
      });
      if (entries.length === 0) showNotice(`Nessuna linea in servizio ora entro ${NEARBY_RADIUS}m`);
      else nearby = entries;
    } catch (e) {
      const denied = (e as GeolocationPositionError).code === 1;
      showNotice(denied ? 'Permesso di localizzazione negato' : 'Impossibile ottenere la posizione');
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
    highlightedStopId = stop.id;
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
      onlines={openPicker}
      ontogglestops={toggleStops}
      onnearby={showNearby}
      ontogglezoom={() => (showZoomButtons = !showZoomButtons)}
    />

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
      lines={pickerLines}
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
    <VariantSheet group={variantGroup} {entries} {selected} onset={setVariants} onclose={() => (variantGroup = null)} />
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
      <StopSheet stop={selectedStop} {data} onviewline={viewLineFromStop} onclose={() => (selectedStop = null)} />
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
