export type Position = { start: Record<string, never> } | { track: { _0: number } } | { home: { _0: number } };
export type MovementSegment = { marble: number; displacement: boolean; route: Position[]; startMS: number; durationMS: number };
export type Step = { marble: number; destination: Position };
export type Marble = { seat: number; number: number; position: Position };
export type Move = { cardIndex: number; steps: Step[] };
export type Card = { joker: Record<string, never> } | { standard: { rank: number; suit: string } };
export type Member = { id: string; name: string; color: number; ready: boolean; partner?: string; isBot: boolean };
export type Snapshot = {
  room: {
    ruleset: string;
    revision: number;
    individual: boolean;
    members: Member[];
    invitations: { sender: string; recipient: string }[];
    seats: string[];
    activeSeat?: number;
    winner?: number;
    presentingMove: boolean;
    elapsedMoveMS?: number;
    sampledAtMS?: number;
    marbles: Marble[];
    lastMove?: { revision?: number; card?: Card; segments?: MovementSegment[]; durationMS?: number; seat: number; steps: Step[]; before: Marble[]; routes: Position[][] };
  };
  player: string;
  personal: { seat?: number; hand: Card[]; legalPlays: Move[] };
};

export type Action =
  | { join: { code: string; ticket?: string; name: string; color: number } }
  | { resume: { token: string } }
  | { ready: { revision: number; value: boolean } }
  | { invite: { revision: number; recipient: string } }
  | { respond: { revision: number; sender: string; accept: boolean } }
  | { unpair: { revision: number } }
  | { play: { revision: number; move: Move } }
  | { preview: { revision: number; index: number } };

export type Reply = {
  version: 1;
  requestID?: string;
  token?: string;
  routes?: Position[][];
  snapshot?: Snapshot;
  connectedPlayers?: string[];
  error?: "versionMismatch" | "unauthorized" | "staleRevision" | "rejected";
};

export function makeRequest(action: Action) {
  // getRandomValues also works on an HTTP LAN origin.
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  const id = Array.from(bytes, (byte, index) =>
    ([4, 6, 8, 10].includes(index) ? "-" : "") + byte.toString(16).padStart(2, "0")
  ).join("");
  return { version: 1, id, action };
}

export function decodeReply(text: unknown): Reply {
  if (typeof text !== "string") throw new Error("Invalid response format");
  const reply = JSON.parse(text) as Reply | null;
  if (reply?.version !== 1) throw new Error("Unsupported host protocol");
  if (reply.snapshot) {
    const { room, player, personal } = reply.snapshot;
    if (!Number.isInteger(room?.revision) || !Array.isArray(room.members) ||
        !Array.isArray(room.seats) || !Array.isArray(room.marbles) || !Array.isArray(room.invitations) ||
        typeof player !== "string" || !Array.isArray(personal?.hand) ||
        !Array.isArray(personal.legalPlays)) throw new Error("Invalid game snapshot");
  }
  return reply;
}
