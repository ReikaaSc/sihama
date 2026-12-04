import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL");
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if (!supabaseUrl || !serviceRoleKey) {
  throw new Error("Missing Supabase Edge Function environment variables.");
}

const admin = createClient(supabaseUrl, serviceRoleKey, {
  auth: {
    autoRefreshToken: false,
    persistSession: false,
  },
});

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return respond(405, { error: "Method not allowed." });
  }

  const authorization = request.headers.get("Authorization");
  const accessToken = authorization?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!accessToken) return respond(401, { error: "Authentication required." });

  const { data: userData, error: userError } = await admin.auth.getUser(
    accessToken,
  );
  if (userError || !userData.user) {
    return respond(401, { error: "Authentication required." });
  }

  try {
    const userId = userData.user.id;
    const bucket = admin.storage.from("sihama-media");
    const prefixes = ["reports", "orders", "products", "verifikasi"].map(
      (folder) => `${folder}/${userId}`,
    );
    const pendingPrefixes = [...prefixes];
    const paths: string[] = [];

    while (pendingPrefixes.length > 0) {
      const prefix = pendingPrefixes.pop()!;
      let offset = 0;
      const pageSize = 100;

      while (true) {
        const { data, error } = await bucket.list(prefix, {
          limit: pageSize,
          offset,
          sortBy: { column: "name", order: "asc" },
        });
        if (error) throw error;

        for (const entry of data) {
          const path = `${prefix}/${entry.name}`;
          if (entry.id == null) {
            pendingPrefixes.push(path);
          } else {
            paths.push(path);
          }
        }

        if (data.length < pageSize) break;
        offset += data.length;
      }
    }

    for (let start = 0; start < paths.length; start += 100) {
      const { error } = await bucket.remove(paths.slice(start, start + 100));
      if (error) throw error;
    }

    const { error: productsError } = await admin
      .from("produk")
      .delete()
      .eq("dibuat_oleh", userId);
    if (productsError) throw productsError;

    const { error: deleteUserError } = await admin.auth.admin.deleteUser(
      userId,
    );
    if (deleteUserError) throw deleteUserError;

    return respond(200, { deleted: true });
  } catch (error) {
    console.error("Account deletion failed.", error);
    return respond(500, {
      error: "Account data could not be fully deleted. Please contact support.",
    });
  }
});
