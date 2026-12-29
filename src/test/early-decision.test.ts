import { describe, it, expect, vi, beforeEach, afterEach } from "vitest";
import {
  hasSpeciesAgreement,
  waitForDecision,
  PLANTNET_GRACE_MS,
  SOFT_DEADLINE_MS,
} from "../../supabase/functions/identify-plant/early-decision";
import type { ModelInput, ModelName } from "../../supabase/functions/identify-plant/consensus";

const ok = (model: ModelName, scientificName: string | null): ModelInput => ({
  model, success: true, scientificName,
});
const failed = (model: ModelName): ModelInput => ({ model, success: false, scientificName: null });
const after = <T,>(ms: number, value: T) =>
  new Promise<T>((resolve) => setTimeout(() => resolve(value), ms));

describe("hasSpeciesAgreement", () => {
  it("accepts exact and normalized matches", () => {
    expect(hasSpeciesAgreement([ok("claude", "ficus lyrata"), ok("gemini", "ficus lyrata")])).toBe(true);
    expect(hasSpeciesAgreement([ok("claude", "ficus lyrata 'bambino'"), ok("gemini", "ficus lyrata")])).toBe(true);
  });

  it("rejects identical answers that only name the genus", () => {
    expect(hasSpeciesAgreement([ok("gemini", "dahlia"), ok("gpt4o", "dahlia")])).toBe(false);
    expect(hasSpeciesAgreement([ok("gemini", "dahlia spp."), ok("gpt4o", "dahlia")])).toBe(false);
  });

  it("rejects genus-only matches, single answers and failures", () => {
    expect(hasSpeciesAgreement([ok("claude", "ficus lyrata"), ok("gemini", "ficus benjamina")])).toBe(false);
    expect(hasSpeciesAgreement([ok("claude", "ficus lyrata")])).toBe(false);
    expect(hasSpeciesAgreement([ok("claude", "ficus lyrata"), failed("gemini")])).toBe(false);
  });
});

describe("waitForDecision", () => {
  beforeEach(() => { vi.useFakeTimers(); });
  afterEach(() => { vi.useRealTimers(); });

  async function run(llm: Promise<ModelInput>[], plantnet: Promise<string>) {
    const start = Date.now();
    const pending = waitForDecision(llm, plantnet).then((r) => ({ ...r, ms: Date.now() - start }));
    await vi.runAllTimersAsync();
    return pending;
  }

  it("does not wait for a slow model once two agree on the species", async () => {
    const r = await run([
      after(15_000, failed("claude")),
      after(3_000, ok("gemini", "ficus lyrata")),
      after(4_000, ok("gpt4o", "ficus lyrata")),
    ], after(400, "pn"));
    expect(r.ms).toBe(4_000);
    expect(r.llmResults.map((x) => x.model)).toEqual(["gemini", "gpt4o"]);
    expect(r.plantnetResult).toBe("pn");
  });

  it("waits for the third model when the first two disagree", async () => {
    const r = await run([
      after(6_000, ok("claude", "ficus lyrata")),
      after(3_000, ok("gemini", "ficus benjamina")),
      after(4_000, ok("gpt4o", "ficus lyrata")),
    ], after(400, "pn"));
    expect(r.ms).toBe(6_000);
    expect(r.llmResults).toHaveLength(3);
  });

  it("settles for one usable answer at the soft deadline", async () => {
    const r = await run([
      after(15_000, failed("claude")),
      after(100, failed("gemini")),
      after(4_000, ok("gpt4o", "ficus lyrata")),
    ], after(400, "pn"));
    expect(r.ms).toBe(SOFT_DEADLINE_MS);
    expect(r.llmResults.map((x) => x.model)).toEqual(["gemini", "gpt4o"]);
  });

  it("keeps waiting past the soft deadline while nothing usable has arrived", async () => {
    const r = await run([
      after(11_000, ok("claude", "ficus lyrata")),
      after(100, failed("gemini")),
      after(200, failed("gpt4o")),
    ], after(400, "pn"));
    expect(r.ms).toBe(11_000);
  });

  it("returns as soon as every model has failed", async () => {
    const r = await run(
      [after(300, failed("claude")), after(100, failed("gemini")), after(200, failed("gpt4o"))],
      after(50, "pn"),
    );
    expect(r.ms).toBe(300);
    expect(r.llmResults.every((x) => !x.success)).toBe(true);
  });

  it("gives PlantNet only its grace period and freezes the LLM answers", async () => {
    const r = await run([
      after(2_500, ok("claude", "ficus benjamina")),
      after(2_000, ok("gemini", "ficus lyrata")),
      after(2_000, ok("gpt4o", "ficus lyrata")),
    ], after(9_000, "pn"));
    expect(r.ms).toBe(2_000 + PLANTNET_GRACE_MS);
    expect(r.plantnetResult).toBeNull();
    expect(r.llmResults).toHaveLength(2);
  });
});
