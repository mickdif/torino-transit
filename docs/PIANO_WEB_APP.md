# Piano: web app Torino Transit con backend minimo

Stato: **in sviluppo** (aggiornato il 22/12/2026). Pipeline dati pronta; web app v1 parziale.
Interfaccia di riferimento: [interfaccia.md](interfaccia.md).

## 1. Obiettivo e vincoli

- Web app per la rete GTT di Torino: mappa, fermate, arrivi (programmati e real-time), preferiti.
- Grafica e UX uguali o molto simili all'app Flutter per iPhone; il real-time può essere posticipato.
- Backend ridotto al minimo: un solo proxy per i dati real-time, perché il browser non può leggerli direttamente (CORS).
- Hosting gratuito o quasi, senza server né database da gestire.
- Non usare API di GTTTools (tools.gtt.cx / repo ornato-t/GTTTools).

## 1b. Roadmap

Aggiornata il 23/12/2026. Sito pubblicato dal PC su https://torino-transit.mldf.workers.dev.

- **v1 (online):** mappa, linee, orari programmati, "Linee vicino a te", tabellone metro. Solo dati statici.
  Da completare: fermate delle linee selezionate, nomi stazione sui badge metro, data degli orari in pagina.
- **Tempo reale (prossimo):** prima la posizione dei mezzi sulla mappa (`vehicle_position`), poi arrivi e ritardi
  nelle fermate (`trip_update`, da verificare di giorno). Introduce il Worker proxy.
- **Preferiti (desiderata):** fermate e linee salvate sul dispositivo, senza account.
- **Stazioni ferroviarie (accantonate):** tabelloni partenze e arrivi; lavoro sul branch `web/treni`.
- **Più avanti:** installazione sulla schermata Home, aggiornamento automatico degli orari (serve un server in
  Italia: GTT non risponde a gran parte degli indirizzi esteri).


## 2. Fonti dati

| Dato | Fonte | Note |
|---|---|---|
| Statico (fermate, linee, orari, tracciati) | GTFS `gtt_gtfs.zip` (AperTO / gtt.to.it) | Circa 64 MB per `stop_times.txt`. Licenza CC BY 4.0 dichiarata da AperTO. |
| Real-time posizione mezzi | GTT GTFS-RT `https://percorsieorari.gtt.to.it/das_gtfsrt/vehicle_position.aspx` | Protobuf, **senza header CORS**. Licenza GTT: uso non commerciale, attribuzione, revocabile. |
| Real-time aggiornamenti corse | GTT GTFS-RT `trip_update.aspx` | Stesse condizioni del feed precedente. |
| Arrivi per fermata | Mato GraphQL `https://plan.muoversiatorino.it/otp/routers/mato/index/graphql` | **Non documentato**, nessun SLA. Accetta POST con CORS per qualsiasi origin. |

Il feed `alerts.aspx` esiste ma non è necessario per la v1.

> **Nota di verifica (17/12/2026)**
> - **Mato CORS:** verificato. Il preflight `OPTIONS` e il `POST` rispondono con `Access-Control-Allow-Origin` per l'origin di test `https://example.pages.dev` (l'header riflette l'origin). Non è ancora verificato per tutte le origin: va ricontrollato con il dominio reale. Se confermato, la v3 può chiamare Mato dal browser e il Worker per `/api/arrivals` diventa facoltativo.
> - **Mato dati:** la query di `flutter/lib/data/mato/mato_arrivals_service.dart` per la palina 867 (MARSIGLI) risponde 200 con partenze, linee e destinazioni. In quel momento `realtime` era `false` su tutte le partenze: il real-time non è sempre disponibile, quindi serve il fallback sugli orari programmati. Il comportamento per palina inesistente non è ancora verificato.
> - **Licenza GTT (stato):** non ancora verificata. Il testo dei termini non è stato trovato (`gtt.to.it/cms/open-data` restituisce 404). Decisione: si procede con la richiesta a GTT prima del lancio pubblico. Prima della v3 serve il link ai termini ufficiali per confermare che un sito pubblico con proxy sia compatibile.
> - **Licenza GTT sul GTFS statico (22/12/2026):** letta su https://www.gtt.to.it/gtt_gtfs_license.html. Solo uso non commerciale; citazione "Data source: GTT S.p.A. – Gruppo Torinese Trasporti" con link a gtt.to.it. Prevale sull'indicazione CC BY 4.0 di altri cataloghi. Il server GTT non risponde a gran parte degli indirizzi esteri.
> - **Progetto:** open source e senza scopo di lucro; l'intenzione è pubblicarlo. Il feed real-time è revocabile.

