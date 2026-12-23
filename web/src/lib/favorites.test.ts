import { describe, expect, it } from 'vitest';
import { loadFavorites, saveFavorites, toggleFavorite } from './favorites';

function memory(initial: string | null = null) {
  let value = initial;
  return () => ({ getItem: () => value, setItem: (_: string, next: string) => void (value = next) });
}

describe('preferiti', () => {
  it('aggiunge e toglie', () => {
    const one = toggleFavorite({ stops: [], lines: [] }, 'stops', '12');
    expect(one).toEqual({ stops: ['12'], lines: [] });
    expect(toggleFavorite(one, 'stops', '12').stops).toEqual([]);
  });

  it('rilegge quello che ha salvato', () => {
    const store = memory();
    expect(saveFavorites({ stops: ['1'], lines: ['4'] }, store)).toBe(true);
    expect(loadFavorites(store)).toEqual({ stops: ['1'], lines: ['4'] });
  });

  it('ignora dati rovinati o browser che nega la memoria', () => {
    expect(loadFavorites(memory('{nope'))).toEqual({ stops: [], lines: [] });
    const denied = () => {
      throw new Error('denied');
    };
    expect(loadFavorites(denied)).toEqual({ stops: [], lines: [] });
    expect(saveFavorites({ stops: [], lines: [] }, denied)).toBe(false);
  });
});
