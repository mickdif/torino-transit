// Preferiti salvati nel browser: id delle fermate e sigle delle linee.
export interface Favorites {
  stops: string[];
  lines: string[];
}

const KEY = 'preferiti';
type Store = Pick<Storage, 'getItem' | 'setItem'>;

const strings = (value: unknown): string[] => (Array.isArray(value) ? value.filter((v) => typeof v === 'string') : []);

// Se il browser nega o ha rovinato i dati si riparte da un elenco vuoto.
export function loadFavorites(store: () => Store = () => localStorage): Favorites {
  try {
    const saved = JSON.parse(store().getItem(KEY) ?? '{}');
    return { stops: strings(saved?.stops), lines: strings(saved?.lines) };
  } catch {
    return { stops: [], lines: [] };
  }
}

// Falso se il browser non permette di salvare.
export function saveFavorites(favorites: Favorites, store: () => Store = () => localStorage): boolean {
  try {
    store().setItem(KEY, JSON.stringify(favorites));
    return true;
  } catch {
    return false;
  }
}

export function toggleFavorite(favorites: Favorites, kind: keyof Favorites, id: string): Favorites {
  const list = favorites[kind];
  return { ...favorites, [kind]: list.includes(id) ? list.filter((v) => v !== id) : [...list, id] };
}