## 3. Architettura

```
Browser (SPA statica)
  ├─ dati statici GTFS preprocessati (JSON) ──► CDN statica (Cloudflare Pages)
  └─ real-time ──► Cloudflare Worker (proxy + cache)
                      ├─ GTT GTFS-RT (vehicle_position, trip_update)
                      └─ Mato GraphQL (arrivi per fermata)
```

### Componenti e costi stimati

| Componente | Scelta | Costo |
|---|---|---|
| Frontend statico | Cloudflare Pages | 0 € (verificare limiti piano gratuito) |
| Proxy real-time | Cloudflare Worker | 0 € nel piano gratuito (verificare limiti) |
| Build dati | GitHub Actions, job settimanale | 0 € (repo pubblico o minuti inclusi) |
| Dominio | opzionale | circa 10 €/anno |

Hosting scelto: **Cloudflare** (Pages + Workers). Vercel Hobby sarebbe compatibile con la licenza solo per uso personale e non commerciale, e Vercel può disattivare il progetto senza preavviso (termini §4).

## 4. Scelte tecniche

- **Frontend:** SPA JavaScript leggera (Vite + Svelte o React), mappa MapLibre o Leaflet.
  Flutter Web scartato per la v1: il progetto attuale usa `dart:io`, SQLite nativo e `path_provider`, che andrebbero riscritti; il bundle Flutter Web è pesante per il mobile.
- **Dati statici preprocessati:** uno script in CI genera JSON separati:
  - `stops.json`, `routes.json`, tracciati (`shapes`) semplificati;
  - orari aggregati per fermata, caricati on demand, senza scaricare `stop_times` completo.
  Implementato in `pipeline/build_data.py`.
- **Proxy Worker, cache breve (15–30 s):**
  - `/api/vehicles` legge il feed `vehicle_position.aspx` e lo restituisce in binario con header CORS; la decodifica protobuf avviene nel browser.
  - `/api/arrivals/:stop` esegue la POST a Mato e restituisce JSON. La query è quella già in `flutter/lib/data/mato/mato_arrivals_service.dart`.
  - CORS limitato all'origin del sito. Timeout e risposta 503 in caso di errore a monte.
  - Nessun dato personale salvato, nessun log delle posizioni degli utenti.

### Stack deciso (per implementazione)

| Ambito | Scelta | Licenza |
|---|---|---|
| Frontend | Svelte + Vite, TypeScript | MIT |
| Mappa | MapLibre GL JS, tile OpenFreeMap (attribuzione OSM) | BSD-3 / ODbL dati |
| Proxy | Worker Cloudflare con Hono, TypeScript | MIT |
| Decodifica GTFS-RT | `gtfs-realtime-bindings` | Apache-2.0 |
| Pipeline dati | Python, `pipeline/build_data.py` | open source |
| Test | Vitest (unit), Playwright (E2E) | MIT / Apache-2.0 |
| Hosting | Cloudflare Pages + Workers, piano gratuito | servizio proprietario |
| Struttura | monorepo: `web/`, `worker/` (futura), `pipeline/`, `docs/`, `flutter/` (riferimento) | — |

Preferenza generale: componenti open source. Cloudflare è l'unica eccezione, scelta per il piano gratuito; il proxy con Hono resta migrabile su un VPS.

## 5. Fasi

**Fase 0 – Prerequisiti**
- ~~Sistemare il repo Flutter~~: **completato**. l'app ora è in `flutter/`.
- Chiarire la licenza: valutare una richiesta a GTT per uso pubblico e CORS prima del lancio.

