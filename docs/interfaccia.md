# Interfaccia di riferimento (app Flutter)

La web app deve riprodurre grafica e UX dell'app Flutter. In caso di dubbio fa fede il codice in
`flutter/lib/presentation/map/`. Il real-time è rimandato.

## Schermata principale
- Barra in alto: pulsante ☰ e ricerca "Cerca linea o fermata" (linee e fermate, ordinate per pertinenza).
- A sinistra, **sempre visibili** come pulsanti tondi piccoli: Linee, Fermate in vista, Linee vicino a te.
  ☰ li espande con etichetta e aggiunge "Impostazioni": Pulsanti zoom, Info database (solo debug).
- In basso a destra: zoom + / − (visibili di default) e ricentra su Torino.
- In alto a destra, solo con fermate visibili (zoom ≥ 15): codice palina / nome fermata.

## Selettore "Linee" (foglio dal basso, 60%, trascinabile 35–85%)
- Azioni: Filtri (con pallino se diversi dal default), [mezzi in tempo reale], seleziona tutte,
  deseleziona tutte, cerca.
- Striscia orizzontale delle linee selezionate (tocco = rimuove).
- Griglia di badge tondi colorati, metro per prima. Tocco = tutta la linea;
  pressione lunga = scelta della singola direzione/variante.

## Filtri
- Agenzia (default: **Urbano**), solo notturne, solo in servizio ora (solo con "Attive oggi"),
  data: Attive oggi / Tutte le varianti / Scegli data.

## Scheda fermata (max 85%)
- Titolo con codice palina; viste "Per linea" e "Cronologico".
- Per linea: 3 corse, poi "Mostra altre corse" (5 alla volta); "Vedi linea sulla mappa".

## Linee vicino a te (max 85%)
- Fermate entro 200 m, solo varianti in servizio ora; viste "Per linea" e "Per fermata".
- Azioni: mostra tutte sulla mappa, vedi fermata.

## Regole
- Colori: metro rosso, tram verde, bus urbano blu, extraurbano arancio, altro viola.
- Notturne: fondo blu notte e bordo giallo (riconosciute da `route_long_name` che inizia con "notturna").
- Selezionare una linea non sposta né zooma la mappa.
- Fermate blu; rossa solo quella scelta dall'utente.
- Nomi fermata senza il prefisso "Fermata NNN - ".

## Differenze note della web app (22/12/2026)
- Il menu a sinistra è nascosto dietro ☰.
- Manca il selettore linee (griglia e varianti): "Linee e filtri" apre solo i filtri.
- Manca "Linee vicino a te".
- Filtro agenzia iniziale "Tutte"; pulsanti zoom nascosti di default.
- Manca "solo in servizio ora".
