// Tells a partner about a planned moment (BACKLOG.md Ticket 18, "Planned moments").
// Called by the app right after a plan is made or moved ("planned"), and right after the
// partner confirms ("confirmed"). The push text never says which day, and holds nothing
// else: the lock screen can be seen by other people.
//   planned:   the person who planned calls it; the partner is told.
//   confirmed: the partner who confirmed calls it; the person who planned is told.
// Removing a plan sends nothing, on purpose.
//
// Safe to call more than once: the notification is "claimed" atomically through
// partner_notified_at / owner_notified_at, so one plan (or one new day, since moving a plan
// clears the claim) sends at most one push.
import { serve } from "https://deno.land/std@0.190.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { corsHeaders, sendPushToUsers } from "../_shared/pushHelpers.ts";

const FLAG = "planned_moments";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

const handler = async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response(null, { headers: corsHeaders });
  }

  try {
    const authHeader = req.headers.get("Authorization");
    if (!authHeader) return json({ error: "Unauthorized" }, 401);

    const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

    const token = authHeader.replace("Bearer ", "");
    const { data: { user }, error: authError } = await supabase.auth.getUser(token);
    if (authError || !user) return json({ error: "Unauthorized" }, 401);

    const { moment_id, kind }: { moment_id?: string; kind?: string } = await req.json().catch(() => ({}));
    if (!moment_id) return json({ error: "moment_id is required" }, 400);
    if (kind !== "planned" && kind !== "confirmed") return json({ error: "kind must be planned or confirmed" }, 400);

    // Flag first: when the feature is off nothing is sent, whatever the app says.
    const { data: enabled, error: flagError } = await supabase.rpc("feature_enabled_for", {
      flag_key: FLAG,
      uid: user.id,
    });
    if (flagError) throw flagError;
    if (!enabled) return json({ sent: 0, skipped: "feature_off" });

    const { data: moment } = await supabase
      .from("planned_moments")
      .select("id, couple_id, user_id, confirmed_at, completed_at")
      .eq("id", moment_id)
      .maybeSingle();
    if (!moment) return json({ error: "Moment not found" }, 404);

    // The moment must belong to the caller's couple.
    const { data: couple } = await supabase
      .from("couples")
      .select("user1_id, user2_id")
      .eq("id", moment.couple_id)
      .maybeSingle();
    if (!couple || (couple.user1_id !== user.id && couple.user2_id !== user.id)) {
      return json({ error: "Moment not found" }, 404);
    }

    const callerIsOwner = moment.user_id === user.id;
    const recipientId = callerIsOwner ? (couple.user1_id === user.id ? couple.user2_id : couple.user1_id) : moment.user_id;
    const claimColumn = kind === "planned" ? "partner_notified_at" : "owner_notified_at";

    if (kind === "planned") {
      if (!callerIsOwner) return json({ error: "Only the person who planned can announce a plan" }, 403);
      if (moment.completed_at) return json({ sent: 0, skipped: "already_happened" });
    } else {
      if (callerIsOwner) return json({ error: "Only the partner can announce a confirmation" }, 403);
      if (!moment.confirmed_at) return json({ error: "Nothing confirmed yet" }, 400);
    }

    // Claim the notification: only the first caller gets a row back.
    const { data: claimed, error: claimError } = await supabase
      .from("planned_moments")
      .update({ [claimColumn]: new Date().toISOString() })
      .eq("id", moment.id)
      .is(claimColumn, null)
      .select("id");
    if (claimError) throw claimError;
    if (!claimed || claimed.length === 0) return json({ sent: 0, skipped: "already_notified" });

    // Only notify someone who can see the feature themselves.
    const { data: recipientEnabled } = await supabase.rpc("feature_enabled_for", { flag_key: FLAG, uid: recipientId });
    if (!recipientEnabled) return json({ sent: 0, skipped: "partner_feature_off" });

    const body = kind === "planned" ? "Your partner planned something. See when." : "Your partner confirmed.";

    const sent = await sendPushToUsers(supabase, [recipientId], "fiftytwoormore", body, {
      screen: "Home",
      action: "openMoments",
    });

    return json({ sent });
  } catch (error) {
    console.error("Error in notify-partner-planned:", error);
    return json({ error: "Internal error" }, 500);
  }
};

serve(handler);
