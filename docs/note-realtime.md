# Note sul real-time

Raccolte dai commit dell'app Flutter (agosto 2026). Osservazioni sul feed di allora: vanno
riverificate prima di implementare la funzione.

## GTFS-RT GTT
- I `trip_id` real-time non corrispondono a quelli del GTFS statico.
- `TripUpdate` non valorizza `route_id`: si abbina con `start_time` e si conferma la linea
  tramite `vehicle_id` sul feed delle posizioni (circa 95% in comune).
- La presenza di `start_time` in `VehiclePosition` oscillava dal 92% al 2% nella stessa ora.
- `stop_time_update` non ha `stop_id`, solo `stop_sequence`.
- Circa il 2,5% dei mezzi ha posizione (0, 0): va trattata come assente.

## Decisione di prodotto
Un orario di arrivo viene solo dal `TripUpdate` di GTT o dall'orario programmato, mai da una
stima sulla posizione GPS: con le deviazioni mostrava come in arrivo mezzi già passati.

## Alternativa: Mato (OTP)
Abbina già orari e real-time lato server. Client in `flutter/lib/data/mato/`. Endpoint e forma
della query sono stati individuati tramite GTTTools (GPL-3.0); non ne va copiato il codice.
