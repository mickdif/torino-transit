// Disegno di linee e fermate sulla mappa.
import { Marker, type GeoJSONSource, type Map as MapLibreMap } from 'maplibre-gl';
import { PATHS } from '../components/Icon.svelte';
import type { Dataset, Route, Stop } from './gtfs';
import type { Vehicle } from './vehicles';
import { badgeColors, cleanStopName, lineColor, METRO_RED, type Variant } from './lines';

// Sotto questo zoom le etichette delle linee restano nascoste, come nell'app Flutter.
export const LABEL_ZOOM = 15;
// Zoom minimo per i badge: di tutte le fermate in vista, e di quelle delle linee selezionate.
export const STOP_ZOOM = 14;
export const LINE_STOP_ZOOM = 12;
// A zoom 14 su uno schermo grande le fermate in vista sono parecchie centinaia.
const MAX_STOP_MARKERS = 1500;
const STOP_PIN_COLOR = '#448AFF';
const STOP_FAVORITE_COLOR = '#FFC107'; // oro, con testo scuro per leggerlo

export function addLineLayers(map: MapLibreMap) {
  map.addSource('lines', { type: 'geojson', data: { type: 'FeatureCollection', features: [] } });
  map.addLayer({
    id: 'lines-path',
    type: 'line',
    source: 'lines',
    paint: { 'line-color': ['get', 'color'], 'line-width': 4 },
    layout: { 'line-cap': 'round', 'line-join': 'round' },
  });
  map.addLayer({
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

export function drawLines(map: MapLibreMap, data: Dataset, variants: Variant[]) {
  const source = map.getSource('lines') as GeoJSONSource | undefined;
  if (!source) return;
  // Più servizi condividono lo stesso tracciato: va disegnato una volta sola.
  const unique = new Map(variants.map((v) => [`${v.routeId}|${v.shapeId}`, v]));
  source.setData({
    type: 'FeatureCollection',
    features: [...unique.values()].flatMap((v) => {
      const shape = data.shapes[v.shapeId];
      const route = data.routes[v.routeId];
      if (!shape || shape.length < 2) return [];
      return [
        {
          type: 'Feature' as const,
          properties: { color: lineColor(route), label: route?.short ?? '' },
          geometry: { type: 'LineString' as const, coordinates: shape.map(([lat, lon]) => [lon, lat]) },
        },
      ];
    }),
  });
}

export interface StopMarkerOptions {
  showNames: boolean;
  favoriteIds: ReadonlySet<string>;
  // Le stazioni metro mostrano sempre il nome, su sfondo rosso.
  metroLabels: ReadonlyMap<string, string>;
  onSelect: (stop: Stop) => void;
}

// Badge delle fermate nell'area visibile.
export function createStopMarkers(map: MapLibreMap, stops: Stop[], options: StopMarkerOptions): Marker[] {
  const bounds = map.getBounds();
  const markers: Marker[] = [];
  for (const stop of stops) {
    if (markers.length >= MAX_STOP_MARKERS) break;
    if (!bounds.contains([stop.lon, stop.lat])) continue;
    const el = document.createElement('button');
    el.type = 'button';
    el.className = 'stop-badge';
    const metro = options.metroLabels.get(stop.id);
    const favorite = options.favoriteIds.has(stop.id);
    el.style.background = favorite ? STOP_FAVORITE_COLOR : metro ? METRO_RED : STOP_PIN_COLOR;
    if (favorite) el.style.color = '#1a1c1e';
    el.textContent = metro ?? (options.showNames ? cleanStopName(stop.name) : stop.code);
    el.title = cleanStopName(stop.name);
    el.addEventListener('click', () => options.onSelect(stop));
    markers.push(new Marker({ element: el }).setLngLat([stop.lon, stop.lat]).addTo(map));
  }
  return markers;
}

export interface VehicleOnMap {
  vehicle: Vehicle;
  route: Route | undefined;
  heading: number | null;
}

// Badge dei mezzi, come nell'app Flutter: cerchio con icona e linea, punta nella direzione di marcia.
export function createVehicleMarkers(map: MapLibreMap, items: VehicleOnMap[]): Marker[] {
  return items.map(({ vehicle, route, heading }) => {
    const el = document.createElement('div');
    el.className = 'vehicle';
    el.title = `Mezzo ${vehicle.id} · linea ${route?.short ?? vehicle.route}`;
    const colors = badgeColors(route);
    const circle = document.createElement('div');
    circle.className = 'vehicle-circle';
    circle.style.background = colors.fill;
    if (colors.border) circle.style.borderColor = colors.border;
    circle.innerHTML = `<svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path fill="currentColor" d="${route?.type === 0 ? PATHS.tram : PATHS.bus}"/></svg>`;
    const label = document.createElement('span');
    label.textContent = route?.short ?? vehicle.route;
    circle.append(label);
    el.append(circle);
    const marker = new Marker({ element: el }).setLngLat([vehicle.lon, vehicle.lat]);
    if (heading !== null) {
      // La punta ruota con la mappa; il cerchio resta dritto.
      const wedge = document.createElement('div');
      wedge.className = 'vehicle-wedge';
      const turn = () => (wedge.style.transform = `rotate(${heading - map.getBearing()}deg)`);
      turn();
      map.on('rotate', turn);
      el.append(wedge);
      const remove = marker.remove.bind(marker);
      marker.remove = () => {
        map.off('rotate', turn);
        return remove();
      };
    }
    return marker.addTo(map);
  });
}
