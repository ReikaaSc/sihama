import { createClient } from "npm:@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL");
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
const cleanupCronSecret = Deno.env.get("CLEANUP_CRON_SECRET");
if (!supabaseUrl || !serviceRoleKey || !cleanupCronSecret) {
  throw new Error("Missing Supabase Edge Function environment variables.");
}

const admin = createClient(supabaseUrl, serviceRoleKey, {
  auth: {
    autoRefreshToken: false,
    persistSession: false,
  },
});

type ClaimedReport = {
  laporan_id: string;
  jalur_foto: string | null;
};

function parseClaimedReports(value: unknown): ClaimedReport[] {
  if (!Array.isArray(value)) {
    throw new Error("Claim RPC returned an invalid report batch.");
  }
  return value.map((entry) => {
    if (typeof entry !== "object" || entry === null) {
      throw new Error("Claim RPC returned an invalid report.");
    }
    const report = entry as Record<string, unknown>;
    if (
      typeof report.laporan_id !== "string" ||
      (report.jalur_foto !== null && typeof report.jalur_foto !== "string")
    ) {
      throw new Error("Claim RPC returned an invalid report.");
    }
    return {
      laporan_id: report.laporan_id,
      jalur_foto: report.jalur_foto,
    };
  });
}

function respond(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return respond(405, { error: "Method not allowed." });
  }

  if (request.headers.get("x-cleanup-secret") !== cleanupCronSecret) {
    return respond(401, { error: "Authentication required." });
  }

  try {
    const { data: reports, error: claimError } = await admin.rpc(
      "claim_expired_unclaimed_reports",
      { p_batch_size: 100 },
    );
    if (claimError) throw claimError;
    const claimedReports = parseClaimedReports(reports);
    if (claimedReports.length === 0) {
      return respond(200, { claimed: 0, deleted: 0 });
    }

    const reportIds = claimedReports.map((report) => report.laporan_id);
    const photoPaths = claimedReports
      .map((report) => report.jalur_foto)
      .filter((path): path is string => path != null && path.length > 0);

    if (photoPaths.length > 0) {
      const { error: storageError } = await admin.storage
        .from("sihama-media")
        .remove(photoPaths);
      if (storageError) {
        await releaseClaims(reportIds);
        throw storageError;
      }
    }

    const { data: deleted, error: finalizeError } = await admin.rpc(
      "finalize_expired_unclaimed_reports",
      { p_report_ids: reportIds },
    );
    if (finalizeError) {
      await releaseClaims(reportIds);
      throw finalizeError;
    }

    return respond(200, { claimed: reportIds.length, deleted });
  } catch (error) {
    console.error("Unclaimed report cleanup failed.", error);
    return respond(500, { error: "Report cleanup failed." });
  }
});

async function releaseClaims(reportIds: string[]) {
  const { error } = await admin.rpc("release_expired_unclaimed_reports", {
    p_report_ids: reportIds,
  });
  if (error) {
    console.error("Failed to release report cleanup claims.", error);
    throw error;
  }
}
