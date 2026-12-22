// Posizione del telefono, con messaggi leggibili quando non è disponibile.
export function currentPosition(): Promise<GeolocationCoordinates> {
  if (!window.isSecureContext || !navigator.geolocation) {
    return Promise.reject(new Error('La posizione è disponibile solo su una connessione sicura (HTTPS)'));
  }
  return new Promise((resolve, reject) =>
    navigator.geolocation.getCurrentPosition(
      (position) => resolve(position.coords),
      (error) =>
        reject(new Error(error.code === 1 ? 'Permesso di localizzazione negato' : 'Impossibile ottenere la posizione')),
      { enableHighAccuracy: true, timeout: 15000 },
    ),
  );
}
