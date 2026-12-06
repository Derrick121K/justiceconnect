import { createClient } from "@supabase/supabase-js";
import { createInterface } from "node:readline/promises";
import { stdin, stdout } from "node:process";
const origin = "https://haoqyqjpvfybpehslcyw.supabase.co";
const email = "derrick@jmsekapaholdings.co.za";
const expectedId = "0e691130-0c38-4851-9e7a-495c2c7e11db";
const key = process.env.JC_MFA_ANON_KEY;
const password = process.env.JC_MFA_PASSWORD;
delete process.env.JC_MFA_PASSWORD;
delete process.env.JC_MFA_ANON_KEY;
if (!key || !password || !stdin.isTTY || !stdout.isTTY) {
 console.error("Run the PowerShell enrollment launcher interactively.");
 process.exit(1);
}
if (key.startsWith("eyJ")) {
 try {
  const claims = JSON.parse(Buffer.from(key.split(".")[1], "base64url").toString("utf8"));
  if (claims.role !== "anon" || claims.ref !== "haoqyqjpvfybpehslcyw") throw Error();
 } catch { console.error("Use only the legacy anon key for JusticeConnect."); process.exit(1); }
} else if (!key.startsWith("sb_publishable_")) {
 console.error("Use only a publishable or legacy anon key."); process.exit(1);
}
const db = createClient(origin, key, { auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false } });
const rl = createInterface({ input: stdin, output: stdout });
let phase = "sign in", signedIn = false;
try {
 const login = await db.auth.signInWithPassword({ email, password });
 if (login.error || login.data.user?.id !== expectedId) throw Error();
 signedIn = true;
 phase = "list factors";
 const factors = await db.auth.mfa.listFactors();
 if (factors.error) throw Error();
 let factor = factors.data.totp.find(f => f.status === "verified");
 if (!factor) {
  const existing = factors.data.all;
  if (existing.length) {
   phase = "remove exposed unfinished factor";
   if (existing.length !== 1 || existing[0].id !== "5e255d2f-c95c-4439-8b46-856d58558e5f" || existing[0].status !== "unverified" || existing[0].factor_type !== "totp") throw Error();
   const removed = await db.auth.mfa.unenroll({ factorId: existing[0].id });
   if (removed.error) throw Error();
   const remaining = await db.auth.mfa.listFactors();
   if (remaining.error || remaining.data.all.length) throw Error();
   console.log("PASS exposed unfinished factor removed through Supabase Auth.");
  }
  phase = "enroll TOTP";
  const result = await db.auth.mfa.enroll({ factorType: "totp", friendlyName: "JusticeConnect administrator" });
  if (result.error || !result.data?.totp?.secret) throw Error();
  factor = result.data;
  console.log("PRIVATE: Add a time-based account named JusticeConnect to your authenticator using this manual setup key.");
  console.log(result.data.totp.secret);
  console.log("Do not copy the key into chat, screenshots, logs or messages.");
 }
 phase = "verify authenticator";
 let verified = false;
 for (let i=0;i<3;i++) {
  const code = (await rl.question("Current six-digit authenticator code: ")).trim();
  if (!/^\\d{6}$/.test(code)) { console.log("Enter exactly six digits."); continue; }
  const challenge = await db.auth.mfa.challenge({ factorId: factor.id });
  if (challenge.error) throw Error();
  const result = await db.auth.mfa.verify({ factorId: factor.id, challengeId: challenge.data.id, code });
  if (!result.error) { verified = true; break; }
  console.log("Verification failed. Use a fresh code.");
 }
 if (!verified) throw Error();
 phase = "verify AAL2";
 const aal = await db.auth.mfa.getAuthenticatorAssuranceLevel();
 const checked = await db.auth.mfa.listFactors();
 if (aal.error || checked.error || aal.data.currentLevel !== "aal2" || !checked.data.totp.some(f => f.id === factor.id && f.status === "verified")) throw Error();
 console.log("PASS hosted JusticeConnect administrator TOTP verified; session AAL2.");
} catch {
 console.error("FAIL administrator MFA at step: " + phase + ". No existing factor was removed.");
 process.exitCode = 1;
} finally {
 rl.close();
 if (signedIn) {
  try { const result = await db.auth.signOut({ scope: "local" }); if (result.error) throw Error(); }
  catch { console.error("Local session sign-out could not be verified."); process.exitCode = 1; }
 }
}
