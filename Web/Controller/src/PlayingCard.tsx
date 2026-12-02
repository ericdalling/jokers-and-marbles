import type { Card } from "./wire";

const ranks = ["", "Ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "Jack", "Queen", "King"];
const faces = import.meta.glob<string>("../assets/cards/*.svg", {
  eager: true, import: "default", query: "?url&no-inline",
});

export function cardName(card: Card) {
  return "joker" in card ? "Joker" : `${ranks[card.standard.rank]} of ${card.standard.suit}`;
}

export function cardFaceID(card: Card) {
  return "joker" in card ? "joker" : `${card.standard.suit}-${card.standard.rank}`;
}

export function CardFace({ card }: { card: Card }) {
  const id = cardFaceID(card);
  return <img className="card-face" src={faces[`../assets/cards/${id}.svg`]} data-card-face={id} alt="" draggable={false} />;
}
