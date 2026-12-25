import { removeAccount } from "../functions/delete-account/handler.ts";

Deno.test("only the verified owner is passed to Auth administration", async () => {
  const owner = "c930cc28-567b-402a-9336-739aad0778ac";
  const url = "https://example.invalid";
  for (
    const state of [
      "missing",
      "denied",
      "bad-id",
      "valid",
      "unavailable",
      "wrong-method",
    ]
  ) {
    let calls = 0;
    const post = state !== "wrong-method";
    const request = new Request(url, {
      method: post ? "POST" : "GET",
      headers: state === "missing" ? {} : { Authorization: "Bearer example" },
      body: post ? '{"id":"00000000-0000-0000-0000-000000000000"}' : null,
    });
    const response = await removeAccount(
      request,
      url,
      "client",
      "server",
      async (path, init) => {
        calls++;
        const key = new Headers(init?.headers).get("apikey");
        if (calls === 1) {
          if (path !== url + "/auth/v1/user" || key !== "client") throw Error();
          if (state === "denied") return new Response(null, { status: 401 });
          return Response.json({ id: state === "bad-id" ? "invalid" : owner });
        }
        if (
          key !== "server" || path !== url + "/auth/v1/admin/users/" + owner ||
          init?.method !== "DELETE"
        ) throw Error();
        return new Response(null, {
          status: state === "unavailable" ? 500 : 200,
        });
      },
    );
    const expected = state === "valid"
      ? 204
      : state === "unavailable"
      ? 502
      : !post
      ? 405
      : 401;
    const count = state === "valid" || state === "unavailable"
      ? 2
      : state === "missing" || !post
      ? 0
      : 1;
    if (response.status !== expected || calls !== count) throw Error(state);
  }
});
