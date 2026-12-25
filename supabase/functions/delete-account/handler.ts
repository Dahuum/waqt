// No client parameters identify the account. Auth verifies the bearer first.
export async function removeAccount(
  request: Request,
  project: string,
  publicKey: string,
  serverKey: string,
  send: typeof fetch = fetch,
) {
  const result = (status: number) =>
    new Response(null, { status, headers: { "Cache-Control": "no-store" } });
  if (request.method !== "POST") return result(405);
  if (!project || !publicKey || !serverKey) return result(503);
  const authorization = request.headers.get("Authorization") || "";
  if (!/^Bearer [^\s]+$/i.test(authorization)) return result(401);
  try {
    const checked = await send(project + "/auth/v1/user", {
      redirect: "error",
      headers: { apikey: publicKey, authorization },
    });
    if (!checked.ok) return result(checked.status >= 500 ? 503 : 401);
    const { id } = await checked.json();
    if (
      typeof id !== "string" ||
      !/^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(id)
    ) return result(401);
    const deleted = await send(project + "/auth/v1/admin/users/" + id, {
      method: "DELETE",
      redirect: "error",
      headers: { apikey: serverKey, authorization: "Bearer " + serverKey },
    });
    return result(deleted.ok ? 204 : 502);
  } catch {
    return result(503);
  }
}
