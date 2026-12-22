# Torino Transit

Trasporto pubblico GTT di Torino: mappa, linee, fermate e orari.
La priorità è la web app; l'app Flutter per iPhone è il riferimento per grafica e UX.

## Cartelle

| Cartella | Contenuto |
|---|---|
| `web/` | Web app (Svelte + Vite + MapLibre) |
| `pipeline/` | Script Python che genera i dati statici dal GTFS |
| `flutter/` | App Flutter originale, solo come riferimento |
| `docs/` | Piano, interfaccia di riferimento, note sul real-time |

`worker/` (proxy real-time) verrà creata quando servirà.

## Avvio

Dalla radice del progetto, per generare i dati (senza `--input-dir` scarica lo zip ufficiale):

```
python pipeline/build_data.py
```

Poi, in `web/`:

```
npm install
npm run dev
```

## Controlli

```
python -m unittest discover -s pipeline/tests
```

In `web/`: `npm test` e `npm run check`.

## Storia del progetto

Il branch `archivio/storia-luglio-agosto-2026` conserva lo sviluppo dell'app Flutter precedente
al "restart commit", con i motivi delle scelte nei messaggi di commit. Non va eliminato.