**Fase 1 – Pipeline dati (CI)**
- Script Python che scarica il GTFS e genera i JSON.
- Controlli di validità: conteggio fermate e linee, dimensione dei file.
- Workflow GitHub Actions che a ogni push su `web/v0` e ogni settimana genera i dati, costruisce il sito e lo pubblica su Cloudflare (la build su Cloudflare non riesce a scaricare da GTT).

**Fase 2 – Worker proxy**
- Endpoint `/api/vehicles` e `/api/arrivals/:stop`, cache, timeout, gestione errori.
- Test locali con `wrangler dev`.

**Fase 3 – Frontend (per versione)**
- v1: mappa con fermate e tracciati; ricerca fermata per codice o nome; orari programmati per fermata e linea; geolocalizzazione (solo HTTPS, quindi su Pages).
- v2: tabelloni delle stazioni dei treni.
- v3: arrivi real-time con indicazione dei ritardi, appoggiati al Worker.
- v4: posizione dei mezzi sulla mappa. Polling ogni 15–20 s, filtro per area visibile, percorso dallo `shape_id` del viaggio, bus e tram da `routes.txt`. Interpolazione opzionale.
- Trasversale: preferiti in `localStorage`; PWA opzionale per installazione su iOS.

**Fase 4 – Deploy**
- Pages collegato al repo con build automatica.
- Worker deployato da CI con `wrangler`.
- Dominio personalizzato e HTTPS.

**Fase 5 – Test e monitoraggio**
- Unit test per parsing GTFS-RT, parsing arrivi Mato, formattazione orari.
- Test manuali su Safari iOS e Chrome Android.
- Uptime check gratuito sull'endpoint del Worker.
- Controllo della dimensione del bundle.

**Fase 6 – Lancio e manutenzione**
- Aggiornamento settimanale dei dati statici.
- Monitoraggio di eventuali cambi negli endpoint Mato e GTT (non documentati).

## 6. Rischi

| Rischio | Impatto | Mitigazione |
|---|---|---|
| Licenza GTT e uso pubblico del real-time | Blocco del feed, problemi legali | Contatto preventivo a GTT; proxy disattivabile |
| Mato non documentato | Arrivi non disponibili | Fallback su orari programmati; messaggio chiaro |
| Limiti del piano gratuito | Costi o throttling | Verificare i limiti prima del lancio; cache |
| Dati statici obsoleti | Orari errati | Workflow settimanale monitorato |
| Repo Flutter incoerente | Perdita di codice di riferimento | Fase 0 prima di qualsiasi riuso |
| Richieste Worker (100k/giorno nel piano gratuito) | Blocco oltre circa 15–20 utenti con polling costante (v4) | Cache del CDN senza invocare il Worker, da verificare con Cache Rule su dominio custom; eventuale piano a pagamento |
| CPU Worker (10 ms nel piano gratuito) | Errore 1102 sui picchi | Decodifica misurata circa 0,15 ms a regime; test a freddo prima di v3; piano a pagamento come fallback |
| Feed GTT-RT vecchio o fermo | Posizioni errate | Mostrare l'età del dato, nascondere i veicoli oltre soglia |

## 7. Decisioni aperte

1. Repository remoto e deploy: la pipeline oggi non pubblica i dati.
2. Fonte dati per i tabelloni treni (v2): verificare API pubbliche e termini di utilizzo.
3. Licenza: preparare una bozza di richiesta a GTT, oppure procedere come progetto personale non pubblico?

Decisioni prese: hosting Cloudflare; scope per versioni come da roadmap (posizione mezzi in v4); framework Svelte; mappa MapLibre con OpenFreeMap; TypeScript; monorepo; ripristino dei file Flutter dall'indice git (completato).
Decisioni pipeline (17/12/2026): la webapp non scarica mai il GTFS, lo fa solo la CI. La CI controlla settimanalmente lo zip ufficiale con richiesta condizionale (ETag) e ricostruisce i JSON solo se cambia `feed_version` in `feed_info.txt`, perché l'ETag cambia anche senza variazioni dei dati. Artefatti generati in CI e deployati su Pages, senza commit nel repo. `gtt_gtfs/` è rimossa dal tracking git e ignorata; `flutter/assets/gtfs/` resta perché la app Flutter la usa.
