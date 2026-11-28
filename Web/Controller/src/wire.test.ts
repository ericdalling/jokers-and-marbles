import { describe, expect, it } from "vitest";
import { decodeReply, makeRequest } from "./wire";

describe("browser wire protocol", () => {
  it("wraps Swift's tagged action with a versioned command identifier", () => {
    const action = { ready: { revision: 7, value: true } };
    const request = makeRequest(action);
    expect(request).toMatchObject({ version: 1, action });
    expect(request.id).toMatch(/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/);
  });
  it("rejects unsupported protocols and malformed snapshots", () => {
    expect(() => decodeReply('{"version":2}')).toThrow("Unsupported host protocol");
    expect(() => decodeReply('{"version":1,"snapshot":{"room":{}}}')).toThrow("Invalid game snapshot");
    expect(decodeReply('{"version":1,"error":"staleRevision"}').error).toBe("staleRevision");
  });
});
