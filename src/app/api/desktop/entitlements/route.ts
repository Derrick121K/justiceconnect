import { createClient } from "@/lib/supabase/server";
import { isSupabaseConfigured } from "@/lib/supabase/env";

const headers = { "Cache-Control": "private, no-store" };
const respond = (body: object, status = 200) => Response.json(body, { status, headers });

export async function GET(request: Request) {
  if (!isSupabaseConfigured) return respond({ error: "Desktop access unavailable" }, 503);
  const db = await createClient();
  const { data: { user } } = await db.auth.getUser();
  if (!user) return respond({ error: "Sign in required" }, 401);
  const firm = new URL(request.url).searchParams.get("firm");
  if (firm !== null && !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(firm)) {
    return respond({ error: "Invalid firm" }, 400);
  }
  if (firm === null) {
    const { data, error } = await db.rpc("list_my_desktop_firms");
    return error ? respond({ error: "Desktop access unavailable" }, 503) : respond({ firms: data ?? [] });
  }
  const { data, error } = await db.rpc("list_my_desktop_modules", { target_firm: firm });
  if (error) return respond({ error: "Desktop access unavailable" }, 503);
  if (!data?.length) return respond({ error: "No desktop modules available for this firm" }, 403);
  return respond({ modules: data.map((module: { module_key: string }) => module.module_key) });
}
