import { describe, expect, it } from "vitest";
import { cardFaceID, cardName } from "./PlayingCard";
import type { Card } from "./wire";

const artwork = import.meta.glob<string>("../assets/cards/*.svg", { eager: true, import: "default", query: "?raw" });

describe("shared card artwork", () => {
  const suits = ["hearts", "diamonds", "clubs", "spades"] as const;

  it.each(suits)("uses correct pip counts, color, and opposing indices for %s", suit => {
    for (let rank = 1; rank <= 13; rank++) {
      const card: Card = { standard: { rank, suit } };
      expect(cardFaceID(card)).toBe(`${suit}-${rank}`);
      expect(cardName(card)).toContain(` of ${suit}`);
      const face = artwork[`../assets/cards/${cardFaceID(card)}.svg`];
      expect(face.match(/data-corner/g)).toHaveLength(2);
      expect(face).toContain('data-corner="true" transform="rotate(180 60 84)"');
      const ink = suit === "hearts" || suit === "diamonds" ? "#a51e36" : "#242025";
      expect(face).toContain(`stroke="${ink}"`);
      if (rank < 11) {
        expect(face.match(/data-pip/g)).toHaveLength(rank);
        expect(face.match(/rotate\(180\) scale/g) ?? []).toHaveLength(Math.floor(rank / 2) - (rank === 6 || rank === 7 || rank === 8 ? 1 : 0));
      } else {
        expect(face).toContain('data-court="true"');
        expect(face).toContain('<g transform="rotate(180 60 84)">');
      }
    }
  });

  it("bundles a distinct illustrated joker and all 52 standard faces", () => {
    expect(Object.keys(artwork)).toHaveLength(53);
    expect(new Set(Object.values(artwork)).size).toBe(53);
    expect(artwork[`../assets/cards/${cardFaceID({ joker: {} })}.svg`]).toContain('data-court="true"');
  });
});
