// ─── early-decision.ts ────────────────────────────────────────────────────────
// Decides when the edge function has enough provider answers to respond, so one
// slow provider never holds the user hostage.
// No Deno globals, no external imports — works in both Deno and Node/Vitest.

import { computeConsensus, normalizeScientificName, type ModelInput } from "./consensus.ts";

/** After this long, a single usable answer is enough to respond. */
export const SOFT_DEADLINE_MS = 8_000;

/** Extra time PlantNet gets once the LLMs are decided (its p95 is < 1s). */
export const PLANTNET_GRACE_MS = 1_000;

/**
 * True when at least two LLMs agree on the species. Genus-only agreement does
 * not count, including two models that both answer just "dahlia": the third
 * model may still settle which species it is.
 */
export function hasSpeciesAgreement(results: ModelInput[]): boolean {
  const withSpecies = results.filter(
    (r) => r.scientificName !== null && normalizeScientificName(r.scientificName).includes(" "),
  );
  for (const { matchLevel } of computeConsensus(withSpecies).values()) {
    if (matchLevel === "exact" || matchLevel === "normalized") return true;
  }
  return false;
}

export interface EarlyDecision<L, P> {
  /** LLM answers available at decision time, in the order they were launched. */
  llmResults: L[];
  /** null when PlantNet had not answered within its grace period. */
  plantnetResult: P | null;
}

/**
 * Resolves as soon as one of these holds:
 *   1. two LLMs agree on the species,
 *   2. every LLM has finished,
 *   3. the soft deadline has passed and at least one LLM succeeded.
 *
 * Callers must pass promises that never reject (failures are result values).
 * Pending promises are left running so the caller can still log their outcome.
 */
export async function waitForDecision<L extends ModelInput, P>(
  llmCalls: Promise<L>[],
  plantnetCall: Promise<P>,
  softDeadlineMs = SOFT_DEADLINE_MS,
  plantnetGraceMs = PLANTNET_GRACE_MS,
): Promise<EarlyDecision<L, P>> {
  const settled: (L | undefined)[] = llmCalls.map(() => undefined);
  const available = () => settled.filter((r): r is L => r !== undefined);

  let deadlineTimer: ReturnType<typeof setTimeout> | undefined;
  await new Promise<void>((resolve) => {
    let deadlinePassed = false;
    const check = () => {
      const results = available();
      if (
        results.length === llmCalls.length ||
        hasSpeciesAgreement(results) ||
        (deadlinePassed && results.some((r) => r.success))
      ) {
        resolve();
      }
    };
    llmCalls.forEach((call, i) => {
      call.then((r) => {
        settled[i] = r;
        check();
      });
    });
    deadlineTimer = setTimeout(() => {
      deadlinePassed = true;
      check();
    }, softDeadlineMs);
  });
  clearTimeout(deadlineTimer);

  // Freeze the LLM answers now: a late one must not change the decision.
  const llmResults = available();

  let graceTimer: ReturnType<typeof setTimeout> | undefined;
  const plantnetResult = await Promise.race([
    plantnetCall,
    new Promise<null>((resolve) => {
      graceTimer = setTimeout(() => resolve(null), plantnetGraceMs);
    }),
  ]);
  clearTimeout(graceTimer);

  return { llmResults, plantnetResult };
}
