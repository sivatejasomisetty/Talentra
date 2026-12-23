import { roles, emailFor } from "../roles";
import { timingSafeEqual } from "node:crypto";

// Local fixture selector only. Never issue a session, cookie, token or database identity.
function enabled(req) {
  return (
    !process.env.VERCEL &&
    !process.env.TALENTRA_API_ORIGIN &&
    !!process.env.TALENTRA_DEMO_PASSWORD &&
    /^(localhost|127\.0\.0\.1)(:\d+)?$/.test(req.headers.get("host") || "")
  );
}
function reply(body, status = 200) {
  return Response.json(body, {
    status,
    headers: { "Cache-Control": "no-store" },
  });
}
export function GET(req) {
  return reply({ enabled: enabled(req) });
}
export async function POST(req) {
  if (!enabled(req)) return reply({}, 404);
  if (
    req.headers.get("content-type") !== "application/json" ||
    Number(req.headers.get("content-length")) > 2048
  )
    return reply({}, 400);
  const body = await req.json().catch(() => null);
  const role = roles.find(([key]) => emailFor(key) === body?.email);
  if (!role || typeof body.password !== "string") return reply({}, 401);
  const entered = Buffer.from(body.password),
    expected = Buffer.from(process.env.TALENTRA_DEMO_PASSWORD);
  if (entered.length !== expected.length || !timingSafeEqual(entered, expected))
    return reply({}, 401);
  return reply({ view: role[0] });
}
