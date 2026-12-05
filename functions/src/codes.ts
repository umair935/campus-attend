import { createHmac } from "node:crypto";

// Must match lib/src/domain/qr_code.dart in the Flutter app.
export const STEP_SECONDS = 15;
const PREFIX = "campusattend";
const VERSION = "1";

export interface ScannedCode {
  classId: string;
  sessionId: string;
  step: number;
  code: string;
}

export function stepAt(time: Date): number {
  return Math.floor(Math.floor(time.getTime() / 1000) / STEP_SECONDS);
}

export function codeFor(secret: string, sessionId: string, step: number): string {
  return createHmac("sha256", secret).update(`${sessionId}:${step}`).digest("hex").slice(0, 8);
}

export function parse(raw: string): ScannedCode | null {
  const parts = raw.trim().split(":");
  if (parts.length !== 6 || parts[0] !== PREFIX || parts[1] !== VERSION) return null;
  const step = Number(parts[4]);
  if (!Number.isInteger(step) || !parts[2] || !parts[3] || !/^[0-9a-f]{8}$/.test(parts[5])) return null;
  return { classId: parts[2], sessionId: parts[3], step, code: parts[5] };
}

/** Accepts the current step and the one before it, so a code is valid for 15 to 30 seconds. */
export function verify(secret: string, scanned: ScannedCode, now: Date): boolean {
  const current = stepAt(now);
  if (scanned.step !== current && scanned.step !== current - 1) return false;
  const expected = Buffer.from(codeFor(secret, scanned.sessionId, scanned.step));
  const given = Buffer.from(scanned.code);
  return expected.length === given.length && timingSafeEqual(expected, given);
}

function timingSafeEqual(a: Buffer, b: Buffer): boolean {
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}
