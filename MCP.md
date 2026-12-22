# JO × MCP — scope (proposal, not built)

Companion to `johub/DESIGN.md` §5 (the hub's MCP surface). Status: **SCOPED** —
nothing here is implemented yet; this is the agreed shape before code.

## Goal

JO's artefacts (images, audio, models, bookmarks) become *referenceable things*:
an `@` mention attaches an artefact by a stable IRI, and that reference is carried
to the model as an MCP resource. JO has no MCP client or server today; this scope
adds the minimum **real** MCP surface to make "send as MCP resource" true — not a
text stub.

## Where MCP sits in the ecosystem

- **johub** is an MCP **server** (Rust, hand-rolled JSON-RPC 2.0, stdio +
  streamable-HTTP) exposing app-management **tools** (`list_apps`, `install`,
  `launch`, …). Its tool JSON-Schema maps 1:1 onto JO's TOOLING.md capability
  shape (DESIGN §5.1).
- DESIGN **§5.2** foresees JO's tooling growing a `launcher` capability that
  **calls** the hub's MCP — JO as MCP **client**. That bridge is separate and
  later.
- **This scope is the other direction:** JO **exposing** its artefacts as MCP
  **resources**, so agents / the hub / any MCP client can discover and read them,
  and JO's own `@` mentions can reference them by IRI.

## Role decision (proposed)

JO is an MCP **server** for its artefacts. The §5.2 client bridge to the hub is a
later, separate phase.

## The Godot constraint (the hard part)

Godot ships an HTTP **client** and `TCPServer`, but **no HTTP server**. A
streamable-HTTP MCP server in GDScript means hand-rolling HTTP over `TCPServer`;
stdio MCP is awkward for a GUI app. Options:

- **A. GDScript server inside JO** — hand-rolled JSON-RPC + minimal HTTP over
  `TCPServer`, localhost. Self-contained (no extra binary, "just works" for a
  kid's install); most protocol code in the least natural place; the HTTP layer
  is fiddly.
- **B. Rust sidecar (recommended)** — a small binary reusing johub's JSON-RPC
  core + transports, serving JO's artefacts as resources. JO writes an artefact
  manifest into `.jo/`; the sidecar reads it. Protocol code stays where it is
  proven (johub); costs a second binary + a manifest contract.
- **C. The hub absorbs it** — extend johub to also serve JO's artefact resources
  (reading JO's `.jo`). One MCP server for the ecosystem; couples the hub to JO's
  data layout.

Recommendation: **B** — protocol code stays proven, JO keeps a simple manifest
contract, and the same sidecar core can later host the §5.2 client bridge.
(If shipping a sidecar binary is unacceptable for a child's install, **A** is the
self-contained fallback.)

## Resource + IRI model

- IRI scheme: `jo://artefacts/<kind>/<skill>/<name>` — kind ∈ `image`, `audio`,
  `model`, `bookmark`. Stable per skill+name; resolves to a file path / model id /
  bookmark URL via the manifest.
- MCP surface v1: `resources/list` (the active skill's artefacts),
  `resources/read` (return the artefact — path/URI + metadata; images/audio as
  `resource_link` or inline per MCP content rules), `resources/templates` later.
- Manifest contract: JO writes `.jo/mcp/artefacts.json` (kind, iri, title,
  path/uri, mime) whenever the active skill or artefacts change. The server reads
  it — no JO-side protocol code beyond writing the manifest.

## @mention integration (the UI payoff)

- The `@` picker lists **only** the active skill's artefacts (images / audio /
  models / bookmarks) — stripping `@scene` / `@selection` / `@skill` / `@file` /
  `@folder` (those get rebuilt from ground up later, per TODO).
- Selecting inserts `@artefact:<iri>`; resolution emits an MCP-style resource
  block (iri + kind + title) into the request. When the send path speaks MCP that
  block becomes a `resource_link`; until then it is a readable reference.

## Phases

1. **Manifest + references (no protocol yet).** Artefacts-only `@` picker, the
   `.jo/mcp/artefacts.json` manifest, and IRI reference blocks in the request.
   Delivers the UI + the reference shape; de-risks before any server.
2. **Server.** Sidecar (B) or in-JO (A) MCP server: `resources/list` +
   `resources/read` over the manifest.
3. **MCP-aware send path.** The model client emits `resource_link`s; a local MCP
   gateway (or the hub) resolves them for the provider.
4. **Client bridge (later).** §5.2 — JO tooling calls the hub's MCP (`launcher`).

## Open decisions

- Sidecar (B) vs in-JO (A) vs hub-absorbs (C).
- Who resolves `resource_link`s for the provider today — gateway, hub, or none yet.
- v1 transport: streamable-HTTP (localhost) vs stdio.
- Images/audio served as base64 inline, or as file URIs the client fetches.