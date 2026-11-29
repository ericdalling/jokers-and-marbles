import type { Card } from "./wire";

const ranks = ["", "Ace", "2", "3", "4", "5", "6", "7", "8", "9", "10", "Jack", "Queen", "King"];
const symbols = { hearts: "♥", diamonds: "♦", clubs: "♣", spades: "♠" };

export function cardName(card: Card) {
  return "joker" in card ? "Joker" : `${ranks[card.standard.rank]} of ${card.standard.suit}`;
}

export function CardFace({ card }: { card: Card }) {
  const suit = "standard" in card ? card.standard.suit : undefined;
  const rank = "standard" in card ? card.standard.rank : undefined;
  const corner = rank === undefined ? "JOKER" : ({ 1: "A", 11: "J", 12: "Q", 13: "K" }[rank] ?? rank);
  const symbol = suit ? symbols[suit as keyof typeof symbols] : "✦";
  return (
    <span className={`card-face ${!suit || suit === "hearts" || suit === "diamonds" ? "card-red" : ""}`} aria-hidden="true">
      <span className="card-corner">{corner}<small>{symbol}</small></span>
      <span className="card-emblem">{symbol}</span>
      <span className="card-corner card-corner-bottom">{corner}<small>{symbol}</small></span>
    </span>
  );
}
